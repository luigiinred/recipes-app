import RecipeKit
import SwiftUI
import WebKit

/// Online search, always on, and each of its sources, on unless switched off in Settings → Search.
enum SearchSetting: String, CaseIterable, Identifiable {
    case discoverSearch, searchWeb, searchGoogle, searchFollowedSites, searchYouTube

    var id: String { rawValue }
    var key: String { "feature.\(rawValue)" }

    var parent: SearchSetting? { self == .discoverSearch ? nil : .discoverSearch }

    var isOn: Bool {
        if self == .discoverSearch { return true }
        let defaults = UserDefaults.standard
        let value = defaults.object(forKey: key) == nil || defaults.bool(forKey: key)
        return value && (parent?.isOn ?? true)
    }

    var title: String {
        switch self {
        case .discoverSearch: "Search Recipes Online"
        case .searchWeb: "Web Results"
        case .searchGoogle: "Search the Web"
        case .searchFollowedSites: "Sites You Follow"
        case .searchYouTube: "YouTube"
        }
    }

    var detail: String {
        switch self {
        case .discoverSearch: "When you search the Kitchen or Recipes, recipes from the web show up under your own."
        case .searchWeb: "Google's results, read in a hidden browser, shown as a clean list. DuckDuckGo fills in when Google gives none."
        case .searchGoogle: "A last row that opens Google; tapping a result shows it as a recipe."
        case .searchFollowedSites: "Posts from the WordPress sites in your feeds."
        case .searchYouTube: "Recipe videos."
        }
    }
}

struct SearchSettingsPage: View {
    var body: some View {
        ThemedForm {
            Section {
                ForEach(SearchSetting.allCases.filter { $0.parent != nil }) { SearchSettingToggle(setting: $0) }
            } header: {
                Text("Sources")
            } footer: {
                Text("None of these need an account or a key.")
            }
        }
        .formStyle(.grouped)
        .themedCanvas()
        .navigationTitle("Search")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// Each result's page, read once as its row appears, for the photo and time a search engine leaves out.
@MainActor
final class OnlineResultPreviews {
    static let shared = OnlineResultPreviews()
    private var loading: [URL: Task<PagePreview?, Never>] = [:]

    func preview(for link: URL) async -> PagePreview? {
        if let task = loading[link] { return await task.value }
        let task = Task { await PagePreview.load(link) }
        loading[link] = task
        return await task.value
    }
}

/// Google in the app's browser, at the end of every search.
struct SearchTheWebLink: View {
    @AppStorage(SearchSetting.searchGoogle.key) private var enabled = true
    let query: String

    var body: some View {
        if enabled, let url = RecipeSearch.webSearchURL(query) {
            NavigationLink { RecipeWebBrowser(start: url, title: "“\(query)”") } label: {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                    Text("Search Google for “\(query)”").lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").appFont(.footnote, weight: .semibold).foregroundStyle(.tertiary)
                }
                .appFont(.body)
                .padding(16)
                .frame(minHeight: 52)
                .tintedCard()
            }
            .buttonStyle(.plain)
        }
    }
}

/// Google's results for a query, read from the page after it runs in a browser no one sees, since Google only builds them with JavaScript.
@MainActor
enum GoogleResults {
    static func search(_ query: String) async throws -> [RecipeSearchResult] {
        async let fallback = RecipeSearch.web(query)
        var found: [RecipeSearchResult] = []
        if let url = RecipeSearch.webSearchURL(query) {
            let page = WebPage()
            if (try? await finishLoading(page, url)) != nil {
                for _ in 0..<12 {
                    if let results = try? await results(on: page), !results.isEmpty { found = results; break }
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
        }
        guard found.count < 8 else { return found }
        do { return found + (try await fallback) } catch {
            guard found.isEmpty else { return found }
            throw error
        }
    }

    private static func finishLoading(_ page: WebPage, _ url: URL) async throws {
        for try await _ in page.load(URLRequest(url: url, timeoutInterval: 15)) {}
    }

    /// Groups the result cards' links by where they go, taking each card's first lines of text and its first picture.
    private static let script = """
    const groups = new Map();
    for (const a of document.querySelectorAll('#rso a[href], #search a[href]')) {
      if (!a.href.startsWith('http')) continue;
      const u = new URL(a.href);
      if (/(^|\\.)google\\./.test(u.hostname) && u.pathname !== '/goto' && u.pathname !== '/url') continue;
      let group = groups.get(a.href);
      if (!group) { group = { url: a.href, lines: [], image: '' }; groups.set(a.href, group); }
      const lines = (a.innerText || '').split('\\n').map(t => t.trim()).filter(Boolean);
      if (!group.lines.length && lines.length) group.lines = lines.slice(0, 3);
      if (!group.image) {
        const img = a.querySelector('img');
        const src = img && (img.currentSrc || img.src);
        if (src && (src.startsWith('http') || src.startsWith('data:image'))) group.image = src;
      }
    }
    return [...groups.values()].filter(g => g.lines.length).map(g => ({ title: g.lines[0], detail: g.lines.slice(1).join(' '), url: g.url, image: g.image }));
    """

    private static func results(on page: WebPage) async throws -> [RecipeSearchResult] {
        guard let rows = try await page.callJavaScript(script) as? [[String: Any]], !rows.isEmpty else { return [] }
        let cards: [(title: String, detail: String, link: URL, image: URL?)] = rows.compactMap { row in
            guard let title = row["title"] as? String, !title.isEmpty, let link = (row["url"] as? String).flatMap(URL.init(string:)) else { return nil }
            let image = (row["image"] as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }
            return (title, row["detail"] as? String ?? "", link, image)
        }
        let resolved = await withTaskGroup(of: (Int, URL?).self) { group in
            for (index, card) in cards.enumerated() { group.addTask { (index, await destination(of: card.link)) } }
            var found: [Int: URL] = [:]
            for await (index, url) in group { if let url { found[index] = url } }
            return found
        }
        var seen = Set<String>()
        return cards.indices.compactMap { index in
            guard let link = resolved[index], link.scheme?.hasPrefix("http") == true, !RecipeSearch.isSearchEnginePage(link),
                  seen.insert(link.absoluteString).inserted else { return nil }
            let card = cards[index]
            let host = link.host?.replacingOccurrences(of: "www.", with: "") ?? ""
            let rating = card.detail.range(of: #"^\d(\.\d)? \([\d.,]+K?\)"#, options: .regularExpression).map { "★ " + card.detail[$0] }
            return RecipeSearchResult(title: card.title, link: link, source: [host, rating].compactMap { $0 }.joined(separator: " · "),
                                      imageURL: card.image, kind: .web)
        }
    }

    /// Google's mobile links go through `/goto`, which answers with a redirect to the page; this reads it without following.
    nonisolated private static func destination(of url: URL) async -> URL? {
        guard RecipeSearch.isSearchEnginePage(url) else { return url }
        guard url.path == "/goto" else {
            let target = RecipeSearch.destination(of: url)
            return target == url ? nil : target
        }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko)", forHTTPHeaderField: "User-Agent")
        guard let response = try? await URLSession.shared.data(for: request, delegate: StopAtRedirect()).1 as? HTTPURLResponse,
              let location = response.value(forHTTPHeaderField: "Location") else { return nil }
        return URL(string: location, relativeTo: url)?.absoluteURL
    }
}

private final class StopAtRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        nil
    }
}

/// Google in the app. Tapping a result opens it in the app's own recipe layout, with Save to My Recipes, instead of the site.
struct RecipeWebBrowser: View {
    let start: URL
    let title: String

    @State private var page: WebPage?
    @State private var opened: OpenedPage?

    private struct OpenedPage: Identifiable, Hashable {
        let url: URL
        var id: String { url.absoluteString }
    }

    var body: some View {
        Group {
            if let page {
                WebView(page).ignoresSafeArea(edges: .bottom)
            } else {
                RecipeRowsSkeleton().padding(.top, 16)
            }
        }
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationDestination(item: $opened) { opened in
            FoundRecipePage(found: FoundRecipe(link: opened.url))
        }
        .task {
            guard page == nil else { return }
            let page = WebPage(navigationDecider: ResultLinks { opened = OpenedPage(url: $0) })
            page.load(URLRequest(url: start))
            self.page = page
        }
    }
}

/// Keeps searching inside the browser, and hands any page away from the search engine to the recipe preview.
private struct ResultLinks: WebPage.NavigationDeciding {
    let open: @MainActor (URL) -> Void

    func decidePolicy(for action: WebPage.NavigationAction, preferences: inout WebPage.NavigationPreferences) async -> WKNavigationActionPolicy {
        guard let url = action.request.url, action.target?.isMainFrame ?? true, url.scheme?.hasPrefix("http") == true else { return .allow }
        let destination = RecipeSearch.destination(of: url)
        guard !RecipeSearch.isSearchEnginePage(destination) else { return .allow }
        await open(destination)
        return .cancel
    }
}

struct SearchSettingToggle: View {
    let setting: SearchSetting
    @AppStorage private var isOn: Bool

    init(setting: SearchSetting) {
        self.setting = setting
        _isOn = AppStorage(wrappedValue: true, setting.key)
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(setting.title)
                Text(setting.detail).appFont(.caption).foregroundStyle(.secondary)
            }
        }
    }
}


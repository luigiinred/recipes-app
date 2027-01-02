import Foundation
import RecipeKit

/// Looks for sites to follow: a name in the catalog and among YouTube channels, an address by visiting it.
@MainActor @Observable
final class SiteFinder {
    struct Site: Identifiable, Hashable {
        var url: String
        var title: String
        var detail: String
        var id: String { url }
    }

    enum Answer: Equatable {
        case site(Site)
        /// A Mealie server, which needs a name and maybe a key.
        case cookbook(String)
        case nothing(String)
    }

    private(set) var channels: [Site] = []
    private(set) var isSearching = false
    private(set) var channelsFailed = false
    private(set) var isChecking = false
    private(set) var answer: Answer?

    @ObservationIgnored private let discover: @Sendable (URL) async throws -> (url: URL, title: String)
    @ObservationIgnored private let isMealie: @Sendable (URL) async -> Bool
    @ObservationIgnored private let search: @Sendable (String) async throws -> [YouTubeChannel]

    init(
        discover: @escaping @Sendable (URL) async throws -> (url: URL, title: String) = { try await FeedService.discover(from: $0) },
        isMealie: @escaping @Sendable (URL) async -> Bool = { await MealieClient(server: $0, token: "").answers() },
        search: @escaping @Sendable (String) async throws -> [YouTubeChannel] = { try await YouTubeChannels.search($0) }
    ) {
        self.discover = discover
        self.isMealie = isMealie
        self.search = search
    }

    /// The web address in what was typed, when that's what it is.
    static func address(in text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let subreddit = FeedService.subreddit(text) { return subreddit.url }
        guard !text.isEmpty, !text.contains(where: \.isWhitespace), let dot = text.lastIndex(of: "."), dot != text.startIndex,
              text[text.index(after: dot)...].count >= 2,
              let url = URL(string: text.contains("://") ? text : "https://" + text), url.host()?.contains(".") == true else { return nil }
        return url
    }

    static func catalog(_ text: String) -> [Site] {
        let words = text.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return [] }
        return PopularFeed.all.filter { site in
            let all = "\(site.name) \(site.detail) \(site.kind.rawValue)"
            return words.allSatisfy { all.localizedCaseInsensitiveContains($0) }
        }
        .map(Site.init)
    }

    func look(for text: String, pause: Duration = .milliseconds(500)) async {
        answer = nil
        channels = []
        channelsFailed = false
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        isSearching = text.count >= 2 && Self.address(in: text) == nil
        guard isSearching else { return }
        try? await Task.sleep(for: pause)
        guard !Task.isCancelled else { return }
        do {
            let found = try await search(text)
            guard !Task.isCancelled else { return }
            channels = found.map { Site(url: $0.feedURL.absoluteString, title: $0.title, detail: $0.detail.isEmpty ? "YouTube" : $0.detail) }
        } catch {
            guard !Task.isCancelled else { return }
            channelsFailed = true
        }
        isSearching = false
    }

    func check(_ text: String) async {
        guard !isChecking, let url = Self.address(in: text) else { return }
        isChecking = true
        answer = nil
        defer { isChecking = false }
        do {
            let found = try await discover(url)
            answer = .site(Site(url: found.url.absoluteString, title: found.title, detail: FoundCredit.host(of: url)))
        } catch {
            if let server = MealieClient.publicPage(text)?.server ?? MealieClient.normalizedServer(text), await isMealie(server) {
                answer = .cookbook(text)
            } else {
                answer = .nothing(error.isOffline ? "You're offline. Try again when you're back."
                                  : "Nothing to follow at \(FoundCredit.host(of: url)). Try the site's home page.")
            }
        }
    }
}

extension SiteFinder.Site {
    init(_ popular: PopularFeed) { self.init(url: popular.url, title: popular.name, detail: popular.detail) }
}

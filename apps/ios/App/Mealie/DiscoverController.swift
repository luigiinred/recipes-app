import Foundation
import RecipeKit

/// A Mealie server someone shared to browse. The app only ever reads from it.
struct DiscoverSource: Codable, Identifiable, Hashable {
    var id = UUID()
    var server: String
    var token: String
    var username: String?
    var label: String?
    /// Set for a public group, browsed without a token.
    var group: String?

    var host: String { URL(string: server)?.host() ?? server }
    var name: String { label?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? host }
    var link: MealieLink? { MealieClient.normalizedServer(server).map { MealieLink(server: $0, token: token, kind: .discover, group: group) } }
    func browser(session: URLSession = .shared) -> MealieBrowser? {
        MealieClient.normalizedServer(server).map { MealieBrowser(server: $0, token: token, group: group, session: session) }
    }
}

/// The servers shown in Discover on the Recipes tab, each with the recipes read from it so far.
@MainActor
final class DiscoverController: ObservableObject {
    @Published private(set) var sources: [DiscoverSource]
    private var catalogs: [UUID: DiscoverCatalog] = [:]
    private let isPreview: Bool
    private let session: URLSession

    init() {
        isPreview = false
        session = .shared
        sources = MealieCredentials.discoverSources()
    }

    /// For previews, snapshots and tests: never touches the Keychain, and reaches servers only through `session`.
    init(previewing catalogs: [DiscoverCatalog], session: URLSession = .shared) {
        isPreview = true
        self.session = session
        sources = catalogs.map(\.source)
        self.catalogs = Dictionary(uniqueKeysWithValues: catalogs.map { ($0.source.id, $0) })
    }

    func catalog(for id: UUID) -> DiscoverCatalog? {
        if let catalog = catalogs[id] { return catalog }
        guard let source = sources.first(where: { $0.id == id }) else { return nil }
        let catalog = DiscoverCatalog(source: source, session: session)
        catalogs[id] = catalog
        return catalog
    }

    /// Checks the token against the server first. A server can be added more than once, even the one you sync with,
    /// so each entry is its own way in.
    @discardableResult
    func add(address: String, token: String, label: String? = nil) async throws -> DiscoverSource {
        let source = try await checked(address: address, token: token, label: label)
        sources.append(source)
        save()
        return source
    }

    /// Follows the cookbook a link points to. One you follow already is kept, and takes the link's newer key.
    func follow(_ link: MealieLink) async throws -> DiscoverSource {
        if let known = sources.first(where: { $0.link?.server == link.server && $0.token == link.token && $0.group == link.group }) { return known }
        let address = link.group.map { link.server.appendingPathComponent("g").appendingPathComponent($0) } ?? link.server
        let new = try await checked(address: address.absoluteString, token: link.token, label: nil)
        let known = sources.firstIndex {
            $0.server == new.server && $0.group == new.group
                && ($0.token.isEmpty ? new.token.isEmpty : !new.token.isEmpty && new.username?.isEmpty == false && $0.username == new.username)
        }
        guard let known else {
            sources.append(new)
            save()
            return new
        }
        sources[known].token = new.token
        catalogs[sources[known].id] = nil
        save()
        return sources[known]
    }

    /// Checks a new key against the server, then reads the cookbook with it.
    func replaceKey(of source: DiscoverSource, with token: String) async throws {
        let new = try await checked(address: source.server, token: token, label: source.label)
        guard let index = sources.firstIndex(where: { $0.id == source.id }) else { return }
        (sources[index].token, sources[index].username, sources[index].group) = (new.token, new.username, new.group)
        catalogs[source.id] = nil
        save()
    }

    /// Puts back a cookbook that was just unfollowed.
    func restore(_ source: DiscoverSource, at index: Int?) {
        guard !sources.contains(where: { $0.id == source.id }) else { return }
        sources.insert(source, at: min(index ?? sources.count, sources.count))
        save()
    }

    /// With no token, reads the public recipes of the group the address names (`…/g/<group>`), or the server's default group.
    private func checked(address: String, token: String, label: String?) async throws -> DiscoverSource {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let server: URL
        var group: String?
        if token.isEmpty {
            if let page = MealieClient.publicPage(address) {
                (server, group) = (page.server, page.group)
            } else {
                guard let url = MealieClient.normalizedServer(address) else { throw MealieError.notMealie }
                server = url
                group = await MealieClient(server: url, token: "", session: session).defaultGroup()
            }
        } else {
            guard let url = MealieClient.normalizedServer(address) else { throw MealieError.notMealie }
            server = url
        }
        var source = DiscoverSource(
            server: server.absoluteString, token: token, label: label?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty, group: group
        )
        source.username = try await source.browser(session: session)?.check()
        return source
    }

    func rename(_ source: DiscoverSource, to label: String) {
        guard let index = sources.firstIndex(where: { $0.id == source.id }) else { return }
        sources[index].label = label.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
        save()
    }

    func move(from offsets: IndexSet, to destination: Int) {
        sources.move(fromOffsets: offsets, toOffset: destination)
        save()
    }

    func remove(_ source: DiscoverSource) {
        sources.removeAll { $0.id == source.id }
        catalogs[source.id] = nil
        save()
    }

    /// Picks up servers added or removed on another device.
    func refresh() {
        guard !isPreview else { return }
        let stored = MealieCredentials.discoverSources()
        guard stored != sources else { return }
        for source in sources where !stored.contains(source) { catalogs[source.id] = nil }
        sources = stored
    }

    private func save() {
        guard !isPreview else { return }
        MealieCredentials.saveDiscoverSources(sources)
    }
}

/// One server's recipes, read into an in-memory library so the Recipes tab's own views can show them.
@MainActor
final class DiscoverCatalog: ObservableObject {
    enum State: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    let source: DiscoverSource
    let library: RecipeLibrary
    @Published private(set) var state = State.loading
    @Published private(set) var detailed: Set<UUID> = []
    /// The server turned the key away.
    private(set) var isDenied = false

    private let browser: MealieBrowser?
    private var slugs: [UUID: String] = [:]
    private var photos: [UUID: Data] = [:]
    private var isLoading = false

    init(source: DiscoverSource, session: URLSession = .shared) {
        self.source = source
        let browser = source.browser(session: session)
        self.browser = browser
        library = RecipeLibrary(browsing: { id in await browser?.image(for: id, thumbnail: true) })
    }

    init(previewing source: DiscoverSource, recipes: [Recipe], images: [UUID: Data] = [:]) {
        self.source = source
        browser = nil
        library = RecipeLibrary(recipes: recipes, images: images)
        photos = images
        detailed = Set(recipes.map(\.id))
        state = .loaded
    }

    func load(force: Bool = false) async {
        guard let browser, !isLoading, force || state != .loaded else { return }
        isLoading = true
        defer { isLoading = false }
        if state != .loaded { state = .loading }
        do {
            let entries = try await browser.recipes()
            slugs = Dictionary(entries.map { ($0.recipe.id, $0.slug) }, uniquingKeysWith: { first, _ in first })
            detailed = []
            isDenied = false
            library.browse(entries.map(\.recipe), imageIDs: Set(entries.filter(\.hasImage).map(\.recipe.id)))
            state = .loaded
        } catch {
            isDenied = error as? MealieError == .unauthorized
            if isDenied || state != .loaded { state = .failed(error.localizedDescription) }
        }
    }

    /// The list leaves out ingredients and steps, so a recipe is read in full when it's opened.
    func loadDetails(_ id: UUID) async throws {
        guard let browser, !detailed.contains(id), let slug = slugs[id] else { return }
        guard let recipe = try await browser.recipe(slug: slug) else { throw MealieError.notMealie }
        library.browse(recipe)
        detailed.insert(id)
    }

    func photo(for id: UUID) async -> Data? {
        if let data = photos[id] { return data }
        guard let browser, library.hasImage(id), let data = await browser.image(for: id, thumbnail: false) else { return nil }
        photos[id] = data
        return data
    }

    /// The recipe with its photo, as a new one for your own library.
    func copy(of id: UUID) async throws -> ImportResult {
        try await loadDetails(id)
        guard let recipe = library.recipe(id: id) else { throw MealieError.notMealie }
        let photo = await photo(for: id).flatMap { RecipeImageProcessing.jpegData(from: $0) }
        var page: URL?
        if recipe.sourceURL?.isEmpty != false, let browser, let slug = slugs[id] { page = await browser.page(slug: slug) }
        return ImportResult(recipe: MealieBrowser.copy(of: recipe, page: page, from: source.name), imageData: photo)
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

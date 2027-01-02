import Foundation
import RecipeKit

/// Feed posts by feed address, so a feed can be browsed before it's followed.
@MainActor
final class FeedLoader: ObservableObject {
    enum State {
        case loading
        case loaded([FeedEntry])
        case failed(String)
    }

    @Published private(set) var states: [String: State] = [:]
    @Published private(set) var results: [String: ImportResult] = [:]
    /// Feeds with no older posts to page in.
    @Published private(set) var exhausted: Set<String> = []
    @Published private(set) var viewed: ViewedPosts
    private var pages: [String: Int] = [:]
    private var loadingMore: Set<String> = []
    /// Feeds fetched since launch; any others may only have saved posts.
    private var fresh: Set<String> = []
    private var lastOfflineRefresh: Date?
    private let fetches: Bool
    private let read: LinkReading.Importer
    private var readings: [String: ImportProgressModel] = [:]
    private var reading: [String: Task<ImportResult, Error>] = [:]
    private let cache = FeedCache.standard
    private let viewedStore: ViewedPostsStore?
    private var viewedSave: Task<Void, Never>?
    /// Posts marked new while open, so going back doesn't mark them viewed again.
    private(set) var keptNew: Set<String> = []

    static let offlineRefreshInterval: TimeInterval = 15 * 60

    nonisolated static var savesOffline: Bool {
        UserDefaults.standard.object(forKey: AppSettings.Key.feedsOffline) as? Bool ?? true
    }

    /// A seeded loader never fetches, so previews and snapshots stay offline.
    init(seed: [String: State]? = nil, results: [String: ImportResult] = [:], viewed: ViewedPosts = ViewedPosts(),
         read: (@Sendable (URL) async throws -> ImportResult)? = nil) {
        fetches = seed == nil
        self.read = if let read { { url, _ in try await read(url) } } else if seed == nil {
            { try await RecipeImporter.importResult(from: $0, progress: $1) }
        } else {
            { _, _ in
                try await Task.sleep(for: .seconds(3600))
                throw CancellationError()
            }
        }
        viewedStore = fetches ? .standard : nil
        self.viewed = viewedStore?.load() ?? viewed
        states = seed ?? [:]
        exhausted = Set(states.keys)
        self.results = results
    }

    /// The post's recipe, read once however many places ask for it.
    @discardableResult
    func recipe(for entry: FeedEntry) async throws -> ImportResult {
        if let result = results[entry.id] { return result }
        if let running = reading[entry.id] { return try await running.value }
        let model = progress(for: entry), report = model.report
        model.reset()
        let task = Task { [read] in try await read(entry.link, report) }
        reading[entry.id] = task
        defer { reading[entry.id] = nil }
        let result = try await task.value
        results[entry.id] = result
        return result
    }

    /// How far a post's recipe has come. Kept once it's read, as the pot is still closing on what was found.
    func progress(for entry: FeedEntry) -> ImportProgressModel {
        if let known = readings[entry.id] { return known }
        let model = ImportProgressModel()
        readings[entry.id] = model
        return model
    }

    func load(_ feed: Feed, force: Bool = false) async {
        await load(url: feed.url, force: force)
    }

    func load(url address: String, force: Bool = false) async {
        guard fetches else { return }
        if !force, fresh.contains(address) { return }
        guard let url = URL(string: address) else {
            states[address] = .failed("Bad feed address.")
            return
        }
        if states[address]?.entries == nil {
            let cache = cache
            if let saved = await Task.detached(operation: { cache.snapshot(for: address) }).value, !saved.entries.isEmpty {
                states[address] = .loaded(saved.entries)
            } else {
                states[address] = .loading
            }
        }
        do {
            let entries = try await FeedService.fetch(url).entries
            states[address] = .loaded(entries)
            fresh.insert(address)
            pages[address] = 1
            exhausted.remove(address)
            if Self.savesOffline {
                let cache = cache
                Task.detached { try? cache.save(entries, for: address) }
            }
        } catch {
            if states[address]?.entries == nil { states[address] = .failed(error.localizedDescription) }
        }
    }

    /// Saves the newest posts and photos of followed feeds for offline reading, at most every so often.
    func refreshOffline(_ feeds: [Feed]) async {
        guard fetches, Self.savesOffline, !feeds.isEmpty else { return }
        if let last = lastOfflineRefresh, Date().timeIntervalSince(last) < Self.offlineRefreshInterval { return }
        lastOfflineRefresh = Date()
        let fetched = await cache.refresh(feeds)
        for (address, entries) in fetched where !fresh.contains(address) {
            states[address] = .loaded(entries)
            fresh.insert(address)
            pages[address] = 1
            exhausted.remove(address)
        }
    }

    /// Appends the feed's next page of older posts.
    func loadMore(url address: String) async {
        guard fetches, let entries = states[address]?.entries, !exhausted.contains(address), !loadingMore.contains(address),
              let url = URL(string: address) else { return }
        loadingMore.insert(address)
        defer { loadingMore.remove(address) }
        let page = (pages[address] ?? 1) + 1
        let known = Set(entries.map(\.id))
        let older = (try? await FeedService.fetch(FeedService.pageURL(url, page: page)).entries)?.filter { !known.contains($0.id) } ?? []
        guard !older.isEmpty, let current = states[address]?.entries else {
            exhausted.insert(address)
            return
        }
        states[address] = .loaded(current + older)
        pages[address] = page
    }
}

extension FeedLoader {
    func isViewed(_ entry: FeedEntry) -> Bool { viewed.contains(entry.id) }

    func markViewed(_ ids: some Sequence<String>) {
        keptNew.subtract(ids)
        viewed.insert(ids)
        saveViewed()
    }

    func markNew(_ ids: some Sequence<String>) {
        keptNew.formUnion(ids)
        viewed.remove(ids)
        saveViewed()
    }

    func opened(_ entry: FeedEntry) { keptNew.remove(entry.id) }

    func resetViewed() {
        viewed = ViewedPosts()
        saveViewed()
    }

    private func saveViewed() {
        guard let viewedStore else { return }
        let posts = viewed
        let previous = viewedSave
        viewedSave = Task.detached {
            await previous?.value
            try? viewedStore.save(posts)
        }
    }

    /// Sends the followed feeds' newest posts to the Feeds widget.
    func publishWidget(_ feeds: [Feed]) async {
        #if os(iOS)
        let loaded = states.compactMapValues(\.entries)
        await FeedWidgetSync.publish(feeds, loaded: loaded, viewed: viewed)
        #endif
    }
}

extension FeedLoader.State {
    var isFailed: Bool { if case .failed = self { true } else { false } }
    var entries: [FeedEntry]? { if case .loaded(let entries) = self { entries } else { nil } }
}

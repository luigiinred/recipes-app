import Foundation

/// Recipes and feeds saved by the share extension while it can't reach the app's library, waiting for the app to take them in.
public struct ShareInbox: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// Nil when this build has no App Group, or `RECIPES_DIR` points the app at a folder of its own.
    public static var shared: ShareInbox? {
        #if os(macOS)
        // macOS returns a group folder even without the entitlement, and touching it asks the user for permission.
        return nil
        #else
        guard ProcessInfo.processInfo.environment["RECIPES_DIR"]?.isEmpty ?? true else { return nil }
        return WidgetStore.groupContainer.map { ShareInbox(directory: $0.appendingPathComponent("Inbox", isDirectory: true)) }
        #endif
    }

    /// `body` writes one recipe or feed to an empty library, which joins the inbox whole or not at all.
    @discardableResult
    public func write<T>(_ body: (Library) throws -> T) throws -> T {
        let name = String(format: "%015.0f-", Date().timeIntervalSince1970 * 1000) + UUID().uuidString.lowercased()
        let draft = directory.appendingPathComponent(".\(name)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: draft, withIntermediateDirectories: true)
            let result = try body(Library(root: draft))
            try FileManager.default.moveItem(at: draft, to: directory.appendingPathComponent(name, isDirectory: true))
            return result
        } catch {
            try? FileManager.default.removeItem(at: draft)
            throw error
        }
    }

    public func recipes() -> [Recipe] { Self.latest(entries().compactMap(\.recipe)) }

    public func feeds() -> [Feed] { entries().compactMap(\.feed) }

    /// Moves what an earlier version saved in the extension's own folder, which the app can't open, into the inbox.
    public func adopt(_ stranded: Library) {
        for url in Self.documents(in: stranded.recipes.directory) {
            guard let recipe = Self.decode(Recipe.self, at: url) else { continue }
            let photos = [stranded.images.fileURL(for: recipe.id)] + recipe.stepImages.compactMap { $0 }.map(stranded.stepImages.fileURL)
            move([url] + photos.filter { FileManager.default.fileExists(atPath: $0.path) }, from: stranded.root)
        }
        for url in Self.documents(in: stranded.feeds.directory) where Self.decode(Feed.self, at: url) != nil {
            move([url], from: stranded.root)
        }
    }

    private func move(_ files: [URL], from root: URL) {
        let copied: Void? = try? write { entry in
            for file in files {
                let folder = entry.root.appendingPathComponent(file.deletingLastPathComponent().lastPathComponent)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: file, to: folder.appendingPathComponent(file.lastPathComponent))
            }
        }
        guard copied != nil else { return }
        for file in files { try? FileManager.default.removeItem(at: file) }
    }

    private static let emptying = NSLock()

    /// Moves everything into `library`. An entry is deleted only once the library has all of it; one that can't be read or saved stays.
    public func empty(into library: Library) {
        Self.emptying.withLock {
            let entries = entries()
            guard !entries.isEmpty else { return }
            for recipe in Self.latest(entries.compactMap(\.recipe)) {
                let sources = entries.filter { $0.recipe?.id == recipe.id }
                guard (try? Self.add(recipe, photosFrom: sources.map(\.files), to: library)) != nil else { continue }
                for entry in sources { try? FileManager.default.removeItem(at: entry.files.root) }
            }
            for entry in entries {
                guard let feed = entry.feed, (try? Self.add(feed, to: library)) != nil else { continue }
                try? FileManager.default.removeItem(at: entry.files.root)
            }
        }
    }

    private static func add(_ recipe: Recipe, photosFrom sources: [Library], to library: Library) throws {
        let listing = try library.recipes.listing()
        guard !listing.notLocal.contains(recipe.id) else { throw CocoaError(.fileReadUnknown) }
        let target: Recipe
        if var existing = listing.items.first(where: { $0.id == recipe.id }) {
            // Changes made on the share sheet after the app took the recipe in; otherwise the library's copy is the newer one.
            if recipe.updatedAt >= existing.updatedAt {
                (existing.wantToCook, existing.queuedAt, existing.isFavorite) = (recipe.wantToCook, recipe.queuedAt, recipe.isFavorite)
            }
            target = existing
        } else if let merged = listing.items.lazy.compactMap({ merging(recipe, into: $0) }).first {
            target = merged
        } else {
            var new = recipe
            new.tags = RecipeTags.standardized(recipe.tags + RecipeTags.matching(listing.items.flatMap(\.tags), for: recipe))
            target = new
        }
        // Photos go first, so a recipe never reaches the library without them.
        try copyPhoto(recipe.id, as: target.id, from: sources.map(\.images), to: library.images)
        for id in target.stepImages.compactMap({ $0 }) { try copyPhoto(id, as: id, from: sources.map(\.stepImages), to: library.stepImages) }
        if !listing.items.contains(target) { try library.recipes.save(target) }
    }

    /// The library's recipe with what this copy of the same page adds, or nil when they differ.
    private static func merging(_ recipe: Recipe, into existing: Recipe) -> Recipe? {
        guard let source = recipe.sourceURL, source == existing.sourceURL else { return nil }
        return RecipeDuplicates.groups(in: [existing, recipe], withPhotos: [existing.id]).first?.kept
    }

    private static func copyPhoto(_ id: UUID, as newID: UUID, from sources: [RecipeImageStore], to store: RecipeImageStore) throws {
        guard let url = sources.map({ $0.fileURL(for: id) }).last(where: { FileManager.default.fileExists(atPath: $0.path) }) else { return }
        let held = store.stampListing()
        guard held.stamps[newID] == nil, !held.notLocal.contains(newID) else { return }
        try store.save(FileIO.read(url), for: newID)
    }

    private static func add(_ feed: Feed, to library: Library) throws {
        let listing = try library.feeds.listing()
        guard listing.notLocal.isEmpty else { throw CocoaError(.fileReadUnknown) }
        if !listing.items.contains(where: { $0.url == feed.url }) { try library.feeds.save(feed) }
    }

    private struct Entry {
        let files: Library
        var recipe: Recipe?
        var feed: Feed?
    }

    /// Oldest first, leaving out drafts and anything unreadable.
    private func entries() -> [Entry] {
        let folders = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        return folders.sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { folder in
            let files = Library(root: folder)
            let (recipes, feeds) = (Self.documents(in: files.recipes.directory), Self.documents(in: files.feeds.directory))
            guard recipes.count + feeds.count == 1 else { return nil }
            let entry = Entry(files: files, recipe: recipes.first.flatMap { Self.decode(Recipe.self, at: $0) },
                              feed: feeds.first.flatMap { Self.decode(Feed.self, at: $0) })
            return entry.recipe == nil && entry.feed == nil ? nil : entry
        }
    }

    private static func latest(_ recipes: [Recipe]) -> [Recipe] {
        recipes.enumerated().filter { index, recipe in !recipes[(index + 1)...].contains { $0.id == recipe.id } }.map(\.element)
    }

    private static func documents(in folder: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "json" }
    }

    private static func decode<T: Decodable>(_ type: T.Type, at url: URL) -> T? {
        (try? Data(contentsOf: url)).flatMap { try? RecipeCoding.makeDecoder().decode(type, from: $0) }
    }
}

/// Where the share extension saves: the app's own library when it can reach it, else the inbox.
public enum ShareDestination: Sendable {
    case library(Library)
    case inbox(ShareInbox)

    /// Nil when nothing the extension can write would reach the app. An extension's `localRoot` is its own, never the app's.
    public init?(_ resolved: RecipeLocation.Resolved, localRoot: URL = RecipeLocation.localRoot, inbox: ShareInbox?) {
        if resolved.root.standardizedFileURL != localRoot.standardizedFileURL {
            self = .library(resolved.library)
        } else if let inbox {
            self = .inbox(inbox)
        } else {
            return nil
        }
    }

    public var isInbox: Bool { if case .inbox = self { true } else { false } }

    public func recipes() -> [Recipe] {
        switch self {
        case .library(let library): (try? library.recipes.list()) ?? []
        case .inbox(let inbox): inbox.recipes()
        }
    }

    public func feeds() -> [Feed] {
        switch self {
        case .library(let library): (try? library.feeds.list()) ?? []
        case .inbox(let inbox): inbox.feeds()
        }
    }

    @discardableResult
    public func write<T>(_ body: (Library) throws -> T) throws -> T {
        switch self {
        case .library(let library): try body(library)
        case .inbox(let inbox): try inbox.write(body)
        }
    }
}

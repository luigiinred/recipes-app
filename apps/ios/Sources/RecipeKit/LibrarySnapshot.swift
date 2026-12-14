import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Everything the app shows from a library, kept as one file on this device so launch never waits on iCloud.
public struct LibrarySnapshot: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version = Self.currentVersion
    public var root: String
    public var isICloud: Bool
    public var recipes: [Recipe]
    public var mealPlan: [MealPlanEntry]
    public var upNextNotes: [UpNextNote]
    public var groceries: [GroceryItem]
    public var feeds: [Feed]
    public var categoryOrder: [String]
    public var imageStamps: [UUID: Date]
    public var stepImageStamps: [UUID: Date]

    public init(
        root: URL, isICloud: Bool, recipes: [Recipe], mealPlan: [MealPlanEntry], upNextNotes: [UpNextNote], groceries: [GroceryItem],
        feeds: [Feed], categoryOrder: [String], imageStamps: [UUID: Date], stepImageStamps: [UUID: Date]
    ) {
        self.root = root.standardizedFileURL.path
        self.isICloud = isICloud
        self.recipes = recipes
        self.mealPlan = mealPlan
        self.upNextNotes = upNextNotes
        self.groceries = groceries
        self.feeds = feeds
        self.categoryOrder = categoryOrder
        self.imageStamps = imageStamps
        self.stepImageStamps = stepImageStamps
    }
}

/// What was read from a library folder, plus the files iCloud hasn't put on this device yet.
public struct DocumentListing<Item: Identifiable & Sendable>: Sendable where Item.ID == UUID {
    public var items: [Item]
    public var notLocal: Set<UUID>

    public init(items: [Item], notLocal: Set<UUID> = []) {
        self.items = items
        self.notLocal = notLocal
    }

    /// The items read, plus the earlier copies of any that are still waiting on iCloud, so an evicted file doesn't vanish.
    public func keeping(_ earlier: [Item]) -> [Item] {
        guard !notLocal.isEmpty else { return items }
        let read = Set(items.map(\.id))
        return items + earlier.filter { notLocal.contains($0.id) && !read.contains($0.id) }
    }
}

/// The device-only copy of the library: a snapshot of its documents and thumbnails of its photos.
public struct LocalLibraryCache: Sendable {
    public let directory: URL

    public init(directory: URL = RecipeLocation.localCacheRoot) {
        self.directory = directory
    }

    private var snapshotURL: URL { directory.appendingPathComponent("Library.json") }
    private var thumbnailDirectory: URL { directory.appendingPathComponent("Thumbnails") }

    public func loadSnapshot() -> LibrarySnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL),
              let snapshot = try? JSONDecoder().decode(LibrarySnapshot.self, from: data),
              snapshot.version == LibrarySnapshot.currentVersion else { return nil }
        return snapshot
    }

    public func save(_ snapshot: LibrarySnapshot) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Exact dates, unlike the library's ISO 8601 files, so photo stamps still match after a round trip.
        try JSONEncoder().encode(snapshot).write(to: snapshotURL, options: .atomic)
        pruneThumbnails(keeping: Set(snapshot.imageStamps.keys).union(snapshot.stepImageStamps.keys))
    }

    /// The cached thumbnail, only while it was made from the photo with this modification stamp.
    public func thumbnail(for id: UUID, stamp: Date) -> CGImage? {
        let url = thumbnailURL(for: id)
        guard let cached = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
              abs(cached.timeIntervalSince(stamp)) < 1,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    public func saveThumbnail(_ image: CGImage, for id: UUID, stamp: Date) {
        let url = thumbnailURL(for: id)
        try? FileManager.default.createDirectory(at: thumbnailDirectory, withIntermediateDirectories: true)
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return }
        try? FileManager.default.setAttributes([.modificationDate: stamp], ofItemAtPath: url.path)
    }

    private func thumbnailURL(for id: UUID) -> URL {
        thumbnailDirectory.appendingPathComponent("\(id.uuidString.lowercased()).jpg")
    }

    private func pruneThumbnails(keeping ids: Set<UUID>) {
        let urls = (try? FileManager.default.contentsOfDirectory(at: thumbnailDirectory, includingPropertiesForKeys: nil)) ?? []
        for url in urls {
            guard let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent), !ids.contains(id) else { continue }
            try? FileManager.default.removeItem(at: url)
        }
    }
}

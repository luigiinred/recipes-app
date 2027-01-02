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
    /// Missing from copies saved before shelves had groups.
    public var shelfGroups: ShelfGroups?
    public var imageStamps: [UUID: Date]
    public var stepImageStamps: [UUID: Date]

    public init(
        root: URL, isICloud: Bool, recipes: [Recipe], mealPlan: [MealPlanEntry], upNextNotes: [UpNextNote], groceries: [GroceryItem],
        feeds: [Feed], categoryOrder: [String], shelfGroups: ShelfGroups? = nil, imageStamps: [UUID: Date], stepImageStamps: [UUID: Date]
    ) {
        self.root = root.standardizedFileURL.path
        self.isICloud = isICloud
        self.recipes = recipes
        self.mealPlan = mealPlan
        self.upNextNotes = upNextNotes
        self.groceries = groceries
        self.feeds = feeds
        self.categoryOrder = categoryOrder
        self.shelfGroups = shelfGroups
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

    /// The cached thumbnail, decoded and ready to draw, only while it was made from the photo with this modification stamp.
    /// A missing small one is made from the large one.
    public func thumbnail(for id: UUID, stamp: Date, size: PhotoSize = .large) -> CGImage? {
        if let image = decoded(thumbnailURL(for: id, size: size), stamp: stamp) { return image }
        guard size == .small, let image = decoded(thumbnailURL(for: id, size: .large), stamp: stamp, maxPixelSize: size.maxPixelSize) else { return nil }
        write(image, to: thumbnailURL(for: id, size: .small), stamp: stamp)
        return image
    }

    public func saveThumbnail(_ image: CGImage, for id: UUID, stamp: Date) {
        write(image, to: thumbnailURL(for: id, size: .large), stamp: stamp)
    }

    public func hasThumbnails(for id: UUID, stamp: Date) -> Bool {
        PhotoSize.allCases.allSatisfy { isCurrent(thumbnailURL(for: id, size: $0), stamp: stamp) }
    }

    private func isCurrent(_ url: URL, stamp: Date) -> Bool {
        guard let cached = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else { return false }
        return abs(cached.timeIntervalSince(stamp)) < 0.01
    }

    private func decoded(_ url: URL, stamp: Date, maxPixelSize: Int? = nil) -> CGImage? {
        guard isCurrent(url, stamp: stamp), let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        // Without this the decoding waits until the photo is drawn, on the main thread.
        var options: [CFString: Any] = [kCGImageSourceShouldCacheImmediately: true]
        guard let maxPixelSize else { return CGImageSourceCreateImageAtIndex(source, 0, options as CFDictionary) }
        options[kCGImageSourceCreateThumbnailFromImageAlways] = true
        options[kCGImageSourceThumbnailMaxPixelSize] = maxPixelSize
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private func write(_ image: CGImage, to url: URL, stamp: Date) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return }
        // Dated before it's in place, so a photo can't take the stamp of one saved at the same moment.
        let draft = url.appendingPathExtension(UUID().uuidString)
        do {
            try data.write(to: draft)
            try FileManager.default.setAttributes([.modificationDate: stamp], ofItemAtPath: draft.path)
            guard rename(draft.path, url.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
        } catch {
            try? FileManager.default.removeItem(at: draft)
        }
    }

    private func thumbnailDirectory(_ size: PhotoSize) -> URL {
        size == .large ? thumbnailDirectory : thumbnailDirectory.appendingPathComponent("Small")
    }

    private func thumbnailURL(for id: UUID, size: PhotoSize) -> URL {
        thumbnailDirectory(size).appendingPathComponent("\(id.uuidString.lowercased()).jpg")
    }

    private func pruneThumbnails(keeping ids: Set<UUID>) {
        for size in PhotoSize.allCases {
            let urls = (try? FileManager.default.contentsOfDirectory(at: thumbnailDirectory(size), includingPropertiesForKeys: nil)) ?? []
            for url in urls {
                guard let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent), !ids.contains(id) else { continue }
                try? FileManager.default.removeItem(at: url)
            }
        }
    }
}

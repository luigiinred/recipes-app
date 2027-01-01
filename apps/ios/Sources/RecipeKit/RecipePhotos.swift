import CoreGraphics
import Dispatch
import Foundation

/// Small fills rows and tiles, and stands in on a card until the large one is there.
public enum PhotoSize: CaseIterable, Sendable {
    case small, large

    public var maxPixelSize: Int { self == .small ? 480 : 1200 }

    /// The smallest size that stays sharp in a picture this many pixels on its longest side, whatever the photo's shape.
    public static func filling(_ pixels: CGFloat) -> PhotoSize { pixels > 300 ? .large : .small }
}

/// Where a photo comes from when this device has no copy of it ready to draw.
public enum PhotoSource: Sendable {
    case stored(RecipeImageStore)
    case downloaded(Data)
}

/// Decoded photos up to a number of bytes, dropping the ones unused for longest.
struct PhotoMemory {
    private struct Entry {
        let stamp: Date
        let image: CGImage
        var used: Int
        var cost: Int { image.bytesPerRow * image.height }
    }

    let limit: Int
    private(set) var cost = 0
    private var entries: [UUID: Entry] = [:]
    private var clock = 0

    init(limit: Int) { self.limit = limit }

    mutating func image(for id: UUID, stamp: Date) -> CGImage? {
        guard let entry = entries[id], entry.stamp == stamp else { return nil }
        clock += 1
        entries[id]?.used = clock
        return entry.image
    }

    mutating func insert(_ image: CGImage, for id: UUID, stamp: Date) {
        clock += 1
        if let old = entries[id] { cost -= old.cost }
        let entry = Entry(stamp: stamp, image: image, used: clock)
        entries[id] = entry
        cost += entry.cost
        while cost > limit, entries.count > 1, let oldest = entries.min(by: { $0.value.used < $1.value.used }) {
            entries[oldest.key] = nil
            cost -= oldest.value.cost
        }
    }

    mutating func removeAll() {
        entries = [:]
        cost = 0
    }
}

/// A library's photos, ready to draw: a bounded set in memory, both sizes on disk, and the originals behind them.
@MainActor
public final class RecipePhotos {
    private let cache: LocalLibraryCache?
    private let queue = PhotoQueue()
    private var memory: [PhotoSize: PhotoMemory]
    private var pressure: (any DispatchSourceMemoryPressure)?
    private var prepared: [UUID: Date] = [:]
    private(set) var preparation: Task<Void, Never>?

    /// `keepsAll` is for photos handed over in memory, which couldn't be read again.
    public init(cache: LocalLibraryCache?, keepsAll: Bool = false) {
        self.cache = cache
        let megabyte = 1 << 20
        memory = [.small: PhotoMemory(limit: keepsAll ? .max : 64 * megabyte), .large: PhotoMemory(limit: keepsAll ? .max : 96 * megabyte)]
        guard !keepsAll else { return }
        let pressure = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        pressure.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.emptyMemory() } }
        pressure.activate()
        self.pressure = pressure
    }

    deinit {
        pressure?.cancel()
        preparation?.cancel()
    }

    public func add(_ image: CGImage, for id: UUID, stamp: Date) {
        memory[.large]?.insert(image, for: id, stamp: stamp)
    }

    func emptyMemory() {
        for size in PhotoSize.allCases { memory[size]?.removeAll() }
    }

    /// A copy already in memory: of `size`, or the largest there is.
    public func cached(_ id: UUID, stamp: Date, size: PhotoSize? = nil) -> CGImage? {
        if let size { return memory[size]?.image(for: id, stamp: stamp) }
        return memory[.large]?.image(for: id, stamp: stamp) ?? memory[.small]?.image(for: id, stamp: stamp)
    }

    /// At least `size`. Nil when there's no photo or the caller was cancelled; a photo still in iCloud is waited for.
    public func load(_ id: UUID, stamp: Date, size: PhotoSize, from source: () async -> PhotoSource?) async -> CGImage? {
        if let image = cached(id, stamp: stamp, size: .large) ?? cached(id, stamp: stamp, size: size) { return image }
        let rank: PhotoQueue.Rank = size == .small ? .small : .large
        if let cache {
            let saved = await queue.run(.init(id: id, stamp: stamp, size: size), rank: rank) {
                cache.thumbnail(for: id, stamp: stamp, size: size).map { PhotoWork(result: .ready([size: $0])) } ?? PhotoWork(result: .missing)
            }
            if let image = keep(saved, id: id, stamp: stamp, size: size) { return image }
        }
        guard !Task.isCancelled, let source = await source() else { return nil }
        while !Task.isCancelled {
            let made = await queue.run(.init(id: id, stamp: stamp), rank: rank) { [cache] in Self.make(id, stamp: stamp, from: source, cache: cache) }
            guard case .downloading = made else { return keep(made, id: id, stamp: stamp, size: size) }
            try? await Task.sleep(for: .seconds(1))
        }
        return nil
    }

    private func keep(_ result: PhotoResult, id: UUID, stamp: Date, size: PhotoSize) -> CGImage? {
        guard case .ready(let images) = result else { return nil }
        let kept: PhotoSize = images[size] == nil ? .large : size
        guard let image = images[kept] else { return nil }
        memory[kept]?.insert(image, for: id, stamp: stamp)
        return image
    }

    /// Puts both sizes of every photo on disk, one at a time while nothing on screen is waiting, in the order given.
    public func prepare(_ order: @autoclosure () -> [UUID], stamps: [UUID: Date], in store: RecipeImageStore) {
        guard let cache, stamps != prepared else { return }
        prepared = stamps
        preparation?.cancel()
        var seen = Set<UUID>()
        let ids = order().filter { seen.insert($0).inserted }
        let queue = queue
        preparation = Task.detached(priority: .utility) {
            var left = ids.compactMap { id in stamps[id].map { (id: id, stamp: $0) } }.filter { !cache.hasThumbnails(for: $0.id, stamp: $0.stamp) }
            while !left.isEmpty {
                var downloading: [(id: UUID, stamp: Date)] = []
                for (id, stamp) in left {
                    guard !Task.isCancelled else { return }
                    let result = await queue.run(.init(id: id, stamp: stamp), rank: .background) {
                        if let small = cache.thumbnail(for: id, stamp: stamp, size: .small) { return PhotoWork(result: .ready([.small: small])) }
                        let made = Self.make(id, stamp: stamp, from: .stored(store), cache: cache)
                        made.afterwards?()
                        return PhotoWork(result: made.result)
                    }
                    if case .downloading = result { downloading.append((id, stamp)) }
                }
                left = downloading
                if !left.isEmpty { try? await Task.sleep(for: .seconds(10)) }
            }
        }
    }

    private nonisolated static func make(_ id: UUID, stamp: Date, from source: PhotoSource, cache: LocalLibraryCache?) -> PhotoWork {
        let original: Data?
        switch source {
        case .downloaded(let data): original = data
        case .stored(let store):
            if store.startDownloadIfNotLocal(id) { return PhotoWork(result: .downloading) }
            original = store.localData(for: id)
        }
        guard let large = original.flatMap({ RecipeImageProcessing.thumbnail(from: $0, maxPixelSize: PhotoSize.large.maxPixelSize) }) else { return PhotoWork(result: .missing) }
        return PhotoWork(result: .ready([.large: large])) {
            cache?.saveThumbnail(large, for: id, stamp: stamp)
            _ = cache?.thumbnail(for: id, stamp: stamp, size: .small)
        }
    }
}

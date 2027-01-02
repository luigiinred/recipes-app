import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import RecipeKit

@Suite("Recipe photos")
@MainActor
struct RecipePhotosTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var cache: LocalLibraryCache { LocalLibraryCache(directory: root.appendingPathComponent("Cache")) }
    private var store: RecipeImageStore { RecipeImageStore(directory: root.appendingPathComponent("Images")) }

    private static func image(_ width: Int, _ height: Int, red: CGFloat = 1) throws -> CGImage {
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(red: red, green: 0.5, blue: 1 - red, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try #require(context.makeImage())
    }

    private static func jpeg(_ width: Int = 1600, _ height: Int = 1200, red: CGFloat = 1) throws -> Data {
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try image(width, height, red: red), nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private func red(_ image: CGImage?) throws -> UInt8 {
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(try #require(image), in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return pixel[0]
    }

    private func stamp(_ id: UUID) throws -> Date { try #require(store.stamps()[id]) }

    /// Saving happens after a photo is handed over.
    private func waitUntilSaved(_ id: UUID, _ stamp: Date) async throws {
        for _ in 0..<500 where !cache.hasThumbnails(for: id, stamp: stamp) { try await Task.sleep(for: .milliseconds(5)) }
        #expect(cache.hasThumbnails(for: id, stamp: stamp))
    }

    private func longest(_ image: CGImage?) -> Int? { image.map { max($0.width, $0.height) } }

    @Test("rows get the small size and cards the large one, from files made the first time")
    func sizes() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID()
        try store.save(Self.jpeg(), for: id)
        let stamp = try stamp(id)
        #expect(longest(await RecipePhotos(cache: cache).load(id, stamp: stamp, size: .small) { .stored(store) }) == 1200)
        try await waitUntilSaved(id, stamp)

        let photos = RecipePhotos(cache: cache)
        #expect(longest(await photos.load(id, stamp: stamp, size: .small) { nil }) == 480)
        #expect(photos.cached(id, stamp: stamp, size: .large) == nil)
        #expect(longest(await photos.load(id, stamp: stamp, size: .large) { nil }) == 1200)
        #expect(longest(photos.cached(id, stamp: stamp)) == 1200)
        #expect(PhotoSize.filling(64 * 3) == .small)
        #expect(PhotoSize.filling(362 * 3) == .large)
    }

    @Test("a cache from before there were two sizes gets its small one without the original")
    func oldCache() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID(), stamp = Date(timeIntervalSince1970: 1_700_000_000.123456)
        cache.saveThumbnail(try Self.image(1200, 900), for: id, stamp: stamp)
        #expect(!cache.hasThumbnails(for: id, stamp: stamp))
        #expect(longest(await RecipePhotos(cache: cache).load(id, stamp: stamp, size: .small) { Issue.record("read the original"); return nil }) == 480)
        #expect(cache.hasThumbnails(for: id, stamp: stamp))
    }

    @Test("a replaced photo shows its new version in both sizes, however soon it was replaced")
    func replaced() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID(), photos = RecipePhotos(cache: cache)
        try store.save(Self.jpeg(red: 1), for: id)
        let before = try stamp(id)
        for size in PhotoSize.allCases { #expect(try await red(photos.load(id, stamp: before, size: size) { .stored(store) }) > 200) }
        try store.save(Self.jpeg(red: 0), for: id)
        try FileManager.default.setAttributes([.modificationDate: before.addingTimeInterval(0.1)], ofItemAtPath: store.fileURL(for: id).path)
        let after = try stamp(id)
        #expect(photos.cached(id, stamp: after) == nil)
        for size in PhotoSize.allCases { #expect(try await red(photos.load(id, stamp: after, size: size) { .stored(store) }) < 50) }
        try await waitUntilSaved(id, after)
        #expect(try await red(RecipePhotos(cache: cache).load(id, stamp: after, size: .small) { nil }) < 50)
    }

    @Test("a copy still being saved never passes for the photo that replaced it")
    func savedTogether() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let cache = cache, before = Date(timeIntervalSince1970: 1_700_000_000), after = before.addingTimeInterval(1)
        let old = try #require(RecipeImageProcessing.thumbnail(from: Self.jpeg(red: 1), maxPixelSize: 64))
        let new = try #require(RecipeImageProcessing.thumbnail(from: Self.jpeg(red: 0), maxPixelSize: 64))
        for _ in 0..<300 {
            let id = UUID()
            await withTaskGroup(of: Void.self) { group in
                group.addTask { cache.saveThumbnail(old, for: id, stamp: before) }
                group.addTask { cache.saveThumbnail(new, for: id, stamp: after) }
            }
            if let image = cache.thumbnail(for: id, stamp: after) { #expect(try red(image) < 50) }
        }
    }

    @Test("saving a snapshot drops both sizes of a deleted photo")
    func pruning() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let kept = UUID(), deleted = UUID(), stamp = Date(timeIntervalSince1970: 1_700_000_000)
        for id in [kept, deleted] {
            cache.saveThumbnail(try Self.image(1200, 900), for: id, stamp: stamp)
            _ = cache.thumbnail(for: id, stamp: stamp, size: .small)
        }
        try cache.save(LibrarySnapshot(root: root, isICloud: false, recipes: [], mealPlan: [], upNextNotes: [], groceries: [], feeds: [],
                                       categoryOrder: [], imageStamps: [kept: stamp], stepImageStamps: [:]))
        #expect(cache.hasThumbnails(for: kept, stamp: stamp))
        for size in PhotoSize.allCases { #expect(cache.thumbnail(for: deleted, stamp: stamp, size: size) == nil) }
    }

    @Test("memory drops what was unused for longest once it's full")
    func memoryLimit() throws {
        let image = try Self.image(100, 100), cost = image.bytesPerRow * image.height
        var memory = PhotoMemory(limit: cost * 3)
        let ids = (0..<4).map { _ in UUID() }
        for id in ids.prefix(3) { memory.insert(image, for: id, stamp: .distantPast) }
        #expect(memory.image(for: ids[0], stamp: .distantPast) != nil)
        memory.insert(image, for: ids[3], stamp: .distantPast)
        #expect(ids.map { memory.image(for: $0, stamp: .distantPast) != nil } == [true, false, true, true])
        memory.insert(image, for: ids[3], stamp: .distantFuture)
        #expect(memory.cost == cost * 3)
    }

    @Test("a memory warning empties memory, and photos come back from disk")
    func memoryWarning() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID(), photos = RecipePhotos(cache: cache)
        try store.save(Self.jpeg(), for: id)
        let stamp = try stamp(id)
        _ = await photos.load(id, stamp: stamp, size: .large) { .stored(store) }
        try await waitUntilSaved(id, stamp)
        photos.emptyMemory()
        #expect(photos.cached(id, stamp: stamp) == nil)
        #expect(await photos.load(id, stamp: stamp, size: .large) { nil } != nil)
    }

    @Test("preparing puts every photo on disk, and again only when a photo changes")
    func preparing() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let ids = (0..<5).map { _ in UUID() }
        for id in ids { try store.save(Self.jpeg(400, 300), for: id) }
        let photos = RecipePhotos(cache: cache), stamps = store.stamps()
        photos.prepare(ids, stamps: stamps, in: store)
        let first = photos.preparation
        await first?.value
        #expect(ids.allSatisfy { cache.hasThumbnails(for: $0, stamp: stamps[$0]!) })
        photos.prepare(ids, stamps: stamps, in: store)
        #expect(photos.preparation == first)
        try store.delete(for: ids[0])
        photos.prepare(ids, stamps: store.stamps(), in: store)
        #expect(photos.preparation != first)
    }

    @Test("a photo another process is holding doesn't keep the rest waiting")
    func heldPhoto() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID(), release = DispatchSemaphore(value: 0), url = store.fileURL(for: id)
        try store.save(Self.jpeg(), for: id)
        let stamp = try stamp(id)
        await withCheckedContinuation { held in
            Thread.detachNewThread {
                NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: nil) { _ in
                    held.resume()
                    release.wait()
                }
            }
        }
        defer { release.signal() }
        #expect(await RecipePhotos(cache: cache).load(id, stamp: stamp, size: .small) { .stored(store) } != nil)
    }

    @Test("a library with no cache still gets its photos")
    func noCache() async throws {
        let id = UUID(), photos = RecipePhotos(cache: nil)
        let data = try Self.jpeg()
        #expect(longest(await photos.load(id, stamp: .distantPast, size: .small) { .downloaded(data) }) == 1200)
        #expect(await photos.load(UUID(), stamp: .distantPast, size: .small) { .downloaded(Data()) } == nil)
    }
}

@Suite("Photo queue")
struct PhotoQueueTests {
    /// Holds work until it's let go, and notes what ran.
    private final class Gate: @unchecked Sendable {
        private let lock = NSLock()
        private let door = DispatchSemaphore(value: 0)
        private var names: [String] = []
        private var running = 0
        private(set) var mostAtOnce = 0

        var ran: [String] { lock.withLock { names } }

        func work(_ name: String, held: Bool = false) -> @Sendable () -> PhotoWork {
            { [self] in
                lock.withLock { names.append(name); running += 1; mostAtOnce = max(mostAtOnce, running) }
                if held { door.wait() } else { usleep(2000) }
                lock.withLock { running -= 1 }
                return PhotoWork(result: .ready([:]))
            }
        }

        func open() { door.signal() }
    }

    private func key() -> PhotoQueue.Key { .init(id: UUID(), stamp: .distantPast) }

    private func until(_ condition: () async -> Bool) async throws {
        for _ in 0..<500 where await !condition() { try await Task.sleep(for: .milliseconds(5)) }
        #expect(await condition())
    }

    @Test("only so much runs at once")
    func limit() async {
        let queue = PhotoQueue(limit: 3), gate = Gate()
        await withTaskGroup(of: Void.self) { group in
            for index in 0..<30 { group.addTask { _ = await queue.run(key(), rank: .small, work: gate.work("\(index)")) } }
        }
        #expect(gate.ran.count == 30)
        #expect(gate.mostAtOnce <= 3)
    }

    @Test("what came on screen last goes first, and getting ready for later goes last")
    func order() async throws {
        let queue = PhotoQueue(limit: 1), gate = Gate()
        let held = Task { await queue.run(key(), rank: .small, work: gate.work("held", held: true)) }
        try await until { gate.ran == ["held"] }
        var tasks: [Task<PhotoResult, Never>] = []
        for (name, rank) in [("later", .background), ("large", .large), ("older", .small), ("newer", .small)] as [(String, PhotoQueue.Rank)] {
            let count = tasks.count
            tasks.append(Task { await queue.run(key(), rank: rank, work: gate.work(name)) })
            try await until { await queue.waitingCount == count + 1 }
        }
        gate.open()
        for task in tasks + [held] { _ = await task.value }
        #expect(gate.ran == ["held", "newer", "older", "large", "later"])
    }

    @Test("a photo that scrolls away before its turn is never read")
    func cancellation() async throws {
        let queue = PhotoQueue(limit: 1), gate = Gate()
        let held = Task { await queue.run(key(), rank: .small, work: gate.work("held", held: true)) }
        try await until { gate.ran == ["held"] }
        let gone = Task { await queue.run(key(), rank: .small, work: gate.work("gone")) }
        try await until { await queue.waitingCount == 1 }
        gone.cancel()
        guard case .missing = await gone.value else { Issue.record("a cancelled photo arrived"); return }
        #expect(await queue.waitingCount == 0)
        gate.open()
        _ = await held.value
        #expect(gate.ran == ["held"])
    }

    @Test("two views of one photo share the work, and one leaving doesn't stop it for the other")
    func sharing() async throws {
        let queue = PhotoQueue(limit: 1), gate = Gate(), shared = key()
        let held = Task { await queue.run(key(), rank: .small, work: gate.work("held", held: true)) }
        try await until { gate.ran == ["held"] }
        let first = Task { await queue.run(shared, rank: .small, work: gate.work("photo")) }
        try await until { await queue.waitingCount == 1 }
        let second = Task { await queue.run(shared, rank: .small, work: gate.work("photo")) }
        try await Task.sleep(for: .milliseconds(20))
        first.cancel()
        _ = await first.value
        gate.open()
        guard case .ready = await second.value else { Issue.record("the other view lost its photo"); return }
        _ = await held.value
        #expect(gate.ran == ["held", "photo"])
    }
}

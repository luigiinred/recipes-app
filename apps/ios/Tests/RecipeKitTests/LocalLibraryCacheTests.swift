import CoreGraphics
import XCTest
@testable import RecipeKit

final class LocalLibraryCacheTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func snapshot(recipes: [Recipe], imageStamps: [UUID: Date] = [:]) -> LibrarySnapshot {
        LibrarySnapshot(
            root: directory.appendingPathComponent("Library"), isICloud: true, recipes: recipes, mealPlan: [], upNextNotes: [],
            groceries: [GroceryItem(name: "Eggs")], feeds: [], categoryOrder: ["Dinner"], imageStamps: imageStamps, stepImageStamps: [:]
        )
    }

    func testSnapshotRoundTrips() throws {
        let cache = LocalLibraryCache(directory: directory)
        XCTAssertNil(cache.loadSnapshot())
        let saved = snapshot(recipes: [Recipe(title: "Pancakes"), Recipe(title: "Soup")])
        try cache.save(saved)
        XCTAssertEqual(cache.loadSnapshot(), saved)
    }

    func testSnapshotFromAnotherVersionIsIgnored() throws {
        let cache = LocalLibraryCache(directory: directory)
        var old = snapshot(recipes: [Recipe(title: "Pancakes")])
        old.version = LibrarySnapshot.currentVersion + 1
        try cache.save(old)
        XCTAssertNil(cache.loadSnapshot())
    }

    func testThumbnailIsUsedOnlyForTheStampItWasMadeFrom() throws {
        let cache = LocalLibraryCache(directory: directory)
        let id = UUID()
        let stamp = Date(timeIntervalSince1970: 1_700_000_000)
        cache.saveThumbnail(try Self.image(), for: id, stamp: stamp)
        XCTAssertNotNil(cache.thumbnail(for: id, stamp: stamp))
        XCTAssertNil(cache.thumbnail(for: id, stamp: stamp.addingTimeInterval(60)))
    }

    func testSavingASnapshotDropsThumbnailsOfRemovedPhotos() throws {
        let cache = LocalLibraryCache(directory: directory)
        let kept = UUID(), removed = UUID()
        let stamp = Date(timeIntervalSince1970: 1_700_000_000)
        cache.saveThumbnail(try Self.image(), for: kept, stamp: stamp)
        cache.saveThumbnail(try Self.image(), for: removed, stamp: stamp)
        try cache.save(snapshot(recipes: [], imageStamps: [kept: stamp]))
        XCTAssertNotNil(cache.thumbnail(for: kept, stamp: stamp))
        XCTAssertNil(cache.thumbnail(for: removed, stamp: stamp))
    }

    func testListingNamesFilesNotOnThisDevice() throws {
        let store = RecipeStore(directory: directory)
        try store.save(Recipe(title: "Pancakes"))
        let evicted = UUID()
        FileManager.default.createFile(atPath: directory.appendingPathComponent(".\(evicted.uuidString.lowercased()).json.icloud").path, contents: Data())
        let listing = try store.listing()
        XCTAssertEqual(listing.items.map(\.title), ["Pancakes"])
        XCTAssertEqual(listing.notLocal, [evicted])
    }

    func testDeletingARecipeNotOnThisDeviceRemovesIt() throws {
        let store = RecipeStore(directory: directory)
        let recipe = Recipe(title: "Evicted")
        let placeholder = directory.appendingPathComponent(".\(recipe.id.uuidString.lowercased()).json.icloud")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: placeholder.path, contents: Data())
        try store.delete(recipe)
        XCTAssertTrue(try store.listing().notLocal.isEmpty)
    }

    func testListingKeepsEarlierCopiesOnlyOfFilesNotOnThisDevice() {
        let evicted = Recipe(title: "Evicted"), deleted = Recipe(title: "Deleted"), read = Recipe(title: "Read")
        let listing = DocumentListing(items: [read], notLocal: [evicted.id])
        XCTAssertEqual(listing.keeping([evicted, deleted, read]).map(\.title), ["Read", "Evicted"])
    }

    private static func image() throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(red: 1, green: 0.5, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        return try XCTUnwrap(context.makeImage())
    }
}

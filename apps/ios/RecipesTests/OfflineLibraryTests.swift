import Foundation
import RecipeKit
import Testing
@testable import Recipes

@Suite("Offline library", .serialized)
@MainActor
struct OfflineLibraryTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var cache: LocalLibraryCache { LocalLibraryCache(directory: root.appendingPathComponent("Cache")) }
    private var library: Library { Library(root: root.appendingPathComponent("Library")) }

    @Test("reading the library keeps an on-device copy of it")
    func keepsACopy() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try library.recipes.save(Recipe(title: "Pancakes"))
        try library.recipes.save(Recipe(title: "Soup"))
        let model = RecipeLibrary(opening: library, cache: cache)
        await model.reload()
        await model.snapshotWrite?.value
        #expect(cache.loadSnapshot()?.recipes.map(\.title) == ["Pancakes", "Soup"])
    }

    @Test("the saved copy opens without the sync message")
    func opensTheSavedCopy() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try library.recipes.save(Recipe(title: "Pancakes"))
        let earlier = RecipeLibrary(opening: library, cache: cache)
        await earlier.reload()
        await earlier.snapshotWrite?.value

        let model = RecipeLibrary(opening: library, cache: cache)
        #expect(!model.isFirstRead)
        await model.showSavedCopy()
        #expect(model.recipes.map(\.title) == ["Pancakes"])
        #expect(model.isLoaded)
        #expect(!model.isFirstRead)
    }

    @Test("with nothing saved, the first read says so")
    func firstReadHasNoCopy() async {
        let model = RecipeLibrary(opening: library, cache: cache)
        await model.showSavedCopy()
        #expect(!model.isLoaded)
        #expect(model.isFirstRead)
    }

    @Test("a recipe iCloud evicts from the device stays, and one deleted elsewhere goes")
    func evictedRecipesStay() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let evicted = try library.recipes.save(Recipe(title: "Pancakes"))
        let deleted = try library.recipes.save(Recipe(title: "Soup"))
        let model = RecipeLibrary(opening: library, cache: cache)
        await model.reload()

        let file = library.recipes.fileURL(for: evicted.id)
        try FileManager.default.removeItem(at: file)
        FileManager.default.createFile(atPath: file.deletingLastPathComponent().appendingPathComponent(".\(file.lastPathComponent).icloud").path, contents: Data())
        try library.recipes.delete(deleted)
        await model.reload()

        #expect(model.recipes.map(\.title) == ["Pancakes"])
    }
}

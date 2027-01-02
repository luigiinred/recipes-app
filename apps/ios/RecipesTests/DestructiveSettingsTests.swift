import Foundation
import RecipeKit
import Testing
@testable import Recipes

@Suite("Deleting needs a confirmation", .serialized)
@MainActor
struct DestructiveSettingsTests {
    @Test("a sync never agrees to deletions by itself")
    func syncDefaults() {
        let options = MealieSyncController(previewing: .idle).options()
        #expect(options.agreedDeletions == 0)
        #expect(!options.allowMassDeletion)
    }

    @Test("agreeing to deletions does nothing unless a sync asked")
    func nothingRefused() async {
        let mealie = MealieSyncController(previewing: .idle, address: "https://mealie.example.com")
        await mealie.syncDeleting(40)
        #expect(mealie.status == .idle)
    }

    @Test("nothing is erased until DELETE is typed", arguments: ["", "delet", "deleted", "DELETE ALL", "yes"])
    func unconfirmed(typed: String) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let disk = Library(root: root)
        try disk.recipes.save(Recipe(title: "Soup"))
        let library = RecipeLibrary(opening: disk)
        await library.reload()
        let mealie = MealieSyncController(previewing: .idle, address: "https://mealie.example.com")
        #expect(await LibraryEraser(typed: typed).erase(library, disconnecting: mealie) == false)
        #expect(try disk.recipes.list().count == 1)
        #expect(mealie.status == .idle)
    }

    @Test("DELETE counts in any case", arguments: ["DELETE", "delete", " Delete "])
    func confirmed(typed: String) {
        #expect(LibraryEraser(typed: typed).isConfirmed)
    }

    // On a Mac the tests share the app's own sync history, which erasing forgets.
    #if os(iOS)
    @Test("typing it empties the library")
    func erases() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let disk = Library(root: root)
        try disk.recipes.save(Recipe(title: "Soup"))
        let library = RecipeLibrary(opening: disk)
        await library.reload()
        #expect(await LibraryEraser(typed: "delete").erase(library, disconnecting: MealieSyncController(previewing: .disconnected)))
        #expect(try disk.recipes.list().isEmpty)
        #expect(library.recipes.isEmpty)
    }
    #endif
}

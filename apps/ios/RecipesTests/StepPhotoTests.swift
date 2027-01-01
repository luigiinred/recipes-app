import Foundation
import RecipeKit
import Testing
@testable import Recipes

@Suite("Step photos", .serialized)
@MainActor
struct StepPhotoTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    private func opened(_ recipe: Recipe) async throws -> (RecipeLibrary, Library) {
        let library = Library(root: root)
        try library.recipes.save(recipe)
        let model = RecipeLibrary(opening: library)
        await model.reload()
        return (model, library)
    }

    @Test("a photo shows on its step at once, and Undo takes away what was added and brings back what was removed")
    func addRemoveAndUndo() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (model, library) = try await opened(Recipe(title: "Soup", steps: ["Chop.", "Simmer.", "Serve."]))
        let photo = try #require(SampleData.stepImages.values.first)
        func shown() throws -> Recipe { try #require(model.recipes.first) }

        let step = try #require(StepTarget(shown(), index: 1))
        await model.changeStepPhoto(photo, for: step)
        let id = try #require(try shown().stepImage(forStep: 1))
        #expect(model.stepImageStamps[id] != nil)
        #expect(await model.loadStepImage(for: id) != nil)
        #expect(ToastCenter.shared.current?.message == "Added a photo to step 2")

        await model.changeStepPhoto(nil, for: step)
        #expect(try shown().stepImage(forStep: 1) == nil)
        #expect(library.stepImages.stamps().isEmpty)
        let undo = try #require(ToastCenter.shared.current?.action)
        await undo()
        #expect(try shown().stepImage(forStep: 1) != nil)
        #expect(library.stepImages.stamps().count == 1)
        ToastCenter.shared.dismiss()
    }

    @Test("something that isn't a photo changes nothing")
    func unreadablePhoto() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (model, library) = try await opened(Recipe(title: "Soup", steps: ["Chop."]))
        await model.changeStepPhoto(Data([0]), for: try #require(StepTarget(model.recipes[0], index: 0)))
        #expect(model.recipes[0].stepImages.isEmpty)
        #expect(library.stepImages.stamps().isEmpty)
        #expect(ToastCenter.shared.current?.message == "Couldn't read that photo")
        ToastCenter.shared.dismiss()
    }
}

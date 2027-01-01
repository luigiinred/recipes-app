import XCTest
@testable import RecipeKit

final class StepPhotosTests: XCTestCase {
    private var root: URL!
    private var library: Library!
    private let one = Data([1]), two = Data([2]), three = Data([3])

    override func setUp() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        library = Library(root: root)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
    }

    private func saved(steps: [String] = ["Chop.", "Simmer.", "Serve."], photos: [Data?] = []) throws -> Recipe {
        try library.add(ImportResult(recipe: Recipe(title: "Soup", steps: steps), stepImageData: photos))
    }

    private func stored(_ recipe: Recipe) throws -> Recipe { try library.recipes.stored(recipe) }

    private func photos(_ recipe: Recipe) throws -> [Data?] {
        let recipe = try stored(recipe)
        return recipe.steps.indices.map { recipe.stepImage(forStep: $0).flatMap(library.stepImages.data) }
    }

    private func target(_ recipe: Recipe, _ index: Int) throws -> StepTarget { try XCTUnwrap(StepTarget(recipe, index: index)) }

    func testAddingToAMiddleStepKeepsTheOthersInPlace() throws {
        let recipe = try saved(photos: [one, nil, three])
        let change = try library.setStepPhoto(two, for: target(recipe, 1), of: recipe)
        XCTAssertEqual(try photos(recipe), [one, two, three])
        XCTAssertEqual(change.step.index, 1)
        XCTAssertNil(change.previous)
        XCTAssertTrue(change.canUndo)
    }

    func testARecipeWithNoPhotosOrTooFewGetsRoomForThem() throws {
        let recipe = try saved()
        try library.setStepPhoto(two, for: target(recipe, 1), of: recipe)
        XCTAssertEqual(try photos(recipe), [nil, two, nil])

        var short = try stored(recipe)
        short.stepImages = [nil, short.stepImages[1]]
        try library.recipes.save(short)
        try library.setStepPhoto(three, for: target(short, 2), of: short)
        XCTAssertEqual(try photos(recipe), [nil, two, three])
    }

    func testReplacingDeletesTheOldFileAndUndoPutsItBack() throws {
        let recipe = try saved(photos: [one, two, nil])
        let old = try XCTUnwrap(recipe.stepImage(forStep: 1))
        let change = try library.setStepPhoto(three, for: target(recipe, 1), of: recipe)
        XCTAssertEqual(try photos(recipe), [one, three, nil])
        XCTAssertNil(library.stepImages.data(for: old))

        try library.setStepPhoto(change.previous, for: change.step, of: recipe)
        XCTAssertEqual(try photos(recipe), [one, two, nil])
        XCTAssertEqual(library.stepImages.stamps().count, 2)
    }

    func testRemovingTakesOnlyThatPhotoAndUndoPutsItBack() throws {
        let recipe = try saved(photos: [one, two, three])
        let change = try library.setStepPhoto(nil, for: target(recipe, 1), of: recipe)
        XCTAssertEqual(try photos(recipe), [one, nil, three])
        XCTAssertEqual(library.stepImages.stamps().count, 2)
        try library.setStepPhoto(change.previous, for: change.step, of: recipe)
        XCTAssertEqual(try photos(recipe), [one, two, three])
    }

    func testRemovingTheOnlyPhotoLeavesNone() throws {
        let recipe = try saved(photos: [nil, two, nil])
        try library.setStepPhoto(nil, for: target(recipe, 1), of: recipe)
        XCTAssertEqual(try stored(recipe).stepImages, [])
        XCTAssertTrue(library.stepImages.stamps().isEmpty)
    }

    func testAnEditMadeElsewhereIsKeptAndThePhotoFollowsItsStep() throws {
        let shown = try saved(photos: [one, nil, nil])
        var edited = shown
        edited.title = "Better Soup"
        edited.steps.insert("Wash.", at: 0)
        edited.stepImages.insert(nil, at: 0)
        try library.recipes.save(edited)

        let change = try library.setStepPhoto(two, for: target(shown, 1), of: shown)
        XCTAssertEqual(try stored(shown).title, "Better Soup")
        XCTAssertEqual(try stored(shown).steps, ["Wash.", "Chop.", "Simmer.", "Serve."])
        XCTAssertEqual(try photos(shown), [nil, one, two, nil])
        XCTAssertEqual(change.step.index, 2)
    }

    func testARewordedStepKeepsItsPlaceAndRepeatedStepsDoNotMix() throws {
        let shown = try saved(steps: ["Stir.", "Rest.", "Stir."])
        try library.setStepPhoto(three, for: target(shown, 2), of: shown)
        XCTAssertEqual(try photos(shown), [nil, nil, three])

        var edited = try stored(shown)
        edited.steps[1] = "Rest for an hour."
        try library.recipes.save(edited)
        try library.setStepPhoto(two, for: target(shown, 1), of: shown)
        XCTAssertEqual(try photos(shown), [nil, two, three])
    }

    func testAPhotoSurvivesItsStepBeingTidiedOnSave() throws {
        let recipe = Recipe(title: "Old", steps: ["mix", " ", "bake it"])
        try FileManager.default.createDirectory(at: library.recipes.directory, withIntermediateDirectories: true)
        try RecipeCoding.makeEncoder().encode(recipe).write(to: library.recipes.fileURL(for: recipe.id))
        let change = try library.setStepPhoto(two, for: target(recipe, 2), of: recipe)
        XCTAssertEqual(try stored(recipe).steps, ["Mix.", "Bake it."])
        XCTAssertEqual(try photos(recipe), [nil, two])
        try library.setStepPhoto(nil, for: change.step, of: recipe)
        XCTAssertEqual(try photos(recipe), [nil, nil])
    }

    func testARemovedStepOrRecipeChangesNothing() throws {
        let shown = try saved(photos: [one, nil, nil])
        var edited = shown
        edited.steps.remove(at: 1)
        edited.stepImages.remove(at: 1)
        try library.recipes.save(edited)
        XCTAssertThrowsError(try library.setStepPhoto(two, for: target(shown, 1), of: shown))
        XCTAssertEqual(try photos(shown), [one, nil])
        XCTAssertEqual(library.stepImages.stamps().count, 1)

        try library.deleteRecipe(try stored(shown))
        XCTAssertThrowsError(try library.setStepPhoto(two, for: target(shown, 0), of: shown))
        XCTAssertTrue(try library.recipes.list().isEmpty)
        XCTAssertTrue(library.stepImages.stamps().isEmpty)
    }
}

import XCTest
@testable import RecipeKit

final class SourceWordsTests: XCTestCase {
    private let captions = [
        "so today it's shakshuka, all in one pan", "start with two tablespoons of olive oil", "then one onion, sliced nice and thin",
        "and a red pepper same thing", "let that go for about ten minutes", "now three cloves of", "garlic and a teaspoon of cumin",
        "a can of whole tomatoes, crush them by hand", "make little wells and crack in six eggs", "lid on, five minutes",
    ]

    private func said(_ place: Range<Int>?, in source: SourceWords) -> String? { place.map { source.words[$0].joined(separator: " ") } }

    func testIngredientsAreFoundWithTheirAmounts() {
        var source = SourceWords(captions)
        let found = ["2 tbsp olive oil", "1 onion, sliced", "1 red pepper", "3 cloves garlic", "1 tsp ground cumin", "1 can whole tomatoes", "6 eggs"]
            .map { said(source.place(ofIngredient: $0), in: source) }
        XCTAssertEqual(found, ["two tablespoons of olive oil", "one onion,", "a red pepper", "three cloves of garlic", "a teaspoon of cumin", "a can of whole tomatoes,", "six eggs"])
    }

    func testWhatIsntSaidIsntFound() {
        var source = SourceWords(captions)
        XCTAssertNil(source.place(ofIngredient: "1 cup coconut milk"))
        XCTAssertNil(source.place(ofStep: "Serve."))
    }

    func testNoWordIsGivenTwice() {
        var source = SourceWords(["salt the water", "more salt"])
        XCTAssertEqual(source.place(ofIngredient: "salt"), 0..<1)
        XCTAssertEqual(source.place(ofIngredient: "1 tsp salt"), 4..<5)
        XCTAssertNil(source.place(ofIngredient: "salt"))
    }

    func testStepsAreFoundByWhatTheyShare() {
        var source = SourceWords(captions)
        XCTAssertEqual(said(source.place(ofStep: "Stir in the garlic and cumin."), in: source), "garlic and a teaspoon of cumin")
        XCTAssertEqual(said(source.place(ofStep: "Crack the eggs into the wells."), in: source), "wells and crack in six eggs")
    }

    func testAnEmptySource() {
        var source = SourceWords(["", "  "])
        XCTAssertTrue(source.words.isEmpty)
        XCTAssertNil(source.place(ofIngredient: "salt"))
    }
}

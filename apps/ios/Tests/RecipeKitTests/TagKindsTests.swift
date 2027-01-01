import XCTest
@testable import RecipeKit

final class TagKindsTests: XCTestCase {
    private func tree(_ tags: String...) -> [CategoryNode] { CategoryTree.build(from: tags) }

    func testKnownNamesAreFactsUnlessTheyHoldTags() {
        let tags = tree("Breakfast", "Vegetarian", "egg", "Pasta/Baked", "Dinner/Rice", "Grandma's", "Vegetables")
        let kinds = TagKinds()
        XCTAssertEqual(kinds.shelves(in: tags).map(\.name), ["Breakfast", "Dinner", "Grandma's", "Pasta", "Vegetables"])
        XCTAssertFalse(kinds.factNames(in: tags).contains("Pasta"), "a shelf isn't offered as a fact too")
        XCTAssertTrue(kinds.factNames(in: tags).contains("Eggs"))
    }

    func testOverridesWinAndSurviveStorage() {
        var kinds = TagKinds()
        kinds.show("Fish", asFact: false)
        kinds.show("Weeknight", asFact: true)
        let stored = TagKinds(rawValue: kinds.rawValue)
        XCTAssertEqual(stored, kinds)
        XCTAssertEqual(stored.shelves(in: tree("Fish", "Weeknight", "Beef")).map(\.name), ["Fish"])
        XCTAssertEqual(stored.factNames(in: tree("Fish", "Weeknight")).last, "Weeknight")
        XCTAssertFalse(stored.factNames(in: tree("Fish")).contains("Fish"))
        kinds.rename(tree("weeknight")[0], to: "Quick")
        XCTAssertTrue(kinds.isFact(tree("Quick")[0]))
        kinds.show("Fish", asFact: true)
        kinds.show("Quick", asFact: false)
        XCTAssertEqual(kinds.rawValue, "")
    }

    func testARenamedShelfStaysAShelf() {
        var kinds = TagKinds()
        kinds.rename(tree("Weeknight")[0], to: "Pasta")
        XCTAssertFalse(kinds.isFact(tree("Pasta")[0]))
        kinds.rename(tree("Pasta")[0], to: "Weeknight")
        XCTAssertEqual(kinds, TagKinds())
        kinds.rename(tree("Beef")[0], to: "Red Meat")
        XCTAssertTrue(kinds.isFact(tree("Red Meat")[0]))
    }

    func testFactsSayWhatIsTaggedAndWhatIsGuessed() {
        let soup = Recipe(title: "Tomato Soup", ingredients: ["6 tomatoes", "1 cup cream"], steps: [])
        XCTAssertEqual(RecipeTags.facts(for: soup).map(\.label), ["Looks vegetarian"])
        let tagged = Recipe(title: "Tomato Soup", ingredients: ["6 tomatoes", "1 cup cream"], steps: [], tags: ["vegetarian"])
        XCTAssertEqual(RecipeTags.facts(for: tagged).map(\.label), ["Vegetarian"])
        let nested = Recipe(title: "Pesto", ingredients: ["basil"], steps: [], tags: ["Dinner/Pasta", "Vegan"])
        XCTAssertEqual(RecipeTags.facts(for: nested).map(\.label), ["Vegetarian", "Vegan", "Pasta"])
    }

    func testMeatNamedOnlyInTheTitleOrTagsRulesOutADietGuess() {
        let titled = Recipe(title: "Chicken Curry", ingredients: ["1 onion", "curry paste"], steps: [])
        XCTAssertEqual(RecipeTags.facts(for: titled).map(\.label), ["Looks like chicken"])
        let tagged = Recipe(title: "Sunday Pie", ingredients: ["1 onion", "pastry"], steps: [], tags: ["Beef"])
        XCTAssertEqual(RecipeTags.facts(for: tagged).map(\.label), ["Beef"])
    }
}

final class RecipeFilingTests: XCTestCase {
    func testFilingAndUnfilingRoundTrips() {
        for tags in [[], ["Dinner/Soups", "Vegetarian"], ["dinner", "Dinner/Soups", "A, B"], ["Weeknight"]] {
            for path in ["Dinner", "Dinner/Soups", "Lunch", "Vegetarian", "Dinner/Pasta"] {
                var filing = RecipeFiling(tags)
                filing.toggle(path)
                XCTAssertNotEqual(filing.contains(path), RecipeFiling(tags).contains(path))
                filing.toggle(path)
                XCTAssertEqual(filing.contains(path), RecipeFiling(tags).contains(path))
                XCTAssertTrue(Set(tags).isSubset(of: filing.tags), "\(tags) \(path) gave \(filing.tags)")
            }
        }
    }

    func testASectionTakesItsShelfsPlace() {
        var filing = RecipeFiling(["Vegetarian"])
        filing.toggle("Dinner")
        filing.toggle("Dinner/Soups")
        XCTAssertEqual(filing.tags, ["Vegetarian", "Dinner/Soups"])
        filing.toggle("Dinner/Soups")
        XCTAssertEqual(filing.tags, ["Vegetarian", "Dinner"])
        filing.toggle("Dinner")
        XCTAssertFalse(filing.differs(from: ["Vegetarian"]))
    }

    func testAShelfTheRecipeCameWithIsKept() {
        var filing = RecipeFiling(["Dinner"])
        filing.toggle("Dinner/Soups")
        XCTAssertEqual(filing.tags, ["Dinner", "Dinner/Soups"])
    }

    func testPlacesGroupSectionsAndLeaveOutFacts() {
        let filing = RecipeFiling(["Dinner/Soups", "Vegetarian", "dinner/Pasta/Baked", "Lunch"])
        let places = filing.places(isFact: RecipeTags.isFactName)
        XCTAssertEqual(places.map(\.shelf), ["Dinner", "Lunch"])
        XCTAssertEqual(places.first?.sections, ["Soups", "Pasta › Baked"])
    }
}

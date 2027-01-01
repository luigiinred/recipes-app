import Testing
@testable import Recipes

@MainActor
struct CookbookPageTests {
    @Test(arguments: ["2", "225", "1½", "¾", "2–3", "10–12", "1½–2", "1,000"])
    func commonAmountsShareTheColumn(amount: String) {
        #expect(AlignedIngredientLine.fitsColumn(amount))
    }

    @Test(arguments: ["1½–2½", "100–120", "1,000–1,200"])
    func longAmountsRunInWithTheText(amount: String) {
        #expect(!AlignedIngredientLine.fitsColumn(amount))
    }

    @Test func longerStepNumbersAreSetSmaller() {
        let spine = SpineMetrics.compact
        #expect(spine.numberSize(for: 9) == spine.stepNumber)
        #expect(spine.numberSize(for: 10) < spine.numberSize(for: 9))
        #expect(spine.numberSize(for: 100) < spine.numberSize(for: 99))
    }
}

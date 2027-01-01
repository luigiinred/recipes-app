import SwiftUI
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

    @Test(arguments: [Theme.defaultAccentHex, "D9A011", "3E8E5A", "3B6FD6", "5C6670"], ["FFFFFF", "F4ECD8", "27221B", "000000"])
    func everyAccentReadsOnThePage(accent: String, page: String) throws {
        let page = try #require(Color(hex: page)), ink = try #require(Color(hex: accent)).readable(on: page)
        let (a, b) = (ink.resolve(in: EnvironmentValues()).luminance, page.resolve(in: EnvironmentValues()).luminance)
        #expect((max(a, b) + 0.05) / (min(a, b) + 0.05) >= 4.9)
    }

    @Test func aReadableAccentIsLeftAlone() throws {
        let accent = try #require(Color(hex: "BA3801"))
        #expect(accent.readable(on: .white) == accent)
    }
}

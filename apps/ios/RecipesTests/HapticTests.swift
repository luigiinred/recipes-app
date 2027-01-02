@testable import Recipes
import Testing

struct HapticTests {
    @Test func checkingOffTheLastItemFinishesTheList() {
        #expect(Haptic.checking(leaving: 3) == .snap)
        #expect(Haptic.checking(leaving: 1) == .snap)
        #expect(Haptic.checking(leaving: 0) == .done)
    }

    @Test func eachMeaningFeelsDifferent() {
        let feedback = Haptic.allCases.map(\.feedback)
        for (index, one) in feedback.enumerated() {
            #expect(!feedback[(index + 1)...].contains(one))
        }
    }
}

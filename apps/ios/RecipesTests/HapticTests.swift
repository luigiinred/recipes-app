@testable import Recipes
import Testing

struct HapticTests {
    @Test func checkingOffTheLastItemFinishesTheList() {
        #expect(Haptic.checking(leaving: 3) == .snap)
        #expect(Haptic.checking(leaving: 1) == .snap)
        #expect(Haptic.checking(leaving: 0) == .done)
    }
}

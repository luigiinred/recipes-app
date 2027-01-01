import RecipeKit
import SwiftUI
import Testing
@testable import Recipes

@Suite("Cook mode and timers", .serialized)
@MainActor
struct CookModeSnapshotTests {
    @Test("a step with a detected timer, running timers below")
    func step() {
        assertPageSnapshots(of: CookModeView(), inNavigationStack: false, coverage: .adaptive)
    }

    @Test("the dial of a running timer")
    func timerDial() {
        let timer = CookTimer(label: "Shakshuka · step 3", duration: 600, endsAt: SampleData.now.addingTimeInterval(443))
        assertPageSnapshots(of: TimerSheet(timer: timer), inNavigationStack: false, macSize: CGSize(width: 420, height: 680))
    }

    @Test("the dial before the timer starts")
    func timerDialWaiting() {
        let timer = CookTimer(label: "Shakshuka · step 3", duration: 600, endsAt: SampleData.now.addingTimeInterval(600))
        assertPageSnapshots(of: TimerSheet(timer: timer, isWaiting: true), inNavigationStack: false, macSize: CGSize(width: 420, height: 680))
    }

    @Test("the dial past an hour")
    func timerDialPastAnHour() {
        let timer = CookTimer(label: "Chili · step 2", duration: 4800, endsAt: SampleData.now.addingTimeInterval(4800))
        assertPageSnapshots(of: TimerSheet(timer: timer), inNavigationStack: false, macSize: CGSize(width: 420, height: 680), coverage: .sheet)
    }

    @Test("ingredients")
    func ingredients() {
        assertPageSnapshots(of: IngredientsSheet(recipe: SampleData.shakshuka), inNavigationStack: false, macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }
}

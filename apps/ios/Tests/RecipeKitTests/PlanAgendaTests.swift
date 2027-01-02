import Foundation
@testable import RecipeKit
import Testing

private let beef = UUID(), soup = UUID()

private func meal(_ day: Int, _ meal: Meal = .dinner, _ recipe: UUID? = beef, position: Double? = nil) -> MealPlanEntry {
    MealPlanEntry(recipeID: recipe, title: "Beef", day: String(format: "2026-11-%02d", day), meal: meal, position: position)
}

private func date(_ day: Int) -> Date { DayKey.date(from: String(format: "2026-11-%02d", day))! }

@Suite("Plan as a list")
struct PlanAgendaTests {
    private func rows(_ entries: [MealPlanEntry], leading: Meal = .dinner, apart: [Int] = [], minutes: Int? = nil) -> [PlanAgenda.Row] {
        PlanAgenda(entries, from: date(1), through: date(7), leading: leading, apart: Set(apart.map { String(format: "2026-11-%02d", $0) })) { _ in minutes }.rows
    }

    private func days(_ rows: [PlanAgenda.Row]) -> [Int] { rows.map(\.days.count) }

    @Test("free days in a row fold into one")
    func folds() {
        #expect(days(rows([])) == [7])
        let week = rows([meal(1), meal(4, .dinner, soup)])
        #expect(days(week) == [1, 2, 1, 3])
        #expect(week.map(\.isFree) == [false, true, false, true])
        #expect(week.map(\.isFolded) == [false, true, false, true])
    }

    @Test("a day kept apart never joins its neighbors")
    func apart() {
        #expect(days(rows([], apart: [1])) == [1, 6])
        #expect(days(rows([], apart: [3, 4])) == [2, 1, 1, 3])
    }

    @Test("leftovers join the day they were cooked")
    func leftovers() {
        let week = rows([meal(1), meal(2), meal(3)])
        #expect(days(week) == [3, 4])
        #expect(week[0].dishes.count == 3)
    }

    @Test("something else on either day, or a dish quick enough to make again, keeps them apart")
    func staysApart() {
        #expect(days(rows([meal(1), meal(2), meal(2, .lunch, soup)])) == [1, 1, 5])
        #expect(days(rows([meal(1), meal(1, .lunch, soup), meal(2)])) == [1, 1, 5])
        #expect(days(rows([meal(1), meal(2)], minutes: 10)) == [1, 1, 5])
    }

    @Test("dinner leads, then lunch, and the rest follow in order")
    func leads() {
        let breakfast = meal(1, .breakfast, soup), lunch = meal(1, .lunch, soup), dinner = meal(1)
        let day = rows([breakfast, dinner, lunch])[0]
        #expect(day.dishes == [dinner])
        #expect(day.others == [breakfast, lunch])
        #expect(!day.lacks(.dinner) && day.lacks(.snack))
        #expect(rows([breakfast, lunch])[0].dishes == [lunch])
        #expect(rows([breakfast, dinner], leading: .breakfast)[0].dishes == [breakfast])
    }

    @Test("the next open night skips the ones with a dinner")
    func nextOpen() {
        let plan = [meal(1), meal(2), meal(3, .lunch), meal(4)]
        #expect(PlanAgenda.nextOpen(for: .dinner, in: plan, from: date(1)) == date(3))
        #expect(PlanAgenda.nextOpen(for: .lunch, in: plan, from: date(1)) == date(1))
    }
}

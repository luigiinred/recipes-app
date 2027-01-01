import Foundation
@testable import RecipeKit
import Testing

private let beef = UUID(), porridge = UUID()
private let week = (1...7).map { String(format: "2026-11-%02d", $0) }

private func meal(_ day: Int, _ meal: Meal = .dinner, _ recipe: UUID? = beef, month: Int = 11, position: Double? = nil, title: String = "Beef") -> MealPlanEntry {
    MealPlanEntry(recipeID: recipe, title: title, day: String(format: "2026-%02d-%02d", month, day), meal: meal, position: position)
}

@Suite("Leftovers")
struct PlanRunsTests {
    @Test("the same recipe at the same meal on following days is one run")
    func joins() {
        let days = [meal(1), meal(2), meal(3)]
        let runs = PlanRuns(days.shuffled())
        #expect(runs[days[0]] == PlanRuns.Link(cookedOn: week[0], previous: nil, next: days[1].id))
        #expect(runs[days[1]] == PlanRuns.Link(cookedOn: week[0], previous: days[0].id, next: days[2].id))
        #expect(runs[days[2]] == PlanRuns.Link(cookedOn: week[0], previous: days[1].id, next: nil))
        #expect(days.map(runs.isLeftover) == [false, true, true])
    }

    @Test("a day's gap, another meal, another recipe or a typed meal doesn't join", arguments: [
        [meal(1), meal(3)], [meal(1), meal(2, .lunch)], [meal(1), meal(2, .dinner, porridge)],
        [meal(1, .dinner, nil, title: "Pizza night"), meal(2, .dinner, nil, title: "Pizza night")],
    ])
    func staysApart(_ entries: [MealPlanEntry]) {
        let runs = PlanRuns(entries)
        #expect(entries.allSatisfy { runs[$0] == nil })
    }

    @Test("a gap starts a new run with its own cooking day")
    func twoRuns() {
        let days = [meal(1), meal(2), meal(5), meal(6)]
        #expect(PlanRuns(days)[days[3]]?.cookedOn == week[4])
    }

    @Test("joins over the end of a month")
    func monthEnd() {
        let days = [meal(31, month: 10), meal(1)]
        #expect(PlanRuns(days).isLeftover(days[1]))
    }

    @Test("planned twice at one meal, only the first joins")
    func duplicates() {
        let first = meal(1, position: 0), copy = meal(1, position: 1), next = meal(2)
        let runs = PlanRuns([copy, first, next])
        #expect(runs[first]?.next == next.id)
        #expect(runs[copy] == nil)
        #expect(runs[next]?.previous == first.id)
    }

    @Test("says leftovers and from when, or again for something quick")
    func notes() {
        let days = [meal(1), meal(2)]
        let runs = PlanRuns(days)
        #expect(runs.note(for: days[0], minutes: 200) == nil)
        #expect(runs.note(for: days[1], minutes: 200) == "Leftovers from Sunday")
        #expect(runs.note(for: days[1], minutes: nil) == "Leftovers from Sunday")
        #expect(runs.note(for: days[1], minutes: 20) == "Leftovers from Sunday")
        #expect(runs.note(for: days[1], minutes: 19) == "Again")
    }
}

@Suite("Plan lanes")
struct LaneMetricsTests {
    private func lanes(_ entries: [MealPlanEntry], hidden: Set<Meal> = [], minutes: Int? = nil) -> LaneMetrics {
        LaneMetrics(days: week, entries: entries, runs: PlanRuns(entries), hidden: hidden, size: .capsule(), label: 16) { _ in minutes }
    }

    @Test("length is cooking time", arguments: [(nil, 44), (5, 44), (15, 44), (35, 59), (60, 78), (90, 100), (200, 100)] as [(Int?, Int)])
    func length(_ minutes: Int?, _ height: Int) {
        #expect(Int(PieceSize.capsule().height(minutes: minutes).rounded()) == height)
    }

    @Test("an empty week keeps its three lanes, and a snack adds one")
    func emptyAndSnack() {
        #expect(lanes([]).lanes.map(\.meal) == [.breakfast, .lunch, .dinner])
        #expect(lanes([]).lanes.allSatisfy { $0.height == 62 })
        #expect(lanes([meal(1, .snack)]).lanes.map(\.meal) == Meal.allCases)
    }

    @Test("a hidden meal leaves no gap, unless the week already has one planned")
    func hidden() {
        let bare = lanes([meal(1)], hidden: [.breakfast])
        #expect(bare.lanes.map(\.meal) == [.lunch, .dinner])
        #expect(bare.lanes.first?.top == 8)
        #expect(lanes([meal(1, .breakfast)], hidden: [.breakfast]).lanes.map(\.meal) == [.breakfast, .lunch, .dinner])
    }

    @Test("leftovers are short, and their strip runs between the two days")
    func strip() throws {
        let days = [meal(1), meal(2)]
        let week = lanes(days, minutes: 200)
        #expect(week.pieces.map(\.height) == [100, 44])
        let strip = try #require(week.strips.first)
        #expect(week.strips.count == 1)
        #expect((strip.from, strip.to) == (0, 1))
        #expect(strip.fromY == strip.toY)
    }

    @Test("a run that started last week or goes on next week runs off the side")
    func edges() {
        let week = lanes([meal(31, month: 10), meal(1), meal(7), meal(8)])
        #expect(Set(week.strips.map { [$0.from, $0.to] }) == [[-1, 0], [6, 7]])
    }

    @Test("two meals stack, and a third becomes a count")
    func stacks() {
        let two = lanes([meal(1, .lunch, nil, position: 0), meal(1, .lunch, nil, position: 1)])
        #expect(two.pieces.count == 2)
        #expect(two.pieces[1].y == two.pieces[0].y + 48)
        #expect(two.overflows.isEmpty)
        let four = lanes((0..<4).map { meal(1, .lunch, nil, position: Double($0)) })
        #expect(four.pieces.count == 1)
        #expect(four.overflows.map(\.count) == [3])
    }

    @Test("a strip skips a day whose meal is behind the count")
    func stripToHidden() {
        let week = lanes([meal(1), meal(2, .dinner, nil, position: 0), meal(2, .dinner, porridge, position: 1), meal(2, position: 2)])
        #expect(week.strips.isEmpty)
    }
}

@Suite("Month bars")
struct MonthRowTests {
    private func row(_ entries: [MealPlanEntry], capacity: Int = 2) -> MonthRow {
        MonthRow(days: week, entries: entries, runs: PlanRuns(entries), capacity: capacity)
    }

    @Test("a run is one long bar, and another meal goes under it")
    func run() {
        let row = self.row([meal(2), meal(3), meal(4), meal(3, .lunch, porridge)])
        #expect(row.bars.map(\.entries.count) == [3, 1])
        #expect(row.bars.map(\.slot) == [0, 1])
        #expect(row.bars.allSatisfy { $0.startsHere && $0.endsHere })
    }

    @Test("a run over the week's edge is open on that side")
    func openEnds() throws {
        let bar = try #require(row([meal(31, month: 10), meal(1), meal(2)]).bars.first)
        #expect(bar.entries.count == 2)
        #expect(!bar.startsHere && bar.endsHere)
    }

    @Test("what doesn't fit is counted on its day")
    func overflow() {
        let row = self.row((0..<4).map { meal(3, .lunch, nil, position: Double($0)) })
        #expect(row.bars.count == 2)
        #expect(row.hidden == [0, 0, 2, 0, 0, 0, 0])
    }
}

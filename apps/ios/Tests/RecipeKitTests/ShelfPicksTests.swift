import RecipeKit
import XCTest

final class ShelfPicksTests: XCTestCase {
    private struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state
        }
    }

    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    private func recipes(_ count: Int) -> [Recipe] {
        (0..<count).map { Recipe(title: "Dish \($0)", createdAt: start.addingTimeInterval(Double($0) * 86_400)) }
    }

    func testEveryRecipeComesUpOnceBeforeAnyComesBack() {
        let recipes = recipes(12)
        for seed in 0..<20 {
            var picks = ShelfPicks(), random = Seeded(state: UInt64(seed)), dealt: [UUID] = []
            for _ in 0..<12 { dealt.append(picks.next(on: "Picnic", from: recipes, opened: RecentlyOpened(rawValue: ""), current: dealt.last, using: &random)!) }
            XCTAssertEqual(Set(dealt).count, 12)
            XCTAssertNotEqual(picks.next(on: "Picnic", from: recipes, opened: RecentlyOpened(rawValue: ""), current: dealt.last, using: &random), dealt.last)
        }
    }

    func testFavorsWhatWasOpenedLongestAgoThenWhatWasAddedFirst() {
        let recipes = recipes(12)
        var opened = RecentlyOpened(rawValue: "")
        for recipe in recipes.prefix(3) { opened.open(recipe.id, at: start.addingTimeInterval(86_400 * 100)) }
        let expected = Set(recipes[3..<7].map(\.id))
        var found = Set<UUID>()
        for seed in 0..<60 {
            var picks = ShelfPicks(), random = Seeded(state: UInt64(seed))
            found.insert(picks.next(on: "Picnic", from: recipes, opened: opened, using: &random)!)
        }
        XCTAssertEqual(found, expected)
    }

    func testWhatWasOpenedLatelySitsOutWhileThereAreOthers() {
        let recipes = recipes(12), now = start.addingTimeInterval(86_400 * 100)
        var opened = RecentlyOpened(rawValue: "")
        for recipe in recipes.prefix(8) { opened.open(recipe.id, at: now.addingTimeInterval(-86_400)) }
        opened.open(recipes[8].id, at: now.addingTimeInterval(-86_400 * 20))
        var picks = ShelfPicks(), random = Seeded(state: 3), dealt: [UUID] = []
        for _ in 0..<12 { dealt.append(picks.next(on: "Picnic", from: recipes, opened: opened, now: now, current: dealt.last, using: &random)!) }
        XCTAssertEqual(Set(dealt.prefix(4)), Set(recipes[8...].map(\.id)))
        XCTAssertEqual(Set(dealt), Set(recipes[8...].map(\.id)))
        XCTAssertFalse(zip(dealt, dealt.dropFirst()).contains { $0 == $1 })
    }

    func testStillGoesRoundWhenEverythingWasOpenedLately() {
        let recipes = recipes(6), now = start.addingTimeInterval(86_400 * 100)
        var opened = RecentlyOpened(rawValue: "")
        for recipe in recipes { opened.open(recipe.id, at: now.addingTimeInterval(-3_600)) }
        var picks = ShelfPicks(), random = Seeded(state: 5), dealt: [UUID] = []
        for _ in 0..<6 { dealt.append(picks.next(on: "Picnic", from: recipes, opened: opened, now: now, current: dealt.last, using: &random)!) }
        XCTAssertEqual(Set(dealt).count, 6)
    }

    func testABigShelfStaysAwayFromWhatIsOpenedMost() {
        let recipes = recipes(320), now = start.addingTimeInterval(86_400 * 400)
        var opened = RecentlyOpened(rawValue: "")
        for (index, recipe) in recipes.enumerated().reversed() where index.isMultiple(of: 2) { opened.open(recipe.id, at: now.addingTimeInterval(-86_400 * Double(index))) }
        let quietest = Set(recipes.sorted { (opened.dates[$0.id] ?? $0.createdAt) < (opened.dates[$1.id] ?? $1.createdAt) }.prefix(108).map(\.id))
        for seed in 0..<40 {
            var picks = ShelfPicks(), random = Seeded(state: UInt64(seed))
            XCTAssertTrue(quietest.contains(picks.next(on: "Picnic", from: recipes, opened: opened, now: now, using: &random)!))
        }
    }

    func testKeepsGoingWhereItLeftOffForEachShelf() {
        let recipes = recipes(6)
        var picks = ShelfPicks(), random = Seeded(state: 4)
        let first = (0..<3).compactMap { _ in picks.next(on: "Picnic", from: recipes, opened: RecentlyOpened(rawValue: ""), using: &random) }
        _ = picks.next(on: "Potluck", from: recipes, opened: RecentlyOpened(rawValue: ""), using: &random)
        var later = ShelfPicks(rawValue: picks.rawValue)
        XCTAssertEqual(later, picks)
        let rest = (0..<3).compactMap { _ in later.next(on: "picnic", from: recipes, opened: RecentlyOpened(rawValue: ""), using: &random) }
        XCTAssertEqual(Set(first + rest), Set(recipes.map(\.id)))
        XCTAssertEqual(ShelfPicks(rawValue: "nonsense"), ShelfPicks())
    }

    func testRecipesThatLeftOrJoinedTheShelfDoNotHoldItUp() {
        let recipes = recipes(6)
        var picks = ShelfPicks(), random = Seeded(state: 9)
        for _ in 0..<6 { _ = picks.next(on: "Picnic", from: recipes, opened: RecentlyOpened(rawValue: ""), using: &random) }
        let new = Recipe(title: "New Dish")
        XCTAssertEqual(picks.next(on: "Picnic", from: Array(recipes.dropFirst()) + [new], opened: RecentlyOpened(rawValue: ""), using: &random), new.id)
    }

    func testNothingElseToOffer() {
        let only = recipes(1)
        var picks = ShelfPicks(), random = Seeded(state: 1)
        XCTAssertNil(picks.next(on: "Picnic", from: [], opened: RecentlyOpened(rawValue: ""), using: &random))
        XCTAssertNil(picks.next(on: "Picnic", from: only, opened: RecentlyOpened(rawValue: ""), current: only[0].id, using: &random))
    }
}

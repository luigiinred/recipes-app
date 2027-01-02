import XCTest
@testable import RecipeKit

final class RatingAskTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Denver")!
        return calendar
    }()
    private lazy var start = at(2026, 10, 1, 20)

    private func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func day(_ count: Int, hour: Int = 8) -> Date {
        calendar.date(bySettingHour: hour, minute: 0, second: 0, of: calendar.date(byAdding: .day, value: count, to: start)!)!
    }

    private func shows(_ ask: RatingAsk, _ count: Int, saved: Int = 1, busy: Bool = false) -> Bool {
        ask.showsCard(savedRecipes: saved, isBusy: busy, now: day(count), calendar: calendar)
    }

    // MARK: Starting

    func testStartsOnTheThirdDayAfterFirstUse() {
        let ask = RatingAsk(firstUsed: start)
        XCTAssertEqual((0...4).map { shows(ask, $0) }, [false, false, false, true, true])
    }

    func testCountsDaysAcrossAClockChange() {
        for (first, second, third) in [(at(2026, 10, 30, 23), at(2026, 11, 1, 23), at(2026, 11, 2, 0)), (at(2027, 3, 12, 23), at(2027, 3, 14, 23), at(2027, 3, 15, 0))] {
            let ask = RatingAsk(firstUsed: first)
            XCTAssertFalse(ask.showsCard(savedRecipes: 1, isBusy: false, now: second, calendar: calendar))
            XCTAssertTrue(ask.showsCard(savedRecipes: 1, isBusy: false, now: third, calendar: calendar))
        }
    }

    func testNeedsASavedRecipeAndAQuietMoment() {
        let ask = RatingAsk(firstUsed: start)
        XCTAssertFalse(shows(ask, 3, saved: 0))
        XCTAssertFalse(shows(ask, 3, busy: true))
    }

    // MARK: Updating

    func testUpdatingWaitsADayOrACloseOrBoth() {
        func ask(wasHere: Bool, answered: Bool) -> RatingAsk { RatingAsk(startingAt: start, wasHere: wasHere, answeredBanner: answered, calendar: calendar) }
        let new = ask(wasHere: false, answered: false), updating = ask(wasHere: true, answered: false)
        XCTAssertEqual((0...3).map { shows(new, $0) }, [false, false, false, true])
        XCTAssertEqual((0...3).map { shows(updating, $0) }, [false, true, true, true])
        for wasHere in [true, false] {
            let answered = ask(wasHere: wasHere, answered: true)
            XCTAssertFalse(shows(answered, 179))
            XCTAssertTrue(shows(answered, 180))
        }
    }

    // MARK: The card

    func testClosingBringsItBackOnceAfter180Days() {
        var ask = RatingAsk(firstUsed: start)
        ask.seen(now: day(3), calendar: calendar)
        ask.close(now: day(3))
        XCTAssertFalse(shows(ask, 3 + 179))
        XCTAssertTrue(shows(ask, 3 + 180))
        ask.close(now: day(183))
        XCTAssertFalse(shows(ask, 183 + 180))
        XCTAssertFalse(shows(ask, 5000))
    }

    func testLeavesAfterFiveDaysSeenAndCountsAsClosedOnTheLast() {
        var ask = RatingAsk(firstUsed: start)
        for count in [3, 5, 6, 10, 20] {
            XCTAssertTrue(shows(ask, count))
            ask.seen(now: day(count), calendar: calendar)
            ask.seen(now: day(count, hour: 20), calendar: calendar)
        }
        XCTAssertEqual(ask.cardDays.count, 5)
        XCTAssertTrue(shows(ask, 20), "it stays for the rest of its last day")
        XCTAssertFalse(shows(ask, 21))
        XCTAssertFalse(shows(ask, 199))
        XCTAssertTrue(shows(ask, 200))
        ask.seen(now: day(200), calendar: calendar)
        XCTAssertEqual(ask.cardDays.count, 1)
        XCTAssertEqual(ask.cardClosed.count, 1)
        ask.close(now: day(200))
        XCTAssertFalse(shows(ask, 2000))
    }

    func testRatingEndsTheCardForGood() {
        var ask = RatingAsk(firstUsed: start)
        ask.rate(now: day(3))
        XCTAssertFalse(shows(ask, 3))
        XCTAssertFalse(shows(ask, 3000))
    }

    // MARK: Trouble and odd clocks

    func testWaitsADayAfterTrouble() {
        var ask = RatingAsk(firstUsed: start)
        ask.hold(now: day(5), calendar: calendar)
        XCTAssertFalse(shows(ask, 5))
        XCTAssertTrue(shows(ask, 6))
    }

    func testDatesFromTheFutureCountAsNow() {
        var closed = RatingAsk(firstUsed: start)
        closed.close(now: day(900))
        closed.repair(now: day(10), calendar: calendar)
        XCTAssertFalse(shows(closed, 189))
        XCTAssertTrue(shows(closed, 190))

        var held = RatingAsk(firstUsed: start)
        held.hold(now: day(900), calendar: calendar)
        XCTAssertFalse(shows(held, 10))
        held.repair(now: day(10), calendar: calendar)
        XCTAssertTrue(shows(held, 11))

        var early = RatingAsk(firstUsed: day(900))
        XCTAssertFalse(shows(early, 10))
        early.repair(now: day(10), calendar: calendar)
        XCTAssertFalse(shows(early, 12))
        XCTAssertTrue(shows(early, 13))

        var seen = RatingAsk(firstUsed: start)
        for count in 900...904 { seen.seen(now: day(count), calendar: calendar) }
        seen.repair(now: day(10), calendar: calendar)
        XCTAssertEqual(seen.cardDays, [DayKey.string(from: day(10), calendar: calendar)])
    }

    func testFlyingAcrossTimeZonesMovesItByADayAtMost() {
        let ask = RatingAsk(firstUsed: start)
        for zone in ["Pacific/Auckland", "Pacific/Honolulu", "Europe/London"] {
            var there = calendar
            there.timeZone = TimeZone(identifier: zone)!
            XCTAssertFalse(ask.showsCard(savedRecipes: 1, isBusy: false, now: day(1), calendar: there), zone)
            XCTAssertTrue(ask.showsCard(savedRecipes: 1, isBusy: false, now: day(4), calendar: there), zone)
        }
    }

    func testReadsBackWhatItSaved() throws {
        var ask = RatingAsk(startingAt: start, wasHere: true, answeredBanner: true, calendar: calendar)
        ask.seen(now: day(190), calendar: calendar)
        ask.hold(now: day(190), calendar: calendar)
        ask.rate(now: day(191))
        XCTAssertEqual(try JSONDecoder().decode(RatingAsk.self, from: JSONEncoder().encode(ask)), ask)
    }
}

import XCTest
@testable import RecipeKit

final class MealtimesTests: XCTestCase {
    func testDefaults() {
        XCTAssertEqual([Meal.breakfast, .lunch, .snack, .dinner].map { Mealtimes()[$0] }, [480, 720, 900, 1080])
        XCTAssertEqual(Mealtimes().rawValue, "")
    }

    func testKeepsOnlyWhatChanged() {
        var mealtimes = Mealtimes()
        mealtimes[.dinner] = 1170
        mealtimes[.lunch] = 720
        XCTAssertEqual(mealtimes.rawValue, "dinner:1170")
        XCTAssertEqual(Mealtimes(rawValue: mealtimes.rawValue), mealtimes)
        mealtimes[.dinner] = 1080
        XCTAssertEqual(mealtimes, Mealtimes())
    }

    func testIgnoresWhatItCannotRead() {
        XCTAssertEqual(Mealtimes(rawValue: "brunch:600,lunch:-5,dinner:1440,snack:noon,breakfast:540").rawValue, "breakfast:540")
    }
}

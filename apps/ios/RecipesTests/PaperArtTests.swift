import RecipeKit
import XCTest
@testable import Recipes

@MainActor
final class PaperArtTests: XCTestCase {
    private let canvas = CGRect(x: -602, y: -602, width: 1204, height: 1204)

    func testEveryFoodIsDrawnInsideItsCanvas() {
        for food in Food.allCases {
            XCTAssertGreaterThan(food.cutout.sheets.count, 0, food.rawValue)
            XCTAssertTrue(canvas.contains(food.cutout.silhouette.boundingRect), food.rawValue)
        }
    }

    func testPageIconsFitTheSameCircle() {
        for icon in PageIcon.allCases {
            let points = icon.cutout.silhouette.cgPath.boundingBoxOfPath
            XCTAssertTrue(CGRect(x: -400, y: -400, width: 800, height: 800).contains(points), icon.rawValue)
        }
    }

    func testEveryPageHasItsOwnIcon() {
        let pages = HomeSection.allCases.filter(\.isPage)
        XCTAssertEqual(Set(pages.compactMap(\.icon)), Set(PageIcon.allCases))
        XCTAssertEqual(Set(PageIcon.allCases.map(\.paper)).count, PageIcon.allCases.count)
    }
}

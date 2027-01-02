import XCTest
@testable import RecipeKit

final class FoundListTests: XCTestCase {
    private struct Item: Equatable { var name: String; var address: String? }
    private func key(_ item: Item) -> String? { RecipeAddress.key(item.address) }

    func testTheFirstCopyOfAnAddressWinsAndNothingMoves() {
        var list = FoundList<Item>()
        list.append([Item(name: "followed", address: "https://example.com/soup/")], key: key)
        list.append([Item(name: "web", address: "http://www.example.com/soup"), Item(name: "other", address: "https://example.org/soup")], key: key)
        XCTAssertEqual(list.items.map(\.name), ["followed", "other"])
    }

    func testItemsWithoutAnAddressAreAllKept() {
        var list = FoundList<Item>()
        list.append([Item(name: "a", address: nil), Item(name: "b", address: nil)], key: key)
        XCTAssertEqual(list.items.map(\.name), ["a", "b"])
    }

    func testAnswersLandTogetherInOrder() {
        var batch = AnswerBatch<String, Int>(["sites", "web", "video"])
        XCTAssertEqual(batch.answer("video", with: [3]), [])
        XCTAssertEqual(batch.answer("sites", with: [1]), [])
        XCTAssertTrue(batch.isWaiting)
        XCTAssertEqual(batch.answer("web", with: [2]), [1, 2, 3])
        XCTAssertFalse(batch.isWaiting)
    }

    func testAfterTimeIsUpLateAnswersJoinTheEnd() {
        var batch = AnswerBatch<String, Int>(["web", "video"])
        XCTAssertEqual(batch.answer("video", with: [3]), [])
        XCTAssertEqual(batch.release(), [3])
        XCTAssertEqual(batch.answer("web", with: [2]), [2])
        XCTAssertEqual(batch.answer("web", with: [2]), [], "An answer counts once")
    }
}

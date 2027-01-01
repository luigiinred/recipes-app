import XCTest
@testable import RecipeKit

final class RecentlyOpenedTests: XCTestCase {
    private let a = UUID(), b = UUID()
    private let noon = Date(timeIntervalSince1970: 1_793_800_000)

    /// How versions before opening times read and wrote the same string.
    private func oldIDs(_ raw: String) -> [UUID] { raw.split(separator: ",").compactMap { UUID(uuidString: String($0)) } }
    private func oldAdding(_ id: UUID, to raw: String) -> String {
        ([id] + oldIDs(raw).filter { $0 != id }).prefix(10).map(\.uuidString).joined(separator: ",")
    }

    func testReadsAListWithoutTimes() {
        let opened = RecentlyOpened(rawValue: "\(a.uuidString),\(b.uuidString)")
        XCTAssertEqual(opened.ids, [a, b])
        XCTAssertEqual(opened.dates, [:])
        XCTAssertEqual(opened.rawValue, "\(a.uuidString),\(b.uuidString)")
        XCTAssertEqual(RecentlyOpened(rawValue: "").ids, [])
    }

    func testAnOlderVersionReadsTheSameRecipes() {
        var opened = RecentlyOpened(rawValue: b.uuidString)
        opened.open(a, at: noon)
        XCTAssertEqual(oldIDs(opened.rawValue), [a, b])
        XCTAssertEqual(RecentlyOpened(rawValue: opened.rawValue), opened)
        XCTAssertEqual(opened.dates, [a: noon])
        let back = RecentlyOpened(rawValue: oldAdding(b, to: opened.rawValue))
        XCTAssertEqual(back.ids, [b, a])
        XCTAssertEqual(back.dates, [:])
    }

    func testStaysSmall() {
        var opened = RecentlyOpened(rawValue: "")
        for index in 0..<500 { opened.open(UUID(), at: noon.addingTimeInterval(Double(index))) }
        opened.open(a, at: noon)
        opened.open(a, at: noon.addingTimeInterval(60))
        XCTAssertEqual(opened.ids.count, 10)
        XCTAssertEqual(opened.dates.count, 10)
        XCTAssertEqual(opened.ids.first, a)
        XCTAssertEqual(opened.dates[a], noon.addingTimeInterval(60))
        XCTAssertLessThan(opened.rawValue.count, 500)
    }

    func testSkipsWhatItCannotRead() {
        let opened = RecentlyOpened(rawValue: "12,what,\(a.uuidString),-4,\(b.uuidString),x,1793800000,\(a.uuidString),99")
        XCTAssertEqual(opened.ids, [a, b])
        XCTAssertEqual(opened.dates, [b: noon])
    }
}

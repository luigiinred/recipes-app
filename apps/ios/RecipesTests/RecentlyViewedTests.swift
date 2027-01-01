import Foundation
@testable import Recipes
import Testing

struct RecentlyViewedTests {
    @Test func theLatestComesFirstWithoutRepeats() {
        let a = UUID(), b = UUID()
        let raw = [a, b, a].reduce("") { RecentlyViewed.adding($1, to: $0) }
        #expect(RecentlyViewed.ids(raw) == [a, b])
    }

    @Test func keepsOnlyTheLastFew() {
        let ids = (0..<15).map { _ in UUID() }
        let raw = ids.reduce("") { RecentlyViewed.adding($1, to: $0) }
        #expect(RecentlyViewed.ids(raw) == ids.reversed().prefix(RecentlyViewed.limit).map { $0 })
    }
}

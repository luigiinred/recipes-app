import SnapshotTesting
import SwiftUI
import Testing
@testable import Recipes

@MainActor
@Suite("Loading states", .serialized)
struct LoadingSnapshotTests {
    @Test("an online search still running")
    func onlineSearch() {
        assertPageSnapshots(of: ScrollView { OnlineSearchProgress().padding(20) }, coverage: .sheet)
    }

    @Test("an article opening in the reader")
    func article() {
        assertPageSnapshots(of: ArticleSkeleton(), coverage: .sheet)
    }
}

import RecipeKit
import SnapshotTesting
import SwiftUI
import XCTest
@testable import Recipes

@MainActor
final class FeedStreamSnapshotTests: XCTestCase {
    func testStream() {
        assertPageSnapshots(of: DiscoverPage(), coverage: .adaptive)
    }

    func testNoFeeds() {
        assertPageSnapshots(of: DiscoverPage().environmentObject(RecipeLibrary(recipes: [])))
    }

    func testFeedPreview() {
        assertPageSnapshots(of: SitePage(url: SampleData.feeds[0].url, title: "Simply Recipes"))
    }

    func testDrinksCard() {
        SampleData.defaults.set(true, forKey: AppSettings.Key.drinksEnabled)
        defer { SampleData.defaults.removeObject(forKey: AppSettings.Key.drinksEnabled) }
        assertPageSnapshots(of: DiscoverPage(), coverage: .sheet)
    }

    func testDiscoverSettings() {
        assertPageSnapshots(of: RecipeFeedsPage(showsTabToggle: true), coverage: .sheet)
    }

    func testPostAsRecipe() {
        assertPageSnapshots(of: FoundRecipePage(found: FoundRecipe(entry: SampleData.feedEntries[0], feed: SampleData.feeds[0])))
    }

    #if os(iOS)
    func testHomeShelf() {
        assertPageSnapshots(of: RootView(tab: .recipes), inNavigationStack: false, coverage: .adaptive)
    }
    #endif

    func testFindSites() {
        assertPageSnapshots(of: FindSitesPage())
    }

    func testSiteShelf() {
        let posts = Dictionary(uniqueKeysWithValues: PopularFeed.all.map { ($0.url, FeedLoader.State.loaded(SampleData.feedEntries)) })
        assertPageSnapshots(of: SiteShelfPage(kind: .weeknight).environmentObject(FeedLoader(seed: posts)), coverage: .screen)
    }

    func testOneAtATime() {
        SampleData.defaults.set(FeedLayout.swipe.rawValue, forKey: AppSettings.Key.feedLayout)
        defer { SampleData.defaults.removeObject(forKey: AppSettings.Key.feedLayout) }
        assertPageSnapshots(of: DiscoverPage(), coverage: .screen)
    }

    func testRecipeLoading() {
        assertPageSnapshots(of: RecipeDetailSkeleton(), coverage: .sheet)
    }
}

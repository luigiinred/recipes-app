import RecipeKit
import SwiftUI
import Testing
@testable import Recipes

@Suite("Onboarding", .serialized)
@MainActor
struct OnboardingTests {
    @Test("four distinct secure sources, mixing web pages and videos")
    func sources() {
        let all = OnboardingSources.all
        #expect(all.count == 4)
        #expect(Set(all.map(\.id)).count == 4)
        #expect(all.allSatisfy { $0.url.scheme == "https" && $0.url.host != nil })
        for source in all {
            #expect((YouTubeImporter.videoID(from: source.url) != nil) == (source.kind == .video), "\(source.title) is mislabeled")
        }
        #expect(all.contains { $0.kind == .web } && all.contains { $0.kind == .video })
    }

    @Test("an imported recipe matches its source, including a normalized video link")
    func matching() throws {
        let web = try #require(OnboardingSources.all.first { $0.kind == .web })
        let video = try #require(OnboardingSources.all.first { $0.kind == .video })
        #expect(web.matches(Recipe(title: "A", sourceURL: web.url.absoluteString)))
        #expect(video.matches(Recipe(title: "B", sourceURL: video.url.absoluteString + "&t=30s")))
        #expect(!web.matches(Recipe(title: "C", sourceURL: video.url.absoluteString)))
        #expect(!web.matches(Recipe(title: "D")))
    }

    #if os(iOS)
    @Test("showing and hiding a Home section keeps the others as they were")
    func homeSections() {
        UserDefaults.standard.removeObject(forKey: AppSettings.Key.tabOrder)
        // A fresh install starts with Recently Viewed off, an older one with it on.
        var (order, hidden) = HomeSection.showing(.tags, false, order: "", hidden: "")
        #expect(HomeSection.hidden(hidden, order: order).subtracting([.recent]) == [.tags, .discover])
        (order, hidden) = HomeSection.showing(.discover, true, order: order, hidden: hidden)
        #expect(HomeSection.hidden(hidden, order: order).subtracting([.recent]) == [.tags])
        #expect(HomeSection.order(order) == HomeSection.allCases)
    }

    @Test("an older Home order gets the next meal, the page links, then the week, in the old tab order and visibility")
    func homePagesCarryOver() {
        let tabs: [TabItem] = [.home, .groceries, .feeds]
        let order = HomeSection.order("favorites,tags", tabs: tabs)
        #expect(Array(order.prefix(7)) == [.today, .groceriesPage, .discoverPage, .planPage, .recipesPage, .drinksPage, .week])
        let hidden = HomeSection.hidden("", order: "favorites,tags", tabs: tabs)
        #expect(hidden.contains(.planPage) && !hidden.contains(.recipesPage) && !hidden.contains(.groceriesPage))
    }

    @Test("tiles next to each other share a grid")
    func homeBlocks() {
        let blocks = HomeSection.blocks([.planPage, .groceriesPage, .favorites, .drinksPage])
        #expect(blocks.map(\.id) == ["page.plan+page.groceries", "favorites", "page.drinks"])
    }
    #endif

    @Test("showing and hiding a tab")
    func tabs() {
        let hidden = AppSettings.showing(.plan, false, hidden: AppSettings.showing(.feeds, false, hidden: ""))
        #expect(AppSettings.hiddenTabs(hidden) == [.feeds, .plan])
        #expect(AppSettings.hiddenTabs(AppSettings.showing(.feeds, true, hidden: hidden)) == [.plan])
    }

    @Test("arranged tabs carry over the older tab choices and keep a library tab")
    func arrangedTabs() throws {
        let defaults = try #require(UserDefaults(suiteName: "tabs-\(UUID().uuidString)"))
        defaults.set(FirstTab.recipes.rawValue, forKey: AppSettings.Key.firstTab)
        defaults.set("plan", forKey: AppSettings.Key.hiddenTabs)
        defaults.set(true, forKey: AppSettings.Key.settingsInTabBar)
        #expect(AppSettings.tabs("", defaults: defaults) == [.recipes, .feeds, .groceries, .settings])
        #expect(AppSettings.tabs("groceries,home,recipes", defaults: defaults) == [.groceries, .home, .recipes])
        #expect(AppSettings.tabs("feeds,plan", defaults: defaults).first == .recipes)
    }

    private func library(adding indices: [Int]) -> RecipeLibrary {
        RecipeLibrary(recipes: indices.map {
            let source = OnboardingSources.all[$0]
            return Recipe(title: source.title, summary: "Imported from \(source.site).", servings: 4, prepMinutes: 10, cookMinutes: 20,
                          ingredients: ["2 eggs"], steps: ["Cook."], sourceURL: source.url.absoluteString)
        })
    }

    private func snapshot(
        _ step: OnboardingView.Step, library: RecipeLibrary? = nil,
        discover: DiscoverController? = nil, testName: String = #function
    ) {
        let page = OnboardingView(step: step, loadsPreviews: false) {}
            .environmentObject(library ?? self.library(adding: []))
            .environmentObject(discover ?? DiscoverController(previewing: []))
        assertPageSnapshots(of: page, inNavigationStack: false, macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet, testName: testName)
    }

    @Test("welcome")
    func welcome() { snapshot(.welcome) }

    @Test("add: nothing imported yet")
    func addEmpty() { snapshot(.add) }

    @Test("add: a web recipe and a video imported")
    func addSome() { snapshot(.add, library: library(adding: [0, 2])) }
}

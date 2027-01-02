import RecipeKit
import SwiftUI
import Testing
@testable import Recipes

@Suite("App screens", .serialized)
@MainActor
struct AppScreenSnapshotTests {
    #if os(iOS)
    @Test("Recipes tab")
    func recipesTab() {
        assertPageSnapshots(of: RootView(tab: .recipes), inNavigationStack: false, coverage: .adaptive)
    }

    @Test("A tag's page, with its subtags")
    func tagPage() {
        assertPageSnapshots(of: RootView(tab: .recipes, recipesPath: [.tag("Dinner")]), inNavigationStack: false)
    }

    @Test("Every recipe, from View All")
    func allRecipes() {
        assertPageSnapshots(of: RootView(tab: .recipes, recipesPath: [.allRecipes]), inNavigationStack: false)
    }

    @Test("iPad: Recipes home as a grid of collections and categories")
    func iPadRecipesHome() {
        assertPageSnapshots(of: RootView(tab: .recipes), inNavigationStack: false, coverage: .iPad)
    }

    @Test("iPad: a category's recipes as a grid")
    func iPadCategoryGrid() {
        assertPageSnapshots(of: RootView(tab: .recipes, recipesCollection: .category("Dinner")), inNavigationStack: false, coverage: .iPad)
    }

    @Test("iPad: a category holding recipes shows photo cards")
    func iPadRecipeCards() {
        assertPageSnapshots(of: RootView(tab: .recipes, recipesCollection: .category("Dinner/Mains")), inNavigationStack: false, coverage: .iPad)
    }

    @Test("iPad: a recipe opened full screen from its category")
    func iPadRecipeSelected() {
        assertPageSnapshots(
            of: RootView(tab: .recipes, recipeSelection: SampleData.chili.id, recipesCollection: .category("Dinner")),
            inNavigationStack: false, coverage: .iPad
        )
    }

    @Test("iPad: Plan, the month")
    func iPadPlan() {
        SampleData.defaults.set(true, forKey: "comingUpShowsMonth")
        defer { SampleData.defaults.removeObject(forKey: "comingUpShowsMonth") }
        assertPageSnapshots(of: RootView(tab: .plan), inNavigationStack: false, coverage: .iPad)
    }

    @Test("iPad: Plan, the coming days beside Up Next")
    func iPadPlanWeek() {
        assertPageSnapshots(of: RootView(tab: .plan), inNavigationStack: false, coverage: .iPad)
    }

    @Test("Home, searched from its header")
    func homeSearch() {
        assertPageSnapshots(of: RootView(tab: .recipes, searchQuery: "tomato"), inNavigationStack: false)
    }

    @Test("Plan tab: the coming days")
    func planWeek() {
        assertPageSnapshots(of: PlanPage(open: { _ in }), coverage: .adaptive)
    }

    @Test("Plan tab: nothing planned")
    func planEmptyWeek() {
        assertPageSnapshots(of: RootView(recipesPath: [.plan]).environmentObject(RecipeLibrary(recipes: SampleData.recipes)), inNavigationStack: false)
    }

    @Test("Plan creator: recommended recipes")
    func planCreator() {
        assertPageSnapshots(of: PlanCreatorSheet(weekStart: SampleData.now), inNavigationStack: false, coverage: .sheet)
    }

    @Test("Smart plan sheet")
    func planSmart() {
        assertPageSnapshots(of: SmartPlanSheet(weekStart: SampleData.now), inNavigationStack: false, coverage: .sheet)
    }

    @Test("Groceries tab")
    func groceriesTab() {
        assertPageSnapshots(of: RootView(tab: .groceries), inNavigationStack: false)
    }
    #else
    @Test("Recipes: all, with a recipe open")
    func recipes() {
        assertPageSnapshots(of: RootView(section: .recipes, selection: SampleData.shakshuka.id), inNavigationStack: false)
    }

    @Test("Plan: Up Next with a recipe open")
    func planQueue() {
        assertPageSnapshots(of: RootView(section: .plan, selection: SampleData.chili.id), inNavigationStack: false)
    }

    @Test("Plan: the coming days")
    func planWeek() {
        assertPageSnapshots(of: RootView(section: .plan), inNavigationStack: false)
    }

    @Test("Groceries")
    func groceries() {
        assertPageSnapshots(of: RootView(section: .groceries), inNavigationStack: false)
    }

    #endif
}

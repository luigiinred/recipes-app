import Foundation
import RecipeKit
import Testing
@testable import Recipes

struct ScreenshotLibraryTests {
    private let wednesday = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 4, hour: 12))!

    @Test func everyRecipeHasAPhotoAndSteps() throws {
        let set = try ScreenshotLibrary(now: wednesday)
        for recipe in set.recipes where !recipe.isIdea {
            #expect(set.images[recipe.id] != nil, "\(recipe.title) has no photo")
            #expect(!recipe.steps.isEmpty && !recipe.ingredients.isEmpty, "\(recipe.title) is incomplete")
        }
    }

    @Test func everyStepPhotoIsBundled() throws {
        let set = try ScreenshotLibrary(now: wednesday)
        let used = set.recipes.flatMap(\.stepImages).compactMap { $0 }
        #expect(!used.isEmpty && Set(used) == Set(set.stepImages.keys))
    }

    @Test func plansTheCurrentWeekFromSavedRecipes() throws {
        let set = try ScreenshotLibrary(now: wednesday)
        #expect(Set(set.plan.map(\.day)) == Set((1...7).map { "2026-11-0\($0)" }))
        #expect(set.plan.allSatisfy { $0.recipeID != nil })
    }

    @Test func addingItAgainReplacesIt() throws {
        let first = try ScreenshotLibrary(now: wednesday), second = try ScreenshotLibrary(now: wednesday.addingTimeInterval(86_400))
        #expect(first.recipes.map(\.id) == second.recipes.map(\.id))
        #expect(first.plan.map(\.id) == second.plan.map(\.id))
        #expect(first.groceries.map(\.id) == second.groceries.map(\.id))
        #expect(Set(first.recipes.map(\.id)).count == first.recipes.count)
    }
}

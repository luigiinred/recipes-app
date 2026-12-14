import RecipeKit
import SwiftUI
import Testing
@testable import Recipes

@Suite("Drinks", .serialized)
@MainActor
struct DrinksSnapshotTests {
    private static let daiquiri = #"""
    {"drinks":[{"idDrink":"11006","strDrink":"Daiquiri","strAlcoholic":"Alcoholic","strGlass":"Cocktail glass","strInstructions":"Pour all ingredients into shaker with ice cubes. Shake well. Strain in chilled cocktail glass.","strIngredient1":"Light rum","strIngredient2":"Lime","strIngredient3":"Powdered sugar","strMeasure1":"1 1/2 oz ","strMeasure2":"Juice of 1/2 "}]}
    """#

    private static func db(_ body: String) -> CocktailDB {
        CocktailDB { _ in Data(body.utf8) }
    }

    private static func summary(_ id: Int, _ name: String, _ ingredients: [String]) -> CocktailSummary {
        CocktailSummary(id: "\(id)", name: name, ingredients: ingredients)
    }

    private static let rum = [
        summary(1, "Daiquiri", ["Light rum", "Lime", "Powdered sugar"]),
        summary(2, "3-Mile Long Island Iced Tea", ["Light rum", "Vodka", "Gin", "Tequila", "Triple sec", "Lime juice"]),
        summary(3, "Cuba Libre", ["Light rum", "Lime", "Coca-Cola"]),
        summary(4, "Piña Colada", ["Light rum", "Coconut milk", "Pineapple"]),
        summary(5, "Hurricane", ["Light rum", "Dark rum", "Lime juice"]),
        summary(6, "Mai Tai", ["Light rum", "Orgeat syrup", "Lime juice"]),
    ]

    private static let shelves = [
        DrinkShelf(choice: CocktailBrowseChoice.spirits[0], drinks: rum),
        DrinkShelf(choice: CocktailBrowseChoice.spirits[1], drinks: [
            summary(10, "Moscow Mule", ["Vodka", "Lime juice", "Ginger beer"]),
            summary(11, "Cosmopolitan", ["Vodka", "Triple sec", "Cranberry juice", "Lime juice"]),
            summary(12, "Black Russian", ["Vodka", "Coffee liqueur"]),
        ]),
        DrinkShelf(choice: CocktailBrowseChoice.spirits[2], drinks: [summary(20, "Gin Fizz", ["Gin", "Lemon", "Sugar"])]),
    ]

    private static func shelvesPage(_ state: DrinksController.Shelves, spirits: [CocktailBrowseChoice] = []) -> some View {
        DrinksView(controller: DrinksController(shelves: state), spirits: spirits)
    }

    private static func results(_ state: DrinksController.State, spirits: [CocktailBrowseChoice] = [], ingredients: [CocktailBrowseChoice]) -> some View {
        DrinksView(controller: DrinksController(seed: state), spirits: spirits, ingredients: ingredients)
    }

    private static let lime = CocktailBrowseChoice.pantry[0]

    @Test("shelves by spirit")
    func shelvesBySpirit() {
        assertPageSnapshots(of: Self.shelvesPage(.loaded(Self.shelves)))
    }

    @Test("two spirits picked")
    func pickedSpirits() {
        assertPageSnapshots(of: Self.shelvesPage(.loaded(Self.shelves), spirits: [CocktailBrowseChoice.spirits[0], CocktailBrowseChoice.spirits[2]]), coverage: .sheet)
    }

    private static func library(favoriting names: [String]) -> RecipeLibrary {
        let recipes = names.enumerated().map { index, name in
            Recipe(title: name, ingredients: ["Light rum", "Lime", "Mint"], sourceURL: "https://www.thecocktaildb.com/drink/\(index + 1)", isFavorite: true)
        }
        return RecipeLibrary(recipes: recipes, mealPlan: [], groceries: [], feeds: [], images: [:], stepImages: [:], remindersStatus: .synced(SampleData.now))
    }

    @Test("favorite drinks on Home")
    func homeShelf() {
        assertPageSnapshots(of: HomeDrinksShelf(margin: 16).environmentObject(Self.library(favoriting: ["Daiquiri", "Cuba Libre"])), coverage: .sheet)
    }

    @Test("favorites above the spirit shelves")
    func favoritesShelf() {
        assertPageSnapshots(of: Self.shelvesPage(.loaded(Self.shelves)).environmentObject(Self.library(favoriting: ["Daiquiri", "Cuba Libre"])), coverage: .sheet)
    }

    @Test("shelves loading")
    func loading() {
        assertPageSnapshots(of: Self.shelvesPage(.loading), coverage: .sheet)
    }

    @Test("shelves couldn't reach the service")
    func failed() {
        assertPageSnapshots(of: Self.shelvesPage(.failed("Couldn't reach TheCocktailDB.")), coverage: .sheet)
    }

    @Test("ingredient search with two ingredients")
    func ingredientSearch() {
        let found = Array(Self.rum.prefix(3))
        assertPageSnapshots(of: Self.results(.loaded(found), ingredients: [CocktailBrowseChoice.pantry[0], CocktailBrowseChoice.pantry[7]]))
    }

    @Test("ingredient search with a spirit")
    func ingredientAndSpirit() {
        assertPageSnapshots(of: Self.results(.loaded([Self.rum[0]]), spirits: [CocktailBrowseChoice.spirits[0]], ingredients: [Self.lime]), coverage: .sheet)
    }

    @Test("ingredient search loading")
    func resultsLoading() {
        assertPageSnapshots(of: Self.results(.loading, ingredients: [Self.lime]), coverage: .sheet)
    }

    @Test("no drink has every ingredient")
    func empty() {
        assertPageSnapshots(of: Self.results(.loaded([]), ingredients: [Self.lime, CocktailBrowseChoice.pantry[9]]), coverage: .sheet)
    }

    private static func page(_ json: String, id: String) async throws -> DrinkPage {
        let drink = try #require(try await db(json).lookup(id))
        return DrinkPage(drinks: DrinksController(seed: .loaded([]), details: [drink]), id: id)
    }

    @Test("a drink, ready to add")
    func detail() async throws {
        assertPageSnapshots(of: try await Self.page(Self.daiquiri, id: "11006"), coverage: .sheet)
    }

    @Test("a drink with no photo, measures or instructions")
    func sparseDetail() async throws {
        let sparse = #"{"drinks":[{"idDrink":"7","strDrink":"Mystery","strAlcoholic":"Non alcoholic","strIngredient1":"Ice","strIngredient2":"Soda"}]}"#
        assertPageSnapshots(of: try await Self.page(sparse, id: "7"), coverage: .sheet)
    }

    @Test("a drink that has left the service")
    func missingDetail() {
        let page = DrinkPage(drinks: DrinksController(seed: .loaded([])), id: "404", failure: "This drink isn't on TheCocktailDB anymore.")
        assertPageSnapshots(of: page, coverage: .sheet)
    }

    @Test("a drink when the service is unreachable")
    func unreachableDetail() {
        let page = DrinkPage(drinks: DrinksController(seed: .loaded([])), id: "1", failure: "Couldn't reach TheCocktailDB.")
        assertPageSnapshots(of: page, coverage: .sheet)
    }
}

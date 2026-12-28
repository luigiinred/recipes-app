import XCTest
@testable import RecipeKit

final class CocktailDBTests: XCTestCase {
    private let daiquiri = #"""
    {"drinks":[{"idDrink":"11006","strDrink":"Daiquiri","strCategory":"Ordinary Drink","strAlcoholic":"Alcoholic","strGlass":"Cocktail glass","strInstructions":"Pour all ingredients into shaker with ice cubes. Shake well. Strain in chilled cocktail glass.","strDrinkThumb":"https://www.thecocktaildb.com/images/media/drink/mrz9091589574515.jpg","strIngredient1":"Light rum","strIngredient2":"Lime","strIngredient3":"Powdered sugar","strIngredient4":null,"strMeasure1":"1 1/2 oz ","strMeasure2":"Juice of 1/2 ","strMeasure3":null,"strMeasure4":null}]}
    """#

    private func db(_ responses: [String: String]) -> CocktailDB {
        CocktailDB { url in
            guard let body = responses.first(where: { url.absoluteString.contains($0.key) })?.value else { throw URLError(.notConnectedToInternet) }
            return Data(body.utf8)
        }
    }

    func testDrinkBecomesRecipe() async throws {
        let found = try await db(["lookup.php?i=11006": daiquiri]).lookup("11006")
        let drink = try XCTUnwrap(found)
        let recipe = drink.recipe
        XCTAssertEqual(recipe.title, "Daiquiri")
        XCTAssertEqual(recipe.ingredients, ["1 1/2 oz Light rum", "Juice of 1/2 Lime", "Powdered sugar"])
        XCTAssertEqual(recipe.steps.count, 3)
        XCTAssertEqual(recipe.tags, ["Cocktails"])
        XCTAssertEqual(recipe.servings, 1)
        XCTAssertEqual(recipe.sourceURL, "https://www.thecocktaildb.com/drink/11006")
        XCTAssertEqual(recipe.imageURL, "https://www.thecocktaildb.com/images/media/drink/mrz9091589574515.jpg")
        XCTAssertEqual(recipe.summary, "Served in a cocktail glass.")
    }

    func testNoMatchesAreEmptyNotErrors() async throws {
        for body in [#"{"drinks":null}"#, #"{"drinks":"None Found"}"#, #"{"drinks":[]}"#] {
            let found = try await db(["search.php": body]).search("zzz")
            XCTAssertEqual(found, [])
        }
    }

    func testNonAlcoholicAndMissingDetails() async throws {
        let body = #"{"drinks":[{"idDrink":"1","strDrink":"Virgin","strAlcoholic":"Non alcoholic","strInstructions":null,"strIngredient1":"Ice"}]}"#
        let found = try await db(["random.php": body]).random()
        let drink = try XCTUnwrap(found)
        XCTAssertFalse(drink.isAlcoholic)
        XCTAssertNil(drink.imageURL)
        XCTAssertEqual(drink.recipe.ingredients, ["Ice"])
        XCTAssertEqual(drink.recipe.steps, [])
        XCTAssertEqual(drink.recipe.summary, "Non-alcoholic.")
    }

    func testBrowseMergesIngredientsWithoutRepeats() async throws {
        let light = #"{"drinks":[{"idDrink":"2","strDrink":"Mojito","strDrinkThumb":"https://x/2.jpg"},{"idDrink":"1","strDrink":"Daiquiri","strDrinkThumb":"https://x/1.jpg"}]}"#
        let dark = #"{"drinks":[{"idDrink":"1","strDrink":"Daiquiri","strDrinkThumb":"https://x/1.jpg"}]}"#
        let found = try await db(["i=Light%20rum": light, "i=Dark%20rum": dark, "i=Spiced%20rum": #"{"drinks":"None Found"}"#])
            .browse(CocktailBrowseChoice.spirits[0])
        XCTAssertEqual(found.map(\.name), ["Daiquiri", "Mojito"])
    }

    func testBrowseFailsOnlyWhenEveryIngredientFails() async throws {
        let partial = db(["i=Light%20rum": #"{"drinks":[{"idDrink":"1","strDrink":"Daiquiri"}]}"#])
        let found = try await partial.browse(CocktailBrowseChoice.spirits[0])
        XCTAssertEqual(found.count, 1)
        do {
            _ = try await db([:]).browse(CocktailBrowseChoice.spirits[0])
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? CocktailDB.Failure, .unreachable)
        }
    }

    func testGarbageIsUnreadable() async {
        do {
            _ = try await db(["search.php": "<html>"]).search("x")
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? CocktailDB.Failure, .unreadable)
        }
    }

    func testSavedCopyAnswersWithoutTheNetwork() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("cocktails-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let two = #"{"drinks":[{"idDrink":"1","strDrink":"Daiquiri","strIngredient1":"Light rum","strIngredient2":"Lime"},{"idDrink":"2","strDrink":"Mojito","strIngredient1":"Light rum","strIngredient2":"Mint"}]}"#
        try Data(two.utf8).write(to: file)
        let saved = try XCTUnwrap(CocktailDB.saved(at: file))

        let byName = try await saved.search("mojo")
        XCTAssertEqual(byName.count, 0)
        let found = try await saved.search("moji")
        XCTAssertEqual(found.map(\.name), ["Mojito"])
        let looked = try await saved.lookup("1")
        XCTAssertEqual(looked?.ingredients.map(\.name), ["Light rum", "Lime"])
        let lime = try await saved.browse(CocktailBrowseChoice(title: "Lime", ingredients: ["lime"]))
        XCTAssertEqual(lime.map(\.name), ["Daiquiri"])
        let rum = try await saved.browse(CocktailBrowseChoice.spirits[0])
        XCTAssertEqual(rum.map(\.name), ["Daiquiri", "Mojito"])
        XCTAssertEqual(rum.first?.ingredients, ["Light rum", "Lime"])
        let both = try await saved.browse(all: [CocktailBrowseChoice.spirits[0], CocktailBrowseChoice(title: "Lime", ingredients: ["lime"])])
        XCTAssertEqual(both.map(\.name), ["Daiquiri"])
        let none = try await saved.browse(all: [])
        XCTAssertEqual(none.count, 0)
        let random = try await saved.random()
        XCTAssertNotNil(random)
        XCTAssertNil(CocktailDB.saved(at: file.appendingPathExtension("missing")))
        let anyRum = try await saved.drinks(matching: "rum")
        XCTAssertEqual(anyRum.map(\.name), ["Daiquiri", "Mojito"])
        let mint = try await saved.drinks(matching: "MINT")
        XCTAssertEqual(mint.map(\.name), ["Mojito"])
        let blank = try await saved.drinks(matching: "  ")
        XCTAssertEqual(blank.count, 0)
    }

    func testMatchingIncludesIngredientMatches() async throws {
        let found = try await db([
            "search.php": #"{"drinks":null}"#,
            "filter.php": #"{"drinks":[{"idDrink":"7","strDrink":"Gimlet"}]}"#,
        ]).drinks(matching: "gin")
        XCTAssertEqual(found.map(\.name), ["Gimlet"])
    }
}

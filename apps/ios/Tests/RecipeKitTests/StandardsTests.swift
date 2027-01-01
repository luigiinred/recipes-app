import XCTest
@testable import RecipeKit

final class StandardsTests: XCTestCase {
    func testIngredientParsingAndStandardForm() {
        let cases: [(String, String, IngredientUnit?, String, String)] = [
            ("2 Tablespoons butter", "2", .tablespoon, "butter", "2 tbsp butter"),
            ("1 tablespoon olive oil", "1", .tablespoon, "olive oil", "1 tbsp olive oil"),
            ("500g black beans, dried", "500", .gram, "black beans, dried", "500 g black beans, dried"),
            ("1½ cup milk", "1 1/2", .cup, "milk", "1 1/2 cups milk"),
            ("½ cups flour", "1/2", .cup, "flour", "1/2 cup flour"),
            ("2 cloves of garlic, minced", "2", .clove, "garlic, minced", "2 cloves garlic, minced"),
            ("4 bell peppers", "4", nil, "bell peppers", "4 bell peppers"),
            ("2-3 lbs. chicken thighs", "2-3", .pound, "chicken thighs", "2-3 lb chicken thighs"),
            ("8 fl oz water", "8", .fluidOunce, "water", "8 fl oz water"),
            ("Salt to taste", "", nil, "Salt to taste", "Salt to taste"),
            ("2 cups", "", nil, "2 cups", "2 cups"),
            ("1 to 2 oz cheese", "1-2", .ounce, "cheese", "1-2 oz cheese"),
            ("1 - 2 oz cheese", "1-2", .ounce, "cheese", "1-2 oz cheese"),
            ("1–2 tablespoons honey", "1-2", .tablespoon, "honey", "1-2 tbsp honey"),
            ("1 1/2 to 2 cups stock", "1 1/2-2", .cup, "stock", "1 1/2-2 cups stock"),
            ("½-1 tsp salt", "1/2-1", .teaspoon, "salt", "1/2-1 tsp salt"),
            ("2 or 3 eggs", "2-3", nil, "eggs", "2-3 eggs"),
            ("1 (18.25 ounce) package devil's food cake mix", "1", .package, "(18.25 ounce) devil's food cake mix", "1 package (18.25 ounce) devil's food cake mix"),
            ("2 (14 oz) cans diced tomatoes", "2", .can, "(14 oz) diced tomatoes", "2 cans (14 oz) diced tomatoes"),
            ("1 (8-ounce) can tomato sauce", "1", .can, "(8-ounce) tomato sauce", "1 can (8-ounce) tomato sauce"),
            ("1 (28 ounce) tomatoes", "1", nil, "(28 ounce) tomatoes", "1 (28 ounce) tomatoes"),
        ]
        for (input, quantity, unit, item, text) in cases {
            let ingredient = Ingredient(parsing: input)
            XCTAssertEqual(ingredient.quantity, quantity, input)
            XCTAssertEqual(ingredient.unit, unit, input)
            XCTAssertEqual(ingredient.item, item, input)
            XCTAssertEqual(ingredient.text, text, input)
            XCTAssertEqual(Ingredient(parsing: ingredient.text).text, text, "idempotent: \(input)")
        }
    }

    func testQuantitiesHaveOneWrittenForm() {
        let cases: [(String, String)] = [
            ("0.5 cup milk", "1/2 cup milk"),
            ("1.5 cups flour", "1 1/2 cups flour"),
            (".25 tsp salt", "1/4 tsp salt"),
            ("0.33 cup oil", "1/3 cup oil"),
            ("0.2 tsp salt", "0.2 tsp salt"),
            ("0.5-1 tsp chili", "1/2-1 tsp chili"),
            ("1/2 l stock", "0.5 l stock"),
            ("1 1/2 kg potatoes", "1.5 kg potatoes"),
            ("0.75 kg beef", "0.75 kg beef"),
            ("2.5 eggs", "2 1/2 eggs"),
        ]
        for (input, expected) in cases {
            XCTAssertEqual(Ingredient(parsing: input).text, expected, input)
            XCTAssertEqual(Ingredient(parsing: expected).text, expected, "idempotent: \(input)")
        }
    }

    func testDisplayAmountsUseFractionGlyphsAndEnDashes() {
        let cases: [(String, String, String)] = [
            ("1 1/2 cups flour", "1½", "1½ cups"),
            ("3/4 cup sugar", "¾", "¾ cup"),
            ("0.5 cup milk", "½", "½ cup"),
            ("2-3 tbsp milk", "2–3", "2–3 tbsp"),
            ("1 1/2 to 2 1/2 tsp vanilla", "1½–2½", "1½–2½ tsp"),
            ("225 g butter", "225", "225 g"),
            ("1/2 l stock", "0.5", "0.5 l"),
            ("5/16 cup oil", "5/16", "5/16 cup"),
            ("1,000-1,200 ml water", "1,000–1,200", "1,000–1,200 ml"),
            ("12 eggs", "12", "12"),
            ("Salt to taste", "", ""),
        ]
        for (input, quantity, amount) in cases {
            let ingredient = Ingredient(parsing: input)
            XCTAssertEqual(ingredient.displayQuantity, quantity, input)
            XCTAssertEqual(ingredient.displayAmount, amount, input)
            XCTAssertEqual(Ingredient(parsing: amount + " item").text, Ingredient(parsing: ingredient.amount + " item").text, "reads back: \(input)")
        }
    }

    func testUnitSearch() {
        XCTAssertEqual(IngredientUnit.matching("tabl").first, .tablespoon)
        XCTAssertEqual(IngredientUnit.matching("gr").first, .gram)
        XCTAssertEqual(IngredientUnit.matching("").first, .cup)
        XCTAssertTrue(IngredientUnit.matching("knob").isEmpty)
        XCTAssertEqual(IngredientUnit(alias: "fl oz"), .fluidOunce)
        XCTAssertEqual(Ingredient(parsing: "3 pieces chicken").unit, .piece)
    }

    func testScalingIngredients() {
        let cases: [(String, Double, String)] = [
            ("1 1/2 cups flour", 2, "3 cups flour"),
            ("1 cup sugar", 0.5, "1/2 cup sugar"),
            ("1/3 cup oil", 3, "1 cup oil"),
            ("1-2 oz cheese", 2, "2-4 oz cheese"),
            ("1 to 1 1/2 cups milk", 2, "2-3 cups milk"),
            ("4 eggs", 1.5, "6 eggs"),
            ("1 (18.25 ounce) package cake mix", 2, "2 packages (18.25 ounce) cake mix"),
            ("2 cloves garlic, minced", 2, "4 cloves garlic, minced"),
            ("Salt to taste", 3, "Salt to taste"),
            ("1 cup flour", 1, "1 cup flour"),
            ("1 tsp salt", 0.25, "1/4 tsp salt"),
            ("1 egg", 1.0 / 3, "1/3 egg"),
            ("1/8 tsp salt", 1.5, "0.2 tsp salt"),
        ]
        for (input, factor, expected) in cases {
            XCTAssertEqual(Ingredient(parsing: input).scaled(by: factor).text, expected, "\(input) x \(factor)")
        }
    }

    func testScalingARecipeScalesServings() {
        let recipe = Recipe(title: "Soup", servings: 4, ingredients: ["2 cups broth", "salt"], steps: ["Simmer."])
        let doubled = recipe.scaled(by: 2)
        XCTAssertEqual(doubled.ingredients, ["4 cups broth", "salt"])
        XCTAssertEqual(doubled.servings, 8)
        XCTAssertEqual(recipe.scaled(by: 1), recipe)
    }

    func testIngredientPartsForDisplay() {
        let garlic = Ingredient(parsing: "3 Cloves garlic, minced")
        XCTAssertEqual(garlic.amount, "3 cloves")
        XCTAssertEqual(garlic.name, "garlic")
        XCTAssertEqual(garlic.preparation, "minced")
        let beans = Ingredient(parsing: "500g black beans, dried")
        XCTAssertEqual(beans.amount, "500 g")
        XCTAssertEqual(beans.name, "black beans")
        XCTAssertEqual(beans.preparation, "dried")
        let salt = Ingredient(parsing: "Salt to taste")
        XCTAssertEqual(salt.amount, "")
        XCTAssertEqual(salt.name, "Salt to taste")
        XCTAssertEqual(salt.preparation, "")
    }

    func testUnitWithoutQuantityReadsAsOne() {
        XCTAssertEqual(Ingredient(quantity: "", unit: .pinch, item: "salt").text, "1 pinch salt")
    }

    func testStepCleanup() {
        XCTAssertEqual(RecipeStandards.standardStep("  Step 2:  whisk   the eggs "), "Whisk the eggs.")
        XCTAssertEqual(RecipeStandards.standardStep("3) Bake for 20 minutes!"), "Bake for 20 minutes!")
        XCTAssertEqual(RecipeStandards.standardStep("• simmer"), "Simmer.")
        XCTAssertEqual(RecipeStandards.standardStep("   "), "")
    }

    func testStandardizedIsIdempotentAndKeepsTimestampsAligned() {
        let recipe = Recipe(
            title: "  Soup  ", ingredients: ["2 Tablespoons butter", "", "1 onion"], steps: ["1. chop", "", "simmer"],
            stepTimestamps: [5, 10, 15], tags: ["Vegetarian", "Dinner/Soup", "vegetarian"]
        )
        let once = recipe.standardized()
        XCTAssertEqual(once.title, "Soup")
        XCTAssertEqual(once.ingredients, ["2 tbsp butter", "1 onion"])
        XCTAssertEqual(once.steps, ["Chop.", "Simmer."])
        XCTAssertEqual(once.stepTimestamps, [5, 15])
        XCTAssertEqual(once.tags, ["Vegetarian", "Dinner/Soup"])
        XCTAssertEqual(once.standardized(), once)
    }

    func testExistingTagsThatFitARecipe() {
        let library = ["Fish", "Dinner/Soup", "Vegan", "Vegetarian", "Breakfast", "Dessert", "Lemon", "Weeknight", "Beef"]

        let salmon = Recipe(title: "Lemon Garlic Salmon", ingredients: ["2 salmon fillets", "1 lemon", "3 cloves garlic", "2 tbsp butter"])
        XCTAssertEqual(RecipeTags.matching(library, for: salmon), ["Fish", "Lemon"])

        let curry = Recipe(title: "Chickpea Curry", ingredients: ["2 cans chickpeas", "1 can coconut milk", "200 g spinach"])
        XCTAssertEqual(RecipeTags.matching(library, for: curry), ["Vegan", "Vegetarian"])

        let chicken = Recipe(title: "Chicken Noodle Soup", ingredients: ["1 chicken", "200 g noodles", "1 l chicken stock"])
        XCTAssertEqual(RecipeTags.matching(library, for: chicken), ["Dinner/Soup"])

        let pancakes = Recipe(title: "Lemon Ricotta Pancakes", ingredients: ["1 cup ricotta", "3 eggs", "1/2 cup flour", "1 lemon"])
        XCTAssertEqual(RecipeTags.matching(library, for: pancakes), ["Vegetarian", "Breakfast", "Lemon"])
    }

    func testMatchingNeverInventsATag() {
        let salmon = Recipe(title: "Salmon", ingredients: ["1 lb salmon", "salt"])
        XCTAssertEqual(RecipeTags.matching([], for: salmon), [])
        XCTAssertEqual(RecipeTags.matching(["Weeknight", "Grill"], for: salmon), [])
    }

    func testMatchingSkipsTagsAlreadyThereOrInsideTheirCategory() {
        let soup = Recipe(title: "Tomato Soup", ingredients: ["4 tomatoes", "2 cups broth"], tags: ["Dinner/Soup"])
        XCTAssertEqual(RecipeTags.matching(["Dinner/Soup", "Dinner"], for: soup), [])
    }

    func testImportedTitlesLoseTheSiteName() {
        XCTAssertEqual(RecipeStandards.importedTitle("Amazing White Chocolate Chip Cookies | Preppy Kitchen"), "Amazing White Chocolate Chip Cookies")
        XCTAssertEqual(RecipeStandards.importedTitle("The Best Chewy Chocolate Chip Cookies Recipe by Tasty"), "The Best Chewy Chocolate Chip Cookies")
        XCTAssertEqual(RecipeStandards.importedTitle("Gordon Ramsay Demonstrates Eggs | Season 8 Ep. 5 | MASTERCHEF"), "Gordon Ramsay Demonstrates Eggs")
        XCTAssertEqual(RecipeStandards.importedTitle("Mac and Cheese"), "Mac and Cheese")
    }

    func testSaveStandardizesIngredients() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let saved = try RecipeStore(directory: directory).save(Recipe(title: "Toast", ingredients: ["2 SLICES sourdough bread"], steps: ["toast it"], tags: ["breakfast"]))
        XCTAssertEqual(saved.ingredients, ["2 slices sourdough bread"])
        XCTAssertEqual(saved.steps, ["Toast it."])
        XCTAssertEqual(saved.tags, ["breakfast"])
    }
}

final class StepImageTests: XCTestCase {
    private var root: URL!

    override func setUp() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
    }

    func testImportSavesStepImagesAndDeleteRemovesThem() throws {
        let library = Library(root: root)
        let photo = Data([0xFF, 0xD8, 0xFF, 0xD9])
        let result = ImportResult(
            recipe: Recipe(title: "Bread", steps: ["Mix", "Rest", "Bake"]),
            stepImageData: [photo, nil, photo]
        )
        let saved = try library.add(result)
        XCTAssertEqual(saved.steps, ["Mix.", "Rest.", "Bake."])
        XCTAssertEqual(saved.stepImages.count, 3)
        XCTAssertNil(saved.stepImages[1])
        let first = try XCTUnwrap(saved.stepImage(forStep: 0))
        XCTAssertEqual(library.stepImages.data(for: first), photo)

        let export = try library.export()
        XCTAssertEqual(export.stepImages.count, 2)
        let decoded = try RecipeCoding.makeDecoder().decode(LibraryExport.self, from: try export.jsonData())
        XCTAssertEqual(decoded.stepImages[first.uuidString.lowercased()], photo)

        try library.deleteRecipe(saved)
        XCTAssertNil(library.stepImages.data(for: first))
    }

    func testDeletingARecipeClearsItFromTheCalendar() throws {
        let library = Library(root: root)
        let saved = try library.recipes.save(Recipe(title: "Chili", wantToCook: true))
        let other = try library.recipes.save(Recipe(title: "Soup"))
        try library.mealPlan.save(MealPlanEntry(recipeID: saved.id, title: "Chili", day: "2026-10-21", meal: .dinner))
        try library.mealPlan.save(MealPlanEntry(recipeID: other.id, title: "Soup", day: "2026-10-22", meal: .dinner))
        try library.mealPlan.save(MealPlanEntry(title: "Takeout", day: "2026-10-23", meal: .dinner))

        try library.deleteRecipe(saved)

        XCTAssertEqual(try library.mealPlan.list().map(\.title).sorted(), ["Soup", "Takeout"])
        XCTAssertEqual(try library.recipes.list().map(\.title), ["Soup"])
    }

    func testDroppingAnEmptyStepKeepsImagesAligned() {
        let a = UUID(), c = UUID()
        let recipe = Recipe(title: "R", steps: ["One", " ", "Three"], stepImages: [a, UUID(), c]).standardized()
        XCTAssertEqual(recipe.steps, ["One.", "Three."])
        XCTAssertEqual(recipe.stepImages, [a, c])
    }

    func testOldRecipeFilesDecodeWithoutStepImages() throws {
        let json = #"{"title":"Old","steps":["Stir."]}"#
        let recipe = try RecipeCoding.makeDecoder().decode(Recipe.self, from: Data(json.utf8))
        XCTAssertTrue(recipe.stepImages.isEmpty)
        XCTAssertNil(recipe.stepImage(forStep: 0))
    }

    func testWebPageStepImagesFollowTheSteps() {
        let html = """
        <script type="application/ld+json">{"@type":"Recipe","name":"Bread","recipeInstructions":[
        {"@type":"HowToStep","text":"Mix.","image":"https://example.com/1.jpg"},
        {"@type":"HowToStep","text":"Bake."}]}</script>
        """
        XCTAssertEqual(RecipeImporter.stepImageURLs(fromHTML: html), ["https://example.com/1.jpg", nil])
        XCTAssertEqual(RecipeImporter.stepImageURLs(fromHTML: "<html></html>"), [])
    }
}

final class RatingAndQueueTests: XCTestCase {
    func testTopRatedAndQueueCollections() {
        let early = Date(timeIntervalSince1970: 1_000), late = Date(timeIntervalSince1970: 2_000)
        let a = Recipe(title: "A", rating: 5)
        let b = Recipe(title: "B", rating: 4)
        let c = Recipe(title: "C", rating: 3)
        let q1 = Recipe(title: "Q1", wantToCook: true, queuedAt: late)
        let q2 = Recipe(title: "Q2", wantToCook: true, queuedAt: early)
        let all = [c, b, a, q1, q2]
        XCTAssertEqual(RecipeCollection.topRated.filter(all).map(\.title), ["A", "B"])
        XCTAssertEqual(RecipeCollection.wantToCook.filter(all).map(\.title), ["Q1", "Q2"])
        XCTAssertEqual(RecipeCollection.smart(for: .favorites), [.recent, .favorites, .uncategorized])
        XCTAssertEqual(RecipeCollection.smart(for: .stars), [.recent, .topRated, .uncategorized])
    }

    func testSavingKeepsRatingValidAndQueueDateOnlyWhileQueued() {
        XCTAssertEqual(Recipe(title: "R", rating: 4).standardized().rating, 4)
        XCTAssertNil(Recipe(title: "R", rating: 9).standardized().rating)
        XCTAssertNil(Recipe(title: "R", rating: 0).standardized().rating)
        XCTAssertNil(Recipe(title: "R", wantToCook: false, queuedAt: Date()).standardized().queuedAt)
        XCTAssertNotNil(Recipe(title: "R", wantToCook: true, queuedAt: Date()).standardized().queuedAt)
    }

    func testOldFilesDecodeWithoutRatingOrQueueDate() throws {
        let recipe = try RecipeCoding.makeDecoder().decode(Recipe.self, from: Data(#"{"title":"Old","wantToCook":true}"#.utf8))
        XCTAssertNil(recipe.rating)
        XCTAssertNil(recipe.queuedAt)
        XCTAssertTrue(recipe.wantToCook)
    }
}

final class IngredientSectionTests: XCTestCase {
    func testDecorativeSymbolsAreStrippedFromIngredients() {
        let recipe = Recipe(title: "R", ingredients: ["🔹 1 lb boneless chicken", "• 2 tbsp. ghee", "▢ Kosher salt", "½ cup flour"]).standardized()
        XCTAssertEqual(recipe.ingredients, ["1 lb boneless chicken", "2 tbsp ghee", "Kosher salt", "1/2 cup flour"])
    }

    func testShoutedHeadingsBecomeIngredientSections() {
        let recipe = Recipe(title: "R", ingredients: [
            "DRESSING:", "1/3 cup olive oil", "3 tbsp white wine vinegar", "SALAD:", "5 cups torn romaine", "1 apple",
        ]).standardized()
        XCTAssertEqual(recipe.ingredients, ["1/3 cup olive oil", "3 tbsp white wine vinegar", "5 cups torn romaine", "1 apple"])
        XCTAssertEqual(recipe.ingredientSections, [IngredientSection(title: "Dressing", start: 0), IngredientSection(title: "Salad", start: 2)])
        XCTAssertEqual(recipe.standardized(), recipe)
    }

    func testNumberedStepsRunTogetherAreSplitAndNotesMoveOut() {
        let blob = "NOTE #1: Cut this up into 1/2\" chunks. NOTE #2: Drain and reserve 1/2 of the liquid. "
            + "1. In a large pot, brown the beef over medium heat. 2. Add the bell pepper. Cook for 5 to 10 more minutes. "
            + "3. Reduce heat to low. 4. Blend in the tomatoes and simmer for 5-10 minutes."
        let recipe = Recipe(title: "R", steps: [blob], notes: "").standardized()
        XCTAssertEqual(recipe.steps, [
            "In a large pot, brown the beef over medium heat.",
            "Add the bell pepper. Cook for 5 to 10 more minutes.",
            "Reduce heat to low.",
            "Blend in the tomatoes and simmer for 5-10 minutes.",
        ])
        XCTAssertTrue(recipe.notes.hasPrefix("NOTE #1:"))
        XCTAssertEqual(recipe.standardized(), recipe)
    }

    func testOrdinaryStepsWithNumbersAreLeftAlone() {
        let steps = ["Bake at 350. 2 cups of sugar go in the bowl. Mix well.", "Cook 10. Minutes pass."]
        XCTAssertEqual(Recipe(title: "R", steps: steps).standardized().steps.count, 2)
    }

    func testMentionsMarkTheIngredientNamesInTheStep() {
        func found(_ step: String, _ list: [String]) -> [String] {
            IngredientMatcher.mentions(in: step, ingredients: list).map { String(step[$0]) }
        }
        XCTAssertEqual(found("Add the black beans and stir.", ["1 can black beans"]), ["black beans"])
        XCTAssertEqual(found("Scatter the parsley on top.", ["2 tbsp finely chopped fresh parsley"]), ["parsley"])
        XCTAssertEqual(found("Dice the onions.", ["1 onion"]), ["onions"])
        XCTAssertEqual(found("Fold in the berries.", ["1 cup blueberries"]), [])
        XCTAssertEqual(found("Heat the olive oil.", ["2 tbsp extra virgin olive oil"]), ["olive oil"])
    }

    func testStepsFindTheirIngredients() {
        let chili = [
            "500 g black beans, dried", "4 cans diced tomatoes", "1 can corn", "4 bell peppers", "1 onion", "2 cloves garlic",
            "5 tbsp tomato paste", "3 tbsp canola oil", "Vegetable broth", "Salt",
        ]
        let find = { (step: String) in IngredientMatcher.indices(in: step, ingredients: chili) }
        XCTAssertEqual(find("Soak the beans overnight in plenty of water."), [0])
        XCTAssertEqual(find("Fry the onion, garlic and peppers in the oil, then stir in the tomato paste."), [3, 4, 5, 6, 7])
        XCTAssertEqual(find("Add everything to the pot with the tomatoes, corn and broth and simmer for 15 minutes."), [1, 2, 8])
        XCTAssertEqual(find("Serve hot."), [])
    }

    func testSharedWordsDoNotLinkTheWrongIngredient() {
        let list = ["2 red bell peppers", "1 tsp black pepper", "1 tbsp olive oil", "1 tbsp canola oil", "1 tomato paste"]
        XCTAssertEqual(IngredientMatcher.indices(in: "Slice the bell peppers.", ingredients: list), [0])
        XCTAssertEqual(IngredientMatcher.indices(in: "Season with black pepper.", ingredients: list), [1])
    }

    func testGroupingReordersAndNumbersSections() throws {
        let list = ["2 potatoes", "1 tsp cinnamon", "2 tbsp oil", "2 tbsp sugar", "1 tsp salt"]
        let result = try XCTUnwrap(IngredientGrouper.apply([
            IngredientGrouper.Group(title: "Cinnamon sugar:", members: [3, 1]),
            IngredientGrouper.Group(title: "Chips", members: [0, 2, 4]),
        ], to: list))
        XCTAssertEqual(result.ingredients, ["1 tsp cinnamon", "2 tbsp sugar", "2 potatoes", "2 tbsp oil", "1 tsp salt"])
        XCTAssertEqual(result.sections, [IngredientSection(title: "Cinnamon sugar", start: 0), IngredientSection(title: "Chips", start: 2)])
    }

    func testGroupingKeepsUnclaimedIngredientsAndIgnoresSingleGroups() throws {
        let list = ["a", "b", "c", "d"]
        let result = try XCTUnwrap(IngredientGrouper.apply([IngredientGrouper.Group(title: "Main", members: [0, 1, 9])], to: list))
        XCTAssertEqual(result.sections.map(\.title), ["Main", "Other"])
        XCTAssertEqual(result.ingredients, list)
        XCTAssertNil(IngredientGrouper.apply([IngredientGrouper.Group(title: "All", members: [0, 1, 2, 3])], to: list))
    }

    func testSectionsSurviveStandardizingAndShowInMarkdown() {
        let recipe = Recipe(
            title: "Chips", ingredients: ["2 potatoes", " ", "1 tsp cinnamon", "2 tbsp sugar"],
            ingredientSections: [IngredientSection(title: "Chips", start: 0), IngredientSection(title: "Cinnamon sugar:", start: 2), IngredientSection(title: " ", start: 3)]
        ).standardized()
        XCTAssertEqual(recipe.ingredients, ["2 potatoes", "1 tsp cinnamon", "2 tbsp sugar"])
        XCTAssertEqual(recipe.ingredientSections, [IngredientSection(title: "Chips", start: 0), IngredientSection(title: "Cinnamon sugar", start: 1)])
        XCTAssertEqual(recipe.ingredientGroups.map { $0.items.count }, [1, 2])
        XCTAssertTrue(recipe.markdown.contains("### Cinnamon sugar"))
        XCTAssertEqual(recipe.standardized(), recipe)
    }

    func testIngredientsBeforeTheFirstHeadingFormAnUntitledGroup() {
        let recipe = Recipe(title: "R", ingredients: ["1 egg", "1 cup flour", "1 cup milk"], ingredientSections: [IngredientSection(title: "Batter", start: 1)])
        XCTAssertEqual(recipe.ingredientGroups.map { $0.title }, [nil, "Batter"])
    }

    func testTextParserTurnsSubheadingsIntoSections() {
        let recipe = RecipeTextParser.parse("""
        Halloween Chips
        Ingredients
        For the chips:
        2 potatoes
        2 tbsp olive oil
        Cinnamon sugar:
        2 tbsp sugar
        1 tsp cinnamon
        Method
        1. Bake.
        """)
        XCTAssertEqual(recipe.ingredients.count, 4)
        XCTAssertEqual(recipe.ingredientSections.map(\.title), ["For the chips", "Cinnamon sugar"])
        XCTAssertEqual(recipe.ingredientSections.map(\.start), [0, 2])
    }
}

final class StepSplitterTests: XCTestCase {
    func testOnlyVeryLongStepsNeedHelp() {
        XCTAssertFalse(StepSplitter.needsHelp(["Brown the beef.", "Add the peppers."]))
        XCTAssertTrue(StepSplitter.needsHelp([String(repeating: "Stir and wait. ", count: 40)]))
    }

    func testModelOutputThatLosesTheTextIsRejected() {
        let original = String(repeating: "Brown the beef and onions over medium heat. ", count: 8)
        XCTAssertNil(StepSplitter.validated(["Brown the beef."], original: original))
        XCTAssertNil(StepSplitter.validated(["Brown the beef.", "Add peppers."], original: original))
        let whole = original.split(separator: ".").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.map { $0 + "." }
        XCTAssertEqual(StepSplitter.validated(whole, original: original)?.count, 8)
    }

    func testUnshoutedLowercasesShoutedWordsAndKeepsAcronyms() {
        XCTAssertEqual(RecipeStandards.unshouted("2 cups SUGAR", sentences: false), "2 cups sugar")
        XCTAssertEqual(RecipeStandards.unshouted("1 tsp VANILLA", sentences: false), "1 tsp vanilla")
        XCTAssertEqual(RecipeStandards.unshouted("1 cup BBQ sauce", sentences: false), "1 cup BBQ sauce")
        XCTAssertEqual(RecipeStandards.unshouted("1/2 cup Milk", sentences: false), "1/2 cup Milk")
        XCTAssertEqual(RecipeStandards.unshouted("COOK TOGETHER UNTIL BLENDED. ADD THE BBQ SAUCE.", sentences: true),
                       "Cook together until blended. Add the BBQ sauce.")
    }

    func testStandardTitleTitleCasesATitleInCapitals() {
        XCTAssertEqual(RecipeStandards.standardTitle("NO BAKE COOKIES"), "No Bake Cookies")
        XCTAssertEqual(RecipeStandards.standardTitle("MAC AND CHEESE"), "Mac and Cheese")
        XCTAssertEqual(RecipeStandards.standardTitle("BBQ RIBS"), "BBQ Ribs")
        XCTAssertEqual(RecipeStandards.standardTitle("No Bake Cookies"), "No Bake Cookies")
    }

    func testCleanupOffersCapitalsFixesForATitleAndIngredients() async {
        let recipe = Recipe(title: "NO BAKE COOKIES", ingredients: ["2 cups SUGAR", "1 stick BUTTER", "1/2 cup Milk"],
                            steps: ["Cook together until well blended."])
        let cleanup = await RecipeCleanup.suggest(for: recipe)
        XCTAssertEqual(cleanup.recipe.title, "No Bake Cookies")
        XCTAssertEqual(cleanup.recipe.ingredients, ["2 cups sugar", "1 stick butter", "1/2 cup Milk"])
        XCTAssertTrue(cleanup.changes.contains { $0.kind == .title })
    }

    func testPunctuationFixIsKeptOnlyWhenTheWordsAreUnchanged() {
        let step = "Add vanilla, peanut butter, and oatmeal Mix well."
        XCTAssertTrue(StepPunctuation.needsHelp(step))
        XCTAssertEqual(StepPunctuation.validated("Add vanilla, peanut butter, and oatmeal. Mix well.", original: step),
                       "Add vanilla, peanut butter, and oatmeal. Mix well.")
        XCTAssertNil(StepPunctuation.validated("Add vanilla and oatmeal. Mix well.", original: step))
        XCTAssertFalse(StepPunctuation.needsHelp("Cook together until well blended."))
    }
}

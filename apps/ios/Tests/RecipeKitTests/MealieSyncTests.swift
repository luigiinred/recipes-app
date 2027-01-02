import CoreGraphics
import ImageIO
import XCTest
@testable import RecipeKit

final class MealieSyncTests: XCTestCase {
    private var root: URL!
    private var state: URL!
    private var mealie: FakeMealie!
    private let server = URL(string: "http://mealie.test")!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("mealiesync-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        state = root.appendingPathComponent("state.json")
        mealie = FakeMealie()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private var library: Library { Library(root: root.appendingPathComponent("library")) }

    private func makeSync(library: Library? = nil, state: URL? = nil, options: MealieSync.Options = .init()) -> MealieSync {
        MealieSync(library: library ?? self.library, server: server, api: mealie, stateURL: state ?? self.state, options: options)
    }

    @discardableResult
    private func save(_ recipe: Recipe, in library: Library? = nil) throws -> Recipe {
        try (library ?? self.library).recipes.save(recipe)
    }

    private func recipes(in library: Library? = nil) throws -> [Recipe] {
        try (library ?? self.library).recipes.list()
    }

    func testNewLocalRecipesAreCreatedInMealieWithoutThePlaceholderContent() async throws {
        try save(Recipe(title: "Pasta", ingredients: ["1 lb pasta"], steps: ["Boil."], tags: ["Dinner"]))
        let report = try await makeSync().sync()
        XCTAssertEqual(report.recipes.sent, 1)
        let remote = try XCTUnwrap(mealie.remote(named: "Pasta"))
        XCTAssertEqual((remote["recipeIngredient"] as? [MealieObject])?.compactMap { $0.string("note") }, ["1 lb pasta"])
        XCTAssertEqual((remote["recipeInstructions"] as? [MealieObject])?.compactMap { $0.string("text") }, ["Boil."])
        XCTAssertEqual((remote["tags"] as? [MealieObject])?.compactMap { $0.string("name") }, ["Dinner"])
    }

    func testFilingAndUnfilingRoundTrips() async throws {
        let before = ["Dinner/Soups", "Vegetarian", "Grandma's"]
        let soup = try save(Recipe(title: "Soup", steps: ["Simmer."], tags: before))
        try await makeSync().sync()
        func remoteTags() -> [String] { (mealie.remote(named: "Soup")?["tags"] as? [MealieObject])?.compactMap { $0.string("name") } ?? [] }
        let sent = remoteTags()

        var filed = try XCTUnwrap(recipes().first { $0.id == soup.id })
        var filing = RecipeFiling(filed.tags)
        filing.toggle("Weeknight")
        filed.tags = filing.tags
        try save(filed)
        try await makeSync().sync()
        XCTAssertTrue(remoteTags().contains("Weeknight"))
        XCTAssertEqual(try recipes().first?.tags, before + ["Weeknight"])

        filing.toggle("Weeknight")
        filed = try XCTUnwrap(recipes().first)
        filed.tags = filing.tags
        try save(filed)
        try await makeSync().sync()
        XCTAssertEqual(remoteTags().sorted(), sent.sorted())
        XCTAssertEqual(try recipes().first?.tags, before)
    }

    func testASyncedRecipeHasAPageInMealie() async throws {
        let pasta = try save(Recipe(title: "Pasta", steps: ["Boil."]))
        XCTAssertNil(MealieSync.slug(forRecipe: pasta.id, stateURL: state, server: server))
        try await makeSync().sync()
        let slug = try XCTUnwrap(MealieSync.slug(forRecipe: pasta.id, stateURL: state, server: server))
        XCTAssertNil(MealieSync.slug(forRecipe: pasta.id, stateURL: state, server: URL(string: "http://other.test")!))
        XCTAssertEqual(MealieClient.recipePageURL(server: server, groupSlug: "home", slug: slug).absoluteString, "http://mealie.test/g/home/r/\(slug)")
        XCTAssertEqual(MealieClient.recipePageURL(server: server, groupSlug: nil, slug: slug).absoluteString, "http://mealie.test/recipe/\(slug)")
    }

    func testASecondPassWithNothingNewDoesNothing() async throws {
        try save(Recipe(title: "Pasta", steps: ["Boil."]))
        mealie.add(name: "Stew", steps: ["Simmer."])
        let sync = makeSync()
        try await sync.sync()
        let report = try await sync.sync()
        XCTAssertFalse(report.changedAnything, "\(report)")
        XCTAssertEqual(try recipes().count, 2)
    }

    func testRecipesFromMealieKeepTheirIDsSoDevicesAgree() async throws {
        mealie.add(name: "Stew", ingredients: ["beef"], steps: ["Simmer."])
        try await makeSync().sync()
        let pulled = try XCTUnwrap(recipes().first)
        XCTAssertEqual(pulled.title, "Stew")
        XCTAssertEqual(pulled.ingredients, ["beef"])
        XCTAssertEqual(pulled.id.uuidString.lowercased(), mealie.remote(named: "Stew")?.string("id"))

        let other = Library(root: root.appendingPathComponent("second"))
        try await makeSync(library: other, state: root.appendingPathComponent("second-state.json")).sync()
        XCTAssertEqual(try recipes(in: other).first?.id, pulled.id)
    }

    func testLocalEditsGoToMealieAndMealieEditsComeBack() async throws {
        var recipe = try save(Recipe(title: "Pasta", steps: ["Boil."]))
        let sync = makeSync()
        try await sync.sync()

        recipe.title = "Better Pasta"
        recipe.steps = ["Boil.", "Drain."]
        recipe.updatedAt = Date(timeIntervalSinceNow: 5)
        try save(recipe)
        var report = try await sync.sync()
        XCTAssertEqual(report.recipes.sent, 1)
        XCTAssertEqual(mealie.recipeNames, ["Better Pasta"])

        mealie.edit("Better Pasta") { $0["description"] = "Quick." }
        report = try await sync.sync()
        XCTAssertEqual(report.recipes.received, 1)
        XCTAssertEqual(try recipes().first?.summary, "Quick.")
        let quiet = try await sync.sync()
        XCTAssertFalse(quiet.changedAnything, "\(quiet)")
    }

    func testTheLaterEditWinsWhenBothSidesChanged() async throws {
        var recipe = try save(Recipe(title: "Pasta", summary: "one"))
        let sync = makeSync()
        try await sync.sync()

        mealie.edit("Pasta") { $0["description"] = "from mealie" }
        recipe.summary = "from app"
        recipe.updatedAt = Date(timeIntervalSince1970: 1_000)
        try DocumentStore<Recipe>(directory: library.recipes.directory).save(recipe)
        let report = try await sync.sync()
        XCTAssertEqual(report.recipes.conflicts, 1)
        XCTAssertEqual(try recipes().first?.summary, "from mealie")
    }

    func testRemovingARecipeOnOneSideLeavesTheOtherSideAlone() async throws {
        let toss = try save(Recipe(title: "Toss me"))
        try save(Recipe(title: "Keep me"))
        let photo = try XCTUnwrap(Self.jpeg(width: 16))
        mealie.add(name: "Remote only")
        try await makeSync().sync()
        let remoteOnly = try XCTUnwrap(recipes().first { $0.title == "Remote only" })
        try library.images.save(photo, for: remoteOnly.id)
        try await makeSync().sync()

        try library.deleteRecipe(toss)
        mealie.remove("Remote only")
        for _ in 0..<3 {
            let report = try await makeSync().sync()
            XCTAssertFalse(report.changedAnything, "\(report)")
            XCTAssertEqual(report.problems, [])
        }
        XCTAssertEqual(mealie.recipeNames, ["Keep me", "Toss me"])
        XCTAssertEqual(try recipes().map(\.title).sorted(), ["Keep me", "Remote only"])
        XCTAssertEqual(library.images.data(for: remoteOnly.id), photo)
    }

    func testAnEditBeatsADeletionOnTheOtherSide() async throws {
        var recipe = try save(Recipe(title: "Pasta"))
        let sync = makeSync()
        try await sync.sync()
        mealie.remove("Pasta")
        recipe.summary = "edited"
        recipe.updatedAt = Date(timeIntervalSinceNow: 5)
        try save(recipe)
        try await sync.sync()
        XCTAssertEqual(mealie.recipeNames, ["Pasta"])
    }

    func testAnEmptiedLibraryDeletesNothingInMealie() async throws {
        for index in 0..<30 { try save(Recipe(title: "Recipe \(index)")) }
        try await makeSync().sync()
        for recipe in try recipes() { try library.deleteRecipe(recipe) }
        try await makeSync(options: .init(allowMassDeletion: true)).sync()
        XCTAssertEqual(mealie.recipeNames.count, 30)
    }

    func testAnEmptiedMealieDeletesNothingHere() async throws {
        for index in 0..<30 { try save(Recipe(title: "Recipe \(index)")) }
        try await makeSync().sync()
        for name in mealie.recipeNames { mealie.remove(name) }
        try await makeSync(options: .init(allowMassDeletion: true)).sync()
        XCTAssertEqual(try recipes().count, 30)
    }

    func testARefusedSyncDeletesOnlyAsMuchAsWasAgreed() async throws {
        for day in 1...30 { try library.mealPlan.save(MealPlanEntry(title: "Dinner", day: String(format: "2026-10-%02d", day), meal: .dinner)) }
        for index in 0..<30 { try library.groceries.save(GroceryItem(name: "Item \(index)")) }
        try await makeSync().sync()
        XCTAssertEqual(mealie.planCount, 30)

        for entry in try library.mealPlan.list() { try library.mealPlan.delete(entry) }
        for item in try library.groceries.list() { try library.groceries.delete(item) }
        await refuses(agreed: 0, counting: 30)
        await refuses(agreed: 29, counting: 30)
        XCTAssertEqual(mealie.planCount, 30)
        XCTAssertEqual(mealie.shoppingNotes.count, 30)

        await refuses(agreed: 30, counting: 30)
        XCTAssertEqual(mealie.planCount, 0)
        XCTAssertEqual(mealie.shoppingNotes.count, 30, "Agreeing to 30 deletions must not delete 60")

        try await makeSync(options: .init(agreedDeletions: 30)).sync()
        XCTAssertEqual(mealie.shoppingNotes.count, 0)
    }

    private func refuses(agreed: Int, counting count: Int) async {
        do {
            try await makeSync(options: .init(agreedDeletions: agreed)).sync()
            XCTFail("The sync went ahead")
        } catch {
            XCTAssertEqual(error as? MealieError, .tooManyDeletions(count))
        }
    }

    func testLosingTheSyncStateAdoptsRecipesInsteadOfDuplicatingThem() async throws {
        try save(Recipe(title: "Pasta", ingredients: ["pasta"], steps: ["Boil."]))
        try await makeSync().sync()
        try FileManager.default.removeItem(at: state)
        let report = try await makeSync().sync()
        XCTAssertEqual(mealie.recipeNames, ["Pasta"])
        XCTAssertEqual(try recipes().count, 1)
        XCTAssertEqual(report.recipes.sent + report.recipes.received, 0)
    }

    func testADuplicatedMealieRecipeBecomesItsOwnRecipeHere() async throws {
        try save(Recipe(title: "Pasta"))
        let sync = makeSync()
        try await sync.sync()
        let original = try XCTUnwrap(mealie.remote(named: "Pasta"))
        mealie.add(name: "Pasta (copy)")
        mealie.edit("Pasta (copy)") { $0["extras"] = original["extras"] }
        try await sync.sync()
        let titles = try recipes().map(\.title).sorted()
        XCTAssertEqual(titles, ["Pasta", "Pasta (copy)"])
        XCTAssertEqual(Set(try recipes().map(\.id)).count, 2)
    }

    func testRatingsAndFavoritesRoundTripAndClear() async throws {
        var recipe = try save(Recipe(title: "Pasta", isFavorite: true, rating: 4))
        let sync = makeSync()
        try await sync.sync()
        XCTAssertEqual(mealie.rating(of: "Pasta"), MealieRating(rating: 4, isFavorite: true))

        recipe.rating = nil
        recipe.isFavorite = false
        recipe.updatedAt = Date(timeIntervalSinceNow: 5)
        try save(recipe)
        try await sync.sync()
        XCTAssertEqual(mealie.rating(of: "Pasta"), MealieRating(rating: nil, isFavorite: false))
        let quiet = try await sync.sync()
        XCTAssertFalse(quiet.changedAnything, "\(quiet)")
    }

    func testPhotosGoBothWaysAndAreNeverDeleted() async throws {
        let recipe = try save(Recipe(title: "Pasta"))
        let jpeg = try XCTUnwrap(Self.jpeg())
        try library.images.save(jpeg, for: recipe.id)
        let sync = makeSync()
        var report = try await sync.sync()
        XCTAssertEqual(report.photos.sent, 1)
        let quiet = try await sync.sync()
        XCTAssertFalse(quiet.changedAnything, "\(quiet)")

        mealie.setPhoto("Pasta", try XCTUnwrap(Self.jpeg(width: 32)))
        report = try await sync.sync()
        XCTAssertEqual(report.photos.received, 1)
        XCTAssertNotEqual(library.images.data(for: recipe.id), jpeg)
        let quiet2 = try await sync.sync()
        XCTAssertFalse(quiet2.changedAnything, "\(quiet2)")

        try library.images.delete(for: recipe.id)
        report = try await sync.sync()
        XCTAssertFalse(report.changedAnything, "\(report)")
        XCTAssertNotNil(mealie.remote(named: "Pasta")?.string("image"))
        XCTAssertNil(library.images.data(for: recipe.id))
    }

    func testOneRecipeMealieRefusesDoesNotStopTheRest() async throws {
        try save(Recipe(title: "Pasta"))
        mealie.failRecipeUpdates = true
        let report = try await makeSync().sync()
        XCTAssertEqual(report.problems.count, 1)
        mealie.failRecipeUpdates = false
        let retry = try await makeSync().sync()
        XCTAssertEqual(retry.recipes.sent, 1)
    }

    func testRetryAfterAFailedCreateFillsTheSameMealieRecipe() async throws {
        try save(Recipe(title: "Pasta", ingredients: ["1 lb pasta"], steps: ["Boil."]))
        mealie.failRecipeUpdates = true
        _ = try await makeSync().sync()
        mealie.failRecipeUpdates = false
        for _ in 0..<3 { _ = try await makeSync().sync() }
        XCTAssertEqual(mealie.recipeNames, ["Pasta"])
        XCTAssertEqual(try recipes().map(\.title), ["Pasta"])
        let remote = try XCTUnwrap(mealie.remote(named: "Pasta"))
        XCTAssertEqual((remote["recipeIngredient"] as? [MealieObject])?.compactMap { $0.string("note") }, ["1 lb pasta"])
        XCTAssertEqual(try recipes().first?.ingredients, ["1 lb pasta"])
    }

    func testLosingStateAfterAFailedCreateDoesNotCopyThePlaceholderBack() async throws {
        try save(Recipe(title: "Pasta", ingredients: ["1 lb pasta"], steps: ["Boil."]))
        mealie.failRecipeUpdates = true
        _ = try await makeSync().sync()
        mealie.failRecipeUpdates = false
        try FileManager.default.removeItem(at: state)
        for _ in 0..<3 { _ = try await makeSync().sync() }
        XCTAssertEqual(mealie.recipeNames, ["Pasta"])
        XCTAssertEqual(try recipes().map(\.title), ["Pasta"])
        XCTAssertEqual(try recipes().first?.ingredients, ["1 lb pasta"])
    }

    // MARK: - Duplicates

    /// A recipe written in Mealie has no app id there, so a device without sync history has to know it another way.
    func testLosingStateDoesNotDuplicateRecipesThatCameFromMealie() async throws {
        mealie.add(name: "Eggrolls", ingredients: ["1 lb chicken"], steps: ["Fry."])
        try await makeSync().sync()
        for _ in 0..<3 {
            try FileManager.default.removeItem(at: state)
            let report = try await makeSync().sync()
            XCTAssertEqual(report.recipes.sent + report.recipes.received, 0)
        }
        XCTAssertEqual(mealie.recipeNames, ["Eggrolls"])
        XCTAssertEqual(try recipes().map(\.title), ["Eggrolls"])
    }

    func testASecondDeviceOnTheSameLibraryDoesNotDuplicateRecipesThatCameFromMealie() async throws {
        mealie.add(name: "Eggrolls", ingredients: ["1 lb chicken"], steps: ["Fry."])
        try await makeSync().sync()
        let second = root.appendingPathComponent("second-state.json")
        for _ in 0..<2 {
            try await makeSync(state: second).sync()
            try await makeSync().sync()
        }
        XCTAssertEqual(mealie.recipeNames, ["Eggrolls"])
        XCTAssertEqual(try recipes().count, 1)
    }

    /// What earlier versions left: two copies here, one linked to the recipe and one to an empty "(1)" it couldn't fill.
    private func leaveDuplicate() async throws -> (linked: Recipe, stranded: Recipe) {
        mealie.add(name: "Eggrolls", ingredients: ["1 lb chicken"], steps: ["Fry."])
        try await makeSync().sync()
        let linked = try XCTUnwrap(recipes().first)
        let stranded = try save(Recipe(title: "Eggrolls", ingredients: ["1 lb chicken"], steps: ["Fry."]))
        let slug = try await mealie.createRecipe(name: "Eggrolls")
        let id = try await mealie.recipe(slug: slug).string("id")!
        var saved = try JSONDecoder().decode(MealieSync.State.self, from: Data(contentsOf: state))
        saved.recipes[stranded.id.uuidString] = .init(remoteID: id, slug: slug, localHash: "", remoteStamp: 0)
        try JSONEncoder().encode(saved).write(to: state)
        XCTAssertEqual(mealie.recipeNames, ["Eggrolls", "Eggrolls (1)"])
        return (linked, stranded)
    }

    func testAnEmptyCopyLeftInMealieIsNotMadeAgain() async throws {
        _ = try await leaveDuplicate()
        for _ in 0..<3 {
            let report = try await makeSync().sync()
            XCTAssertEqual(report.problems.count, 1)
        }
        XCTAssertEqual(mealie.recipeNames, ["Eggrolls", "Eggrolls (1)"])
        XCTAssertEqual(try recipes().count, 2)
    }

    func testRemovingEitherDuplicateHereKeepsTheRecipeInMealie() async throws {
        for removesLinked in [true, false] {
            try tearDownWithError()
            try setUpWithError()
            let copies = try await leaveDuplicate()
            try library.deleteRecipe(removesLinked ? copies.linked : copies.stranded)
            for _ in 0..<2 { try await makeSync().sync() }
            XCTAssertEqual(mealie.recipeNames, ["Eggrolls", "Eggrolls (1)"])
            XCTAssertEqual(try recipes().count, 1)
        }
    }

    private func syncFromTwoDevices(passes: Int = 4) async throws -> [MealieSync.Report] {
        let second = root.appendingPathComponent("second-state.json")
        var last: [MealieSync.Report] = []
        for _ in 0..<passes { last = [try await makeSync(state: second).sync(), try await makeSync().sync()] }
        return last
    }

    /// Two Mealie copies made from one app recipe, as left by devices that each sent it.
    private func addCopies(of recipe: Recipe, ingredients: [[String]]) async throws {
        for (index, list) in ingredients.enumerated() {
            let name = index == 0 ? recipe.title : "\(recipe.title) (\(index))"
            mealie.add(name: name, ingredients: list, steps: recipe.steps)
            let extras = MealieRecipeMapping.body(for: recipe, patching: [:], tags: [], categories: [])["extras"]
            mealie.edit(name) { $0["extras"] = extras }
        }
    }

    func testTwoDevicesDoNotMultiplyCopiesAlreadyInMealie() async throws {
        for _ in 0..<12 {
            try tearDownWithError()
            try setUpWithError()
            let mine = try save(Recipe(title: "Eggrolls", ingredients: ["1 tbsp oil"], steps: ["Fry."]))
            try await addCopies(of: mine, ingredients: [["1 tbsp oil"], ["1 tbsp oil"], ["1 cup oil"]])
            let last = try await syncFromTwoDevices()
            XCTAssertEqual(mealie.recipeNames, ["Eggrolls", "Eggrolls (1)", "Eggrolls (2)"])
            XCTAssertEqual(try recipes().count, 1)
            XCTAssertFalse(last.contains { $0.changedAnything }, "\(last)")
        }
    }

    func testAnEditedCopySharedByTwoDevicesIsNotSentAsANewRecipe() async throws {
        for _ in 0..<12 {
            try tearDownWithError()
            try setUpWithError()
            let mine = try save(Recipe(title: "Eggrolls", ingredients: ["1 tbsp oil"], steps: ["Fry."]))
            try await addCopies(of: mine, ingredients: [["1 tbsp oil"], ["1 cup oil"]])
            let copyID = try XCTUnwrap(mealie.remote(named: "Eggrolls (1)")?.string("id").flatMap(UUID.init))
            try save(Recipe(id: copyID, title: "Eggrolls (1)", ingredients: ["1 cup oil"], steps: ["Fry."]))
            _ = try await syncFromTwoDevices()
            var edited = try XCTUnwrap(recipes().first { $0.id == copyID })
            edited.ingredients = ["2 cups oil"]
            edited.updatedAt = Date(timeIntervalSinceNow: 5)
            try save(edited)
            let last = try await syncFromTwoDevices()
            XCTAssertEqual(mealie.recipeNames, ["Eggrolls", "Eggrolls (1)"])
            XCTAssertEqual(try recipes().count, 2)
            XCTAssertFalse(last.contains { $0.changedAnything }, "\(last)")
        }
    }

    /// Mealie keeps the words it was first given; the app tidies them when it saves.
    func testTidiedWordingIsNotTakenForAnotherRecipe() async throws {
        mealie.add(name: "Eggrolls", ingredients: ["1 tbs oil"], steps: ["Heat oil and fry"])
        try save(Recipe(title: "Eggrolls", ingredients: ["1 tbs oil"], steps: ["Heat oil and fry"]))
        XCTAssertEqual(try recipes().first?.ingredients, ["1 tbsp oil"])
        _ = try await syncFromTwoDevices()
        XCTAssertEqual(mealie.recipeNames, ["Eggrolls"])
        XCTAssertEqual(try recipes().count, 1)
    }

    /// Another device brought this copy into the shared library; here, its Mealie recipe is matched to a different one.
    func testACopyMatchedDifferentlyOnAnotherDeviceIsNotSentAgain() async throws {
        let mine = try save(Recipe(title: "Eggrolls", ingredients: ["1 tbsp oil"], steps: ["Fry."]))
        try await makeSync().sync()
        let remote = try XCTUnwrap(mealie.remote(named: "Eggrolls"))
        let twinID = try XCTUnwrap(remote.string("id").flatMap(UUID.init))
        try save(Recipe(id: twinID, title: "Eggrolls", ingredients: ["1 cup oil"], steps: ["Fry."]))
        for _ in 0..<3 { try await makeSync().sync() }
        XCTAssertEqual(mealie.recipeNames, ["Eggrolls"])
        XCTAssertEqual(Set(try recipes().map(\.id)), [mine.id, twinID])
    }

    func testACopyWhoseMealieRecipeWasMadeByAnotherDeviceIsNotSentAgain() async throws {
        let mine = try save(Recipe(title: "Eggrolls", ingredients: ["1 tbsp oil"], steps: ["Fry."]))
        try await makeSync().sync()
        let other = Recipe(title: "Eggrolls", ingredients: ["1 cup oil"], steps: ["Fry."])
        let extras = MealieRecipeMapping.body(for: other, patching: [:], tags: [], categories: [])["extras"]
        mealie.edit("Eggrolls") { $0["extras"] = extras }
        try await makeSync().sync()
        try save(other)
        for _ in 0..<3 { try await makeSync().sync() }
        XCTAssertEqual(mealie.recipeNames, ["Eggrolls"])
        XCTAssertEqual(Set(try recipes().map(\.id)), [mine.id, other.id])
    }

    func testRemovedDuplicatesStayRemovedAfterMealieTouchesThem() async throws {
        let mine = try save(Recipe(title: "Eggrolls", ingredients: ["1 tbsp oil"], steps: ["Fry."]))
        mealie.add(name: "Eggrolls (1)", ingredients: mine.ingredients, steps: mine.steps)
        let copyID = try XCTUnwrap(mealie.remote(named: "Eggrolls (1)")?.string("id").flatMap(UUID.init))
        let copy = try save(Recipe(id: copyID, title: "Eggrolls (1)", ingredients: mine.ingredients, steps: mine.steps))
        _ = try await syncFromTwoDevices()
        try library.deleteRecipe(copy)
        mealie.edit("Eggrolls (1)") { $0["description"] = "Crispy" }
        _ = try await syncFromTwoDevices()
        XCTAssertEqual(try recipes().map(\.title), ["Eggrolls"])
    }

    func testTwoDevicesSettleAfterAnEditAndAPhoto() async throws {
        mealie.recompressesPhotos = true
        var mine = try save(Recipe(title: "Pasta", ingredients: ["pasta"], steps: ["Boil."], tags: ["Dinner"]))
        try library.images.save(try XCTUnwrap(Self.jpeg(width: 64)), for: mine.id)
        _ = try await syncFromTwoDevices()
        mine = try XCTUnwrap(recipes().first)
        mine.summary = "Quick"
        mine.updatedAt = Date(timeIntervalSinceNow: 5)
        try save(mine)
        let last = try await syncFromTwoDevices()
        XCTAssertFalse(last.contains { $0.changedAnything }, "\(last)")
        XCTAssertEqual(try recipes().first?.summary, "Quick")
        XCTAssertEqual(mealie.remote(named: "Pasta")?.string("description"), "Quick")
    }

    func testDifferentRecipesWithTheSameTitleBothReachMealie() async throws {
        try save(Recipe(title: "Chili", ingredients: ["beef"], steps: ["Simmer."]))
        try save(Recipe(title: "Chili", ingredients: ["beans"], steps: ["Simmer."]))
        let report = try await makeSync().sync()
        XCTAssertEqual(report.problems, [])
        XCTAssertEqual(mealie.recipeNames, ["Chili", "Chili (1)"])
        let quiet = try await makeSync().sync()
        XCTAssertFalse(quiet.changedAnything, "\(quiet)")
        XCTAssertEqual(try recipes().count, 2)
    }

    func testAnUnreadableRecipeFileIsNotTakenForADeletion() async throws {
        let pasta = try save(Recipe(title: "Pasta"))
        try await makeSync().sync()
        try Data("{".utf8).write(to: library.recipes.fileURL(for: pasta.id))
        let report = try await makeSync().sync()
        XCTAssertEqual(report.recipes.deletedInMealie, 0)
        XCTAssertEqual(mealie.recipeNames, ["Pasta"])
    }

    func testSyncHistorySurvivesTheAppContainerMoving() throws {
        func url(container: String) -> URL {
            MealieSync.stateURL(library: URL(fileURLWithPath: "/var/\(container)/Library/Recipes"), server: server, home: "/var/\(container)", base: root)
        }
        XCTAssertEqual(url(container: "A"), url(container: "B"))
        XCTAssertNotEqual(url(container: "A"), MealieSync.stateURL(library: URL(fileURLWithPath: "/shared/Recipes"), server: server, home: "/var/A", base: root))
    }

    func testAPlaceholderWithNoMatchingRecipeIsNotCopiedIntoTheLibrary() async throws {
        mealie.add(name: "Orphan", ingredients: ["1 Cup Flour"], steps: ["Recipe steps as well as other fields"])
        _ = try await makeSync().sync()
        XCTAssertEqual(try recipes().count, 0)
    }

    func testPlanSyncsWithRecipesAndIdeas() async throws {
        let recipe = try save(Recipe(title: "Pasta"))
        try library.mealPlan.save(MealPlanEntry(recipeID: recipe.id, title: "Pasta", day: "2026-10-25", meal: .lunch))
        try library.mealPlan.save(MealPlanEntry(title: "Leftovers", day: "2026-10-26", meal: .snack))
        mealie.addPlanEntry(date: "2026-10-27", type: "drink", title: "Wine")
        let sync = makeSync()
        let report = try await sync.sync()
        XCTAssertEqual(report.mealPlan.sent, 2)
        XCTAssertEqual(report.mealPlan.received, 1)
        XCTAssertEqual(mealie.planCount, 3)
        let entries = try library.mealPlan.list()
        XCTAssertEqual(entries.first { $0.title == "Wine" }?.meal, .snack)
        XCTAssertEqual(entries.first { $0.day == "2026-10-25" }?.recipeID, recipe.id)
        let quiet = try await sync.sync()
        XCTAssertFalse(quiet.changedAnything, "\(quiet)")

        try library.mealPlan.delete(try XCTUnwrap(entries.first { $0.title == "Leftovers" }))
        let removal = try await sync.sync()
        XCTAssertEqual(removal.mealPlan.deletedInMealie, 1)
        XCTAssertEqual(mealie.planCount, 2)
    }

    func testGroceriesSyncAndKeepStructureWhenOnlyCheckedChanges() async throws {
        try library.groceries.save(GroceryItem(name: "black beans", quantity: "500g"))
        mealie.addShoppingItem(note: "milk")
        let sync = makeSync()
        let report = try await sync.sync()
        XCTAssertEqual(report.groceries.sent, 1)
        XCTAssertEqual(report.groceries.received, 1)
        XCTAssertEqual(mealie.shoppingNotes, ["500g black beans", "milk"])

        var beans = try XCTUnwrap(library.groceries.list().first { $0.name == "black beans" })
        XCTAssertEqual(beans.quantity, "500g")
        beans.isChecked = true
        try library.groceries.save(beans)
        try await sync.sync()
        XCTAssertEqual(mealie.shoppingNotes, ["500g black beans", "milk"])
        let quiet = try await sync.sync()
        XCTAssertFalse(quiet.changedAnything, "\(quiet)")
    }

    func testPointingAtAnotherServerStartsFresh() async throws {
        try save(Recipe(title: "Pasta"))
        try await makeSync().sync()
        let elsewhere = MealieSync(library: library, server: URL(string: "http://other.test")!, api: FakeMealie(), stateURL: state)
        let report = try await elsewhere.sync()
        XCTAssertEqual(report.recipes.deletedHere, 0)
        XCTAssertEqual(report.recipes.sent, 1)
    }

    private static func jpeg(width: Int = 16) -> Data? {
        let context = CGContext(data: nil, width: width, height: width, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        context?.setFillColor(red: 1, green: CGFloat(width) / 64, blue: 0, alpha: 1)
        context?.fill(CGRect(x: 0, y: 0, width: width, height: width))
        guard let image = context?.makeImage() else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    // MARK: - Timeline

    private let earlier = Date(timeIntervalSince1970: 1_700_000_000)

    func testCookedItEventsGoToMealiesTimelineAndSetLastMade() async throws {
        var recipe = Recipe(title: "Pasta", steps: ["Boil."])
        recipe.timeline = [TimelineEvent(date: earlier, note: "Needed salt")]
        try save(recipe)
        let report = try await makeSync().sync()
        XCTAssertEqual(report.timeline.sent, 1)
        XCTAssertEqual(mealie.timelineMessages(of: "Pasta"), ["Needed salt"])
        XCTAssertEqual(mealie.lastMade.values.first, earlier)
    }

    func testEventsLoggedInMealieComeBackAndMealieSystemEventsDoNot() async throws {
        try save(Recipe(title: "Pasta", steps: ["Boil."]))
        let sync = makeSync()
        try await sync.sync()
        mealie.addTimelineEvent(recipe: "Pasta", message: "Great with garlic", date: earlier)
        mealie.addTimelineEvent(recipe: "Pasta", message: "Recipe created", date: earlier, type: "system")
        let report = try await sync.sync()
        XCTAssertEqual(report.timeline.received, 1)
        XCTAssertEqual(try recipes().first?.timeline.map(\.note), ["Great with garlic"])
        XCTAssertEqual(try recipes().first?.timeline.first?.date, earlier)
    }

    func testTimelineSyncSettlesWithoutDuplicatesOrRepeatedRecipePushes() async throws {
        var recipe = Recipe(title: "Pasta", steps: ["Boil."])
        recipe.timeline = [TimelineEvent(date: earlier, note: "First")]
        try save(recipe)
        mealie.add(name: "Stew", steps: ["Simmer."])
        mealie.addTimelineEvent(recipe: "Stew", message: "Hearty", date: earlier)
        let sync = makeSync()
        try await sync.sync()
        try await sync.sync()
        let report = try await sync.sync()
        XCTAssertFalse(report.changedAnything, "\(report)")
        XCTAssertEqual(mealie.timelineMessages(of: "Pasta"), ["First"])
        XCTAssertEqual(try recipes().first { $0.title == "Stew" }?.timeline.count, 1)
    }

    func testAnEventAlreadyInBothPlacesIsNotDuplicated() async throws {
        var recipe = Recipe(title: "Pasta", steps: ["Boil."])
        recipe.timeline = [TimelineEvent(date: earlier, note: "Same night")]
        try save(recipe)
        mealie.add(name: "Pasta", steps: ["Boil."])
        mealie.addTimelineEvent(recipe: "Pasta", message: "Same night", date: earlier)
        try await makeSync().sync()
        XCTAssertEqual(mealie.timelineMessages(of: "Pasta"), ["Same night"])
        XCTAssertEqual(try recipes().first?.timeline.count, 1)
    }

    func testRemovingAnEventOnOneSideLeavesTheOtherSideAlone() async throws {
        var recipe = Recipe(title: "Pasta", steps: ["Boil."])
        recipe.timeline = [TimelineEvent(date: earlier, note: "One"), TimelineEvent(date: earlier.addingTimeInterval(86_400), note: "Two")]
        try save(recipe)
        try await makeSync().sync()

        var trimmed = try XCTUnwrap(try recipes().first)
        trimmed.timeline.removeAll { $0.note == "One" }
        try save(trimmed)
        for _ in 0..<2 { try await makeSync().sync() }
        XCTAssertEqual(mealie.timelineMessages(of: "Pasta").sorted(), ["One", "Two"])
        XCTAssertEqual(try recipes().first?.timeline.map(\.note), ["Two"])

        mealie.removeTimelineEvents(of: "Pasta")
        for _ in 0..<2 {
            let report = try await makeSync().sync()
            XCTAssertEqual(report.timeline.sent, 0)
        }
        XCTAssertEqual(try recipes().first?.timeline.map(\.note), ["Two"])
    }
}

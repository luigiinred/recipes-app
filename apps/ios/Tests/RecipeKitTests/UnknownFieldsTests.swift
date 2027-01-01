import XCTest
@testable import RecipeKit

/// Files written by a later version of the app keep the fields this version has never heard of.
final class UnknownFieldsTests: XCTestCase {
    private var root: URL!
    private var library: Library { Library(root: root) }
    private let id = UUID(uuidString: "AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA")!
    private let eventID = UUID(uuidString: "EEEEEEEE-EEEE-4EEE-8EEE-EEEEEEEEEEEE")!

    override func setUp() { root = FileManager.default.temporaryDirectory.appendingPathComponent("unknown-\(UUID().uuidString)") }
    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private let extras = [
        #""nutrition":{"calories":402,"protein":39.8,"source":"site","perServing":[1,[2.5,null],{"deep":{"er":[]}}]}"#,
        #""bigInteger":123456789012345678901234567890"#, #""maxUnsigned":18446744073709551615"#, #""minSigned":-9223372036854775808"#,
        #""precise":3.14159265358979323846"#, #""tiny":0.0000001"#, #""flag":false"#, #""one":1"#, #""nothing":null"#,
        #""emptyObject":{}"#, #""emptyList":[]"#, #""emptyText":"""#, #""dateLike":"2026-01-01T00:00:00.123Z""#,
        #""クッキング 🍲":"crème \"brûlée\"\n/ 👩‍🍳""#,
    ]

    private func future(title: String = "Soup", updatedAt: String = "2026-01-01T00:00:00Z", extras: [String]? = nil) -> String {
        let fields = [
            #""id":"\#(id.uuidString)""#, #""title":"\#(title)""#, #""servings":4"#, #""ingredients":["1 onion","2 carrots"]"#, #""steps":["Simmer."]"#,
            #""ingredientSections":[{"title":"Base","start":0,"color":"red"}]"#,
            #""timeline":[{"id":"\#(eventID.uuidString)","date":"2026-01-01T00:00:00Z","note":"Good","photos":["a",7]}]"#,
            #""createdAt":"2026-01-01T00:00:00Z""#, #""updatedAt":"\#(updatedAt)""#,
        ]
        return "{" + (fields + (extras ?? self.extras)).joined(separator: ",") + "}"
    }

    private func write(_ text: String, to folder: String = "Recipes", id: UUID? = nil) throws {
        let url = file(folder, id)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func file(_ folder: String = "Recipes", _ id: UUID? = nil) -> URL {
        root.appendingPathComponent("\(folder)/\((id ?? self.id).uuidString.lowercased()).json")
    }

    private func object(_ data: Data) throws -> [String: Any] { try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any]) }
    private func saved(_ folder: String = "Recipes", _ id: UUID? = nil) throws -> [String: Any] { try object(Data(contentsOf: file(folder, id))) }

    private func assertKept(_ object: [String: Any], nested: Bool = true, line: UInt = #line) throws {
        let expected = try self.object(Data(("{" + extras.joined(separator: ",") + "}").utf8))
        for (key, value) in expected { XCTAssertEqual(object[key] as? NSObject, value as? NSObject, key, line: line) }
        guard nested else { return }
        XCTAssertEqual((object["ingredientSections"] as? [[String: Any]])?.first?["color"] as? String, "red", line: line)
        XCTAssertEqual((object["timeline"] as? [[String: Any]])?.first?["photos"] as? NSArray, ["a", 7], line: line)
    }

    private func edit(_ change: (inout Recipe) -> Void) throws {
        var recipe = try XCTUnwrap(library.recipes.list().first)
        change(&recipe)
        try library.recipes.save(recipe)
    }

    func testEveryKindOfValueComesBackAsItWas() throws {
        try write(future())
        try edit { _ in }
        try assertKept(saved())
        let text = try String(contentsOf: file(), encoding: .utf8)
        for number in ["false", "123456789012345678901234567890", "18446744073709551615", "-9223372036854775808", "3.14159265358979323846"] {
            XCTAssertTrue(text.contains(" : \(number)"), number)
        }
    }

    func testANumberTooLargeToHoldDoesntHideTheRecipe() throws {
        try write(future(extras: [#""huge":1e400"#, #""large":1e200"#]))
        try edit { $0.isFavorite = true }
        XCTAssertEqual(try saved()["large"] as? Double, 1e200)
    }

    func testEditsKeepThem() throws {
        let edits: [(inout Recipe) -> Void] = [
            { $0.title = "Stew" }, { $0.tags = ["Dinner"] }, { $0.isFavorite = true }, { $0.rating = 5 }, { $0.wantToCook = true; $0.queuedAt = Date() },
            { $0.timeline.append(TimelineEvent(note: "Again")) }, { $0.ingredients.insert("salt", at: 1); $0.steps.append("Serve.") },
        ]
        try write(future())
        for change in edits {
            try edit(change)
            try assertKept(saved())
        }
        XCTAssertEqual(try saved()["title"] as? String, "Stew")
    }

    func testAClearedFieldStaysCleared() throws {
        try write(future())
        try edit { $0.servings = nil }
        XCTAssertNil(try saved()["servings"])
        try edit { $0.isFavorite = true }
        XCTAssertNil(try saved()["servings"])
        try assertKept(saved())
    }

    func testSavingAnOlderCopyKeepsWhatTheFileHas() throws {
        let old = Recipe(id: id, title: "Old", servings: nil)
        try write(future())
        try library.recipes.save(old)
        XCTAssertEqual(try saved()["title"] as? String, "Old")
        XCTAssertNil(try saved()["servings"])
        try assertKept(saved(), nested: false)
    }

    func testAnIncomingValueWinsOverTheFiles() throws {
        try write(future(extras: [#""nutrition":{"calories":1}"#, #""other":true"#]))
        let incoming = try RecipeCoding.makeDecoder().decode(Recipe.self, from: Data(future(extras: [#""nutrition":{"calories":2}"#]).utf8))
        try library.recipes.save(incoming)
        XCTAssertEqual(try saved()["nutrition"] as? NSDictionary, ["calories": 2])
        XCTAssertEqual(try saved()["other"] as? Bool, true)
    }

    func testSavingAgainWritesTheSameBytes() throws {
        try write(future())
        let encoder = RecipeCoding.makeEncoder(), decoder = RecipeCoding.makeDecoder()
        let first = try encoder.encode(decoder.decode(Recipe.self, from: Data(contentsOf: file())))
        let recipe = try decoder.decode(Recipe.self, from: first)
        XCTAssertEqual(try encoder.encode(recipe), first)
        XCTAssertEqual(recipe, try decoder.decode(Recipe.self, from: first))
        XCTAssertEqual(recipe.hashValue, try decoder.decode(Recipe.self, from: first).hashValue)
        try assertKept(object(first))
    }

    func testAChangeToOnlyAnUnknownFieldIsNoticed() throws {
        let decoder = RecipeCoding.makeDecoder()
        let one = try decoder.decode(Recipe.self, from: Data(future(extras: [#""nutrition":{"calories":1}"#]).utf8))
        let two = try decoder.decode(Recipe.self, from: Data(future(extras: [#""nutrition":{"calories":2}"#]).utf8))
        XCTAssertNotEqual(one, two)
    }

    func testARecipeWithoutThemEncodesAsItAlwaysHas() throws {
        let date = Date(timeIntervalSince1970: 1_767_225_600)
        let full = Recipe(
            id: id, title: "Soup/Stew", summary: "Warm", servings: 4, prepMinutes: 5, cookMinutes: 20, ingredients: ["1 onion"],
            ingredientSections: [IngredientSection(title: "Base", start: 0)], steps: ["Chop.", "Simmer."], stepTimestamps: [nil, 42], stepImages: [eventID, nil],
            tags: ["Dinner"], sourceURL: "https://example.com/a", imageURL: "https://example.com/b.jpg", notes: "Good", isFavorite: true, rating: 5,
            wantToCook: true, queuedAt: date, timeline: [TimelineEvent(id: eventID, date: date, note: "Again")], createdAt: date, updatedAt: date
        )
        let encoder = RecipeCoding.makeEncoder()
        XCTAssertEqual(ServerSync.sha256(try encoder.encode(full)), "e46fd34bbaea626dd26f0328d5be6e17cfb8f2d996d2a7e5d99993be205e6be5")
        XCTAssertEqual(ServerSync.sha256(try encoder.encode(Recipe(id: id, title: "Toast", createdAt: date, updatedAt: date))), "b7f53edcf747adf89b1830efb525a44d382800d0685565eb511dff666e450724")
        XCTAssertEqual(try RecipeCoding.makeDecoder().decode(Recipe.self, from: encoder.encode(full)), full)
        let properties = Set(Mirror(reflecting: full).children.compactMap(\.label)).subtracting(["unknownFields"])
        var credited = full
        credited.sourceName = "Salt and Stove"
        XCTAssertEqual(Set(try object(encoder.encode(credited)).keys), properties)
    }

    func testSnapshotAndExportKeepThem() throws {
        try write(future())
        let recipes = try library.recipes.list()
        let cache = LocalLibraryCache(directory: root.appendingPathComponent("Cache"))
        let snapshot = LibrarySnapshot(root: root, isICloud: false, recipes: recipes, mealPlan: [], upNextNotes: [], groceries: [], feeds: [],
                                       categoryOrder: [], imageStamps: [:], stepImageStamps: [:])
        try cache.save(snapshot)
        let loaded = try XCTUnwrap(cache.loadSnapshot())
        XCTAssertEqual(loaded, snapshot)
        try assertKept(object(RecipeCoding.makeEncoder().encode(loaded.recipes[0])))

        let export = try library.export().jsonData()
        try assertKept(XCTUnwrap((object(export)["recipes"] as? [[String: Any]])?.first))
        let restored = try RecipeCoding.makeDecoder().decode(LibraryExport.self, from: export).recipes[0]
        try assertKept(object(RecipeCoding.makeEncoder().encode(restored)))
    }

    func testRemovingDuplicatesAndCopyingKeepThem() throws {
        try write(future())
        let other = UUID()
        let kept = Recipe(id: other, title: "Soup", ingredients: ["1 onion", "2 carrots"], steps: ["Simmer."], createdAt: .distantPast)
        try library.recipes.save(kept)
        XCTAssertEqual(try library.removeDuplicates(), 1)
        XCTAssertEqual(try library.recipes.list().map(\.id), [other])
        try assertKept(saved("Recipes", other))
        let copy = MealieBrowser.copy(of: try library.recipes.list()[0])
        try assertKept(object(RecipeCoding.makeEncoder().encode(copy)), nested: false)
    }

    func testCleanupKeepsThem() async throws {
        try write(future())
        let recipe = try library.recipes.list()[0]
        let cleanup = await RecipeCleanup.suggest(for: recipe)
        try assertKept(object(RecipeCoding.makeEncoder().encode(cleanup.applying(Set(cleanup.changes.map(\.kind))))))
    }

    func testMealieEditsAndTimelineKeepThem() async throws {
        try write(future())
        let mealie = FakeMealie()
        let sync = MealieSync(library: library, server: URL(string: "http://mealie.test")!, api: mealie, stateURL: root.appendingPathComponent("state.json"), options: .init())
        try await sync.sync()
        mealie.edit("Soup") { $0["description"] = "From Mealie" }
        try await sync.sync()
        XCTAssertEqual(try saved()["summary"] as? String, "From Mealie")
        try assertKept(saved())
        mealie.addTimelineEvent(recipe: "Soup", message: "Yum", date: Date(timeIntervalSince1970: 1_767_000_000))
        try await sync.sync()
        XCTAssertEqual((try saved()["timeline"] as? [Any])?.count, 2)
        try assertKept(saved())
        let report = try await sync.sync()
        XCTAssertFalse(report.changedAnything, "\(report)")
    }

    func testOtherDocumentsKeepThem() throws {
        let day = MealPlanEntry(id: id, title: "Soup", day: "2026-01-01", position: 1)
        let item = GroceryItem(id: id, name: "onion", reminderID: "r"), note = UpNextNote(id: id, title: "eggs"), feed = Feed(id: id, url: "https://example.com", title: "Blog")
        func check<Item>(_ store: DocumentStore<Item>, _ item: Item, _ change: (inout Item) -> Void, cleared: String? = nil) throws {
            try store.save(item)
            let folder = store.directory.lastPathComponent
            let plain = try String(contentsOf: file(folder), encoding: .utf8)
            try write(plain.dropLast(2) + "," + extras.joined(separator: ",") + "}", to: folder)
            var changed = try XCTUnwrap(store.list().first)
            change(&changed)
            try store.save(changed)
            try assertKept(saved(folder), nested: false)
            if let cleared { XCTAssertNil(try saved(folder)[cleared], folder) }
        }
        try check(library.mealPlan, day, { $0.day = "2026-01-02"; $0.position = nil }, cleared: "position")
        try check(library.groceries, item, { $0.isChecked = true; $0.reminderID = nil }, cleared: "reminderID")
        try check(library.upNextNotes, note, { $0.title = "milk" })
        try check(library.feeds, feed, { $0.title = "News" })
    }
}

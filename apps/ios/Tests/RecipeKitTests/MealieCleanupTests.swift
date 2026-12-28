import XCTest
@testable import RecipeKit

final class MealieCleanupTests: XCTestCase {
    private let flour = ["1 Cup Flour"]
    private let demo = ["Recipe steps as well as other fields"]

    private func seeded() -> FakeMealie {
        let mealie = FakeMealie()
        mealie.add(name: "Pasta", ingredients: ["1 lb pasta"], steps: ["Boil."])
        mealie.add(name: "Pasta (2)", ingredients: flour, steps: demo)
        mealie.add(name: "Pasta (2) (3)", ingredients: flour, steps: demo)
        mealie.add(name: "Soup", ingredients: flour, steps: demo)
        mealie.add(name: "Stew (2)", ingredients: ["beef"], steps: ["Simmer."])
        return mealie
    }

    func testOnlyPlaceholdersWithARealRecipeOfTheSameNameAreCandidates() async throws {
        let (plan, backup) = try await MealieCleanup(api: seeded()).plan()
        XCTAssertEqual(plan.total, 5)
        XCTAssertEqual(plan.duplicates.map(\.name).sorted(), ["Pasta (2)", "Pasta (2) (3)"])
        XCTAssertEqual(Set(plan.duplicates.map(\.originalSlug)), ["pasta"])
        XCTAssertEqual(plan.unmatchedPlaceholders, ["soup"])
        XCTAssertEqual(backup.count, 5)
    }

    func testApplyBacksUpEverythingThenDeletesOnlyTheDuplicates() async throws {
        let mealie = seeded()
        let cleanup = MealieCleanup(api: mealie)
        let (plan, backup) = try await cleanup.plan()
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("mealie-backup-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let deleted = try await cleanup.apply(plan, backup: backup, to: file)
        XCTAssertEqual(deleted, 2)
        XCTAssertEqual(mealie.recipeNames, ["Pasta", "Soup", "Stew (2)"])
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [[String: Any]])
        XCTAssertEqual(saved.count, 5)
    }

    func testARecipeEditedByHandIsNeverAPlaceholder() async throws {
        let mealie = FakeMealie()
        mealie.add(name: "Pasta", ingredients: ["1 lb pasta"], steps: ["Boil."])
        mealie.add(name: "Pasta (2)", ingredients: flour, steps: demo)
        mealie.edit("Pasta (2)") { $0["orgURL"] = "https://example.com/pasta" }
        let (plan, _) = try await MealieCleanup(api: mealie).plan()
        XCTAssertTrue(plan.duplicates.isEmpty)
    }
}

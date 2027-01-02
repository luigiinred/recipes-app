import XCTest
@testable import RecipeKit

final class ShelfTests: XCTestCase {
    private func recipe(_ title: String, _ ingredients: [String] = [], tags: [String] = [], summary: String = "", created: TimeInterval = 0) -> Recipe {
        Recipe(title: title, summary: summary, ingredients: ingredients, tags: tags, createdAt: Date(timeIntervalSince1970: created))
    }

    private func found(_ shelf: String, _ recipes: [Recipe]) -> [String] { RecipeTags.belonging(on: shelf, among: recipes).map(\.title) }
    private func found(_ shelf: String, _ titles: String...) -> [String] { found(shelf, titles.map { recipe($0) }) }

    // MARK: Offering recipes

    func testFindsSoupsByTheirNames() {
        XCTAssertEqual(
            found("Soups", "Creamy Tomato Soup", "Clam Chowder", "Beef Stew", "Turkey Chili", "Miso Ginger Noodle Soup", "Soup Joumou", "French Onion Soup Recipe"),
            ["Beef Stew", "Clam Chowder", "Creamy Tomato Soup", "French Onion Soup Recipe", "Miso Ginger Noodle Soup", "Soup Joumou", "Turkey Chili"]
        )
    }

    func testLeavesOutWhatOnlyMentionsSoup() {
        XCTAssertEqual(found("Soups", "Chili Garlic Shrimp", "Soup Dumplings", "French Onion Soup Pasta", "Grilled Cheese with Tomato Soup"), [])
        XCTAssertEqual(found("Soups", [
            recipe("Pot Roast Dinner", ["1 packet onion soup mix"]), recipe("Crusty Rolls", summary: "Great with soup."), recipe("Chicken Bake", ["1 can cream of mushroom soup"]),
        ]), [])
    }

    func testNamesThatAreNotFoodFindNothing() {
        let all = [recipe("Family Recipes Cake", ["beef"], summary: "A weeknight family favorite"), recipe("Camping Chili"), recipe("Christmas Cookies"), recipe("Italian Dinner")]
        for name in ["Family Recipes", "Weeknight", "Camping", "Christmas", "Italian", "Favorites", "Dinner", "Lunch", "Vegetarian", "Vegan", "To Try", ""] {
            XCTAssertEqual(found(name, all), [], name)
        }
    }

    func testDessertsAreSweet() {
        XCTAssertEqual(found("Desserts", "Apple Pie", "Chocolate Chip Cookies", "New York Cheesecake", "Banana Pudding"),
                       ["Apple Pie", "Banana Pudding", "Chocolate Chip Cookies", "New York Cheesecake"])
        XCTAssertEqual(found("Desserts", "Chicken Pot Pie", "Shepherd's Pie", "Crab Cakes", "Yorkshire Pudding", "Rice Cakes", "Potato Pancakes"), [])
    }

    func testSaladsAreNotDressings() {
        XCTAssertEqual(found("Salads", "Caprese Salad", "Egg Salad", "Ranch Dressing", "Salad Dressing", "Steak with Salad"), ["Caprese Salad", "Egg Salad"])
    }

    func testMainIngredients() {
        let recipes = [
            recipe("Sunday Roast", ["4 lb beef chuck"]), recipe("Steak Frites", ["2 sirloin steaks"]), recipe("Turkey Burgers", ["1 lb ground turkey"]),
            recipe("Veggie Burger", ["1 can black beans"]), recipe("Cauliflower Steak", ["1 cauliflower"]), recipe("French Onion Soup", ["4 cups beef broth"]),
            recipe("Smash Burger", ["1 lb ground beef"]), recipe("Beef Tacos"), recipe("Gravy", ["1 tsp beef bouillon powder"]),
        ]
        XCTAssertEqual(found("Beef", recipes), ["Beef Tacos", "Smash Burger", "Steak Frites", "Sunday Roast"])
        XCTAssertEqual(found("Chicken", "Chicken Noodle Soup"), ["Chicken Noodle Soup"])
        XCTAssertEqual(found("Pasta", "Chicken Noodle Soup"), [])
        XCTAssertEqual(found("Beans", [recipe("Green Beans Almondine"), recipe("Panna Cotta", ["1 vanilla bean"]), recipe("Black Bean Soup")]), ["Black Bean Soup"])
        XCTAssertEqual(found("Eggs", [recipe("Egg Fried Rice"), recipe("Spinach Quiche"), recipe("Pound Cake", ["4 eggs"])]), ["Spinach Quiche"])
    }

    func testShelvesNamedAfterOtherFoods() {
        XCTAssertEqual(found("Cookies", "Oatmeal Cookies", "Cookie Dough Ice Cream", "Snickerdoodles"), ["Oatmeal Cookies"])
        XCTAssertEqual(found("Curries", "Thai Red Curry", "Chicken Curry", "Curry Powder Popcorn"), ["Chicken Curry", "Thai Red Curry"])
        XCTAssertEqual(found("Pizza", "Margherita Pizza", "Pizza Sauce"), ["Margherita Pizza"])
        XCTAssertEqual(found("Soups & Stews", "Beef Stew", "Lentil Soup", "Apple Pie"), ["Beef Stew", "Lentil Soup"])
        XCTAssertEqual(found("Mac and Cheese", "Mac and Cheese", "Cheese Board"), ["Mac and Cheese"])
        XCTAssertEqual(found("Birthday Cakes", "Chocolate Cake", "Birthday Cake"), ["Birthday Cake"])
    }

    func testLeavesOutWhatIsThereOrDeclined() {
        let filed = recipe("Tomato Soup", tags: ["Soups"]), nested = recipe("Pea Soup", tags: ["Dinner/Soups/Cold"]), loose = recipe("Corn Chowder"), no = recipe("Bean Stew")
        let all = [filed, nested, loose, no]
        XCTAssertEqual(RecipeTags.belonging(on: "Soups", among: all, except: [no.id]).map(\.title), ["Corn Chowder", "Pea Soup"])
        XCTAssertEqual(RecipeTags.belonging(on: "Dinner/Soups", among: all, except: [no.id]).map(\.title), ["Corn Chowder", "Tomato Soup"])
    }

    // MARK: Declined

    func testRemembersWhatWasDeclined() {
        let a = UUID(), b = UUID()
        var declined = DeclinedForShelves()
        declined.decline([a, b], for: "Soups")
        declined.decline([a], for: "Dinner/Soups")
        XCTAssertEqual(DeclinedForShelves(rawValue: declined.rawValue), declined)
        XCTAssertEqual(declined["soups"], [a, b])
        declined.restore([b], for: "Soups")
        XCTAssertEqual(declined["Soups"], [a])
        declined.rename("Dinner", to: "Mains")
        XCTAssertEqual(declined["Mains/Soups"], [a])
        XCTAssertEqual(declined["Dinner/Soups"], [])
        declined.rename("Mains/Soups", to: "Soups")
        XCTAssertEqual(declined["Soups"], [a])
        declined.restore([a], for: "Soups")
        XCTAssertEqual(declined, DeclinedForShelves())
        XCTAssertEqual(DeclinedForShelves(rawValue: "nonsense"), DeclinedForShelves())
    }

    // MARK: Headings

    func testMonths() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        func date(_ year: Int, _ month: Int, _ day: Int) -> TimeInterval { calendar.date(from: DateComponents(year: year, month: month, day: day))!.timeIntervalSince1970 }
        let recipes = [recipe("Old", created: date(2025, 3, 9)), recipe("First", created: date(2026, 3, 1)), recipe("Last", created: date(2026, 3, 31)), recipe("New", created: date(2026, 4, 1))]
        let sections = ShelfSection.months(recipes, now: Date(timeIntervalSince1970: date(2026, 4, 2)), calendar: calendar, locale: Locale(identifier: "en_US"))
        XCTAssertEqual(sections.map(\.title), ["April", "March", "March 2025"])
        XCTAssertEqual(sections.map { $0.recipes.map(\.title) }, [["New"], ["Last", "First"], ["Old"]])
        XCTAssertEqual(Set(sections.map(\.id)).count, 3)
    }

    func testLetters() {
        let sections = ShelfSection.letters(["banana bread", "Éclairs", "Egg Salad", "7-Layer Dip", "“Best” Brownies", "Apple Pie", "!!!"].map { recipe($0) })
        XCTAssertEqual(sections.map(\.title), ["A", "B", "E", "#"])
        XCTAssertEqual(sections[1].recipes.count, 2)
        XCTAssertEqual(sections[2].recipes.map(\.title), ["Éclairs", "Egg Salad"])
        XCTAssertEqual(sections[3].recipes.count, 2)
    }

    func testViewed() {
        let a = recipe("A", created: 1), b = recipe("B", created: 2), c = recipe("C", created: 3), d = recipe("D", created: 4)
        var opened = RecentlyOpened(rawValue: a.id.uuidString)
        opened.open(UUID())
        opened.open(c.id)
        let sections = ShelfSection.viewed([a, b, c, d], opened: opened, rest: "Not viewed yet")
        XCTAssertEqual(sections.map(\.title), [nil, "Not viewed yet"])
        XCTAssertEqual(sections.map { $0.recipes.map(\.title) }, [["C", "A"], ["D", "B"]])
        XCTAssertEqual(ShelfSection.viewed([b], opened: opened, rest: "Not viewed yet").map(\.title), ["Not viewed yet"])
        XCTAssertEqual(ShelfSection.viewed([a], opened: opened, rest: "Not viewed yet").map(\.title), [nil])
    }

    func testLettersFitAnyHeight() {
        for height in [0, -20, 0.001, 90, 400, 4000, .infinity, .nan] as [Double] {
            for count in [0, 1, 26] {
                let scale = LetterScale(height: height, count: count)
                XCTAssertTrue(scale.row >= 1 && scale.row <= 24 && scale.step >= 1, "\(height), \(count)")
                XCTAssertEqual(scale.index(at: -50), count == 0 ? nil : 0)
                XCTAssertEqual(scale.index(at: .infinity), count == 0 ? nil : count - 1)
                XCTAssertNil(scale.index(at: .nan))
            }
        }
        let short = LetterScale(height: 130, count: 26)
        XCTAssertEqual(short.step, 3)
        XCTAssertEqual((0..<26).map { short.index(at: short.middle(of: $0)) }, Array(0..<26))
    }
}

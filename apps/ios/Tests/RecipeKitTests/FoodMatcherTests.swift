import Foundation
import RecipeKit
import Testing

@Suite("Food matching")
struct FoodMatcherTests {
    private func food(_ title: String, _ ingredients: [String] = [], tags: [String] = [], id: UUID = UUID()) -> Food {
        FoodMatcher.match(Recipe(id: id, title: title, ingredients: ingredients, tags: tags))
    }

    @Test("a food inside a longer word isn't that food", arguments: [
        "Eggplant", "Butternut", "Peanut Brittle", "Chickpea", "Buttermilk", "Corned", "Hamlet", "Grapefruit", "Peppercorn", "Ricer", "Lemongrass", "Garlicky", "Codfather", "Horseradish",
    ])
    func wholeWords(_ title: String) {
        #expect(FoodMatcher.food(named: title) == nil)
    }

    @Test("a phrase that only mentions a food isn't that food", arguments: [
        "fish sauce", "oyster sauce", "chicken stock", "beef broth", "garlic powder", "rice vinegar", "black pepper", "ground pepper", "red pepper flakes",
        "corn starch", "bread flour", "black-eyed peas", "lemon extract", "egg wash", "red curry paste",
    ])
    func seasonings(_ item: String) {
        #expect(FoodMatcher.food(named: item) == nil)
    }

    @Test("titles", arguments: [
        ("Shakshuka", Food.egg),
        ("Miso Ginger Noodle Soup", .bowl),
        ("Chicken Noodle Soup", .bowl),
        ("Roasted Butternut Squash Soup", .bowl),
        ("Mushroom Fried Rice", .bowl),
        ("Slow-Braised Beef", .steak),
        ("Steak and Eggs", .steak),
        ("Burrata in Tomato Sauce", .cheese),
        ("Salmon with Lemon", .fish),
        ("Lemon and Garlic Chicken", .drumstick),
        ("Garlic White Wine Clams", .clam),
        ("Pappardelle with Mushrooms and Sage", .farfalle),
        ("Pesto Pasta Salad", .farfalle),
        ("Mac and Cheese", .farfalle),
        ("Caprese Salad", .tomato),
        ("Spinach and Gruyère Quiche", .egg),
        ("Carrot Cake", .cake),
        ("Lemon Lavender Loaf Cake", .cake),
        ("Chocolate Chip Cookies", .cookie),
        ("Lemon Ricotta Pancakes", .pancakes),
        ("Egg Salad Sandwich", .bread),
        ("Avocado Toast", .avocado),
        ("Smoky Black Bean Chili", .chili),
        ("Shepherd’s Pie", .steak),
        ("Cauliflower Steak", .broccoli),
        ("Stuffed Bell Peppers", .pepper),
        ("Jalapeño Poppers", .chili),
        ("PEAS", .peas),
        ("Strawberry Ice Cream", .cake),
        ("Yorkshire Pudding", .bread),
    ])
    func titles(_ title: String, _ expected: Food) {
        #expect(food(title) == expected)
    }

    @Test("a dessert, drink or breakfast tag decides before the ingredients do")
    func tags() {
        #expect(food("Grandma's Favorite", ["2 eggs"], tags: ["Dessert/Baking"]) == .cake)
        #expect(food("Sunset", ["1 lime"], tags: ["Drinks"]) == .glass)
        #expect(food("Weekday Start", ["1 cup oats"], tags: ["Breakfast"]) == .egg)
        #expect(food("Salmon Hash", tags: ["Breakfast"]) == .fish)
    }

    @Test("the main ingredient wins over the first one")
    func ingredients() {
        #expect(food("Tuesday", ["1 onion, diced", "2 carrots", "1 lb chicken thighs", "8 oz pasta"]) == .drumstick)
        #expect(food("Tuesday", ["1 onion, diced", "4 cups chicken stock", "2 carrots, chopped"]) == .carrot)
        #expect(food("Tuesday", ["2 tbsp olive oil", "3 cloves garlic", "salt and black pepper"]) == .garlic)
        #expect(food("Green Salad", ["1 cucumber, sliced", "1 head lettuce"]) == .cucumber)
        #expect(food("Green Salad", ["1 head lettuce"]) == .radish)
        #expect(food("Tuesday", ["1 cup white wine", "1 lb cod"]) == .fish)
    }

    @Test("with nothing to go on, the same recipe always gets the same food")
    func fallback() {
        let id = UUID(uuidString: "10000000-0000-0000-0000-000000000001")!
        let first = food("Untitled", id: id)
        #expect(first == food("Something Else", ["1 cup water"], id: id))
        let foods = Set((0..<200).map { _ in food("Untitled") })
        #expect(foods == [.tomato, .lemon, .carrot, .radish, .mushroom, .onion, .broccoli, .pepper])
    }

    @Test("shelves take their meal's food, then any food they name")
    func shelves() {
        #expect(FoodMatcher.food(forShelf: "Dinner") == .farfalle)
        #expect(FoodMatcher.food(forShelf: "Lunch Ideas") == .bread)
        #expect(FoodMatcher.food(forShelf: "Soups") == .bowl)
        #expect(FoodMatcher.food(forShelf: "Weeknight") == nil)
    }
}

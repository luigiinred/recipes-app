import Foundation
import RecipeKit
import Testing

@Suite("Food matching")
struct FoodMatcherTests {
    private func food(_ title: String, _ ingredients: [String] = [], tags: [String] = [], id: UUID = UUID()) -> Food {
        FoodMatcher.match(Recipe(id: id, title: title, ingredients: ingredients, tags: tags))
    }

    @Test("a food inside a longer word isn't that food", arguments: [
        "Eggless", "Butterscotch", "Buttermilk", "Corned", "Hamlet", "Grapefruit", "Peppercorn", "Ricer", "Lemongrass", "Garlicky", "Codfather", "Horseradish", "Piecemeal", "Tartar", "Beansprout", "Figaro",
    ])
    func wholeWords(_ title: String) {
        #expect(FoodMatcher.food(named: title) == nil)
    }

    @Test("a phrase that only mentions a food isn't that food", arguments: [
        "fish sauce", "oyster sauce", "chicken stock", "beef broth", "garlic powder", "rice vinegar", "black pepper", "ground pepper", "red pepper flakes",
        "corn starch", "bread flour", "lemon extract", "egg wash", "red curry paste", "coconut milk", "coconut oil", "almond flour", "sesame seeds", "curry leaves", "sour cream",
        "apple cider vinegar", "vanilla bean", "cocktail sauce", "pudding mix",
    ])
    func seasonings(_ item: String) {
        #expect(FoodMatcher.food(named: item) == nil)
    }

    @Test("titles", arguments: [
        ("Shakshuka", Food.shakshuka),
        ("Miso Ginger Noodle Soup", .noodles),
        ("Roasted Butternut Squash Soup", .soup),
        ("Chicken Soup", .vegetableSoup),
        ("Mushroom Fried Rice", .friedRice),
        ("Slow-Braised Beef", .steak),
        ("Steak and Eggs", .steak),
        ("Burrata in Tomato Sauce", .cheese),
        ("Salmon with Lemon", .salmon),
        ("Garlic White Wine Clams", .pot), ("Seared Scallops", .scallop), ("Scalloped Potatoes", .casserole),
        ("Pappardelle with Mushrooms and Sage", .spaghetti),
        ("Pesto Pasta Salad", .farfalle),
        ("Mac and Cheese", .macaroni),
        ("Caprese Salad", .tomato),
        ("Spinach and Gruyère Quiche", .egg),
        ("Chocolate Chip Cookies", .cookie),
        ("Lemon Lavender Loaf Cake", .loafCake),
        ("Banana Bread", .loafCake),
        ("Lemon Ricotta Pancakes", .pancakes),
        ("Egg Salad Sandwich", .sandwich),
        ("Avocado Toast", .avocadoToast),
        ("Shepherd’s Pie", .casserole),
        ("Beef and Mustard Pie", .potPie),
        ("Chicken Pot Pie", .potPie),
        ("Pumpkin Pie", .pieSlice),
        ("Cauliflower Steak", .cauliflower),
        ("Spaghetti Squash", .squash),
        ("Zucchini Noodles", .zucchini),
        ("Stuffed Bell Peppers", .stuffedPepper),
        ("Jalapeño Poppers", .chili),
        ("Lettuce Wraps", .greens),
        ("Crab Cakes", .crab),
        ("Beef Taco Soup", .soup),
        ("Chicken Tikka Masala", .curry),
        ("Deviled Eggs", .boiledEgg),
        ("Fruit Salad", .watermelon),
        ("Peanut Butter Cookies", .cookie),
        ("Vegan Chocolate Cake", .chocolateCake),
        ("Carrot Cake", .cake),
        ("Yorkshire Puddings", .biscuits),
        ("Orange Rolls", .cinnamonRoll),
        ("Curry Roasted Carrots", .carrot),
        ("Tom Kha Gai", .vegetableSoup),
        ("Tomato Basil No Knead Bread", .loaf),
        ("Southwest Breakfast Scramble", .egg),
        ("Tofu Scramble", .tofu),
        ("Chocolate No-Bake Cheesecake", .cheesecake),
        ("PEAS", .peas),
        ("Strawberry Ice Cream", .iceCream),
        ("Yorkshire Pudding", .biscuits),
    ])
    func titles(_ title: String, _ expected: Food) {
        #expect(FoodMatcher.food(named: title) == expected)
    }

    @Test("chili is a dish at the end of a name and a pepper anywhere else")
    func chili() {
        #expect(food("Smoky Black Bean Chili") == .chiliBowl)
        #expect(food("Turkey Chili with Cornbread") == .chiliBowl)
        #expect(food("Chili Garlic Shrimp") == .shrimp)
        #expect(FoodMatcher.food(named: "chili") == .chili)
        #expect(food("Tuesday", ["1 red chili, sliced"]) == .chili)
    }

    private static let variants: [String: Set<Food>] = [
        "Carrot Cake": [.cake, .layerCake], "Lemon and Garlic Chicken": [.drumstick, .roastChicken], "Weeknight Pasta": [.farfalle, .penne, .spaghetti],
        "Green Salad": [.salad, .saladPlate], "White Pizza": [.pizza, .pizzaWhole],
    ]

    @Test("a word with several drawings spreads them over a library, and one recipe keeps its own", arguments: variants.keys)
    func variants(_ title: String) {
        let ids = (0..<200).map { _ in UUID() }
        #expect(Set(ids.map { food(title, id: $0) }) == Self.variants[title])
        for id in ids.prefix(20) { #expect(food(title, id: id) == food(title, ["1 cup water"], id: id)) }
    }

    @Test("a tag that names a dish decides before the ingredients do")
    func dishTags() {
        #expect(food("Nonna's", ["1 lb beef"], tags: ["Mains/Lasagna"]) == .lasagna)
        #expect(food("Nonna's", ["1 lb beef"], tags: ["Italian"]) == .steak)
    }

    @Test("a dessert, drink or breakfast tag decides before the ingredients do")
    func tags() {
        #expect(food("Grandma's Favorite", ["2 eggs"], tags: ["Dessert/Baking"]) == .cake)
        #expect(food("Sunset", ["1 lime"], tags: ["Drinks"]) == .glass)
        #expect(food("Weekday Start", ["1 cup oats"], tags: ["Breakfast"]) == .egg)
        #expect(food("Salmon Hash", tags: ["Breakfast"]) == .salmon)
        #expect(food("Sunset", tags: ["Cocktails"]) == .cocktail)
    }

    @Test("the main ingredient wins over the first one")
    func ingredients() {
        #expect(food("Tuesday", ["1 onion, diced", "2 carrots", "1 lb chicken drumsticks", "8 oz pasta"]) == .drumstick)
        #expect(food("Tuesday", ["1 onion, diced", "4 cups chicken stock", "2 carrots, chopped"]) == .carrot)
        #expect(food("Tuesday", ["2 tbsp olive oil", "3 cloves garlic", "salt and black pepper"]) == .garlic)
        #expect(food("Tuesday", ["1 can coconut milk", "1 head broccoli"]) == .broccoli)
        #expect(food("Tuesday", ["1 cup white wine", "1 lb cod"]) == .fish)
    }

    @Test("with nothing to go on, the same recipe always gets the same food")
    func fallback() {
        let id = UUID(uuidString: "10000000-0000-0000-0000-000000000001")!
        let first = food("Untitled", id: id)
        #expect(first == food("Something Else", ["1 cup water"], id: id))
        let foods = Set((0..<200).map { _ in food("Untitled") })
        #expect(foods == [.pot, .skillet, .whisk, .herbs])
    }

    @Test("shelves take their meal's food, then any food they name")
    func shelves() {
        #expect(FoodMatcher.food(forShelf: "Dinner") == .farfalle)
        #expect(FoodMatcher.food(forShelf: "Lunch Ideas") == .sandwich)
        #expect(FoodMatcher.food(forShelf: "Soups") == .soup)
        #expect(FoodMatcher.food(forShelf: "Weeknight") == nil)
    }
}

import Foundation

/// Picks the drawing for a recipe that has no photo. Only whole words count, since a wrong food is worse than a plain one.
public enum FoodMatcher {
    public static func match(_ recipe: Recipe) -> Food {
        let title = hits(in: recipe.title)
        if let food = title.first(where: { $0.role < .plain })?.food { return food }
        for component in recipe.tags.flatMap(CategoryTree.components) {
            if let food = course(component) { return food }
        }
        let ingredients = recipe.ingredients.flatMap { line in
            hits(in: Ingredient(parsing: line).item).filter { $0.food != .glass && $0.role < .plain }
        }
        if let food = ingredients.filter({ $0.role < .aromatic }).min(by: { $0.ingredientRank < $1.ingredientRank })?.food { return food }
        if let food = title.first?.food ?? ingredients.first?.food { return food }
        return fallback[Int(stableHash(recipe.id) % UInt64(fallback.count))]
    }

    /// The food named in a few words, such as a planned note or a grocery, or nil when they name none.
    public static func food(named text: String) -> Food? { hits(in: text).first?.food }

    /// The food for a shelf of recipes named after a meal or a course.
    public static func food(forShelf name: String) -> Food? {
        words(in: name).lazy.compactMap { shelves[$0] }.first ?? food(named: name)
    }

    /// The same number on every launch and device, unlike `hashValue`.
    public static func stableHash(_ id: UUID) -> UInt64 {
        withUnsafeBytes(of: id.uuid) { bytes in
            bytes.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
        }
    }

    // MARK: Words

    /// How much a word says about the dish: "soup" outranks "chicken", which outranks "garlic", which outranks "salad".
    private enum Role: Int, Comparable {
        case dish, fish, poultry, meat, pasta, rice, egg, cheese, vegetable, aromatic, plain

        static func < (a: Role, b: Role) -> Bool { a.rawValue < b.rawValue }
    }

    private struct Hit {
        let food: Food
        let role: Role

        /// A dish named in an ingredient line, like "noodles", counts as what it's made of.
        var ingredientRank: Int {
            guard role == .dish else { return role.rawValue }
            return switch food {
            case .farfalle: Role.pasta.rawValue
            case .bowl: Role.rice.rawValue
            default: Role.vegetable.rawValue + 1
            }
        }
    }

    /// Best first. What comes before "with" or "in" names the dish, so "Salmon with Lemon" is a fish.
    private static func hits(in text: String) -> [Hit] {
        let words = words(in: text)
        var found: [(hit: Hit, aside: Bool, place: Int)] = []
        var aside = false
        var index = 0
        while index < words.count {
            if index > 0, asides.contains(words[index]) { aside = true }
            guard let (length, hit) = phrase(in: words, at: index) else { index += 1; continue }
            let next = index + length
            if let hit, next == words.count || !extracts.contains(words[next]) { found.append((hit, aside, index)) }
            index = next
        }
        return found.sorted { a, b in
            if a.aside != b.aside { return !a.aside }
            if a.hit.role != b.hit.role { return a.hit.role < b.hit.role }
            return a.hit.role == .dish ? a.place > b.place : a.place < b.place
        }.map(\.hit)
    }

    /// The longest known phrase starting here; its hit is nil when the phrase only looks like a food.
    private static func phrase(in words: [String], at index: Int) -> (length: Int, hit: Hit?)? {
        for length in stride(from: min(longestPhrase, words.count - index), through: 1, by: -1) {
            if let hit = vocabulary[words[index..<(index + length)].joined(separator: " ")] { return (length, hit) }
        }
        return nil
    }

    private static func words(in text: String) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "’", with: "'")
            .split { !$0.isLetter && $0 != "'" }.map(String.init)
    }

    private static func course(_ tag: String) -> Food? {
        words(in: tag).lazy.compactMap { courses[$0] }.first
    }

    private static let fallback: [Food] = [.tomato, .lemon, .carrot, .radish, .mushroom, .onion, .broccoli, .pepper]
    private static let asides: Set<String> = ["with", "in", "on", "over", "from", "for", "topped", "served", "without", "no"]
    /// After a food, these make it a seasoning or a liquid: "chicken stock", "lemon pepper", "garlic powder".
    private static let extracts: Set<String> = [
        "stock", "broth", "bouillon", "powder", "seasoning", "oil", "vinegar", "extract", "flour", "starch", "syrup", "crumbs", "flakes",
        "fat", "paste", "liqueur", "bitters", "salt", "pepper", "free", "knife",
    ]

    private static let courses: [String: Food] = [
        "dessert": .cake, "desserts": .cake, "baking": .cake, "sweets": .cake,
        "drink": .glass, "drinks": .glass, "cocktail": .glass, "cocktails": .glass, "beverage": .glass, "beverages": .glass,
        "breakfast": .egg, "breakfasts": .egg,
    ]

    private static let shelves: [String: Food] = courses.merging([
        "brunch": .avocado, "lunch": .bread, "lunches": .bread, "dinner": .farfalle, "dinners": .farfalle, "mains": .farfalle,
        "snack": .cookie, "snacks": .cookie, "side": .radish, "sides": .radish, "salad": .radish, "salads": .radish,
    ]) { a, _ in a }

    private static let vocabulary: [String: Hit?] = {
        var table: [String: Hit?] = [:]
        func add(_ food: Food?, _ role: Role = .plain, _ phrases: String) {
            for phrase in phrases.split(separator: ",") {
                table[phrase.trimmingCharacters(in: .whitespaces)] = .some(food.map { Hit(food: $0, role: role) })
            }
        }
        add(.bowl, .dish, "soup, soups, stew, stews, chowder, bisque, ramen, pho, curry, curries, laksa, goulash, congee, risotto, paella, biryani, pilaf, jambalaya, gumbo, dal, dahl, fried rice, rice bowl, rice bowls, stir fry, noodle, noodles, egg noodle, egg noodles, rice noodle, rice noodles, udon, soba, pad thai, lo mein, chow mein, oatmeal, porridge, bibimbap, hummus, borscht, gazpacho, minestrone")
        add(.farfalle, .dish, "pasta, spaghetti, farfalle, penne, linguine, fettuccine, tagliatelle, pappardelle, macaroni, mac and cheese, mac cheese, mac n cheese, lasagna, lasagne, rigatoni, gnocchi, orzo, ravioli, tortellini, orecchiette, fusilli, bucatini, ziti, carbonara, cacio e pepe, bolognese")
        add(.cake, .dish, "cake, cakes, cheesecake, cheesecakes, cupcake, cupcakes, pie, pies, tart, tarts, egg tart, egg tarts, cobbler, crumble, trifle, tiramisu, pavlova, pudding, frosting, galette, pound cake, loaf cake, ice cream, gelato, sorbet, mousse, custard, panna cotta, fudge, apple crisp, doughnut, doughnuts, donut, donuts, cinnamon rolls")
        add(.cookie, .dish, "cookie, cookies, brownie, brownies, blondie, blondies, biscotti, shortbread, macaron, macarons, macaroon, macaroons, gingerbread, snickerdoodle, snickerdoodles, scone, scones, muffin, muffins")
        add(.pancakes, .dish, "pancake, pancakes, waffle, waffles, crepe, crepes, hotcake, hotcakes, flapjack, flapjacks, french toast")
        add(.bread, .dish, "bread, breads, sandwich, sandwiches, toast, toasts, toastie, bagel, bagels, baguette, sourdough, focaccia, brioche, ciabatta, naan, pita, flatbread, flatbreads, cornbread, yorkshire pudding, yorkshire puddings, burger, burgers, hamburger, hamburgers, cheeseburger, cheeseburgers, panini, bruschetta, crostini, croissant, croissants, dinner rolls")
        add(.avocado, .dish, "avocado toast, guacamole")
        add(.egg, .dish, "omelette, omelettes, omelet, omelets, frittata, frittatas, quiche, quiches, shakshuka, deviled eggs, eggs benedict, huevos rancheros")
        add(.glass, .dish, "smoothie, smoothies, lemonade, limeade, margarita, margaritas, mojito, mojitos, martini, martinis, spritz, sangria, milkshake, milkshakes, iced tea, hot chocolate, eggnog, egg cream, juice, punch, ginger beer, cocktail, cocktails, mocktail, mocktails")
        add(.jar, .dish, "jam, jams, marmalade, chutney, relish, kimchi, sauerkraut, pickles, pickled cucumbers, granola, vinaigrette, lemon curd")
        add(.steak, .dish, "shepherd's pie, shepherds pie, cottage pie, meat pie, steak pie, meatloaf")
        add(.drumstick, .dish, "pot pie, pot pies, butter chicken")
        add(.clam, .dish, "crab cake, crab cakes")
        add(.fish, .dish, "fish cake, fish cakes, fishcakes, fish and chips")
        add(.bowl, .dish, "rice cake, rice cakes")
        add(.broccoli, .vegetable, "broccoli, broccolini, cauliflower, cauliflower steak, cauliflower steaks, cauliflower rice, cauliflower wings")

        add(.fish, .fish, "fish, salmon, cod, tuna, trout, tilapia, halibut, haddock, mackerel, sardine, sardines, snapper, sea bass, swordfish")
        add(.clam, .fish, "clam, clams, mussel, mussels, scallop, scallops, oyster, oysters, shrimp, shrimps, prawn, prawns, crab, lobster, seafood, shellfish")
        add(.drumstick, .poultry, "chicken, turkey, duck, drumstick, drumsticks, wings, poultry")
        add(.steak, .meat, "beef, steak, steaks, brisket, sirloin, ribeye, short rib, short ribs, ribs, pork, lamb, veal, ham, bacon, sausage, sausages, chorizo, prosciutto, pancetta, meatball, meatballs, carnitas, venison, hot dog, hot dogs, cheesesteak, cheesesteaks, cheese steak")
        add(.bowl, .rice, "rice")
        add(.egg, .egg, "egg, eggs")
        add(.cheese, .cheese, "cheese, cheeses, cheddar, mozzarella, burrata, ricotta, parmesan, feta, gruyere, halloumi, paneer, brie, gouda, mascarpone, pizza, pizzas, quesadilla, quesadillas, fondue")
        add(.tomato, .vegetable, "tomato, tomatoes, caprese, marinara, passata")
        add(.mushroom, .vegetable, "mushroom, mushrooms, oyster mushroom, oyster mushrooms, king oyster mushroom, king oyster mushrooms, portobello, portobellos, shiitake, porcini")
        add(.carrot, .vegetable, "carrot, carrots")
        add(.pepper, .vegetable, "peppers, bell pepper, bell peppers, red pepper, green pepper, yellow pepper, orange pepper, stuffed pepper, roasted pepper, sweet pepper")
        add(.corn, .vegetable, "corn, sweetcorn, popcorn, elote")
        add(.peas, .vegetable, "peas, pea, snap peas, snow peas, edamame")
        add(.avocado, .vegetable, "avocado, avocados")
        add(.cucumber, .vegetable, "cucumber, cucumbers, tzatziki")
        add(.radish, .vegetable, "radish, radishes")
        add(.chili, .vegetable, "chili, chilis, chilies, chilli, chile, chiles, jalapeno, jalapenos, jalapeno pepper, chili pepper, chili peppers, chile pepper")
        add(.strawberry, .vegetable, "strawberry, strawberries")
        add(.berry, .vegetable, "berry, berries, blueberry, blueberries, raspberry, raspberries, blackberry, blackberries, cranberry, cranberries")
        add(.kiwi, .vegetable, "kiwi, kiwis, kiwifruit")

        add(.onion, .aromatic, "onion, onions, shallot, shallots")
        add(.garlic, .aromatic, "garlic")
        add(.lemon, .aromatic, "lemon, lemons, lime, limes")
        add(.basil, .aromatic, "basil, pesto")

        add(.radish, .plain, "salad, salads, slaw")
        add(.jar, .plain, "sauce, sauces, salsa, dressing, syrup, seasoning, spread")
        add(.bread, .plain, "loaf, rolls, buns")
        add(.bowl, .plain, "bowl, bowls")
        add(.glass, .plain, "drink, drinks, soda, tea, coffee, latte")

        add(nil, .plain, "fish sauce, oyster sauce, steak sauce, hot sauce, chili oil, chili sauce, chili garlic sauce, chili crisp, chili powder, egg wash, egg replacer, egg roll wrappers, corn tortilla, corn tortillas, butter beans, black eyed peas, split pea, split peas, chick peas, chick pea, crab apple, crab apples, cream cheese frosting, rice paper, rice wine, rice vinegar, oyster crackers, fish stock, ham hock stock, cake mix, cake flour, bread flour, pie crust, pie dough, tart shell, tart dough, ginger root, lemon pepper, lemon grass, tea towel, tea towels, tea light, soda water, baking soda, coffee filter, onion salt, garlic salt, garlic bread crumbs, chicken of the woods, hen of the woods, cocoa butter, curry powder, curry paste, curry leaf, curry leaves, red curry paste, green curry paste")
        return table
    }()

    private static let longestPhrase = vocabulary.keys.map { $0.split(separator: " ").count }.max() ?? 1
}

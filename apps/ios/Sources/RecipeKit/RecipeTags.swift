import Foundation

/// Something a recipe is, rather than somewhere the cook put it.
public struct RecipeFact: Hashable, Sendable {
    public enum Kind: Sendable { case diet, ingredient }

    public let name: String
    public let kind: Kind
    /// Worked out from the recipe's words, so it can be wrong.
    public let isGuess: Bool

    /// The fact as it may be shown: a guess never reads as a statement.
    public var label: String {
        guard isGuess else { return name }
        return kind == .diet ? "Looks \(name.lowercased())" : "Looks like \(name.lowercased())"
    }

    public init(name: String, kind: Kind, isGuess: Bool) {
        self.name = name
        self.kind = kind
        self.isGuess = isGuess
    }
}

/// Tags are the cook's own words. Nothing here invents one; it finds where existing tags fit a recipe,
/// and which recipes fit a tag that was just made.
public enum RecipeTags {
    private static let meats = Set(["Beef", "Pork", "Chicken", "Turkey", "Lamb", "Fish", "Seafood"])
    private static let starches = Set(["Pasta", "Rice", "Eggs", "Beans"])

    /// Words that point at a main ingredient, matched whole-word against a title or a leading ingredient.
    private static let mainKeywords: [String: [String]] = [
        "Beef": ["beef", "steak", "brisket", "sirloin", "ribeye", "short rib", "short ribs", "meatball", "meatballs", "burger"],
        "Pork": ["pork", "bacon", "ham", "sausage", "sausages", "prosciutto", "pancetta", "chorizo", "carnitas"],
        "Chicken": ["chicken", "drumstick", "drumsticks"],
        "Turkey": ["turkey"],
        "Lamb": ["lamb", "mutton"],
        "Fish": ["fish", "salmon", "cod", "tuna", "trout", "tilapia", "halibut", "haddock", "mackerel", "sardine", "sardines", "anchovy", "anchovies", "snapper", "bass"],
        "Seafood": ["shrimp", "prawn", "prawns", "crab", "lobster", "scallop", "scallops", "mussel", "mussels", "clam", "clams", "squid", "calamari", "oyster", "oysters"],
        "Eggs": ["egg", "eggs", "omelet", "omelette", "frittata", "shakshuka", "quiche"],
        "Pasta": ["pasta", "spaghetti", "penne", "linguine", "fettuccine", "macaroni", "lasagna", "lasagne", "rigatoni", "noodle", "noodles", "ramen", "gnocchi", "orzo"],
        "Rice": ["rice", "risotto", "paella", "biryani", "pilaf"],
        "Beans": ["beans", "bean", "lentil", "lentils", "chickpea", "chickpeas", "dal", "dahl", "hummus"],
        "Tofu": ["tofu", "tempeh", "seitan"],
    ]

    /// Words in a title that point at a course.
    private static let courseKeywords: [String: [String]] = [
        "Breakfast": ["breakfast", "brunch", "pancake", "pancakes", "waffle", "waffles", "granola", "oatmeal", "porridge", "french toast", "muffin", "muffins"],
        "Dessert": ["dessert", "desserts", "cake", "cookie", "cookies", "brownie", "brownies", "pie", "pudding", "ice cream", "cheesecake", "tart", "fudge", "mousse"],
        "Soup": ["soup", "stew", "chowder", "bisque", "chili"],
        "Salad": ["salad", "slaw"],
        "Appetizer": ["appetizer", "appetizers", "starter", "starters", "dip", "hors d'oeuvre"],
        "Side": ["side", "side dish"],
        "Snack": ["snack", "snacks"],
        "Drink": ["drink", "drinks", "cocktail", "smoothie", "beverage", "lemonade"],
        "Lunch": ["lunch", "sandwich", "wrap"],
        "Dinner": ["dinner", "main", "main course", "main dish", "entree", "supper"],
    ]

    /// Other names for the tags above.
    private static let aliases: [String: String] = [
        "main course": "Dinner", "main dish": "Dinner", "mains": "Dinner", "entree": "Dinner", "supper": "Dinner",
        "starter": "Appetizer", "starters": "Appetizer", "sweets": "Dessert", "veggie": "Vegetarian", "vegetables": "Vegetarian",
    ]

    /// Ingredients that rule out vegan, but not vegetarian.
    private static let animalProducts = [
        "egg", "eggs", "milk", "butter", "cheese", "cream", "yogurt", "yoghurt", "honey", "ghee", "parmesan", "mozzarella",
        "ricotta", "feta", "mayonnaise", "buttermilk", "gelatin", "whey",
    ]
    /// Words that make "milk", "butter" and the like plant-based: "coconut milk", "peanut butter".
    private static let plantQualifiers = ["coconut", "almond", "oat", "soy", "cashew", "peanut", "cocoa", "plant", "vegan", "nut", "bean", "beans"]
    /// Ingredient lines that mean the dish isn't vegetarian even when no meat is named.
    private static let meatStocks = ["broth", "stock", "bouillon", "lard", "gelatin", "anchovy", "anchovies", "fish sauce", "worcestershire"]

    /// What a recipe says about itself, worked out once so many tags can be checked against it.
    private struct Profile {
        let recipe: Recipe
        let text: [String]
        let mainIngredients: Set<String>
        let isVegetarian: Bool
        let isVegan: Bool
        let titleWords: [String]

        init(_ recipe: Recipe) {
            self.recipe = recipe
            let titleWords = RecipeTags.words(in: recipe.title)
            self.titleWords = titleWords
            text = RecipeTags.words(in: ([recipe.title, recipe.summary] + recipe.tags + recipe.ingredients).joined(separator: " "))

            let items = recipe.ingredients.map { Ingredient(parsing: $0).item.lowercased() }
            let leading = items.prefix(4)
            var main = Set<String>()
            for (tag, words) in mainKeywords {
                let inTitle = words.contains { RecipeTags.contains(titleWords, $0) }
                let inLeading = tag != "Eggs" && leading.contains { item in
                    words.contains { RecipeTags.contains(RecipeTags.words(in: item), $0) } && !RecipeTags.isStock(item)
                }
                if inTitle || inLeading { main.insert(tag) }
            }
            // A named protein beats a starch: "Chicken noodle soup" is a chicken dish.
            if !main.isDisjoint(with: meats) { main.subtract(starches) }
            mainIngredients = main

            let itemWords = items.map { RecipeTags.words(in: $0) }
            let hasMeat = meats.contains { tag in
                mainKeywords[tag]!.contains { word in itemWords.contains { RecipeTags.contains($0, word) } }
            } || items.contains { item in meatStocks.contains { item.contains($0) } }
            let hasAnimal = itemWords.contains { words in
                !plantQualifiers.contains { RecipeTags.contains(words, $0) } && animalProducts.contains { RecipeTags.contains(words, $0) }
            }
            let enough = recipe.ingredients.count >= 2 && !hasMeat
            isVegetarian = enough
            isVegan = enough && !hasAnimal
        }
    }

    /// The tags in `existing` that fit the recipe and aren't already on it or inside a category it's filed in.
    public static func matching(_ existing: [String], for recipe: Recipe) -> [String] {
        let profile = Profile(recipe)
        var seen = Set<String>()
        return existing.compactMap { raw in
            let tag = CategoryTree.normalized(raw)
            guard !tag.isEmpty, seen.insert(tag.lowercased()).inserted, fits(profile, tag: tag) else { return nil }
            return tag
        }
    }

    /// Recipes outside `category` that look like they belong in it: its name says what the dish is (soup, chicken,
    /// dessert), or turns up in the recipe's title, summary, tags or ingredients.
    public static func recipes(fitting category: String, among recipes: [Recipe]) -> [Recipe] {
        recipes.filter { fits(Profile($0), tag: category) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    /// Diets, then main ingredients, in the order they're offered.
    public static let factNames = ["Vegetarian", "Vegan", "Chicken", "Beef", "Pork", "Turkey", "Lamb", "Fish", "Seafood", "Eggs", "Tofu", "Pasta", "Rice", "Beans"]
    private static let diets = ["Vegetarian", "Vegan"]

    /// The built-in fact a tag name stands for, whatever its capitals or plural; nil for a name of the cook's own.
    public static func factName(_ name: String) -> String? {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return factNames.first { [key, key + "s"].contains($0.lowercased()) || $0.lowercased() + "s" == key }
    }

    public static func isFactName(_ name: String) -> Bool { factName(name) != nil }

    /// What the recipe is: read from its tags where they say so, and otherwise guessed from its title and ingredients.
    public static func facts(for recipe: Recipe) -> [RecipeFact] {
        let profile = Profile(recipe)
        let words = Set(recipe.tags.flatMap(CategoryTree.components).compactMap(factName))
        let tagged = words.contains("Vegan") ? words.union(["Vegetarian"]) : words
        let hasMeat = !tagged.union(profile.mainIngredients).isDisjoint(with: meats)
        return factNames.compactMap { name in
            let kind: RecipeFact.Kind = diets.contains(name) ? .diet : .ingredient
            if tagged.contains(name) { return RecipeFact(name: name, kind: kind, isGuess: false) }
            guard matches(profile, known: name), !(kind == .diet && hasMeat) else { return nil }
            return RecipeFact(name: name, kind: kind, isGuess: true)
        }
    }

    /// Writes tags in a consistent form and drops repeats, keeping the capitalization the cook used first.
    public static func standardized(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        return tags.map(CategoryTree.normalized).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    private static func fits(_ profile: Profile, tag: String) -> Bool {
        guard !profile.recipe.tags.contains(where: { CategoryTree.tag($0, isIn: tag) }) else { return false }
        let name = CategoryTree.components(tag).last ?? tag
        if let known = knownTag(name), matches(profile, known: known) { return true }
        let needles = words(in: name).map { $0.hasSuffix("s") ? String($0.dropLast()) : $0 }
        return !needles.isEmpty && needles.allSatisfy { needle in profile.text.contains { $0 == needle || $0 == needle + "s" } }
    }

    private static func matches(_ profile: Profile, known: String) -> Bool {
        switch known {
        case "Vegetarian": return profile.isVegetarian
        case "Vegan": return profile.isVegan
        default:
            if mainKeywords[known] != nil { return profile.mainIngredients.contains(known) }
            return courseKeywords[known]?.contains { contains(profile.titleWords, $0) } ?? false
        }
    }

    /// The built-in meaning of a tag name such as "Dessert", "Main Course" or "Vegan"; nil for any other name.
    private static func knownTag(_ name: String) -> String? {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        let candidates = [key, key.hasSuffix("s") ? String(key.dropLast()) : key]
        let known = Array(mainKeywords.keys) + Array(courseKeywords.keys) + ["Vegetarian", "Vegan"]
        for candidate in candidates {
            if let exact = known.first(where: { $0.lowercased() == candidate }) { return exact }
            if let alias = aliases[candidate] { return alias }
        }
        return nil
    }

    private static func isStock(_ item: String) -> Bool {
        meatStocks.contains { item.contains($0) }
    }

    private static func words(in text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && $0 != "'" }.map(String.init)
    }

    /// Whether the word list contains the keyword, which may be a phrase.
    private static func contains(_ words: [String], _ keyword: String) -> Bool {
        let parts = keyword.split(separator: " ").map(String.init)
        guard let first = parts.first else { return false }
        if parts.count == 1 { return words.contains(first) }
        return words.indices.contains { index in
            index + parts.count <= words.count && Array(words[index..<(index + parts.count)]) == parts
        }
    }
}

// MARK: - Offering recipes for a shelf

extension RecipeTags {
    private enum ShelfKind {
        /// Titles naming one of these dishes, or ending in one of these words.
        case dish(Set<Food>, endings: Set<String>)
        case ingredient(String)
        case named([String], FoodMatcher.Named)
    }

    private static let dishShelves: [String: ShelfKind] = [
        "Soup": .dish([.soup, .vegetableSoup, .chiliBowl], endings: ["soup", "stew", "chowder", "bisque"]),
        "Salad": .dish([.salad, .saladPlate], endings: ["salad", "slaw"]),
        "Dessert": .dish([.cake, .layerCake, .chocolateCake, .cheesecake, .cupcake, .cookie, .brownie, .pie, .pieSlice, .iceCream, .pudding, .donut], endings: []),
        "Breakfast": .dish([.pancakes, .waffle, .oatmeal, .shakshuka], endings: ["omelet", "omelette", "frittata"]),
        "Drink": .dish([.glass, .cocktail, .smoothie, .mug], endings: []),
        "Eggs": .dish([.egg, .boiledEgg, .shakshuka], endings: []),
    ]

    /// Cuts and shapes that other things come in too: a turkey burger, a cauliflower steak.
    private static let borrowedWords: Set<String> = ["burger", "steak", "meatball", "meatballs"]
    private static let beefWords = ["beef", "brisket", "sirloin", "ribeye", "chuck", "flank steak", "skirt steak"]
    private static let otherBeans = ["green bean", "green beans", "string beans", "vanilla bean", "jelly bean", "jelly beans"]
    private static let seasonings: Set<String> = ["powder", "seasoning", "fat", "drippings", "bouillon", "paste", "salt"]

    /// Recipes outside `shelf` that plainly belong on it, for offering without being asked. Stricter than `recipes(fitting:among:)`:
    /// only a title or a main ingredient counts, and a name that isn't a food or a course never finds any.
    public static func belonging(on shelf: String, among recipes: [Recipe], except declined: Set<UUID> = []) -> [Recipe] {
        let kinds = shelfKinds(CategoryTree.components(shelf).last ?? shelf)
        guard !kinds.isEmpty else { return [] }
        return recipes.filter { recipe in
            !declined.contains(recipe.id) && !recipe.tags.contains { CategoryTree.tag($0, isIn: shelf) } && kinds.contains { belongs(recipe, to: $0) }
        }
        .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private static func shelfKinds(_ name: String) -> [ShelfKind] {
        if FoodMatcher.isOneFood(name) { return [shelfKind(name)].compactMap { $0 } }
        return name.replacingOccurrences(of: " and ", with: "&", options: .caseInsensitive)
            .split { "&/+,".contains($0) }.compactMap { shelfKind(String($0)) }
    }

    private static func shelfKind(_ name: String) -> ShelfKind? {
        if let known = knownTag(name) { return dishShelves[known] ?? (mainKeywords[known] != nil ? .ingredient(known) : nil) }
        return FoodMatcher.named(name).map { .named(words(in: name), $0) }
    }

    private static func belongs(_ recipe: Recipe, to kind: ShelfKind) -> Bool {
        var head = FoodMatcher.headWords(in: recipe.title)
        if let last = head.last, ["recipe", "recipes"].contains(last) { head.removeLast() }
        let dish = FoodMatcher.named(recipe.title)
        switch kind {
        case .dish(let foods, let endings):
            guard head.allSatisfy({ !["dressing", "vinaigrette"].contains($0) }) else { return false }
            if let dish, dish.isDish || foods.contains(.egg), !dish.foods.isDisjoint(with: foods) { return true }
            return head.last.map { !forms($0).isDisjoint(with: endings) } ?? false
        case .ingredient(let name):
            return isMain(name, of: recipe, head: head)
        case .named(let needles, let food):
            guard needles.allSatisfy({ needle in head.contains { !forms($0).isDisjoint(with: forms(needle)) } }) else { return false }
            guard food.isDish else { return true }
            if let dish, !dish.foods.isDisjoint(with: food.foods) { return true }
            guard let last = head.last, let needle = needles.last else { return false }
            return !forms(last).isDisjoint(with: forms(needle))
        }
    }

    private static func isMain(_ name: String, of recipe: Recipe, head: [String]) -> Bool {
        let main = Profile(recipe).mainIngredients
        guard main.contains(name), let keywords = mainKeywords[name] else { return false }
        if name == "Beans", otherBeans.contains(where: { contains(head, $0) }) { return false }
        if contains(head, name.lowercased()) { return true }
        guard main.intersection(meats).subtracting([name]).isEmpty else { return false }
        let items = recipe.ingredients.map { Ingredient(parsing: $0).item.lowercased() }.filter { !isStock($0) }.map { words(in: $0) }
        let inTitle = keywords.filter { contains(head, $0) }
        if !inTitle.isEmpty {
            return !inTitle.allSatisfy(borrowedWords.contains) || items.contains { item in beefWords.contains { contains(item, $0) } }
        }
        guard meats.contains(name) || name == "Tofu" else { return false }
        return items.prefix(2).contains { item in seasonings.isDisjoint(with: item) && keywords.contains { contains(item, $0) } }
    }

    private static func forms(_ word: String) -> Set<String> {
        var forms: Set = [word]
        if word.hasSuffix("s") { forms.insert(String(word.dropLast())) }
        if word.hasSuffix("es") { forms.insert(String(word.dropLast(2))) }
        if word.hasSuffix("ies") { forms.insert(word.dropLast(3) + "y") }
        return forms
    }
}

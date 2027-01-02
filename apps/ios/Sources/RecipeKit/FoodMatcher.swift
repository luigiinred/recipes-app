import Foundation

/// Picks the drawing for a recipe that has no photo. Only whole words count, since a wrong food is worse than a plain one.
public enum FoodMatcher {
    public static func match(_ recipe: Recipe) -> Food {
        let pick = stableHash(recipe.id)
        let title = hits(in: recipe.title)
        if let hit = title.first(where: { $0.role < .plain }) { return hit.food(pick) }
        for component in recipe.tags.flatMap(CategoryTree.components) {
            if let food = course(component) { return food }
            if let hit = hits(in: component).first, hit.role == .dish { return hit.food(pick) }
        }
        let ingredients = recipe.ingredients.flatMap { line in
            hits(in: Ingredient(parsing: line).item).filter { $0.food != .glass && $0.role < .plain }
        }
        if let hit = ingredients.filter({ $0.role < .aromatic }).min(by: { $0.ingredientRank < $1.ingredientRank }) { return hit.food(pick) }
        if let hit = title.first ?? ingredients.first { return hit.food(pick) }
        return fallback[Int(pick % UInt64(fallback.count))]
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

    /// What a few words name first of all: every drawing that fits it, and whether it's a dish rather than something in one.
    struct Named {
        let foods: Set<Food>
        let isDish: Bool
    }

    static func named(_ text: String) -> Named? {
        guard let hit = hits(in: text).first, hit.role < .plain else { return nil }
        return Named(foods: Set(hit.foods), isDish: hit.role == .dish)
    }

    /// Whether the whole name is one food, as "Mac and Cheese" is.
    static func isOneFood(_ name: String) -> Bool {
        let words = words(in: name)
        guard !words.isEmpty, let (length, hit) = phrase(in: words, at: 0) else { return false }
        return hit != nil && length == words.count
    }

    /// The words that name the dish, before any "with" or "in".
    static func headWords(in title: String) -> [String] {
        let words = words(in: title)
        return Array(words[..<(words.indices.first { startsAside(words, at: $0) } ?? words.endIndex)])
    }

    // MARK: Words

    /// How much a word says about the dish: "soup" outranks "chicken", which outranks "garlic", which outranks "skillet".
    private enum Role: Int, Comparable {
        case dish, fish, poultry, meat, pasta, rice, egg, cheese, vegetable, aromatic, plain

        static func < (a: Role, b: Role) -> Bool { a.rawValue < b.rawValue }
    }

    private struct Hit {
        /// More than one when the word fits several drawings, so a shelf of pies isn't one pie repeated.
        let foods: [Food]
        let role: Role

        var food: Food { foods[0] }

        func food(_ pick: UInt64) -> Food { foods[Int(pick >> 16) % foods.count] }

        /// A dish named in an ingredient line, like "noodles", counts as what it's made of.
        var ingredientRank: Int {
            guard role == .dish else { return role.rawValue }
            return switch food {
            case .farfalle, .penne, .spaghetti, .macaroni, .noodles, .lasagna: Role.pasta.rawValue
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
            if startsAside(words, at: index) { aside = true }
            guard let (length, hit) = phrase(in: words, at: index) else { index += 1; continue }
            let next = index + length
            if let hit, next == words.count || !extracts.contains(words[next]) { found.append((hit, aside, index)) }
            index = next
        }
        let hits = found.sorted { a, b in
            if a.aside != b.aside { return !a.aside }
            if a.hit.role != b.hit.role { return a.hit.role < b.hit.role }
            return a.hit.role == .dish ? a.place > b.place : a.place < b.place
        }.map(\.hit)
        let isSavoryPie = hits.first?.food == .pie && hits.contains { $0.role > .dish && $0.role <= .meat }
        return isSavoryPie ? [Hit(foods: [.potPie], role: .dish)] + hits : hits
    }

    private static func startsAside(_ words: [String], at index: Int) -> Bool {
        index > 0 && asides.contains(words[index]) && !(words[index] == "no" && index + 1 < words.count && shortcuts.contains(words[index + 1]))
    }

    /// The longest known phrase starting here; its hit is nil when the phrase only looks like a food.
    private static func phrase(in words: [String], at index: Int) -> (length: Int, hit: Hit?)? {
        for length in stride(from: min(longestPhrase, words.count - index), through: 1, by: -1) {
            guard let hit = vocabulary[words[index..<(index + length)].joined(separator: " ")] else { continue }
            // "Turkey Chili" is the dish; "Chili Garlic Shrimp" is the pepper.
            let next = index + length
            if length == 1, words[index] == "chili", index > 0, next == words.count || asides.contains(words[next]) { return (1, Hit(foods: [.chiliBowl], role: .dish)) }
            return (length, hit)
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

    /// Tools, which are true of any recipe.
    private static let fallback: [Food] = [.pot, .skillet, .whisk, .herbs]
    private static let asides: Set<String> = ["with", "in", "on", "over", "from", "for", "topped", "served", "without", "no"]
    /// "No knead bread" is still bread.
    private static let shortcuts: Set<String> = ["knead", "bake", "churn", "cook", "boil", "fuss"]
    /// After a food, these make it a seasoning or a liquid: "chicken stock", "lemon pepper", "coconut milk".
    private static let extracts: Set<String> = [
        "stock", "broth", "bouillon", "powder", "seasoning", "oil", "vinegar", "extract", "flour", "starch", "syrup", "crumbs", "flakes",
        "fat", "paste", "liqueur", "bitters", "salt", "pepper", "free", "knife", "milk", "water", "seed", "seeds", "sugar", "leaf", "leaves",
    ]

    private static let courses: [String: Food] = [
        "dessert": .cake, "desserts": .cake, "baking": .loaf, "sweets": .cake,
        "drink": .glass, "drinks": .glass, "beverage": .glass, "beverages": .glass, "cocktail": .cocktail, "cocktails": .cocktail,
        "breakfast": .egg, "breakfasts": .egg,
    ]

    private static let shelves: [String: Food] = courses.merging([
        "brunch": .avocadoToast, "lunch": .sandwich, "lunches": .sandwich, "dinner": .farfalle, "dinners": .farfalle, "mains": .farfalle,
        "snack": .cookie, "snacks": .cookie, "side": .radish, "sides": .radish,
    ]) { a, _ in a }

    private static let vocabulary: [String: Hit?] = {
        var table: [String: Hit?] = [:]
        /// Phrases end in a singular noun and match its plural too; a trailing "." keeps one as it is.
        func add(oneOf foods: [Food], as role: Role = .dish, _ phrases: String) {
            for phrase in phrases.components(separatedBy: ", ") {
                let hit: Hit? = foods.isEmpty ? nil : Hit(foods: foods, role: role)
                if phrase.hasSuffix(".") { table[String(phrase.dropLast())] = .some(hit); continue }
                table[phrase] = .some(hit)
                table[plural(phrase)] = .some(hit)
            }
        }
        func add(_ food: Food?, as role: Role = .dish, _ phrases: String) { add(oneOf: food.map { [$0] } ?? [], as: role, phrases) }

        add(oneOf: [.soup, .vegetableSoup], "soup")
        add(.vegetableSoup, "tom kha., tom yum., pozole., posole.")
        add(.soup, "bisque, chowder, borscht., gazpacho, vichyssoise, tomato soup, squash soup, carrot soup, pumpkin soup, lentil soup, potato soup, cauliflower soup")
        add(.vegetableSoup, "minestrone, vegetable soup, veggie soup, chicken soup, bean soup, tortilla soup")
        add(.stew, "stew, goulash, gumbo, pot roast, coq au vin., bourguignon., ragout, cassoulet")
        add(oneOf: [.ramen, .noodles], "ramen")
        add(.noodles, "noodle, egg noodle, rice noodle, noodle soup, noodle bowl, udon., soba., pad thai., lo mein., chow mein., pho., laksa, chow fun., vermicelli.")
        add(.curry, "curry, saag., green curry, palak paneer., masala, tikka masala, korma, vindaloo, butter chicken., dal, dahl, daal, rendang, rogan josh.")
        add(.friedRice, "fried rice., biryani, pilaf, pilau, nasi goreng.")
        add(.rice, "risotto, congee, rice pilaf.")
        add(.paella, "paella, jambalaya")
        add(.stirFry, "stir fry, stir fries., kung pao., beef and broccoli., chop suey., sweet and sour.")
        add(.grainBowl, "bowl, rice bowl, grain bowl, burrito bowl, poke., poke bowl, bibimbap, bulgogi bowl")
        add(oneOf: [.salad, .saladPlate], "salad, tabbouleh, tabouli., fattoush.")
        add(oneOf: [.farfalle, .penne, .spaghetti], "pasta")
        add(.eggplant, "ratatouille")
        add(.farfalle, "farfalle., shells., stuffed shells., cannelloni., manicotti., gnocchi., orzo., ravioli., tortellini., orecchiette., fusilli., pasta salad")
        add(.penne, "penne., mostaccioli., ziti., rigatoni.")
        add(.spaghetti, "spaghetti., linguine., linguini., fettuccine., fettuccini., tagliatelle., pappardelle., bucatini., angel hair., carbonara, cacio e pepe., bolognese, alfredo, puttanesca, scampi., aglio e olio.")
        add(.macaroni, "macaroni., mac., mac and cheese., mac cheese., mac n cheese., macaroni and cheese.")
        add(.lasagna, "lasagna, lasagne")
        add(oneOf: [.pizza, .pizzaWhole], "pizza")
        add(.burger, "burger, hamburger, cheeseburger, slider, sloppy joe, patty melt")
        add(.sandwich, "sandwich, banh mi., toastie, panini, blt, grilled cheese, reuben, hoagie, sub sandwich, lobster roll, cheesesteak, cheese steak, po' boy, club sandwich")
        add(.taco, "taco, taquito, flauta, fajita, tostada")
        add(.burrito, "burrito, wrap, chimichanga, gyro, shawarma")
        add(.quesadilla, "quesadilla")
        add(.enchiladas, "enchilada")
        add(.hotDog, "hot dog, corn dog, chili dog")
        add(.dumplings, "dumpling, potsticker, pot sticker, gyoza, wonton, momo, pierogi, bao., bao bun")
        add(.springRolls, "spring roll, egg roll, summer roll, lumpia")
        add(.stirFry, "egg roll in a bowl., egg roll bowl")
        add(.sushi, "sushi., maki., california roll, sushi roll")
        add(.rice, "rice ball, onigiri.")
        add(.kebab, "kebab, kabob, skewer, satay, souvlaki, yakitori.")
        add(.meatballs, "meatball, kofta, kofte")
        add(.meatloaf, "meatloaf, meatloaves., meat loaf")
        add(.casserole, "casserole, gratin, au gratin., moussaka, strata, pasta bake, noodle bake, shepherd's pie, shepherds pie, cottage pie, fish pie, scalloped potato")
        add(.shakshuka, "shakshuka, shakshouka, chakchouka, huevos rancheros.")
        add(.fritters, "fritter, falafel, latke, croquette, arancini., potato pancake")
        add(.hummus, "hummus., dip, baba ganoush., baba ghanoush., tzatziki., queso.")
        add(.fries, "fries., french fries., poutine")
        add(.chiliBowl, "chili con carne., chili recipe")
        add(.potPie, "pot pie, meat pie, steak pie, pork pie, chicken pie, steak and kidney pie, steak and ale pie")
        add(.empanada, "empanada, hand pie, calzone, turnover, pasty, pasties., stromboli")
        add(.samosa, "samosa, pakora")
        add(.tagine, "tagine, tajine")
        add(.stuffedPepper, "stuffed pepper, stuffed bell pepper, stuffed red pepper")
        add(.mash, "mashed potato, mash., colcannon., mashed cauliflower., polenta, grits.")

        add(oneOf: [.bread, .loaf], "bread")
        add(.bread, "toast, bagel, english muffin, bruschetta, crostini., cornbread, corn bread, white bread, sandwich bread, dinner roll, hamburger bun, burger bun, hot dog bun")
        add(.loaf, "sourdough, focaccia, ciabatta, brioche, challah, baguette, french bread, garlic bread, soda bread, rye bread, knead bread.")
        add(.croissant, "croissant, danish, pain au chocolat.")
        add(.flatbread, "flatbread, naan, pita, pitta, roti, chapati, paratha, tortilla, naan bread, pita bread")
        add(.biscuits, "yorkshire pudding, biscuit, scone, biscuits and gravy.")
        add(.cinnamonRoll, "cinnamon roll, cinnamon bun, sticky bun, orange roll, sweet roll")
        add(.muffin, "muffin")
        add(.cupcake, "cupcake, frosting, buttercream, icing")
        add(oneOf: [.cake, .layerCake], "cake")
        add(.cake, "pavlova, pound cake, coffee cake, bundt cake, gateau, strawberry shortcake")
        add(.layerCake, "tiramisu, trifle, sponge cake, victoria sponge, sponge")
        add(.chocolateCake, "chocolate cake, chocolate fudge cake, chocolate layer cake, chocolate lava cake, molten chocolate cake, devil's food cake, devils food cake, black forest cake, black forest gateau, chocolate gateau, flourless chocolate cake")
        add(.loafCake, "loaf cake, banana bread, zucchini bread, pumpkin bread, apple bread, quick bread, lemon loaf, banana loaf")
        add(.cheesecake, "cheesecake")
        add(oneOf: [.pie, .pieSlice], "pie")
        add(.pie, "cobbler, crumble, apple crisp, peach crisp, berry crisp, fruit crisp, apple pie, cherry pie, berry pie, clafoutis.")
        add(.pieSlice, "pumpkin pie, sweet potato pie, cream pie, key lime pie, pecan pie, custard pie")
        add(.tart, "tart, tartlet, tarte, galette, crostata")
        add(.cookie, "cookie, biscotti., shortbread, macaron, macaroon, gingerbread, snickerdoodle, oreo")
        add(.brownie, "brownie, blondie, fudge")
        add(.donut, "donut, doughnut, beignet")
        add(.pancakes, "pancake, crepe, hotcake, flapjack, french toast., dutch baby.")
        add(.waffle, "waffle")
        add(.iceCream, "ice cream, gelato, sorbet, sundae, popsicle, frozen yogurt, granita")
        add(.pudding, "pudding, mousse, custard, flan, panna cotta, creme brulee., creme caramel., blancmange")
        add(.oatmeal, "oatmeal, porridge, overnight oat, granola, muesli, baked oat, oat., oats., baked oatmeal., chia pudding")
        add(.chocolate, "chocolate bark, truffles., chocolate truffle")
        add(.brownie, "brownie bite, magic bar, cookie bar")
        add(.cookie, "oatmeal cookie, pudding cookie")

        add(.glass, "lemonade, limeade, mojito, spritz, sangria, iced tea, ice tea, iced coffee, juice, punch, ginger beer, mocktail, paloma, gin and tonic")
        add(.cocktail, "cocktail, margarita, martini, daiquiri, cosmopolitan, negroni, manhattan")
        add(.smoothie, "smoothie, milkshake, shake, lassi, smoothie bowl, acai bowl")
        add(.mug, "hot chocolate, hot cocoa, latte, cappuccino, mulled wine, mulled cider, apple cider, hot cider, chai., eggnog., egg cream")

        add(.avocado, "guacamole, guac.")
        add(.jar, "jam, marmalade, chutney, relish, kimchi, sauerkraut., pickle, pickled cucumber, lemon curd, compote, apple butter., cranberry sauce")
        add(.sauce, "marinara, pasta sauce, tomato sauce, pizza sauce, bbq sauce, barbecue sauce, enchilada sauce, spaghetti sauce, ketchup")
        add(.crab, "crab cake")
        add(.fish, "fish cake, fishcake, fish and chips., fish finger")
        add(.rice, "rice cake")
        add(.cabbage, "coleslaw, slaw, cabbage roll")
        add(.boiledEgg, "deviled egg, egg salad., boiled egg, hard boiled egg, soft boiled egg, scotch egg")
        add(.egg, "omelette, omelet, frittata, spanish tortilla, quiche, eggs benedict., scrambled egg, fried egg, poached egg")
        add(.potato, "potato salad, baked potato, hash brown, hashbrown, home fries., potato wedge, twice baked potato")
        add(.greens, "lettuce wrap, creamed spinach., caesar salad., kale salad.")
        add(.tomato, "caprese, caprese salad, salsa, pico de gallo., tomato salad")
        add(.cucumber, "cucumber salad")
        add(.watermelon, "fruit salad")
        add(.beans, "bean salad, baked bean, refried bean, chickpea salad, lentil salad, black bean salad")
        add(.salad, "ranch dressing, caesar dressing, salad dressing, dressing, vinaigrette")
        add(.zucchini, "zucchini noodle, zoodle, zucchini boat")
        add(.squash, "spaghetti squash.")
        add(.eggplant, "eggplant parmesan., eggplant parm.")
        add(.tofu, "tofu scramble")
        add(.carrot, "roasted carrot, roast carrot, glazed carrot")
        add(.corn, "popcorn., elote, street corn., creamed corn., corn salad")
        add(.ham, "glazed ham, baked ham")
        add(.nuts, "trail mix")

        add(.fish, as: .fish, "fish., cod., tuna., trout., tilapia., halibut., haddock., mackerel., sardine, snapper., sea bass., swordfish., mahi mahi., catfish., monkfish., seafood.")
        add(.salmon, as: .fish, "salmon.")
        add(.shrimp, as: .fish, "shrimp, prawn, langoustine")
        add(.scallop, as: .fish, "scallop, shellfish.")
        add(.pot, as: .fish, "clam, mussel, oyster")
        add(.crab, as: .fish, "crab, crabmeat.")
        add(oneOf: [.drumstick, .roastChicken], as: .poultry, "chicken., chicken thigh, chicken breast, poultry.")
        add(.drumstick, as: .poultry, "drumstick, wing, chicken wing, chicken leg, chicken drumstick, fried chicken.")
        add(.roastChicken, as: .poultry, "turkey, duck, goose., roast chicken., roasted chicken., whole chicken, rotisserie chicken., cornish hen")
        add(.steak, as: .meat, "beef., steak, brisket, sirloin., ribeye, flank steak, pork., lamb., goat., oxtail, veal., venison., carnitas., pork chop, lamb chop, meat.")
        add(.ribs, as: .meat, "rib, short rib, spare rib, baby back rib, pork rib, beef rib")
        add(.ham, as: .meat, "ham., prosciutto.")
        add(.bacon, as: .meat, "bacon., pancetta.")
        add(.sausage, as: .meat, "sausage, chorizo., kielbasa., bratwurst, brat, italian sausage, andouille., black pudding")
        add(.rice, as: .rice, "rice., arroz.")
        add(.egg, as: .egg, "egg, scramble")
        add(.cheese, as: .cheese, "cheese, cheddar., mozzarella., burrata., ricotta., parmesan., feta., gruyere., halloumi., paneer., brie., gouda., mascarpone., fondue, nacho")
        add(.tofu, as: .cheese, "tofu., tempeh.")
        add(.beans, as: .vegetable, "bean, black bean, white bean, pinto bean, kidney bean, butter bean, navy bean, cannellini bean, lima bean, garbanzo bean, chickpea, chick pea, lentil, black eyed pea")
        add(.greenBeans, as: .vegetable, "green bean, string bean, haricots verts., runner bean")
        add(.broccoli, as: .vegetable, "broccoli., broccolini., broccoli rabe.")
        add(.cauliflower, as: .vegetable, "cauliflower, cauliflower steak, cauliflower rice., cauliflower wing")
        add(.cabbage, as: .vegetable, "cabbage, brussels sprout, brussel sprout")
        add(.greens, as: .vegetable, "spinach., kale., chard., swiss chard., collard, collard green, greens., arugula., lettuce, bok choy., watercress.")
        add(.asparagus, as: .vegetable, "asparagus.")
        add(.zucchini, as: .vegetable, "zucchini, courgette, summer squash.")
        add(.eggplant, as: .vegetable, "eggplant, aubergine")
        add(.squash, as: .vegetable, "squash, butternut squash, butternut., acorn squash, delicata squash")
        add(.pumpkin, as: .vegetable, "pumpkin")
        add(.sweetPotato, as: .vegetable, "sweet potato, yam")
        add(.potato, as: .vegetable, "potato, new potato, fingerling potato")
        add(.beet, as: .vegetable, "beet, beetroot")
        add(.tomato, as: .vegetable, "tomato, cherry tomato, passata.")
        add(.mushroom, as: .vegetable, "mushroom, oyster mushroom, king oyster mushroom, portobello, shiitake, porcini.")
        add(.carrot, as: .vegetable, "carrot")
        add(.pepper, as: .vegetable, "peppers., bell pepper, red pepper, green pepper, yellow pepper, orange pepper, roasted pepper, roasted red pepper, sweet pepper")
        add(.corn, as: .vegetable, "corn., sweetcorn.")
        add(.peas, as: .vegetable, "pea, snap pea, snow pea, edamame.")
        add(.avocado, as: .vegetable, "avocado, avocado half")
        add(.avocadoToast, "avocado toast")
        add(.cucumber, as: .vegetable, "cucumber")
        add(.radish, as: .vegetable, "radish")
        add(.chili, as: .vegetable, "chili, chilli, chile, red chili, green chili, red chilli, green chilli, jalapeno, jalapeno pepper, chili pepper, chile pepper, poblano, poblano pepper, serrano., habanero, jalapeno popper")
        add(.strawberry, as: .vegetable, "strawberry")
        add(.berry, as: .vegetable, "berry, blueberry, raspberry, blackberry, cranberry")
        add(.apple, as: .vegetable, "apple, applesauce.")
        add(.pear, as: .vegetable, "pear")
        add(.banana, as: .vegetable, "banana, plantain")
        add(.peach, as: .vegetable, "peach, nectarine, apricot")
        add(.mango, as: .vegetable, "mango")
        add(.pineapple, as: .vegetable, "pineapple")
        add(.coconut, as: .vegetable, "coconut")
        add(.watermelon, as: .vegetable, "watermelon")
        add(.fig, as: .vegetable, "fig")
        add(.kiwi, as: .vegetable, "kiwi, kiwifruit")
        add(.chocolate, as: .vegetable, "chocolate, dark chocolate, white chocolate, chocolate chip, cocoa., nutella.")

        add(.onion, as: .aromatic, "onion, shallot, red onion")
        add(.scallion, as: .aromatic, "scallion, green onion, spring onion, leek")
        add(.garlic, as: .aromatic, "garlic.")
        add(.ginger, as: .aromatic, "ginger.")
        add(.lemon, as: .aromatic, "lemon, lemon juice.")
        add(.lime, as: .aromatic, "lime, lime juice.")
        add(.orange, as: .aromatic, "orange, clementine, mandarin, tangerine, orange juice.")
        add(.basil, as: .aromatic, "basil., pesto")
        add(.nuts, as: .aromatic, "nut, almond, cashew, pecan, walnut, peanut, pistachio, hazelnut, peanut butter., almond butter., pine nut, mixed nut")
        add(.cinnamon, as: .aromatic, "cinnamon., cinnamon stick, star anise.")

        add(oneOf: [.carrot, .pepper, .broccoli], as: .plain, "vegetable, veggie")
        add(.herbs, as: .plain, "herb, rosemary., thyme., oregano., sage., dill.")
        add(.sauce, as: .plain, "sauce, salsa verde")
        add(.loaf, as: .plain, "loaf, loaves.")
        add(.bread, as: .plain, "rolls., buns.")
        add(.glass, as: .plain, "drink, soda")
        add(.mug, as: .plain, "tea., coffee.")
        add(.skillet, as: .plain, "skillet")
        add(.pie, as: .plain, "pie crust, pie dough, pastry")

        add(nil, "cocktail sauce, fish sauce, oyster sauce, steak sauce, hot sauce, chili oil, chili sauce, sweet chili sauce, chili garlic sauce, chili crisp, egg wash, egg replacer, egg roll wrapper, wonton wrapper, corn tortilla, split pea, crab apple, cream cheese frosting, rice paper, rice wine, oyster cracker, ham hock stock, cake mix, bread flour, tart shell, tart dough, ginger root, lemon grass, tea towel, tea light, soda water, baking soda, coffee filter, garlic bread crumbs, chicken of the woods., hen of the woods., cocoa butter, curry powder, curry leaf, curry leaves., red curry paste, green curry paste, apple cider vinegar, ginger ale, vanilla bean, coffee bean, bean sprout, star fruit, sour cream., heavy cream., ice cream cone, corned., biscuit mix, pudding mix, whipped cream., coconut aminos., nutritional yeast., cream of tartar., pie weight, half and half., oat flour., meat tenderizer., cocktail stick, pie filling, lemon verbena., lemon balm., water chestnut")
        return table
    }()

    private static func plural(_ phrase: String) -> String {
        if phrase.hasSuffix("y"), let before = phrase.dropLast().last, !"aeiou".contains(before) { return phrase.dropLast() + "ies" }
        let hisses = ["s", "x", "ch", "sh", "tomato", "potato", "mango"].contains { phrase.hasSuffix($0) }
        return phrase + (hisses ? "es" : "s")
    }

    private static let longestPhrase = vocabulary.keys.map { $0.split(separator: " ").count }.max() ?? 1
}

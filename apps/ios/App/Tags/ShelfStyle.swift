import RecipeKit
import SwiftUI

/// The food and paper a shelf wears everywhere it appears.
struct ShelfStyle: Equatable {
    let food: Food
    let paper: Paper

    static let plain = ShelfStyle(food: .bowl, paper: .lemon)

    /// Styles by lowercased path. Shelves named after a meal keep their own; the rest take the food most of their
    /// recipes share, and step to another paper beside one that has it already.
    @MainActor
    static func assign(to shelves: [CategoryNode], recipes: [Recipe]) -> [String: ShelfStyle] {
        var styles = shelves.map { shelf in
            FoodMatcher.food(forShelf: shelf.name).map { ShelfStyle(food: $0, paper: $0.shelfPaper) }
        }
        for index in shelves.indices {
            let named = styles[index]
            let near = ([index - 2, index - 1, index + 1, index + 2].filter(shelves.indices.contains)).compactMap { styles[$0] }
            if let named {
                let before = [index - 1, index - 2].filter(shelves.indices.contains).compactMap { styles[$0]?.paper }
                if before.contains(named.paper) { styles[index] = ShelfStyle(food: named.food, paper: paper(for: named.food, avoiding: near.map(\.paper))) }
            } else {
                let foods = commonFoods(in: RecipeCollection.category(shelves[index].path).filter(recipes))
                let food = foods.first { food in !near.contains { $0.food == food } } ?? foods.first ?? .bowl
                styles[index] = ShelfStyle(food: food, paper: paper(for: food, avoiding: near.map(\.paper)))
            }
        }
        return Dictionary(zip(shelves, styles).compactMap { shelf, style in style.map { (shelf.path.lowercased(), $0) } }, uniquingKeysWith: { first, _ in first })
    }

    @MainActor
    static func of(_ path: String, in library: RecipeLibrary, kinds: TagKinds) -> ShelfStyle {
        let root = CategoryTree.components(path).first ?? path
        let tree = library.categoryTree
        if let style = assign(to: kinds.shelves(in: tree), recipes: library.recipes)[root.lowercased()] { return style }
        return assign(to: CategoryTree.build(from: [root], order: []), recipes: library.recipes)[root.lowercased()] ?? .plain
    }

    @MainActor private static var matched: [UUID: (recipe: Recipe, food: Food)] = [:]

    @MainActor
    private static func food(for recipe: Recipe) -> Food {
        if let known = matched[recipe.id], known.recipe == recipe { return known.food }
        let food = FoodMatcher.match(recipe)
        matched[recipe.id] = (recipe, food)
        return food
    }

    @MainActor
    private static func commonFoods(in recipes: [Recipe]) -> [Food] {
        let counts = Dictionary(recipes.map { (food(for: $0), 1) }, uniquingKeysWith: +)
        return counts.sorted { ($1.value, $0.key.rawValue) < ($0.value, $1.key.rawValue) }.map(\.key)
    }

    private static func paper(for food: Food, avoiding taken: [Paper]) -> Paper {
        let start = Paper.allCases.firstIndex(of: food.paper)!
        let order = Paper.allCases[start...] + Paper.allCases[..<start]
        return order.first { !taken.contains($0) && $0 != food.ownColor } ?? food.paper
    }
}

private extension Food {
    /// Meals sit side by side in the alphabet, so each has a paper none of its neighbors wears.
    var shelfPaper: Paper {
        switch self {
        case .egg: .lemon
        case .avocadoToast: .carrot
        case .sandwich: .sky
        case .glass: .berry
        default: paper
        }
    }

    /// The paper this food would disappear on.
    var ownColor: Paper? {
        switch self {
        case .tomato, .strawberry, .chili, .steak: .tomato
        case .carrot: .carrot
        case .lemon, .cheese, .corn, .egg, .farfalle: .lemon
        case .peas, .cucumber, .kiwi, .avocado: .pea
        case .broccoli, .basil: .basil
        case .bread, .cookie, .onion, .garlic: .oat
        case .cake, .radish: .radish
        case .fish, .glass: .sky
        default: nil
        }
    }
}

/// The cook's choices about which tags are shelves. They stay on this device.
@propertyWrapper
struct StoredTagKinds: DynamicProperty {
    @AppStorage(AppSettings.Key.tagKinds) private var kinds = TagKinds()

    var projectedValue: StoredTagKinds { self }

    var wrappedValue: TagKinds {
        get { kinds }
        nonmutating set { kinds = newValue }
    }
}

extension StoredTagKinds {
    /// A section taken off its shelf becomes one, even under a name like Pasta.
    @MainActor
    func keepShelf(_ path: String, movedTo parent: String?) {
        guard parent == nil, CategoryTree.parent(of: path) != nil, let name = CategoryTree.components(path).last else { return }
        kinds.show(name, asFact: false)
    }

    @MainActor
    func show(_ name: String, asFact: Bool) {
        let before = kinds
        withAnimation(Motion.turn) { kinds.show(name, asFact: asFact) }
        ToastCenter.shared.show(asFact ? "“\(name)” is now a fact" : "“\(name)” is now a shelf") { wrappedValue = before }
    }
}

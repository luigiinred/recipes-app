import RecipeKit
import SwiftUI

/// One page of the Kitchen's top, as plain values: a few words, a recipe and what its buttons do.
struct KitchenDish {
    /// What a button does: run something, or open the one menu for choosing a dish.
    struct Action {
        enum Kind {
            case run(@MainActor () -> Void)
            case menu(PlanTarget)
        }

        let title: String
        var symbol: String?
        let kind: Kind
        var hint = ""
    }

    /// Today's meals still to come, when there are several to choose between.
    var tabs: [Meal] = []
    var meal: Meal?
    /// The line over the title, such as "Tonight".
    var label: String?
    var title: String
    /// A second, smaller name: a side dish, or the recipe a question is about.
    var second: String?
    var secondLeads = false
    var line: String?
    var main: Action?
    var other: Action?
    var recipe: Recipe?
    /// Typed into the plan, with no recipe behind it.
    var entry: MealPlanEntry?
    /// The recipe to shop for.
    var shopsFor: Recipe?
    var showsTimer = false
    /// On a card, where there's only room for one line and the name.
    var cardLine = ""
    var dishName = ""
    /// Changes when something is planned, for a tap you can feel.
    var plannedID: UUID?
    var ideaID: UUID?

    var id: String { recipe?.id.uuidString ?? entry?.id.uuidString ?? title }
    var opens: Bool { recipe != nil || entry != nil }
}

/// The live page: cooking, the next planned meal, or a suggestion.
@MainActor
struct NextMealPage {
    let library: RecipeLibrary
    let cook: CookSession
    let browsing: HomeBrowsing
    let motion: Animation

    private var planner: KitchenPlanner { KitchenPlanner(library: library, cook: cook) }

    func callAsFunction(_ next: NextMeal) -> KitchenDish {
        switch next.moment {
        case .cooking(let dish, let step): cooking(dish, step)
        case .planned(let sittings): planned(sittings)
        case .after(let sitting): after(sitting)
        case .idea(let idea): suggestion(idea)
        }
    }

    private func cooking(_ dish: NextMeal.Dish, _ step: Int) -> KitchenDish {
        let recipe = library.recipe(id: dish.id) ?? Recipe(id: dish.id, title: dish.title)
        return KitchenDish(label: "Cooking Now", title: recipe.title,
                           line: recipe.steps.isEmpty ? nil : "Step \(min(step + 1, recipe.steps.count)) of \(recipe.steps.count)",
                           main: .init(title: "Keep Cooking", symbol: "frying.pan", kind: .run { cook.resume() }),
                           other: .init(title: "Made It", kind: .run { planner.madeIt(recipe) }),
                           recipe: recipe, showsTimer: true, cardLine: "Cooking Now", dishName: recipe.title)
    }

    private func planned(_ sittings: [NextMeal.Sitting]) -> KitchenDish {
        let sitting = sittings.first { $0.meal == browsing.kitchenMeal } ?? sittings[0]
        var page = page(sitting)
        page.tabs = sittings.count > 1 ? sittings.map(\.meal) : []
        page.line = sitting.line()
        page.other = .init(title: "Change", kind: .menu(.change(sitting)))
        if let recipe = page.recipe, sitting.canCook {
            page.main = .init(title: "Cook", symbol: "frying.pan", kind: .run { cook.start(recipe) })
            page.shopsFor = recipe
        }
        return page
    }

    private func after(_ sitting: NextMeal.Sitting) -> KitchenDish {
        var page = page(sitting)
        page.line = "Did you make it?"
        page.cardLine = "Did you make it?"
        if let recipe = page.recipe { page.main = .init(title: "Made It", symbol: "checkmark", kind: .run { planner.madeIt(recipe) }) }
        page.other = .init(title: sitting.meal == .dinner ? "Not Tonight" : "Not Today", kind: .run { planner.skip(sitting.entry) })
        return page
    }

    private func page(_ sitting: NextMeal.Sitting) -> KitchenDish {
        let recipe = sitting.dish.flatMap { library.recipe(id: $0.id) }
        let title = recipe?.title ?? sitting.entry.title, others = sitting.others.map(\.title)
        let start = sitting.start.map { sitting.readyAround == nil ? ", start around \(NextMeal.clock($0))" : ", start now" }
        return KitchenDish(meal: sitting.meal, label: sitting.when(), title: title, second: others.isEmpty ? nil : "with \(others.formatted(.list(type: .and)))",
                           recipe: recipe, entry: recipe == nil ? sitting.entry : nil,
                           cardLine: sitting.when() + (start ?? " at \(NextMeal.clock(sitting.eatAt))"), dishName: title, plannedID: sitting.entry.id)
    }

    private func suggestion(_ idea: NextMeal.Idea) -> KitchenDish {
        let index = idea.choices.firstIndex { $0.id == browsing.kitchenIdea } ?? 0
        guard idea.choices.indices.contains(index), let recipe = library.recipe(id: idea.choices[index].id) else {
            let isTonight = idea.daysAway == 0 && idea.meal == .dinner
            return KitchenDish(title: "Nothing planned", line: "Pick something for \(isTonight ? "tonight" : idea.meal.rawValue).",
                               main: .init(title: "Plan \(idea.meal.title)", symbol: "calendar.badge.plus", kind: .menu(.fill(day: idea.eatAt, meal: idea.meal))),
                               cardLine: "Nothing planned", dishName: "Plan \(idea.meal.rawValue)")
        }
        let another = idea.choices.count > 1 ? idea.choices[(index + 1) % idea.choices.count].id : nil
        return KitchenDish(title: idea.question(), second: recipe.title, secondLeads: true, line: idea.line(for: idea.choices[index]),
                           main: .init(title: "Plan It", symbol: "calendar.badge.plus", kind: .run { planner.plan(recipe, on: idea.eatAt, meal: idea.meal) }),
                           other: another.map { id in
                               .init(title: "Another", kind: .run { withAnimation(motion) { browsing.kitchenIdea = id } }, hint: "Shows another recipe")
                           },
                           recipe: recipe, cardLine: idea.question(), dishName: recipe.title, ideaID: recipe.id)
    }
}

/// The colors a dish brings: its photo's, or its food's paper.
struct DishLook {
    var band: Color
    var label: Color
    var button: Color
    var quietButton: Color
    var onButton: Color
    var food: Food?
    /// Whether the words, and the status bar over them, are light.
    var isDark = true
    var tilt: Angle = .zero
    var dishID = ""
}

extension DishLook {
    @MainActor
    init(_ dish: KitchenDish, library: RecipeLibrary, palette: RecipePalette, scheme: ColorScheme) {
        if let recipe = dish.recipe, library.hasImage(recipe.id) || !library.isLoaded {
            let band = palette.band(RecipeColorCache.color(for: recipe, in: library) ?? .cocoa)
            self.init(band: band, label: .white, button: .white, quietButton: .white.opacity(0.13), onButton: band, dishID: dish.id)
        } else {
            self.init(food: dish.recipe.map(FoodMatcher.match) ?? FoodMatcher.food(named: dish.dishName) ?? .bowl, scheme: scheme)
            tilt = (dish.recipe?.id ?? dish.entry?.id).map(Food.tilt) ?? .zero
            dishID = dish.id
        }
    }

    init(food: Food, scheme: ColorScheme) {
        let paper = food.paper, fill = paper.fill.color(in: scheme)
        self.init(band: fill, label: paper.label, button: paper.label, quietButton: paper.isDark ? .black.opacity(0.18) : .white.opacity(0.3),
                  onButton: fill, food: food, isDark: paper.isDark)
    }
}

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
    var plannedID: String?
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

    /// A page that isn't the next meal: why it's here, then the recipe.
    func highlight(_ page: Highlights.Page, now: Date, open: @escaping (UUID) -> Void) -> KitchenDish? {
        guard let id = page.dish?.id, let recipe = library.recipe(id: id) else { return nil }
        let label: String, reason: String?
        switch page.reason {
        case .now: return nil
        case .leftOff(let opened): (label, reason) = ("Pick Up Where You Left Off", "Opened \(Self.ago(opened, now)).")
        // Dragging the queue rewrites its dates, so how long something has waited isn't known.
        case .upNext: (label, reason) = ("Up Next", nil)
        case .makeAgain(let last): (label, reason) = ("Make It Again", "You last made this in \(Self.month(last, now)).")
        }
        let openRecipe = KitchenDish.Action(title: "Open Recipe", symbol: "book", kind: .run { open(id) })
        let planIt = KitchenDish.Action(title: "Plan It", symbol: "calendar.badge.plus", kind: .menu(.day(for: recipe)))
        var result = KitchenDish(label: label, title: recipe.title, recipe: recipe, dishName: recipe.title)
        if let day = page.plannedFor {
            result.line = "Planned for \(Self.dayName(day, now))."
            result.plannedID = DayKey.string(from: day)
            result.main = openRecipe
        } else {
            let line = [reason, page.dish?.minutes.map { "\(NextMeal.duration($0))." }].compactMap(\.self).joined(separator: " ")
            result.line = line.isEmpty ? nil : line
            result.main = page.kind == .leftOff ? openRecipe : planIt
            result.other = page.kind == .leftOff ? .init(title: planIt.title, kind: planIt.kind) : nil
        }
        return result
    }

    static func ago(_ date: Date, _ now: Date) -> String {
        guard now.timeIntervalSince(date) >= 60 else { return "just now" }
        let formatter = RelativeDateTimeFormatter()
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: now)
    }

    static func month(_ date: Date, _ now: Date, calendar: Calendar = .current) -> String {
        let isThisYear = calendar.isDate(date, equalTo: now, toGranularity: .year)
        return date.formatted(isThisYear ? .dateTime.month(.wide) : .dateTime.month(.wide).year())
    }

    static func dayName(_ day: Date, _ now: Date, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: day)).day ?? 0
        switch days {
        case 0: return "today"
        case 1: return "tomorrow"
        case 2..<7: return day.formatted(.dateTime.weekday(.wide))
        default: return day.formatted(.dateTime.month(.wide).day())
        }
    }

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
                           cardLine: sitting.when() + (start ?? " at \(NextMeal.clock(sitting.eatAt))"), dishName: title, plannedID: sitting.entry.id.uuidString)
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
                               .init(title: "Another", kind: .run {
                                   Haptic.tick.play()
                                   browsing.tosses += 1
                                   withAnimation(motion) { browsing.kitchenIdea = id }
                               }, hint: "Shows another recipe")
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
    var reflection: PhotoReflection?
    /// The photo's color, for what lies on the page under it.
    var color: RecipeColor?
    /// Whether the words, and the status bar over them, are light.
    var isDark = true
    /// An orange is lost on most dishes, and a melon on green ones.
    var pulledFruit = SliceMotion.Fruit.watermelon
    var tilt: Angle = .zero
    var dishID = ""
}

extension DishLook {
    @MainActor
    init(_ dish: KitchenDish, library: RecipeLibrary, palette: RecipePalette, scheme: ColorScheme) {
        if let recipe = dish.recipe, library.hasImage(recipe.id) || !library.isLoaded {
            let known = RecipeColorCache.color(for: recipe, in: library), color = known ?? .cocoa
            self.init(band: palette.band(color), label: .white, button: color.bright.color, quietButton: .white.opacity(0.13), onButton: color.onBright.color,
                      reflection: library.hasImage(recipe.id) ? palette.reflection(of: recipe, color: known, in: library) : nil, color: color, dishID: dish.id)
            if let known, (90..<180).contains(OKLCH(known.deep).hue) { pulledFruit = .orange }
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
        if paper == .pea || paper == .basil { pulledFruit = .orange }
    }
}

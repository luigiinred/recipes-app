import RecipeKit
import SwiftUI

/// Every change the Kitchen makes to the plan, each with an Undo that puts the old values back.
@MainActor
struct KitchenPlanner {
    let library: RecipeLibrary
    let cook: CookSession

    func plan(_ recipe: Recipe, on day: Date, meal: Meal) {
        run("\(meal.title) on \(day.formatted(.dateTime.weekday(.wide))) is \(recipe.title)", symbol: "calendar.badge.checkmark", haptic: .drop) {
            await library.plan(recipe, on: day, meal: meal)
        }
    }

    func swap(_ entry: MealPlanEntry, for recipe: Recipe) {
        guard let day = DayKey.date(from: entry.day) else { return }
        run("\(entry.meal.title) is now \(recipe.title)", symbol: "arrow.triangle.2.circlepath", haptic: .drop) {
            await library.plan(recipe, on: day, meal: entry.meal, before: entry)
            await library.remove(entry)
        }
    }

    /// After All Recipes has added something in `entry`'s place.
    func finishSwap(_ entry: MealPlanEntry, since before: PlanValues) {
        let added = library.mealPlan.filter { $0.day == entry.day && $0.meal == entry.meal && before.entries[$0.id] == nil }
        guard let first = added.first else { return }
        Task {
            await library.remove(entry)
            let after = library.planValues()
            ToastCenter.shared.show("\(entry.meal.title) is now \(first.title)", symbol: "arrow.triangle.2.circlepath") { await library.restore(before, over: after) }
        }
    }

    func move(_ entry: MealPlanEntry, to day: Date, named name: String) {
        run("Moved to \(name)", symbol: "calendar", haptic: .drop) {
            await library.place(entry, on: DayKey.string(from: day), before: nil)
        }
    }

    func skip(_ entry: MealPlanEntry) {
        run("\(entry.title) is back in Up Next", symbol: "text.line.first.and.arrowtriangle.forward", haptic: .snap) { await library.unplan(entry) }
    }

    func madeIt(_ recipe: Recipe) {
        Haptic.done.play()
        let wasCooking = cook.current == recipe.id
        Task {
            let undo = await library.undoable { await library.logMade(recipe) }
            let session = wasCooking ? cook.finish() : nil
            ToastCenter.shared.show("Made \(recipe.title)") {
                await undo()
                if let session { cook.restore(session) }
            }
        }
    }

    /// Days among the next seven with nothing for `meal`, leaving out today once it's past.
    static func openDays(for meal: Meal, plan: [MealPlanEntry], mealtimes: Mealtimes, now: Date, calendar: Calendar = .current) -> [Date] {
        let taken = Set(plan.filter { $0.meal == meal }.map(\.day)), today = calendar.startOfDay(for: now)
        let passed = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now) > mealtimes[meal]
        return ((passed ? 1 : 0)..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
            .filter { !taken.contains(DayKey.string(from: $0, calendar: calendar)) }
    }

    private func run(_ message: String, symbol: String, haptic: Haptic, _ change: @escaping () async -> Void) {
        haptic.play()
        Task {
            let undo = await library.undoable(change)
            ToastCenter.shared.show(message, symbol: symbol, undo: undo)
        }
    }
}

/// What the Kitchen's planning menus lead to, shown by the Kitchen itself so a menu's own view can go away.
enum KitchenSheet: Identifiable {
    case allRecipes(day: Date, meal: Meal, replacing: MealPlanEntry?)
    case groceries(Recipe)
    case anotherDay(Recipe)
    case mealtimes
    case settings

    var id: String {
        switch self {
        case .allRecipes(let day, let meal, _): "recipes-\(DayKey.string(from: day))-\(meal.rawValue)"
        case .groceries(let recipe): "groceries-\(recipe.id)"
        case .anotherDay(let recipe): "day-\(recipe.id)"
        case .mealtimes: "mealtimes"
        case .settings: "settings"
        }
    }
}

struct KitchenActions {
    var open: (UUID) -> Void = { _ in }
    var openEntry: (MealPlanEntry) -> Void = { _ in }
    var show: (KitchenSheet) -> Void = { _ in }
}

extension EnvironmentValues {
    @Entry var kitchenActions = KitchenActions()
}

enum PlanTarget {
    case change(NextMeal.Sitting)
    case fill(day: Date, meal: Meal)
    case day(for: Recipe)
}

/// The one menu for planning: a dish for a day, or a day for a dish.
struct PlanMenu<Label: View>: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var cook: CookSession
    @Environment(\.kitchenActions) private var actions
    @Environment(\.referenceDate) private var fixedNow
    @AppStorage(AppSettings.Key.mealtimes) private var mealtimesRaw = ""
    @AppStorage(AppSettings.Key.hiddenMeals) private var hiddenMealsRaw = ""
    let target: PlanTarget
    @ViewBuilder let label: Label

    private var planner: KitchenPlanner { KitchenPlanner(library: library, cook: cook) }

    private var day: Date {
        switch target {
        case .change(let sitting): sitting.eatAt
        case .fill(let day, _): day
        case .day: fixedNow ?? Date()
        }
    }

    private var meal: Meal {
        switch target {
        case .change(let sitting): sitting.meal
        case .fill(_, let meal): meal
        case .day: [Meal.dinner, .lunch, .breakfast].first { !AppSettings.hiddenMeals(hiddenMealsRaw).contains($0) } ?? .dinner
        }
    }

    private var sitting: NextMeal.Sitting? { if case .change(let sitting) = target { sitting } else { nil } }

    private var choices: [Recipe] {
        let queued = library.upNext.compactMap { item -> Recipe? in if case .recipe(let recipe) = item { recipe } else { nil } }
        let recipes = queued.isEmpty ? RecipeCollection.favorites.filter(library.recipes) : queued
        return Array(recipes.filter { $0.id != sitting?.dish?.id }.prefix(3))
    }

    private var title: String { sitting == nil ? "\(meal.title) on \(day.formatted(.dateTime.weekday(.wide)))" : "Change \(meal.title)" }

    var body: some View {
        if case .day(let recipe) = target { days(for: recipe) } else { dishes }
    }

    private func days(for recipe: Recipe) -> some View {
        Menu {
            Section("Plan for \(meal.title)") {
                ForEach(KitchenPlanner.openDays(for: meal, plan: library.mealPlan, mealtimes: Mealtimes(rawValue: mealtimesRaw), now: day), id: \.self) { open in
                    Button(name(open)) { planner.plan(recipe, on: open, meal: meal) }
                }
            }
            Button("Another Day…", systemImage: "calendar") { actions.show(.anotherDay(recipe)) }
        } label: { label }
        .menuOrder(.fixed)
    }

    private func name(_ open: Date) -> String {
        let name = NextMealPage.dayName(open, day)
        return name == "today" && meal == .dinner ? "Tonight" : name.capitalized
    }

    private var dishes: some View {
        Menu {
            Section(title) {
                ForEach(choices) { recipe in
                    Button { choose(recipe) } label: {
                        SwiftUI.Label { Text(recipe.title) } icon: { MenuThumbnail.image(for: recipe, in: library) }
                    }
                }
                Button("All Recipes…", systemImage: "magnifyingglass") { actions.show(.allRecipes(day: day, meal: meal, replacing: sitting?.entry)) }
            }
            if let sitting {
                Section {
                    Button("Move to \(nextDayName)", systemImage: "calendar") { planner.move(sitting.entry, to: nextDay, named: nextDayName) }
                    Button(sitting.daysAway > 0 ? "Take Off the Plan" : meal == .dinner ? "Not Tonight" : "Not Today", systemImage: "xmark") { planner.skip(sitting.entry) }
                }
                Section {
                    Button("Mealtimes…", systemImage: "clock") { actions.show(.mealtimes) }
                }
            }
        } label: { label }
        .menuOrder(.fixed)
    }

    private var nextDay: Date { Calendar.current.date(byAdding: .day, value: 1, to: day) ?? day }

    private var nextDayName: String { sitting?.daysAway == 0 ? "Tomorrow" : nextDay.formatted(.dateTime.weekday(.wide)) }

    private func choose(_ recipe: Recipe) {
        if let sitting { planner.swap(sitting.entry, for: recipe) } else { planner.plan(recipe, on: day, meal: meal) }
    }
}

/// A menu draws a row's picture at its own pixel size, so each is drawn small first.
@MainActor
enum MenuThumbnail {
    private static let side: CGFloat = 32
    private static var drawn: [String: Image] = [:]

    static func image(for recipe: Recipe, in library: RecipeLibrary) -> Image {
        let stamp = library.imageStamps[recipe.id]?.timeIntervalSince1970
        let photo = library.cachedThumbnail(for: recipe.id)
        let key = "\(recipe.id)-\(stamp ?? 0)-\(photo != nil)"
        if let image = drawn[key] { return image }
        let food = FoodMatcher.match(recipe)
        let renderer = ImageRenderer(content: Group {
            if let photo {
                Image(decorative: photo, scale: 1).resizable().scaledToFill()
            } else {
                PaperPicture(food: food)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous)))
        renderer.scale = 3
        #if os(macOS)
        guard let picture = renderer.nsImage else { return Image(systemName: "fork.knife") }
        let image = Image(nsImage: picture)
        #else
        guard let picture = renderer.uiImage else { return Image(systemName: "fork.knife") }
        let image = Image(uiImage: picture.withRenderingMode(.alwaysOriginal))
        #endif
        drawn[key] = image
        return image
    }
}

struct MealtimesSheet: View {
    @SheetDismiss private var dismiss
    @AppStorage(AppSettings.Key.mealtimes) private var raw = ""

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    ForEach([Meal.breakfast, .lunch, .snack, .dinner], id: \.self) { meal in
                        DatePicker(selection: time(meal), displayedComponents: .hourAndMinute) { Label(meal.title, systemImage: meal.symbol) }
                    }
                } footer: {
                    Text("When you usually eat. The Kitchen uses these to say when to start cooking.")
                }
            }
            .formStyle(.grouped)
            .panelTitle("Mealtimes")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { ConfirmButton { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func time(_ meal: Meal) -> Binding<Date> {
        let calendar = Calendar.current
        return Binding {
            let minutes = Mealtimes(rawValue: raw)[meal]
            return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
        } set: { date in
            var times = Mealtimes(rawValue: raw)
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            times[meal] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            raw = times.rawValue
        }
    }
}

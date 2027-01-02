import CoreTransferable
import RecipeKit
import SwiftUI

/// Something dragged around the plan: a recipe from the library or Up Next, a note in Up Next, or a planned meal.
enum BoardCard: Codable, Hashable, Transferable {
    case recipe(UUID)
    case note(UUID)
    case meal(UUID)
    /// An online search result, planned by its name until its recipe is imported.
    case web(URL, String)

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
        ProxyRepresentation(importing: { (item: RecipeDragItem) in BoardCard.recipe(item.id) })
    }
}

/// Every change the Plan page makes.
@MainActor
struct PlanEditor {
    let library: RecipeLibrary
    let cook: CookSession
    let finds: Finds
    let calendar: Calendar
    /// The meal a day is known by.
    let meal: Meal

    private func key(_ day: Date) -> String { DayKey.string(from: day, calendar: calendar) }

    func plan(_ item: UpNextItem, on day: Date) {
        switch item {
        case .recipe(let recipe): KitchenPlanner(library: library, cook: cook).plan(recipe, on: day, meal: meal)
        case .note(let note):
            Haptic.drop.play()
            Task {
                let undo = await library.undoable { await library.plan(note, on: day, meal: meal) }
                ToastCenter.shared.show("\(meal.title) on \(KitchenPlanner.name(of: day)) is \(note.title)", symbol: "calendar.badge.checkmark", undo: undo)
            }
        }
    }

    func remove(_ item: UpNextItem) {
        Task {
            await library.removeFromUpNext(item)
            ToastCenter.shared.show("Removed “\(item.title)” from Up Next", symbol: "minus.circle.fill") { await library.restoreToUpNext(item) }
        }
    }

    func remove(_ leftovers: [MealPlanEntry]) {
        Task {
            let undo = await library.undoable { for entry in leftovers { await library.remove(entry) } }
            ToastCenter.shared.show("Removed the leftovers", symbol: "trash", undo: undo)
        }
    }

    /// Checks a planned meal off, or takes that back.
    func toggleMade(_ entry: MealPlanEntry) {
        guard let recipe = library.recipe(id: entry.recipeID), let day = DayKey.date(from: entry.day, calendar: calendar) else { return }
        let events = made(entry, recipe)
        guard events.isEmpty else {
            Haptic.snap.play()
            Task { for event in events { await library.removeEvent(event, from: recipe) } }
            return
        }
        KitchenPlanner(library: library, cook: cook).madeIt(recipe, on: calendar.isDateInToday(day) ? Date() : calendar.date(byAdding: .hour, value: 12, to: day) ?? day)
    }

    func isMade(_ entry: MealPlanEntry) -> Bool { library.recipe(id: entry.recipeID).map { !made(entry, $0).isEmpty } ?? false }

    private func made(_ entry: MealPlanEntry, _ recipe: Recipe) -> [TimelineEvent] { recipe.timeline.filter { key($0.date) == entry.day } }

    // MARK: Dropping

    func drop(_ cards: [BoardCard], inUpNextAt index: Int?) -> Bool {
        guard !cards.isEmpty else { return false }
        Haptic.drop.play()
        Task {
            for card in cards {
                var id: UUID?
                switch card {
                case .recipe(let recipeID):
                    guard let recipe = library.recipe(id: recipeID) else { continue }
                    if !recipe.wantToCook { await library.setQueued(recipe, true) }
                    id = recipeID
                case .note(let noteID):
                    id = noteID
                case .meal(let entryID):
                    guard let entry = library.mealPlan.first(where: { $0.id == entryID }) else { continue }
                    await library.unplan(entry)
                    id = entry.recipeID ?? library.upNextNotes.first { $0.title.localizedCaseInsensitiveCompare(entry.title) == .orderedSame }?.id
                case .web(let url, let title):
                    finds.queue(FoundRecipe(link: url, title: title), at: index)
                }
                if let id, let index { await library.moveQueued(id, to: index) }
            }
        }
        return true
    }

    /// Lands just before `target` when one's under the drag. Otherwise something new fills the day's main meal if that's open, a meal from
    /// another day keeps its own, and one from the same day goes ahead of `lead`, the dish the day shows.
    func drop(_ cards: [BoardCard], on day: Date, before target: MealPlanEntry? = nil, leading lead: MealPlanEntry? = nil) -> Bool {
        guard !cards.isEmpty else { return false }
        let isOpen = !library.mealPlan.contains { $0.day == key(day) && $0.meal == meal }
        let meal = target?.meal ?? (isOpen ? meal : AppSettings.defaultMeal())
        Haptic.drop.play()
        Task {
            for card in cards {
                switch card {
                case .recipe(let id):
                    guard let recipe = library.recipe(id: id) else { continue }
                    await library.plan(recipe, on: day, meal: meal, before: target)
                case .note(let id):
                    guard let note = library.upNextNotes.first(where: { $0.id == id }) else { continue }
                    await library.plan(note, on: day, meal: meal, before: target)
                case .meal(let id):
                    guard let entry = library.mealPlan.first(where: { $0.id == id }) else { continue }
                    let before = target ?? (entry.day == key(day) ? lead : nil)
                    guard before != nil || entry.day != key(day) else { continue }
                    await library.place(entry, on: key(day), before: before)
                case .web(let url, let title):
                    await finds.plan(FoundRecipe(link: url, title: title), on: day, meal: meal, before: target)
                }
            }
        }
        return true
    }
}

extension View {
    /// Drags `card`, leaving its place empty while it's lifted so it reads as moving rather than copied.
    func movable(_ card: BoardCard, dragging: Binding<BoardCard?>, @ViewBuilder preview: @escaping () -> some View) -> some View {
        let lifted = dragging.wrappedValue == card
        return opacity(lifted ? 0 : 1)
            .draggable(card, preview: preview)
            .modifier(DragTracking(card: card, dragging: dragging))
            .animation(Motion.turn, value: lifted)
    }

    // A drag preview is drawn outside the window's view tree, so it gets none of the app's environment.
    func dragPreviewEnvironment(_ library: RecipeLibrary, accent: Color, appearance: ThemePalette) -> some View {
        frame(width: 220)
            .background(appearance.surface ?? Color(white: 0.5, opacity: 0.15))
            .background(.background)
            .environmentObject(library)
            .environment(\.appAccent, accent)
            .environment(\.appearance, appearance)
    }
}

/// Older systems can't follow a drag session, so there the card stays put while its preview moves.
private struct DragTracking: ViewModifier {
    let card: BoardCard
    @Binding var dragging: BoardCard?

    func body(content: Content) -> some View {
        if #available(iOS 27.0, macOS 26.0, *) {
            content.onDragSessionUpdated { session in
                switch session.phase {
                case .initial, .active: if dragging != card { dragging = card }
                default: if dragging == card { dragging = nil }
                }
            }
        } else {
            content
        }
    }
}

import RecipeKit
import SwiftUI

@MainActor
final class CookSession: ObservableObject {
    @Published var current: UUID?
    @Published var isPresented = false
    @Published var stepIndex: [UUID: Int] = [:] {
        didSet { if stepIndex != oldValue { touch() } }
    }
    /// How many times the written recipe is being made; ingredient amounts follow it.
    @Published var scale = 1.0
    /// When a step was last turned. Nil when nothing is being cooked.
    @Published private(set) var lastActive: Date?

    /// Opened from the recipe's own page, whose color stays at the top while the steps rise over it.
    private(set) var startedOverItsPage = false

    private let defaults: UserDefaults?
    private static let storeKey = "cookSession"

    /// What survives the app closing, so cooking goes on at the right step.
    struct Saved: Codable, Equatable {
        var recipe: UUID
        var step: Int
        var scale: Double
        var lastActive: Date
    }

    /// For previews and tests: neither restores nor saves.
    init(current: UUID? = nil, stepIndex: [UUID: Int] = [:], lastActive: Date? = nil) {
        defaults = nil
        self.current = current
        self.stepIndex = stepIndex
        self.lastActive = lastActive
    }

    init(restoringFrom defaults: UserDefaults) {
        self.defaults = defaults
        if let saved = defaults.data(forKey: Self.storeKey).flatMap({ try? JSONDecoder().decode(Saved.self, from: $0) }) { restore(saved) }
    }

    func start(_ recipe: Recipe, scale: Double = 1, overItsPage: Bool = false) {
        if current != recipe.id || !isPresented { self.scale = scale }
        current = recipe.id
        #if os(iOS)
        startedOverItsPage = overItsPage
        var transaction = Transaction()
        transaction.disablesAnimations = overItsPage
        withTransaction(transaction) { isPresented = true }
        #else
        isPresented = true
        #endif
        touch()
    }

    func resume() {
        guard current != nil else { return }
        #if os(iOS)
        startedOverItsPage = false
        #endif
        isPresented = true
        touch()
    }

    /// Ends the session and returns it, so finishing can be undone.
    @discardableResult
    func finish() -> Saved? {
        let saved = saved
        if let current { stepIndex[current] = nil }
        current = nil
        lastActive = nil
        save()
        return saved
    }

    func restore(_ saved: Saved) {
        stepIndex[saved.recipe] = saved.step
        current = saved.recipe
        scale = saved.scale
        lastActive = saved.lastActive
        save()
    }

    /// The session as `NextMeal` reads it, kept alive by the last timer still running.
    func cooking(timers: [CookTimer]) -> NextMeal.Cooking? {
        guard let current, let lastActive else { return nil }
        let step = stepIndex[current] ?? 0, timerEndsAt = timers.filter { $0.recipeID == current }.map(\.endsAt).max()
        // A look at the first step isn't cooking, and would hide the next meal for hours.
        guard isPresented || step > 0 || timerEndsAt != nil else { return nil }
        return NextMeal.Cooking(recipeID: current, step: step, lastActive: lastActive, timerEndsAt: timerEndsAt)
    }

    private var saved: Saved? {
        guard let current, let lastActive else { return nil }
        return Saved(recipe: current, step: stepIndex[current] ?? 0, scale: scale, lastActive: lastActive)
    }

    private func touch() {
        guard isPresented else { return }
        lastActive = Date()
        save()
    }

    private func save() {
        guard let defaults else { return }
        defaults.set(saved.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.storeKey)
    }
}

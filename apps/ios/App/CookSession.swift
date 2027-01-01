import RecipeKit
import SwiftUI

@MainActor
final class CookSession: ObservableObject {
    @Published var current: UUID?
    @Published var isPresented = false
    @Published var stepIndex: [UUID: Int] = [:]
    /// How many times the written recipe is being made; ingredient amounts follow it.
    @Published var scale = 1.0

    /// Opened from the recipe's own page, whose color stays at the top while the steps rise over it.
    private(set) var startedOverItsPage = false

    init(current: UUID? = nil, stepIndex: [UUID: Int] = [:]) {
        self.current = current
        self.stepIndex = stepIndex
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
    }
}

import RecipeKit
import SwiftUI

@MainActor @Observable
final class ImportProgressModel {
    enum State { case waiting, running, done, skipped }

    struct Step: Identifiable {
        let id: Int
        let title: String
        var state = State.waiting
    }

    private(set) var steps: [Step] = []
    /// What the recipe is called, once that's known.
    private(set) var title: String?
    /// The source's own words, when the on-device model has to read them.
    private(set) var sourceLines: [String] = []
    /// What the model has read and written so far.
    private(set) var ingredients: [String] = []
    private(set) var written: [String] = []
    /// The whole recipe in words, maybe before its photos.
    private(set) var recipe: Recipe?

    /// The on-device model is working, which can take a while.
    var isWriting: Bool { steps.contains { $0.state == .running && SlowImportStep.titles.contains($0.title) } }

    /// "5 ingredients so far", while the model is working.
    var writingText: String? {
        guard isWriting else { return nil }
        if !written.isEmpty { return "Writing step \(written.count + 1)" }
        return ingredients.isEmpty ? "Reading every word" : "\(ingredients.count) \(ingredients.count == 1 ? "ingredient" : "ingredients") so far"
    }

    var doneCount: Int { steps.filter { $0.state == .done || $0.state == .skipped }.count }

    var fraction: Double {
        guard !steps.isEmpty else { return 0 }
        let running = steps.filter { $0.state == .running }.count
        return (Double(doneCount) + Double(running) * 0.5) / Double(steps.count)
    }

    /// Safe to call from any thread; events apply in order on the main actor.
    nonisolated var report: ImportProgress {
        { [weak self] event in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.apply(event) } }
        }
    }

    func apply(_ event: ImportEvent) {
        withAnimation(.snappy) {
            switch event {
            case .plan(let titles): steps = titles.enumerated().map { Step(id: $0.offset, title: $0.element) }
            case .began(let index): set(index, .running)
            case .finished(let index): set(index, .done)
            case .skipped(let index): set(index, .skipped)
            case .titled(let title): self.title = title
            case .source(let lines): sourceLines = lines
            case .found(let ingredient): ingredients.append(ingredient)
            case .wrote(let step): written.append(step)
            case .read(let recipe): self.recipe = recipe
            }
        }
    }

    private func set(_ index: Int, _ state: State) {
        guard steps.indices.contains(index) else { return }
        steps[index].state = state
    }
}

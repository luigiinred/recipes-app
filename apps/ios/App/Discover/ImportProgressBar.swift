import SwiftUI

/// How far the reading has come: a segment for each step, and the step's name.
struct ImportProgressBar: View {
    @ObservedObject var model: ImportProgressModel
    @Environment(\.appAccent) private var accent

    private var current: Int { min(model.steps.count, model.steps.filter { $0.state == .done || $0.state == .skipped }.count + 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Reading the recipe").appFont(.headline)
                Spacer(minLength: 8)
                if !model.steps.isEmpty { Text("\(current) of \(model.steps.count)").appFont(.subheadline).foregroundStyle(.secondary).monospacedDigit() }
            }
            HStack(spacing: 6) {
                ForEach(0..<max(3, model.steps.count), id: \.self) { index in
                    Capsule().fill(isReached(index) ? AnyShapeStyle(accent) : AnyShapeStyle(.well)).frame(height: 4)
                }
            }
            // Keeps its line while there's nothing to say, so the bar doesn't grow.
            Text(model.foundText ?? model.steps.first { $0.state == .running }?.title ?? " ")
                .appFont(.subheadline).foregroundStyle(.secondary).contentTransition(.opacity)
        }
        .padding(16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Reading the recipe")
        .accessibilityValue(model.foundText ?? (model.steps.isEmpty ? "Starting" : "Step \(current) of \(model.steps.count)"))
    }

    private func isReached(_ index: Int) -> Bool {
        model.steps.indices.contains(index) && model.steps[index].state != .waiting
    }
}

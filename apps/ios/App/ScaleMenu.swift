import SwiftUI

/// Chooses how many times to make a recipe; ingredient amounts and servings follow.
struct ScaleMenu: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accentInk) private var ink
    @Binding var scale: Double
    /// At this scale; without one the label shows the multiple.
    var servings: Int?

    static let choices: [(value: Double, title: String)] = [
        (0.5, "½×"), (1, "1×"), (1.5, "1½×"), (2, "2×"), (3, "3×"), (4, "4×"),
    ]

    private var title: String { Self.choices.first { $0.value == scale }?.title ?? "\(scale.formatted())×" }

    var body: some View {
        Menu {
            Picker("Scale", selection: $scale.animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy)) {
                ForEach(Self.choices, id: \.value) { Text($0.title).tag($0.value) }
            }
        } label: {
            Label(servings.map { "Serves \($0)" } ?? "Scale \(title)", systemImage: "slider.horizontal.3")
                .appFont(.subheadline, weight: .semibold)
                .foregroundStyle(ink)
                .padding(.vertical, 13)
                .contentShape(Rectangle())
        }
        .padding(.vertical, -13)
        .sensoryFeedback(.selection, trigger: scale)
        .accessibilityLabel("Scale recipe")
        .accessibilityValue(servings.map { "\(title), serves \($0)" } ?? title)
    }
}

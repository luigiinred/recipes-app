import RecipeKit
import SwiftUI

/// The column that ingredient amounts and step numbers share, and the type beside it, in points at the default text size.
struct SpineMetrics: Equatable {
    var column: CGFloat
    var gap: CGFloat
    var text: CGFloat
    var rowPadding: CGFloat
    var stepColumn: CGFloat
    var stepGap: CGFloat
    var stepText: CGFloat
    var stepNumber: CGFloat
    var stepSpacing: CGFloat
    /// A tall photo stops here and keeps its shape, so it never fills the screen between two steps.
    var photoHeight: CGFloat

    static let compact = SpineMetrics(column: 34, gap: 10, text: 17, rowPadding: 7, stepColumn: 34, stepGap: 10, stepText: 17, stepNumber: 34, stepSpacing: 26, photoHeight: 440)
    static let wide = SpineMetrics(column: 34, gap: 10, text: 18, rowPadding: 9, stepColumn: 48, stepGap: 18, stepText: 20, stepNumber: 44, stepSpacing: 34, photoHeight: 420)
    static let cook = SpineMetrics(column: 40, gap: 10, text: 20, rowPadding: 4, stepColumn: 40, stepGap: 10, stepText: 20, stepNumber: 34, stepSpacing: 26, photoHeight: 440)
    /// A phone on its side.
    static let short: SpineMetrics = {
        var metrics = compact
        metrics.photoHeight = 240
        return metrics
    }()

    static let readingWidth: CGFloat = 620

    /// Two digits are set smaller, so they fill the column instead of leaving it.
    func numberSize(for number: Int) -> CGFloat {
        switch number {
        case ..<10: stepNumber
        case ..<100: stepNumber * 0.78
        default: stepNumber * 0.52
        }
    }
}

extension EnvironmentValues {
    @Entry var spine = SpineMetrics.compact
}

extension ShapeStyle where Self == Color {
    /// Quieter than the words it sits beside. The system's secondary falls under 4.5:1 on a light page.
    static var quietInk: Color { .primary.opacity(0.62) }
}

extension EnvironmentValues {
    /// The accent for words, darkened or lightened where it would be hard to read on the page.
    var accentInk: Color {
        appAccent.readable(on: appearance.canvas ?? (colorScheme == .dark ? .black : .white))
    }
}

extension Color {
    /// The same hue, moved toward black on a light page and white on a dark one until it reaches `contrast`.
    func readable(on page: Color, contrast: Double = 5) -> Color {
        let ink = resolve(in: EnvironmentValues()), paper = page.resolve(in: EnvironmentValues()).luminance
        let current = ink.luminance
        if paper > 0.18 {
            let limit = max(0, (paper + 0.05) / contrast - 0.05)
            guard current > limit else { return self }
            let scale = Float(limit / current)
            return Color(.sRGBLinear, red: Double(ink.linearRed * scale), green: Double(ink.linearGreen * scale), blue: Double(ink.linearBlue * scale))
        }
        let limit = min(1, contrast * (paper + 0.05) - 0.05)
        guard current < limit else { return self }
        let white = Float((limit - current) / (1 - current))
        func lift(_ channel: Float) -> Double { Double(channel + (1 - channel) * white) }
        return Color(.sRGBLinear, red: lift(ink.linearRed), green: lift(ink.linearGreen), blue: lift(ink.linearBlue))
    }
}

extension Color.Resolved {
    var luminance: Double { Double(0.2126 * linearRed + 0.7152 * linearGreen + 0.0722 * linearBlue) }
}

extension VerticalAlignment {
    private enum CapLine: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.firstTextBaseline] }
    }

    /// The top of the capitals in the first line, so type of two sizes hangs from one edge.
    fileprivate static let capLine = VerticalAlignment(CapLine.self)
}

private struct SpineFont: ViewModifier {
    @Environment(\.appFontFamily) private var family
    @ScaledMetric(relativeTo: .body) private var unit: CGFloat = 1
    let size: CGFloat
    let weight: Font.Weight

    func body(content: Content) -> some View {
        let font = family.map { Font.custom($0, fixedSize: size * unit) } ?? Font.system(size: size * unit)
        content.font(font.weight(weight))
    }
}

extension View {
    fileprivate func spineFont(_ size: CGFloat, weight: Font.Weight = .regular) -> some View { modifier(SpineFont(size: size, weight: weight)) }
}

/// The amount in its own right-aligned column, so a list of them reads down one edge. At the largest text sizes a measure sits above the name.
struct AlignedIngredientLine: View {
    @Environment(\.accentInk) private var ink
    @Environment(\.spine) private var spine
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var unit: CGFloat = 1
    let text: String

    var body: some View {
        let ingredient = Ingredient(parsing: text)
        Group {
            if typeSize.isAccessibilitySize {
                if ingredient.unit == nil {
                    Text(IngredientLine.styled(text, amountColor: ink))
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        amount(ingredient.displayAmount)
                        Text(Self.named(ingredient))
                    }
                }
            } else {
                let hangs = Self.fitsColumn(ingredient.displayQuantity)
                HStack(alignment: .firstTextBaseline, spacing: spine.gap * unit) {
                    // A space keeps a baseline to align to.
                    amount(hangs && !ingredient.quantity.isEmpty ? ingredient.displayQuantity : " ")
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .frame(width: spine.column * unit, alignment: .trailing)
                    Text(hangs ? Self.measured(ingredient) : IngredientLine.styled(text, amountColor: ink))
                }
            }
        }
        .spineFont(spine.text)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isStaticText)
    }

    private func amount(_ text: String) -> some View {
        Text(text)
            .spineFont(spine.text, weight: .bold)
            .monospacedDigit()
            .foregroundStyle(ink)
            .contentTransition(reduceMotion ? .opacity : .numericText())
    }

    /// Whether an amount can share the column without shrinking past reading. Longer ones, like "1,000–1,200", run in with the text.
    static func fitsColumn(_ quantity: String) -> Bool {
        let ems = quantity.reduce(0.0) { width, character in
            switch character {
            case ".", ",", " ": width + 0.3
            case "0"..."9", "–": width + 0.6
            default: width + 0.85
            }
        }
        return ems <= 3
    }

    private static func measured(_ ingredient: Ingredient) -> AttributedString {
        guard !ingredient.quantity.isEmpty, let unit = ingredient.unit else { return named(ingredient) }
        var result = AttributedString(unit.label(forQuantity: Ingredient.standardQuantity(ingredient.quantity, unit: unit)) + " ")
        result.foregroundColor = .quietInk
        return result + named(ingredient)
    }

    private static func named(_ ingredient: Ingredient) -> AttributedString {
        AttributedString(ingredient.name) + IngredientLine.note(ingredient)
    }
}

/// Every ingredient under its group's title, set in one column of amounts.
struct IngredientPage: View {
    @Environment(\.spine) private var spine
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var unit: CGFloat = 1
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(recipe.ingredientGroups.enumerated()), id: \.offset) { position, group in
                if let title = group.title {
                    Text(title)
                        .spineFont(spine.text, weight: .semibold)
                        .foregroundStyle(.quietInk)
                        .padding(.leading, typeSize.isAccessibilitySize ? 0 : (spine.column + spine.gap) * unit)
                        .padding(.top, position == 0 ? spine.rowPadding : 20 - spine.rowPadding)
                        .padding(.bottom, 8 - min(8, spine.rowPadding))
                        .accessibilityAddTraits(.isHeader)
                        .uncovered(group.items.first?.index ?? 0)
                }
                ForEach(group.items, id: \.index) { index, text in
                    AlignedIngredientLine(text: text)
                        .padding(.vertical, typeSize.isAccessibilitySize ? 12 : spine.rowPadding)
                        .contentShape(Rectangle())
                        .textSelection(.disabled)
                        .conversionMenu(for: text)
                        .uncovered(index + 1)
                }
            }
        }
    }
}

/// A step set beside its number, with whatever belongs to it underneath.
struct StepLine<Detail: View>: View {
    @Environment(\.accentInk) private var ink
    @Environment(\.appFontFamily) private var family
    @Environment(\.spine) private var spine
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var unit: CGFloat = 1
    let number: Int
    let text: String
    @ViewBuilder let detail: Detail

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                numeral
                column
            }
        } else {
            HStack(alignment: .capLine, spacing: spine.stepGap * unit) {
                numeral
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(width: spine.stepColumn * unit, alignment: .trailing)
                    .padding(.vertical, -Self.numeralLeading * spine.numberSize(for: number) * unit)
                    .alignmentGuide(.capLine) { $0[.firstTextBaseline] - Self.capHeight * spine.numberSize(for: number) * unit }
                column
                    .alignmentGuide(.capLine) { $0[.firstTextBaseline] - Self.capHeight * spine.stepText * unit }
            }
        }
    }

    private static var capHeight: CGFloat { 0.7 }
    /// The empty line space above and below a numeral, which would push one-line steps apart.
    private static var numeralLeading: CGFloat { 0.2 }

    private var numeral: some View {
        Text("\(number)")
            .spineFont(spine.numberSize(for: number), weight: family == nil ? .heavy : .bold)
            .monospacedDigit()
            .foregroundStyle(ink)
            .accessibilityLabel("Step \(number)")
            .accessibilityAddTraits(.isHeader)
    }

    private var column: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(text)
                .spineFont(spine.stepText)
                .lineSpacing(4)
                .multilineTextAlignment(.leading)
            detail
        }
        .frame(maxWidth: SpineMetrics.readingWidth, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The ingredients a step uses, as one line under it.
struct StepIngredients: View {
    @Environment(\.accentInk) private var ink
    let step: String
    let ingredients: [String]

    var body: some View {
        let used = IngredientMatcher.indices(in: step, ingredients: ingredients).map { Ingredient(parsing: ingredients[$0]) }
        if !used.isEmpty {
            Text(used.map(Self.short).joined(separator: ", "))
                .appFont(.subheadline, weight: .medium)
                .foregroundStyle(ink)
                .multilineTextAlignment(.leading)
                .accessibilityLabel("Uses " + used.map(Self.short).joined(separator: ", "))
        }
    }

    /// "2 tbsp olive oil", without the preparation and with the amount kept beside what it measures.
    private static func short(_ ingredient: Ingredient) -> String {
        let amount = ingredient.displayAmount
        return amount.isEmpty ? ingredient.name : amount.replacingOccurrences(of: " ", with: "\u{00A0}") + "\u{00A0}" + ingredient.name
    }
}

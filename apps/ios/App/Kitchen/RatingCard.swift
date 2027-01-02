import RecipeKit
import StoreKit
import SwiftUI

/// Two ways to help, rating the app or sharing it, on a pale wash of the dish above.
struct RatingCard: View {
    /// Turning this off leaves the rest of the app as it is, should App Review object to the card.
    static let isOffered = true

    @Environment(RatingStore.self) private var ratings
    @Environment(\.requestReview) private var requestReview
    @Environment(\.openURL) private var openURL
    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var isTitleFocused: Bool
    @State private var isTestFlight = false
    let card: RatingStore.Card
    /// The dish's, or nil with no dish above or one without a photo.
    let color: RecipeColor?
    /// Everything on one line, where there's width for it.
    let isRow: Bool

    private var wash: RatingWash? { color.map { RatingWash($0, scheme: scheme, increasedContrast: contrast == .increased) } }
    private var isLarge: Bool { typeSize.isAccessibilitySize }
    private var motion: Animation { reduceMotion ? Motion.reduced : Motion.settle }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Radius.large, style: .continuous) }

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(wash.map { AnyShapeStyle($0.tone.color.opacity($0.card)) } ?? AnyShapeStyle(.well), in: shape)
            .overlay(alignment: .topTrailing) { close }
            .animation(motion, value: color)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("rating.card")
            .rises(once: "rating.card")
            .onScrollVisibilityChange(threshold: 0.5) { if $0 { ratings.seen() } }
            .task { isTestFlight = await ReviewPrompt.isTestFlight }
            .onChange(of: card) { isTitleFocused = true }
    }

    @ViewBuilder
    private var content: some View {
        if isRow, !isLarge {
            HStack(spacing: 20) {
                words
                HStack(spacing: 10) { buttons(fills: false) }.padding(.trailing, 32)
            }
        } else {
            let layout = isLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            VStack(alignment: .leading, spacing: 14) {
                words
                if card != .shared { layout { buttons(fills: true) } }
            }
        }
    }

    private var words: some View {
        HStack(alignment: isRow ? .center : .top, spacing: 12) {
            if !isLarge { FoodArt(.tomato, size: 40, angle: .degrees(-8)).lands(once: "rating.food").accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: 3) {
                Text(card.title)
                    .appFont(.headline, weight: .bold)
                    .padding(.trailing, isRow && !isLarge ? 0 : 28)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isTitleFocused)
                Text(card.message).appFont(.subheadline).foregroundStyle(Color.primary.opacity(0.8))
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentTransition(.opacity)
    }

    // MARK: Buttons

    @ViewBuilder
    private func buttons(fills: Bool) -> some View {
        switch card {
        case .ask:
            Button(action: rate) { label("Rate the App", isMain: true, fills: fills) }.buttonStyle(PressStyle())
            if let listing = AppStoreLink.listing {
                AppShareButton(link: listing) { withAnimation(motion) { ratings.shared() } } label: { label("Share the App", isMain: false, fills: fills) }
                    .buttonStyle(PressStyle())
            }
        case .rated:
            if let page = AppStoreLink.writeReview {
                Button { openURL(page) } label: { label("Open the App Store", isMain: false, fills: fills) }.buttonStyle(PressStyle())
            }
        case .shared:
            EmptyView()
        }
    }

    private func label(_ title: String, isMain: Bool, fills: Bool) -> some View {
        Text(title)
            .appFont(.subheadline, weight: .bold)
            .lineLimit(isLarge ? 2 : 1)
            .minimumScaleFactor(0.8)
            .multilineTextAlignment(.center)
            .foregroundStyle(isMain ? wash == nil ? AnyShapeStyle(Theme.onAccent) : AnyShapeStyle(.white) : AnyShapeStyle(Color.primary))
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .frame(maxWidth: fills ? .infinity : nil, minHeight: 44)
            .background(fill(isMain: isMain), in: Capsule())
            .contentShape(Capsule())
    }

    private func fill(isMain: Bool) -> AnyShapeStyle {
        guard let wash else { return isMain ? AnyShapeStyle(accent) : AnyShapeStyle(.well) }
        return AnyShapeStyle(isMain ? wash.button.color : wash.tone.color.opacity(wash.quietButton))
    }

    private var close: some View {
        Button { withAnimation(motion) { ratings.close() } } label: {
            Image(systemName: "xmark")
                .appFont(.footnote, weight: .bold)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .foregroundStyle(Color.primary.opacity(0.7))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Close")
        .accessibilitySortPriority(-1)
    }

    private func rate() {
        let destination = withAnimation(motion) { ratings.rate(isTestFlight: isTestFlight) }
        if destination == .writeReview, let page = AppStoreLink.writeReview { openURL(page) } else { requestReview() }
    }
}

extension RatingStore.Card {
    var title: String { self == .ask ? "Help Support Development" : "Thank you" }

    var message: String {
        switch self {
        case .ask: "Recipes is free and open source, with no ads. A quick rating, or sharing it with a friend, makes a real difference."
        case .rated(.dialog): "If Apple's rating box didn't open, you can rate on the App Store instead."
        case .rated(.writeReview): "If the App Store didn't open, you can try it again from here."
        case .shared: "Sharing it helps more people cook with it."
        }
    }
}

/// How one dish's color is thinned out for the card, and what its main button is filled with.
struct RatingWash: Equatable {
    let tone: RecipeColor.Tone
    let button: RecipeColor.Tone
    let card: Double
    let quietButton = 0.16

    init(_ color: RecipeColor, scheme: ColorScheme, increasedContrast: Bool = false) {
        tone = scheme == .dark ? color.light : color.ink
        card = scheme == .dark ? 0.17 : 0.1
        button = increasedContrast ? color.deeper : scheme == .dark ? color.deep : color.ink
    }
}

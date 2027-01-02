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

    private var wash: RatingWash? { color.map(wash) }
    private func wash(_ color: RecipeColor) -> RatingWash { RatingWash(color, scheme: scheme, increasedContrast: contrast == .increased) }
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
            // At the largest text the card is taller than the screen.
            .onScrollVisibilityChange(threshold: 0.3) { ratings.seen($0) }
            .task { isTestFlight = await ReviewPrompt.isTestFlight }
            // Right after Rate, VoiceOver belongs to Apple's dialog.
            .onChange(of: card) { old, new in if old == .rated || new == .shared { isTitleFocused = true } }
            .task(id: card) {
                guard card == .rated, (try? await Task.sleep(for: RatingStore.watchesFor)) != nil else { return }
                withAnimation(motion) { ratings.watchEnded() }
            }
            .modifier(OpeningSigns { ratings.saw($0) })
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
                if card.hasButtons { layout { buttons(fills: true) } }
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
        case .offersStore:
            if let page = AppStoreLink.writeReview {
                Button {
                    withAnimation(motion) { ratings.openStore() }
                    openURL(page)
                } label: { label("Open the App Store", isMain: false, fills: fills) }.buttonStyle(PressStyle())
            }
        case .rated, .shared:
            EmptyView()
        }
    }

    private func label(_ title: String, isMain: Bool, fills: Bool) -> some View {
        Text(title)
            .appFont(.subheadline, weight: .bold)
            .lineLimit(isLarge ? 2 : 1)
            .minimumScaleFactor(0.8)
            .multilineTextAlignment(.center)
            .foregroundStyle(isMain ? Color.white : Color.primary)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .frame(maxWidth: fills ? .infinity : nil, minHeight: 44)
            .background(fill(isMain: isMain), in: Capsule())
            .contentShape(Capsule())
    }

    private func fill(isMain: Bool) -> AnyShapeStyle {
        // White is hard to read on the accent itself, so with no dish's color the button is a deeper tomato.
        if isMain { return AnyShapeStyle((wash ?? wash(Paper.tomato.recipeColor)).button.color) }
        return wash.map { AnyShapeStyle($0.tone.color.opacity($0.quietButton)) } ?? AnyShapeStyle(.well)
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

/// What the system announces when something opens over the app or in its place.
private struct OpeningSigns: ViewModifier {
    let saw: (RatingStore.Sign) -> Void

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in saw(.leftApp) }
            .onReceive(NotificationCenter.default.publisher(for: UIWindow.didBecomeVisibleNotification)) { _ in saw(.newWindow) }
        #else
        content
        #endif
    }
}

extension RatingStore.Card {
    var hasButtons: Bool { self != .rated && self != .shared }

    var title: String { self == .ask ? "Help Support Development" : "Thank you" }

    var message: String {
        switch self {
        case .ask: "Recipes is free and open source, with no ads. A quick rating, or sharing it with a friend, makes a real difference."
        case .rated: "Your support means a lot."
        case .offersStore where !RatingStore.canTellIfOpened: "You can also rate on the App Store."
        case .offersStore(after: .dialog): "If Apple's rating box didn't open, you can rate on the App Store instead."
        case .offersStore(after: .writeReview): "If the App Store didn't open, you can try it again from here."
        case .shared: "Every share helps someone else find Recipes."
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

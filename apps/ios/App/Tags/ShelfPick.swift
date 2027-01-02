import RecipeKit
import SwiftUI

private let cream = Paper.plum.label

/// Asks a shelf to choose.
struct ShelfPickButton: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let paper: Paper
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if !typeSize.isAccessibilitySize { Image(systemName: "shuffle").accessibilityHidden(true) }
                Text("Pick One for Me")
            }
                .appFont(.subheadline, weight: .bold)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .foregroundStyle(paper.isDark ? AnyShapeStyle(paper.fill) : AnyShapeStyle(cream))
                .background(paper.label, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// One dish dealt onto a shelf's band, in place of its title.
struct ShelfPick: View {
    enum Arrangement { case tall, wide, beside }
    enum Spot { case button, dish }

    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.referenceDate) private var fixedNow
    let recipe: Recipe
    let note: String
    let style: ShelfStyle
    let arrangement: Arrangement
    let focus: AccessibilityFocusState<Spot?>.Binding
    let open: () -> Void
    let another: () -> Void
    let close: () -> Void

    private var now: Date { fixedNow ?? Date() }
    private var isPlanned: Bool {
        let today = DayKey.string(from: now)
        return library.mealPlan.contains { $0.recipeID == recipe.id && $0.day == today && $0.meal == .dinner }
    }

    var body: some View {
        Group {
            switch arrangement {
            case .tall:
                VStack(spacing: 14) {
                    ZStack(alignment: .top) {
                        heading.multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 44).padding(.horizontal, 48)
                        closeButton.frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    picture(240)
                    words(.center)
                    buttons.frame(maxWidth: 460)
                }
            case .wide:
                HStack(spacing: 24) {
                    picture(210)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .top) {
                            heading.frame(minHeight: 44)
                            Spacer(minLength: 8)
                            closeButton
                        }
                        words(.leading)
                        buttons.frame(maxWidth: 380)
                    }
                }
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity, alignment: .leading)
            case .beside:
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 0) {
                        heading.lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        closeButton.padding(.vertical, -6).padding(.trailing, -6)
                    }
                    picture(168).frame(maxWidth: .infinity)
                    words(.leading)
                    buttons
                }
            }
        }
        .foregroundStyle(style.paper.label)
    }

    private var heading: some View {
        Text("How about this?")
            .appFont(arrangement == .beside ? .headline : arrangement == .wide ? .title3 : .title2, weight: .heavy)
            .accessibilityAddTraits(.isHeader)
            .rises(once: "shelf.pick.heading")
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .appFont(.footnote, weight: .bold)
                .frame(width: 32, height: 32)
                .background(style.paper.label.opacity(0.16), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityLabel("Close")
    }

    private func picture(_ size: CGFloat) -> some View {
        Button(action: open) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { RecipeImageView(recipe: recipe) }
                .clipShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                .recipeZoomSource(recipe.id, in: "pick", cornerRadius: Radius.medium)
                .padding(6)
                .background(cream, in: RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: size, maxHeight: size)
        .rotationEffect(.degrees(-2))
        .lands(tilt: 12)
        .id(recipe.id)
        .transition(reduceMotion ? .opacity : .asymmetric(insertion: .offset(x: 120, y: -60).combined(with: .opacity), removal: .offset(x: -160, y: 30).combined(with: .opacity)))
        .accessibilityHidden(true)
    }

    private func words(_ alignment: HorizontalAlignment) -> some View {
        Button(action: open) {
            VStack(alignment: alignment, spacing: 2) {
                Text(recipe.title)
                    .appFont(arrangement == .beside ? .headline : arrangement == .wide ? .largeTitle : .title2, weight: .heavy)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(alignment == .center ? .center : .leading)
                if arrangement != .beside { Text(note).appFont(.subheadline) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(recipe.id)
        .transition(.opacity)
        .accessibilityHint("Opens the recipe")
        .accessibilityFocused(focus, equals: .dish)
    }

    @ViewBuilder
    private var buttons: some View {
        if typeSize.isAccessibilitySize { VStack(spacing: 10) { planButton; anotherButton } } else { HStack(spacing: 10) { planButton; anotherButton } }
    }

    @ViewBuilder
    private var planButton: some View {
        if isPlanned {
            if arrangement == .beside { Text("On for Tonight").pickLabel(isBig: false) } else { Label("On for Tonight", systemImage: "checkmark").pickLabel(isBig: true) }
        } else {
            Button(action: plan) {
                Text("Plan for Tonight")
                    .pickLabel(isBig: arrangement != .beside)
                    .foregroundStyle(style.paper.isDark ? AnyShapeStyle(style.paper.fill) : AnyShapeStyle(cream))
                    .background(style.paper.label, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private var anotherButton: some View {
        Button(action: another) {
            Group {
                if arrangement == .beside {
                    Image(systemName: "shuffle").appFont(.subheadline, weight: .bold).frame(width: 44, height: 44)
                } else {
                    Label("Another", systemImage: "shuffle").pickLabel(isBig: true)
                }
            }
            .background(style.paper.label.opacity(0.16), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Another")
    }

    private func plan() {
        Haptic.drop.play()
        Task {
            let undo = await library.undoable { _ = await library.plan(recipe, on: now, meal: .dinner) }
            ToastCenter.shared.show("\(recipe.title) is on for tonight") { await undo() }
        }
    }
}

private extension View {
    func pickLabel(isBig: Bool) -> some View {
        appFont(isBig ? .body : .subheadline, weight: .bold)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, isBig ? 18 : 6)
            .frame(maxWidth: .infinity, minHeight: isBig ? 48 : 44)
    }
}

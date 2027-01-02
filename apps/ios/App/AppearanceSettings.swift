import RecipeKit
import SwiftUI

struct AppearanceSettingsPage: View {
    var body: some View {
        ScrollView {
            AppearanceChoices()
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
        }
        .groupedPage()
        .settingsPage("Appearance")
    }
}

/// The page's color, and the app's icon.
struct AppearanceChoices: View {
    @AppStorage(AppSettings.Key.appearance) private var appearance = Appearance.system
    @ScaledMetric(relativeTo: .subheadline) private var nameWidth = 92.0
    @Environment(\.appearance) private var palette
    @Environment(\.appAccent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            group("Color Scheme") {
                FittingGrid(columns: [6, 3, 2, 1], minimumWidth: nameWidth, spacing: 8) {
                    ForEach(Appearance.allCases) { modeCard($0) }
                }
            }
            group("App Icon") {
                AppIconPicker()
                #if os(macOS)
                Text("On a Mac, your icon shows in the Dock while Recipes is open.")
                    .appFont(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
                #endif
            }
        }
    }

    private func group(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).appFont(.subheadline, weight: .semibold).foregroundStyle(.secondary).padding(.horizontal, 4)
            content()
        }
    }

    private func modeCard(_ mode: Appearance) -> some View {
        let selected = appearance == mode
        return Button { appearance = mode } label: {
            VStack(spacing: 8) {
                PhonePreview(shades: mode.shades)
                Text(mode.title)
                    .appFont(.subheadline, weight: selected ? .bold : .regular)
                    .foregroundStyle(selected ? .primary : .secondary)
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(palette.groupedCard, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.medium, style: .continuous)
                    .strokeBorder(selected ? accent : Color.secondary.opacity(0.2), lineWidth: selected ? 2 : 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(mode.title) appearance")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A grid with the most of `columns` that leaves each at least `minimumWidth`, so words in it never split.
struct FittingGrid<Content: View>: View {
    let columns: [Int]
    let minimumWidth: CGFloat
    let spacing: CGFloat
    var rowSpacing: CGFloat?
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(columns, id: \.self) { count in
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: .top), count: count), spacing: rowSpacing ?? spacing) { content }
                    .frame(idealWidth: CGFloat(count) * minimumWidth + CGFloat(count - 1) * spacing, maxWidth: .infinity)
            }
        }
    }
}

/// A tiny phone showing the page and cards, or two halves of it side by side for System.
private struct PhonePreview: View {
    let shades: [Shade]

    var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.secondary.opacity(0.12))
            .frame(width: 46, height: 80)
            .overlay {
                HStack(spacing: 0) {
                    ForEach(shades) { pane($0) }
                }
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .padding(3)
            }
            .accessibilityHidden(true)
    }

    private func pane(_ shade: Shade) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 3) {
                Circle().fill(shade.accent).frame(width: 5, height: 5)
                Capsule().fill(shade.accent.opacity(0.35)).frame(height: 3)
            }
            .padding(.top, 8)
            RoundedRectangle(cornerRadius: 4).fill(shade == .white ? shade.page : shade.card).frame(height: 18)
            RoundedRectangle(cornerRadius: 4).fill(shade == .white ? shade.page : shade.card).frame(height: 18)
            Spacer(minLength: 0)
            Capsule().fill(shade.accent).frame(height: 7).padding(.bottom, 6)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(shade == .white ? shade.card : shade.page)
    }
}

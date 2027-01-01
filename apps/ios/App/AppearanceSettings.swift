import RecipeKit
import SwiftUI

/// Light, dark or automatic, and the app's icon.
struct AppearanceSettingsPage: View {
    @AppStorage(AppSettings.Key.appearance) private var appearance = Appearance.system.rawValue
    @Environment(\.appAccent) private var accent

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                group("Color scheme") {
                    HStack(spacing: 10) {
                        ForEach(Appearance.allCases) { mode in modeCard(mode) }
                    }
                }
                group("App icon") {
                    AppIconPicker()
                    #if os(macOS)
                    Text("On a Mac, your icon shows in the Dock while Recipes is open.")
                        .appFont(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
                    #endif
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .settingsPage("Appearance")
    }

    private func group(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).appFont(.subheadline, weight: .semibold).foregroundStyle(.secondary).padding(.horizontal, 4)
            content()
        }
    }

    private func modeCard(_ mode: Appearance) -> some View {
        let selected = appearance == mode.rawValue
        return Button { appearance = mode.rawValue } label: {
            VStack(spacing: 8) {
                PhonePreview(mode: mode)
                Text(mode.title)
                    .appFont(.subheadline, weight: selected ? .bold : .regular)
                    .foregroundStyle(selected ? .primary : .secondary)
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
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

/// A tiny phone showing the page and cards in light, in dark, or both side by side for System.
private struct PhonePreview: View {
    let mode: Appearance

    var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.secondary.opacity(0.12))
            .frame(width: 58, height: 96)
            .overlay {
                HStack(spacing: 0) {
                    if mode != .dark { pane(page: Color(hex: "F2F2F7"), card: .white) }
                    if mode != .light { pane(page: .black, card: Color(hex: "1C1C1E")) }
                }
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .padding(3)
            }
            .accessibilityHidden(true)
    }

    private func pane(page: Color?, card: Color?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 3) {
                Circle().fill(Theme.defaultAccent).frame(width: 5, height: 5)
                Capsule().fill(Theme.defaultAccent.opacity(0.35)).frame(height: 3)
            }
            .padding(.top, 8)
            RoundedRectangle(cornerRadius: 4).fill(card ?? .clear).frame(height: 22)
            RoundedRectangle(cornerRadius: 4).fill(card ?? .clear).frame(height: 22)
            Spacer(minLength: 0)
            Capsule().fill(Theme.defaultAccent).frame(height: 7).padding(.bottom, 6)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(page)
    }
}

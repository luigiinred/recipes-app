import SwiftUI

/// A settings row's label: quiet symbols in one column, colored only on rows that do something. At the largest sizes the words get the room.
struct SettingsLabelStyle: LabelStyle {
    @Environment(\.dynamicTypeSize) private var typeSize
    var isAction = false

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            if !typeSize.isAccessibilitySize {
                configuration.icon
                    .foregroundStyle(isAction ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.primary))
                    .frame(width: 26)
                    .accessibilityHidden(true)
            }
            configuration.title.foregroundStyle(Color.primary)
        }
        .contentShape(Rectangle())
    }
}

extension LabelStyle where Self == SettingsLabelStyle {
    static var settings: SettingsLabelStyle { SettingsLabelStyle() }
    static var settingsAction: SettingsLabelStyle { SettingsLabelStyle(isAction: true) }
}

/// A title with a line about it underneath.
struct SettingsTitle: View {
    let title: String
    let detail: String

    init(_ title: String, detail: String) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail).appFont(.caption).foregroundStyle(.secondary)
        }
    }
}

extension View {
    /// The look every settings form shares.
    func settingsForm() -> some View {
        formStyle(.grouped)
            .labelStyle(.settings)
            .tint(Theme.accent)
            .environment(\.defaultMinListRowHeight, 52)
        #if os(macOS)
            .buttonStyle(.plain)
        #endif
    }

    /// A pop-up menu in a row: a quiet value, and on a Mac the arrows a plain button style would take away.
    func settingsPicker() -> some View {
        tint(.secondary)
        #if os(macOS)
            .buttonStyle(.automatic)
        #endif
    }

    func settingsPage(_ title: String) -> some View {
        settingsSpacing()
            .modifier(SettingsPageWidth())
            .themedCanvas()
            .navigationTitle(title)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    /// Room between a Settings page's title and its first section.
    func settingsSpacing() -> some View { safeAreaPadding(.top, 16) }

    /// The page a grouped list draws, behind content that isn't one.
    func groupedPage() -> some View { modifier(GroupedPage()) }
}

/// Keeps a page's rows to a comfortable width in the middle of a wide screen, without moving its scroll edges.
private struct SettingsPageWidth: ViewModifier {
    private static let limit: CGFloat = 680
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            // Content margins start under the sidebar, which would take the leading one.
            .safeAreaPadding(.horizontal, max(0, (width - Self.limit) / 2))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

private struct GroupedPage: ViewModifier {
    @Environment(\.appearance) private var appearance

    func body(content: Content) -> some View {
        content.background {
            #if os(iOS)
            (appearance.canvas ?? Color(uiColor: .systemGroupedBackground)).ignoresSafeArea()
            #else
            appearance.canvas?.ignoresSafeArea()
            #endif
        }
    }
}

extension ThemePalette {
    /// A card like a grouped list's rows.
    var groupedCard: AnyShapeStyle {
        #if os(iOS)
        AnyShapeStyle(surface ?? Color(uiColor: .secondarySystemGroupedBackground))
        #else
        AnyShapeStyle(.quinary)
        #endif
    }
}

private struct SavedSettingsKey: EnvironmentKey {
    static let defaultValue = UserDefaults.standard
}

extension EnvironmentValues {
    /// Where settings are read from when there are too many keys to bind to each.
    var savedSettings: UserDefaults {
        get { self[SavedSettingsKey.self] }
        set { self[SavedSettingsKey.self] = newValue }
    }
}

import SwiftUI

enum Theme {
    /// Resolved from the environment wherever it is drawn, so a recipe's own color can stand in for it.
    static let accent = AccentStyle()
    static let onAccent = OnAccentStyle()
    static let defaultAccentHex = "DB4738"
    static var defaultAccent: Color { Color(hex: defaultAccentHex) ?? .red }
}

private struct AppAccentKey: EnvironmentKey {
    static let defaultValue = Color(hex: Theme.defaultAccentHex) ?? .red
}

extension EnvironmentValues {
    /// The accent color as a `Color`, for the few places a style won't do (gradients, glass, swipe actions).
    var appAccent: Color {
        get { self[AppAccentKey.self] }
        set { self[AppAccentKey.self] = newValue }
    }
}

extension EnvironmentValues {
    /// A recipe's own color, while its page or Cook Mode is standing it in for the accent.
    @Entry var recipeTint: Color?

    /// Text and symbols on a fill of the accent. A recipe's color is pale in dark mode, where white wouldn't show.
    var onAccent: Color { recipeTint != nil && colorScheme == .dark ? .black : .white }
}

struct AccentStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color { environment.appAccent }
}

struct OnAccentStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color { environment.onAccent }
}

enum Appearance: String, CaseIterable, Identifiable {
    case light, dark, system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: "Light"
        case .dark: "Dark"
        case .system: "System"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .light: .light
        case .dark: .dark
        case .system: nil
        }
    }
}

extension Appearance {
    /// Themes from before light and dark were chosen apart keep the mode they were drawn in.
    static func migrateLegacy(in defaults: UserDefaults = .standard) {
        guard let raw = defaults.string(forKey: AppSettings.Key.appearance), Appearance(rawValue: raw) == nil else { return }
        let mode: Appearance = switch raw {
        case "black": .dark
        case "sepia": .light
        case "custom": defaults.bool(forKey: "customThemeDark") ? .dark : .system
        default: .system
        }
        defaults.set(mode.rawValue, forKey: AppSettings.Key.appearance)
    }
}

/// Colors of its own for a screen's page and cards. The app's look has none, so both follow the system.
struct ThemePalette {
    var canvas: Color? { nil }
    var surface: Color? { nil }
}

extension EnvironmentValues {
    @Entry var appearance = ThemePalette()

    /// A font family to use in place of the system serif. The app's look has none.
    var appFontFamily: String? { nil }
}

extension Color {
    init?(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

/// The app's one look, in the light or dark chosen in Settings.
private struct AppThemeModifier: ViewModifier {
    @AppStorage(AppSettings.Key.appearance) private var appearanceRaw = Appearance.system.rawValue

    func body(content: Content) -> some View {
        content
            .environment(\.appAccent, Theme.defaultAccent)
            .tint(Theme.defaultAccent)
            .fontDesign(.serif)
            .preferredColorScheme((Appearance(rawValue: appearanceRaw) ?? .system).colorScheme)
            #if os(iOS) && !SHARE_EXTENSION
            .onAppear {
                ThemeFonts.apply()
                ThemeTint.apply(Theme.defaultAccent)
            }
            #endif
    }
}

/// A form on the app's page.
struct ThemedForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View { Form { content } }
}

/// Thumbnails and small tiles, cards and grouped rows, then photo cards.
enum Radius {
    static let small: CGFloat = 12
    static let medium: CGFloat = 18
    static let large: CGFloat = 24
    /// A page lying over a band of color.
    static let page: CGFloat = 28
}

/// A quiet grouped area on the page.
struct WellStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        Color.primary.opacity(environment.colorScheme == .dark ? 0.10 : 0.05)
    }
}

extension ShapeStyle where Self == WellStyle {
    static var well: WellStyle { WellStyle() }
}

extension View {
    /// `raised` rows are cards on the page, as in inset grouped lists; the rest sit flush on it.
    func themedRow(raised: Bool = false) -> some View { self }
    func appTheme() -> some View { modifier(AppThemeModifier()) }
    func appFont(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> some View { font(weight.map { .system(style, weight: $0) } ?? .system(style)) }
    /// A screen's or a recipe's title; one to a screen.
    func displayTitle() -> some View { appFont(.largeTitle, weight: .heavy).tracking(-0.4) }
    /// The small uppercase label over a block of content.
    func eyebrow() -> some View { appFont(.caption, weight: .semibold).tracking(1).textCase(.uppercase) }
    func themedCanvas(_ isOn: Bool = true) -> some View { self }
}

/// A hairline along the top of a page under a band of color, since a dark band can nearly match a dark page.
struct PageEdge: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if scheme == .dark {
            UnevenRoundedRectangle(topLeadingRadius: Radius.page, topTrailingRadius: Radius.page, style: .continuous)
                .strokeBorder(.white.opacity(contrast == .increased ? 0.4 : 0.14))
                .frame(height: Radius.page * 2)
                .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .center))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

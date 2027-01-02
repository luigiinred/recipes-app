import RecipeKit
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

/// The one appearance setting. White and gray keep the values they had as Light and Dark. Older versions read sepia as light, black as dark and dark sepia as System.
enum Appearance: String, CaseIterable, Identifiable {
    case system
    case white = "light"
    case gray = "dark"
    case sepia, darkSepia, black

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .white: "White"
        case .gray: "Gray"
        case .sepia: "Sepia"
        case .darkSepia: "Dark Sepia"
        case .black: "Black"
        }
    }

    /// The pages it can draw: one, or for System the one for light and the one for dark.
    var shades: [Shade] {
        switch self {
        case .system: [.white, .gray]
        case .white: [.white]
        case .gray: [.gray]
        case .sepia: [.sepia]
        case .darkSepia: [.darkSepia]
        case .black: [.black]
        }
    }

    var colorScheme: ColorScheme? { shades.count == 1 ? shades[0].scheme : nil }

    func shade(in scheme: ColorScheme) -> Shade { shades.first { $0.scheme == scheme } ?? shades[0] }

    /// The app's choice, where the share extension can read it.
    static var shared: Appearance {
        get { groupDefaults?.string(forKey: AppSettings.Key.appearance).flatMap(Self.init) ?? .system }
        set { groupDefaults?.set(newValue.rawValue, forKey: AppSettings.Key.appearance) }
    }

    private static var groupDefaults: UserDefaults? { WidgetStore.groupIdentifier.flatMap { UserDefaults(suiteName: $0) } }
}

extension Appearance {
    /// Themes from before light and dark were chosen apart keep the mode they were drawn in.
    static func migrateLegacy(in defaults: UserDefaults = .standard) {
        guard let raw = defaults.string(forKey: AppSettings.Key.appearance), Appearance(rawValue: raw) == nil else { return }
        let mode: Appearance = switch raw {
        case "custom": defaults.bool(forKey: "customThemeDark") ? .gray : .system
        default: .system
        }
        defaults.set(mode.rawValue, forKey: AppSettings.Key.appearance)
    }
}

/// The page behind everything, and what sits on it.
enum Shade: String, Identifiable {
    case white, sepia, gray, darkSepia, black

    var id: String { rawValue }
    var scheme: ColorScheme { self == .white || self == .sepia ? .light : .dark }
    var isRaisedDark: Bool { self == .gray || self == .darkSepia }
    var page: Color { Color(hex: colors.page) ?? .clear }
    var card: Color { Color(hex: colors.card) ?? .clear }
    /// Moved as far as each page needs to read as well as it does on white and black.
    var accent: Color { Color(hex: colors.accent) ?? .red }

    private var colors: (page: String, card: String, accent: String) {
        switch self {
        case .white: ("FFFFFF", "F2F2F7", Theme.defaultAccentHex)
        case .sepia: ("F8F1E3", "FFFBF3", "CE3F30")
        case .gray: ("191919", "282828", "E65C4B")
        case .darkSepia: ("221A13", "2F251C", "EB6A58")
        case .black: ("000000", "1C1C1E", Theme.defaultAccentHex)
        }
    }
}

/// The page and card colors that differ from the system's, which `nil` leaves in place.
struct ThemePalette {
    var shade: Shade?
    fileprivate var scheme: ColorScheme?

    init(shade: Shade? = nil) { self.shade = shade }

    /// `nil` inside a part of the screen that's forced the other way.
    private var painted: Shade? {
        guard let shade, shade.scheme == scheme, shade != .white else { return nil }
        #if os(iOS)
        // iOS already draws black pages in dark mode.
        if shade == .black { return nil }
        #endif
        return shade
    }

    var isRaisedDark: Bool { painted?.isRaisedDark == true }
    var canvas: Color? { painted?.page }
    var surface: Color? { painted?.card }
}

private struct ThemePaletteKey: EnvironmentKey {
    static let defaultValue = ThemePalette()
}

extension EnvironmentValues {
    var appearance: ThemePalette {
        get {
            var palette = self[ThemePaletteKey.self]
            palette.scheme = colorScheme
            return palette
        }
        set { self[ThemePaletteKey.self] = newValue }
    }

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

/// The app's one look, on the page chosen in Settings.
private struct AppThemeModifier: ViewModifier {
    @AppStorage(AppSettings.Key.appearance) private var appearance = Appearance.system
    @Environment(\.colorScheme) private var systemScheme

    func body(content: Content) -> some View {
        let shade = appearance.shade(in: systemScheme)
        content
            .shade(shade)
            .fontDesign(.serif)
            .preferredColorScheme(appearance.colorScheme)
            #if os(iOS) && !SHARE_EXTENSION
            .onAppear {
                ThemeFonts.apply()
                ThemeTint.apply(shade)
            }
            .onChange(of: shade) { ThemeTint.apply(shade) }
            #endif
    }
}

/// A form on the app's page.
struct ThemedForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Form { Group { content }.themedRow(raised: true) }.themedCanvas()
    }
}

/// A list on the app's page. `raised` rows are cards, for the grouped styles.
struct ThemedList<Content: View>: View {
    var raised = true
    @ViewBuilder let content: Content

    var body: some View {
        List { Group { content }.themedRow(raised: raised) }.themedCanvas()
    }
}

private struct ThemedRow: ViewModifier {
    @Environment(\.appearance) private var appearance
    let raised: Bool

    func body(content: Content) -> some View {
        content.listRowBackground(raised ? appearance.surface : appearance.canvas)
    }
}

// One view for every shade, so switching never rebuilds the screen and loses its state.
private struct ThemedCanvas: ViewModifier {
    @Environment(\.appearance) private var appearance
    let isOn: Bool

    func body(content: Content) -> some View {
        let canvas = isOn ? appearance.canvas : nil
        content
            .scrollContentBackground(canvas == nil ? .automatic : .hidden)
            .background { canvas?.ignoresSafeArea() }
    }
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
        Color.primary.opacity(environment.appearance.isRaisedDark ? 0.07 : environment.colorScheme == .dark ? 0.10 : 0.05)
    }
}

extension ShapeStyle where Self == WellStyle {
    static var well: WellStyle { WellStyle() }
}

extension View {
    /// `raised` rows are cards on the page, as in inset grouped lists; the rest sit flush on it.
    func themedRow(raised: Bool = false) -> some View { modifier(ThemedRow(raised: raised)) }
    func appTheme() -> some View { modifier(AppThemeModifier()) }
    /// The page, cards and accent for a shade.
    func shade(_ shade: Shade) -> some View {
        var palette = ThemePalette(shade: shade)
        palette.scheme = shade.scheme
        return environment(\.appearance, palette)
            .environment(\.backgroundStyle, palette.canvas.map(AnyShapeStyle.init))
            .environment(\.appAccent, shade.accent)
            .tint(shade.accent)
            #if os(macOS)
            .containerBackground(palette.canvas ?? Color(nsColor: .windowBackgroundColor), for: .window)
            #endif
    }
    func appFont(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> some View { font(weight.map { .system(style, weight: $0) } ?? .system(style)) }
    /// A screen's or a recipe's title; one to a screen.
    func displayTitle() -> some View { appFont(.largeTitle, weight: .heavy).tracking(-0.4) }
    /// The small uppercase label over a block of content.
    func eyebrow() -> some View { appFont(.caption, weight: .semibold).tracking(1).textCase(.uppercase) }
    func themedCanvas(_ isOn: Bool = true) -> some View { modifier(ThemedCanvas(isOn: isOn)) }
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

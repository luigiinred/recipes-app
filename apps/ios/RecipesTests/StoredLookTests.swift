#if os(iOS)
import SwiftUI
import Testing
@testable import Recipes

@Suite("Looks saved by older versions", .serialized)
@MainActor
struct StoredLookTests {
    private static let oldLook = [
        "colorTheme": "blueberry", "colorThemeDark": "custom", "accentColorHex": "3E8E5A", "fontStyle": "futura",
        "customThemeCanvasHex": "E4EEE9", "customThemeSurfaceHex": "F6FAF8", "customThemeAccentHex": "1E7A5C",
        "customThemeDarkCanvasHex": "2F2E24", "customThemeDarkSurfaceHex": "3E3D31", "customThemeDarkAccentHex": "B5A865",
    ]

    private final class Seen {
        var accent: Color?
        var page: Color?
        var card: Color?
        var scheme: ColorScheme?
    }

    private struct Probe: View {
        @Environment(\.appAccent) private var accent
        @Environment(\.colorScheme) private var scheme
        @Environment(\.appearance) private var appearance
        let seen: Seen

        var body: some View {
            seen.accent = accent
            seen.page = appearance.canvas
            seen.card = appearance.surface
            seen.scheme = scheme
            return ThemedForm {
                Text("Sunday Sauce").appFont(.title, weight: .bold).themedRow(raised: true)
                Text("Simmer for 20 minutes.").foregroundStyle(Theme.accent)
                Toggle("Keep the Screen Awake", isOn: .constant(true))
                Button("Cook") {}.buttonStyle(.borderedProminent)
            }
            .themedCanvas()
        }
    }

    private func withDefaults(_ values: [String: String], _ body: (UserDefaults) throws -> Void) rethrows {
        let suite = "StoredLook-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        for (key, value) in values { defaults.set(value, forKey: key) }
        try body(defaults)
    }

    private func draw(_ values: [String: String]) throws -> (pixels: Data, page: [UInt8], seen: Seen) {
        let seen = Seen()
        var image: UIImage?
        try withDefaults(values) { defaults in
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 390, height: 500)
            window.rootViewController = UIHostingController(rootView: Probe(seen: seen).appTheme().defaultAppStorage(defaults))
            window.isHidden = false
            defer { window.isHidden = true }
            window.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
        }
        let drawn = try #require(image)
        return (try #require(drawn.pngData()), try corner(of: drawn), seen)
    }

    /// The page's color beside the cards.
    private func corner(of image: UIImage) throws -> [UInt8] {
        let pixel = try #require(image.cgImage?.cropping(to: CGRect(x: 6, y: 600, width: 1, height: 1)))
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Array(bytes.prefix(3))
    }

    @Test("an old theme, accent and font draw as the standard look, in the chosen mode", arguments: Appearance.allCases)
    func standardLook(mode: Appearance) throws {
        let chosen = [AppSettings.Key.appearance: mode.rawValue]
        let old = try draw(Self.oldLook.merging(chosen) { $1 }), fresh = try draw(chosen)
        #expect(old.pixels == fresh.pixels)
        #expect(old.seen.accent == mode.shade(in: old.seen.scheme ?? .light).accent)
        if let scheme = mode.colorScheme { #expect(old.seen.scheme == scheme) }
    }

    @Test("each choice draws its own page and cards", arguments: [
        ("light", ColorScheme.light, Shade.white, [255, 255, 255]), ("dark", .dark, .gray, [25, 25, 25]),
        ("sepia", .light, .sepia, [248, 241, 227]), ("darkSepia", .dark, .darkSepia, [34, 26, 19]), ("black", .dark, .black, [0, 0, 0]),
    ] as [(String, ColorScheme, Shade, [UInt8])])
    func pages(saved: String, scheme: ColorScheme, shade: Shade, page: [UInt8]) throws {
        let drawn = try draw([AppSettings.Key.appearance: saved])
        #expect(drawn.seen.scheme == scheme)
        #expect(drawn.seen.accent == shade.accent)
        if shade == .white || shade == .black {
            #expect(drawn.seen.page == nil, "the system's own")
            #expect(drawn.seen.card == nil)
            #expect(drawn.seen.accent == Theme.defaultAccent)
        } else {
            #expect(drawn.page == page)
            #expect(drawn.seen.card == shade.card)
        }
    }

    @Test("System is white by day and gray in dark, and what a new install gets")
    func system() {
        #expect(Appearance.system.colorScheme == nil)
        #expect(Appearance.system.shade(in: .light) == .white)
        #expect(Appearance.system.shade(in: .dark) == .gray)
        withDefaults([:]) { defaults in
            Appearance.migrateLegacy(in: defaults)
            #expect(defaults.string(forKey: AppSettings.Key.appearance) == nil)
        }
    }

    @Test("a part of the screen forced the other way keeps the system's colors", arguments: [Shade.sepia, .gray, .darkSepia])
    func forcedScheme(shade: Shade) {
        var values = EnvironmentValues()
        values.appearance = ThemePalette(shade: shade)
        values.colorScheme = shade.scheme
        #expect(values.appearance.canvas == shade.page)
        values.colorScheme = shade.scheme == .dark ? .light : .dark
        #expect(values.appearance.canvas == nil)
    }

    @Test("opening the app leaves the mode and the icon as they were", arguments: Appearance.allCases)
    func choicesStay(mode: Appearance) {
        let chosen = [AppSettings.Key.appearance: mode.rawValue, AppSettings.Key.macAppIcon: AppIconChoice.ramen.rawValue]
        withDefaults(Self.oldLook.merging(chosen) { $1 }) { defaults in
            Appearance.migrateLegacy(in: defaults)
            #expect(defaults.string(forKey: AppSettings.Key.appearance) == mode.rawValue)
            #expect(defaults.string(forKey: AppSettings.Key.macAppIcon) == AppIconChoice.ramen.rawValue)
        }
    }

    @Test("what older versions saved opens as its closest choice", arguments: [
        ("system", Appearance.system), ("light", .white), ("dark", .gray), ("black", .black), ("sepia", .sepia), ("darkSepia", .darkSepia), ("rose", .system), ("custom", .system),
    ])
    func legacyModes(saved: String, mode: Appearance) {
        withDefaults([AppSettings.Key.appearance: saved]) { defaults in
            Appearance.migrateLegacy(in: defaults)
            #expect(defaults.string(forKey: AppSettings.Key.appearance) == mode.rawValue)
        }
    }

    @Test("a choice this version doesn't know opens as System")
    func unknownChoice() throws {
        let unknown = try draw([AppSettings.Key.appearance: "fromTheFuture"]), system = try draw([AppSettings.Key.appearance: "system"])
        #expect(unknown.pixels == system.pixels)
    }

    @Test("words, links and buttons read on dark sepia's page and cards")
    func darkSepiaContrast() {
        let shade = Shade.darkSepia
        let page = tone(shade.page), card = tone(shade.card), accent = tone(shade.accent)
        for paper in [page, card] {
            for surface in [paper, paper.mixed(with: .white, by: 0.07)] {
                #expect(surface.contrast(with: .white) >= 7)
                for contrast in [UIAccessibilityContrast.normal, .high] {
                    let label = UIColor.secondaryLabel.resolvedColor(with: UITraitCollection {
                        $0.userInterfaceStyle = .dark
                        $0.accessibilityContrast = contrast
                    })
                    let quiet = surface.mixed(with: tone(Color(uiColor: label.withAlphaComponent(1))), by: label.cgColor.alpha)
                    #expect(quiet.contrast(with: surface) >= (contrast == .high ? 5.5 : 4.5))
                }
            }
            #expect(accent.contrast(with: paper) >= 4.5)
        }
        #expect(accent.contrast(with: .white) >= 3, "bold labels on buttons")
        for hue in stride(from: 0.0, to: 360, by: 20) {
            let recipe = RecipeColor(hue: hue, chroma: 0.15).accent(for: shade.scheme, on: page)
            #expect(recipe.contrast(with: page.mixed(with: recipe, by: RecipeColor.wash)) >= 4.5)
        }
    }

    private func tone(_ color: Color) -> RecipeColor.Tone {
        let color = color.resolve(in: EnvironmentValues())
        return .init(red: Double(color.red), green: Double(color.green), blue: Double(color.blue))
    }

    @Test("a custom theme that was dark stays dark")
    func legacyCustomDark() {
        withDefaults([AppSettings.Key.appearance: "custom"]) { defaults in
            defaults.set(true, forKey: "customThemeDark")
            Appearance.migrateLegacy(in: defaults)
            #expect(defaults.string(forKey: AppSettings.Key.appearance) == Appearance.gray.rawValue)
        }
    }
}
#endif

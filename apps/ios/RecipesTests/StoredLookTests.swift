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
        var scheme: ColorScheme?
    }

    private struct Probe: View {
        @Environment(\.appAccent) private var accent
        @Environment(\.colorScheme) private var scheme
        let seen: Seen

        var body: some View {
            seen.accent = accent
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

    private func draw(_ values: [String: String]) throws -> (pixels: Data, seen: Seen) {
        let seen = Seen()
        var pixels: Data?
        try withDefaults(values) { defaults in
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 390, height: 500)
            window.rootViewController = UIHostingController(rootView: Probe(seen: seen).appTheme().defaultAppStorage(defaults))
            window.isHidden = false
            defer { window.isHidden = true }
            window.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            pixels = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }.pngData()
        }
        return (try #require(pixels), seen)
    }

    @Test("an old theme, accent and font draw as the standard look, in the chosen mode", arguments: Appearance.allCases)
    func standardLook(mode: Appearance) throws {
        let chosen = [AppSettings.Key.appearance: mode.rawValue]
        let old = try draw(Self.oldLook.merging(chosen) { $1 }), fresh = try draw(chosen)
        #expect(old.pixels == fresh.pixels)
        #expect(old.seen.accent == Theme.defaultAccent)
        if let scheme = mode.colorScheme { #expect(old.seen.scheme == scheme) }
    }

    @Test("light and dark really draw differently")
    func modesDiffer() throws {
        let light = try draw([AppSettings.Key.appearance: "light"]), dark = try draw([AppSettings.Key.appearance: "dark"])
        #expect(light.pixels != dark.pixels)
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

    @Test("themes that once set the mode keep it", arguments: [
        ("black", Appearance.dark), ("sepia", .light), ("rose", .system), ("custom", .system), ("dark", .dark),
    ])
    func legacyModes(saved: String, mode: Appearance) {
        withDefaults([AppSettings.Key.appearance: saved]) { defaults in
            Appearance.migrateLegacy(in: defaults)
            #expect(defaults.string(forKey: AppSettings.Key.appearance) == mode.rawValue)
        }
    }

    @Test("a custom theme that was dark stays dark")
    func legacyCustomDark() {
        withDefaults([AppSettings.Key.appearance: "custom"]) { defaults in
            defaults.set(true, forKey: "customThemeDark")
            Appearance.migrateLegacy(in: defaults)
            #expect(defaults.string(forKey: AppSettings.Key.appearance) == Appearance.dark.rawValue)
        }
    }
}
#endif

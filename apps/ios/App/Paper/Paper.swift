import RecipeKit
import SwiftUI

/// Flat, opaque color for anything the app draws itself. Papers keep their color in every theme.
enum Paper: String, CaseIterable {
    case tomato, carrot, lemon, pea, basil, sky, berry, plum, radish, oat

    var fill: PaperColor { PaperColor(hex: hex) }

    /// Text on this paper. Always full strength, which is what keeps it readable.
    var label: Color { Color(rgb: isDark ? 0xFFF6E6 : 0x33190B) }

    var isDark: Bool {
        switch self {
        case .tomato, .basil, .berry, .plum: true
        case .carrot, .lemon, .pea, .sky, .radish, .oat: false
        }
    }

    private var hex: UInt32 {
        switch self {
        case .tomato: 0xCF3320
        case .carrot: 0xF08A24
        case .lemon: 0xFFC42E
        case .pea: 0xB9CF5A
        case .basil: 0x14714A
        case .sky: 0x8FC7E8
        case .berry: 0x3448B8
        case .plum: 0x8E2F5C
        case .radish: 0xF3B4C4
        case .oat: 0xF0DFBF
        }
    }
}

/// A paper or cut-out color, 12% darker in dark mode so it doesn't glow on black.
struct PaperColor: ShapeStyle {
    let hex: UInt32

    func resolve(in environment: EnvironmentValues) -> Color { color(in: environment.colorScheme) }

    func color(in scheme: ColorScheme) -> Color { Color(rgb: hex, scale: scheme == .dark ? 0.88 : 1) }
}

extension Color {
    fileprivate init(rgb: UInt32, scale: Double = 1) {
        self.init(red: Double((rgb >> 16) & 0xFF) / 255 * scale, green: Double((rgb >> 8) & 0xFF) / 255 * scale, blue: Double(rgb & 0xFF) / 255 * scale)
    }
}

extension Food {
    /// The paper this food stands out on.
    var paper: Paper {
        switch self {
        case .tomato, .strawberry, .bread, .soap: .sky
        case .chili, .broccoli, .bowl: .lemon
        case .mushroom, .corn, .drumstick: .basil
        case .carrot, .lemon, .cheese, .pancakes, .glass: .berry
        case .peas, .kiwi, .cucumber, .basil, .cookie: .radish
        case .radish, .onion, .steak, .clam: .pea
        case .egg, .farfalle: .tomato
        case .garlic, .cake: .plum
        case .avocado, .fish: .carrot
        case .pepper, .berry, .jar: .oat
        }
    }

    /// The slight turn a cut-out lies at, within 14° either way and the same each time for one recipe.
    static func tilt(for id: UUID) -> Angle { .degrees(Double(FoodMatcher.stableHash(id) >> 8 % 29) - 14) }
}

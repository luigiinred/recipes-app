import Foundation
import SwiftUI

/// Four tones of one dish's color, each solved for a fixed brightness so text on it, or in it, always reads.
struct RecipeColor: Equatable, Sendable {
    struct Tone: Equatable, Sendable {
        var red: Double
        var green: Double
        var blue: Double

        var color: Color { Color(red: red, green: green, blue: blue) }
    }

    /// Bands of color under white text.
    let deep: Tone
    /// The same bands in dark mode, and under dark photos.
    let deeper: Tone
    /// Text and numerals on a light page.
    let ink: Tone
    /// Text and numerals on a dark page.
    let light: Tone
    /// The main button on the band, and the words in it.
    let bright: Tone
    let onBright: Tone
    /// A black pan fading into a bright band looks like a filter.
    var isFromDarkPhoto = false

    /// For photos with no clear color of their own.
    static let cocoa = RecipeColor(
        deep: Tone(hex: 0x4A3D35), deeper: Tone(hex: 0x2F2621), ink: Tone(hex: 0x6B5A4E), light: Tone(hex: 0xC9B8AA),
        bright: Tone(hex: 0xEAD6C3), onBright: Tone(hex: 0x2B1D12)
    )

    private init(deep: Tone, deeper: Tone, ink: Tone, light: Tone, bright: Tone, onBright: Tone) {
        self.deep = deep
        self.deeper = deeper
        self.ink = ink
        self.light = light
        self.bright = bright
        self.onBright = onBright
    }

    init(hue: Double, chroma: Double) {
        (bright, onBright) = Self.button(hue)
        let hue = Self.appetizing(hue)
        let chroma = min(max(chroma * 1.1, 0.115), 0.17)
        deep = Tone(hue: hue, chroma: chroma, luminance: 0.12)
        deeper = Tone(hue: hue, chroma: chroma * 0.8, luminance: 0.05)
        ink = Tone(hue: hue, chroma: chroma, luminance: 0.14)
        light = Tone(hue: hue, chroma: min(chroma, 0.13), luminance: 0.42)
    }

    /// The hue at its most vivid, and white or ink on it, whichever reads better.
    private static func button(_ hue: Double) -> (fill: Tone, words: Tone) {
        // Between lemon and leaf is acid, so it leans to lime.
        let hue = (98..<140).contains(hue) ? 124 + (hue - 98) / 42 * 16 : hue
        let vivid = stride(from: 0.62, through: 0.86, by: 0.02).map { OKLCH(Tone(fitting: OKLCH(lightness: $0, chroma: 0.3, hue: hue))) }.max { $0.chroma < $1.chroma }
        var color = OKLCH(lightness: vivid?.lightness ?? 0.7, chroma: min(vivid?.chroma ?? 0, 0.21), hue: hue)
        var fill = Tone(fitting: color)
        let ink = Tone(fitting: OKLCH(lightness: 0.2, chroma: 0.04, hue: hue))
        let words = fill.contrast(with: .white) >= 3.5 ? .white : ink
        while fill.contrast(with: words) < 4.5 {
            color.lightness += words == .white ? -0.01 : 0.01
            fill = Tone(fitting: color)
        }
        return (fill, words)
    }

    /// Dark yellow and tan read as mud, so they lean to burnt orange or leaf green.
    private static func appetizing(_ hue: Double) -> Double {
        switch hue {
        case 42..<98: 42 + (hue - 42) / 56 * 8
        case 98..<140: 132 + (hue - 98) / 42 * 8
        default: hue
        }
    }

    /// The color behind white text.
    func band(for scheme: ColorScheme, increasedContrast: Bool = false) -> Tone {
        scheme == .dark || increasedContrast || isFromDarkPhoto ? deeper : deep
    }

    /// The most light a photo may have behind white text.
    static func brightest(for scheme: ColorScheme, increasedContrast: Bool = false) -> Double {
        increasedContrast ? 0.05 : scheme == .dark ? 0.07 : 0.09
    }

    func onDarkPhoto(_ isDark: Bool) -> Self {
        var copy = self
        copy.isFromDarkPhoto = isDark
        return copy
    }

    /// `ink` or `light`, moved only as far as the page needs: most theme pages are darker than white, and a custom one can be anything.
    func accent(for scheme: ColorScheme, on page: Tone? = nil, minimumContrast: Double = 4.5) -> Tone {
        let page = page ?? (scheme == .dark ? .black : .white)
        var tone = scheme == .dark ? light : ink
        let step = page.luminance < 0.18 ? 1.0 : -1.0
        var color = OKLCH(tone)
        while tone.contrast(with: page.mixed(with: tone, by: Self.wash)) < minimumContrast, (0.02...0.98).contains(color.lightness) {
            color.lightness += step * 0.01
            tone = Tone(fitting: color)
        }
        return tone
    }

    /// How strongly chips tint the page behind accent text.
    static let wash = 0.1
}

extension RecipeColor.Tone {
    static let white = Self(red: 1, green: 1, blue: 1)
    static let black = Self(red: 0, green: 0, blue: 0)

    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    var hex: UInt32 { [red, green, blue].reduce(0) { $0 << 8 | UInt32(($1 * 255).rounded()) } }

    init?(hex: String) {
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        self.init(hex: value)
    }

    /// Gives up saturation, never brightness, when the screen can't show the color.
    init(hue: Double, chroma: Double, luminance: Double) {
        var chroma = chroma
        while true {
            var low = 0.0, high = 1.0
            for _ in 0..<24 {
                let middle = (low + high) / 2
                if Self.luminance(OKLCH(lightness: middle, chroma: chroma, hue: hue).linear) < luminance { low = middle } else { high = middle }
            }
            let linear = OKLCH(lightness: high, chroma: chroma, hue: hue).linear
            if chroma < 0.001 || linear.allSatisfy({ (-0.0005...1.0005).contains($0) }) {
                self.init(linear: linear)
                return
            }
            chroma *= 0.98
        }
    }

    init(fitting color: OKLCH) {
        var color = color
        while color.chroma > 0.001, !color.linear.allSatisfy({ (-0.0005...1.0005).contains($0) }) { color.chroma *= 0.98 }
        self.init(linear: color.linear)
    }

    init(linear: [Double]) {
        let encoded = linear.map { value in
            let value = min(max(value, 0), 1)
            return value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
        }
        self.init(red: encoded[0], green: encoded[1], blue: encoded[2])
    }

    var linear: [Double] {
        [red, green, blue].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
    }

    /// WCAG relative luminance.
    var luminance: Double { Self.luminance(linear) }

    private static func luminance(_ linear: [Double]) -> Double { 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2] }

    func contrast(with other: Self) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// `other` painted over this at `amount` opacity.
    func mixed(with other: Self, by amount: Double) -> Self {
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * amount }
        return Self(red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue))
    }
}

/// A color by perceived lightness, colorfulness and hue in degrees.
struct OKLCH {
    var lightness: Double
    var chroma: Double
    var hue: Double

    init(lightness: Double, chroma: Double, hue: Double) {
        self.lightness = lightness
        self.chroma = chroma
        self.hue = hue
    }

    init(_ tone: RecipeColor.Tone) {
        let rgb = tone.linear
        let l = cbrt(0.4122214708 * rgb[0] + 0.5363325363 * rgb[1] + 0.0514459929 * rgb[2])
        let m = cbrt(0.2119034982 * rgb[0] + 0.6806995451 * rgb[1] + 0.1073969566 * rgb[2])
        let s = cbrt(0.0883024619 * rgb[0] + 0.2817188376 * rgb[1] + 0.6299787005 * rgb[2])
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let b = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        chroma = hypot(a, b)
        let degrees = atan2(b, a) * 180 / .pi
        hue = degrees < 0 ? degrees + 360 : degrees
    }

    /// Linear sRGB, which falls outside 0 to 1 when the screen can't show the color.
    var linear: [Double] {
        let angle = hue * .pi / 180
        let a = chroma * cos(angle), b = chroma * sin(angle)
        let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
        return [
            4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
        ]
    }
}

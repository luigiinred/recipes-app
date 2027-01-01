import CoreGraphics
import RecipeKit
import SwiftUI
import Testing
@testable import Recipes

@Suite("Recipe color")
@MainActor
struct RecipeColorTests {
    private static let photos = Result {
        let library = try ScreenshotLibrary()
        return library.recipes.compactMap { recipe in
            library.images[recipe.id].flatMap { RecipeImageProcessing.thumbnail(from: $0, maxPixelSize: RecipeLibrary.thumbnailSize) }
                .map { (title: recipe.title, color: HeroTint.recipeColor(from: $0)) }
        }
    }

    private func color(of word: String) throws -> RecipeColor {
        try #require(Self.photos.get().first { $0.title.localizedCaseInsensitiveContains(word) }).color
    }

    private func solid(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) throws -> CGImage {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: nil, width: 40, height: 30, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: red, green: green, blue: blue, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        return try #require(context.makeImage())
    }

    private func expectReadable(_ color: RecipeColor, _ name: String) {
        let white = RecipeColor.Tone.white
        for band in [color.deep, color.deeper] {
            #expect(band.contrast(with: white) >= 6, "white on the band, \(name)")
            #expect(band.contrast(with: band.mixed(with: white, by: 0.86)) >= 4.5, "details on the band, \(name)")
            #expect(band.mixed(with: white, by: 0.13).contrast(with: white) >= 4.5, "labels on tiles, \(name)")
        }
        #expect(color.ink.contrast(with: white) >= 5.3, "ink on white, \(name)")
        #expect(color.light.contrast(with: .black) >= 9, "light on black, \(name)")
    }

    @Test("every demo photo gives readable tones")
    func photosAreReadable() throws {
        let photos = try Self.photos.get()
        #expect(photos.count == 19)
        for photo in photos { expectReadable(photo.color, photo.title) }
    }

    @Test("every hue gives readable tones")
    func huesAreReadable() {
        for hue in stride(from: 0.0, to: 360, by: 5) {
            for chroma in [0.05, 0.12, 0.25] { expectReadable(RecipeColor(hue: hue, chroma: chroma), "hue \(hue), chroma \(chroma)") }
        }
    }

    @Test("dishes keep the color you'd name them by", arguments: [("Burrata", 0xB13604), ("Shakshuka", 0xA64200), ("Pesto", 0x3C6D01)] as [(String, UInt32)])
    func knownDishes(word: String, hex: UInt32) throws {
        let deep = try color(of: word).deep, expected = RecipeColor.Tone(hex: hex)
        for (value, target) in zip([deep.red, deep.green, deep.blue], [expected.red, expected.green, expected.blue]) {
            #expect(abs(value - target) < 0.03, "\(word)")
        }
    }

    @Test("cookies have no clear color, so they use cocoa")
    func cookies() throws {
        #expect(try color(of: "Cookies") == .cocoa)
    }

    @Test("gray, white and black pictures use cocoa", arguments: [0, 0.5, 1])
    func neutral(level: Double) throws {
        #expect(HeroTint.recipeColor(from: try solid(level, level, level)) == .cocoa.onDarkPhoto(level == 0))
        expectReadable(.cocoa, "cocoa")
    }

    @Test("a dark photo takes the darker band in light mode, and nothing else about it changes")
    func darkPhotos() throws {
        let dark = HeroTint.recipeColor(from: try solid(0.4, 0.1, 0.05)), bright = HeroTint.recipeColor(from: try solid(0.95, 0.5, 0.3))
        #expect(dark.isFromDarkPhoto)
        #expect(dark.band(for: .light) == dark.deeper)
        #expect(dark.accent(for: .light) == dark.ink)
        #expect(!bright.isFromDarkPhoto)
        #expect(bright.band(for: .light) == bright.deep)
        #expect(bright.band(for: .dark) == bright.deeper)
        #expect(bright.band(for: .light, increasedContrast: true) == bright.deeper)
    }

    @Test("demo photos split into dark and bright where you'd expect")
    func darkDemoPhotos() throws {
        let dark = ["Shakshuka", "Rice", "Noodle", "Curry", "Carrot", "Clams", "Beef", "Lentil"]
        for photo in try Self.photos.get() {
            #expect(photo.color.isFromDarkPhoto == dark.contains { photo.title.contains($0) }, "\(photo.title)")
        }
    }

    @Test("dark yellow turns orange rather than mud")
    func noMud() throws {
        let deep = HeroTint.recipeColor(from: try solid(0.85, 0.7, 0.1)).deep
        #expect((40...52).contains(OKLCH(deep).hue))
    }

    @Test("the accent reads on every theme's page and on its own wash", arguments: [ColorScheme.light, .dark])
    func accentOnThemes(scheme: ColorScheme) throws {
        let pages = ColorTheme.colors.compactMap { $0.swatch(for: scheme) }.compactMap { RecipeColor.Tone(hex: $0.canvasHex) } + [nil]
        #expect(pages.count == ColorTheme.colors.count)
        let colors = try Self.photos.get().map(\.color) + stride(from: 0.0, to: 360, by: 20).map { RecipeColor(hue: $0, chroma: 0.15) } + [.cocoa]
        for page in pages {
            let paper = page ?? (scheme == .dark ? .black : .white)
            for color in colors {
                for minimum in [4.5, 7] {
                    let accent = color.accent(for: scheme, on: page, minimumContrast: minimum)
                    #expect(accent.contrast(with: paper.mixed(with: accent, by: RecipeColor.wash)) >= minimum)
                }
            }
        }
    }

    @Test("every theme's light page takes the ink tone as it is")
    func inkOnThemes() throws {
        let pages = ColorTheme.colors.compactMap { $0.swatch(for: .light) }.compactMap { RecipeColor.Tone(hex: $0.canvasHex) } + [.white]
        let colors = try Self.photos.get().map(\.color) + stride(from: 0.0, to: 360, by: 10).map { RecipeColor(hue: $0, chroma: 0.15) } + [.cocoa]
        for page in pages {
            for color in colors { #expect(color.ink.contrast(with: page) >= 4.5) }
        }
    }

    @Test("a custom page darker than its mode still gets readable text")
    func accentOnOddPages() {
        let color = RecipeColor(hue: 40, chroma: 0.15)
        let dark = RecipeColor.Tone(hex: 0x202020), pale = RecipeColor.Tone(hex: 0xF4ECD8)
        #expect(color.accent(for: .light, on: dark).contrast(with: dark) >= 4.5)
        #expect(color.accent(for: .dark, on: pale).contrast(with: pale) >= 4.5)
    }

    @Test("white pages get the plain tones")
    func accentOnPlainPages() {
        let color = RecipeColor(hue: 40, chroma: 0.15)
        #expect(color.accent(for: .light) == color.ink)
        #expect(color.accent(for: .dark) == color.light)
    }
}

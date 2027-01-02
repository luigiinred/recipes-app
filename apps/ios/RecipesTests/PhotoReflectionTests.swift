import CoreGraphics
import RecipeKit
import SwiftUI
import Testing
@testable import Recipes

@Suite("Photo reflection", .serialized)
@MainActor
struct PhotoReflectionTests {
    private typealias Tone = RecipeColor.Tone

    private struct Photo {
        let name: String
        let image: CGImage
    }

    private static func drawn(_ name: String, _ color: (Int, Int) -> Tone) throws -> Photo {
        let side = 60
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        for x in 0..<side {
            for y in 0..<side {
                let tone = color(x, y)
                context.setFillColor(CGColor(srgbRed: tone.red, green: tone.green, blue: tone.blue, alpha: 1))
                context.fill(CGRect(x: x, y: y, width: 1, height: 1))
            }
        }
        return Photo(name: name, image: try #require(context.makeImage()))
    }

    private static func photos() throws -> [Photo] {
        let library = try ScreenshotLibrary()
        let demo = library.recipes.compactMap { recipe in
            library.images[recipe.id].flatMap { RecipeImageProcessing.thumbnail(from: $0, maxPixelSize: 480) }.map { Photo(name: recipe.title, image: $0) }
        }
        #expect(demo.count == 19)
        return demo + [
            try drawn("white") { _, _ in .white },
            try drawn("black") { _, _ in .black },
            try drawn("yellow") { _, _ in Tone(red: 1, green: 1, blue: 0) },
            try drawn("half white") { x, _ in x < 30 ? .white : .black },
            try drawn("busy") { x, y in (x / 10 + y / 10).isMultiple(of: 2) ? .white : Tone(red: 0.9, green: 0.1, blue: 0) },
        ]
    }

    private func tones(_ image: CGImage) throws -> [Tone] {
        let data = try #require(image.dataProvider?.data as Data?)
        return (0..<image.height).flatMap { y in
            (0..<image.width).map { x in
                let at = y * image.bytesPerRow + x * 4
                return Tone(red: Double(data[at]) / 255, green: Double(data[at + 1]) / 255, blue: Double(data[at + 2]) / 255)
            }
        }
    }

    @Test("white words read on every pixel, with the whitest plate showing through where they start", arguments: [(ColorScheme.light, false), (.dark, false), (.light, true)])
    func contrast(scheme: ColorScheme, increased: Bool) throws {
        let limit = RecipeColor.brightest(for: scheme, increasedContrast: increased)
        for photo in try Self.photos() {
            let picture = try #require(ReflectionPicture.make(from: photo.image, color: HeroTint.recipeColor(from: photo.image), limit: limit))
            let pixels = try tones(picture)
            let brightest = try #require(pixels.max { $0.luminance < $1.luminance })
            let atWords = brightest.mixed(with: .white, by: PhotoFade.atWords)
            #expect(brightest.contrast(with: .white) >= (increased ? 10 : 6), "\(photo.name)")
            #expect(brightest.mixed(with: .white, by: 0.13).contrast(with: .white) >= 4.5, "on a quiet button, \(photo.name)")
            #expect(atWords.contrast(with: .white) >= (increased ? 7 : 4.5), "where the words start, \(photo.name)")
            #expect(atWords.contrast(with: atWords.mixed(with: .white, by: 0.86)) >= 4.5, "details, \(photo.name)")
        }
    }

    @Test("a photo gets only as much darkening as it needs")
    func darkening() {
        #expect(ReflectionPicture.held(0.05, peak: 0.1, limit: 0.12) == 0.05)
        #expect(ReflectionPicture.held(1, peak: 1, limit: 0.12) == 0.12)
        for peak in [0.2, 0.6, 1] {
            let held = stride(from: 0.0, through: peak, by: 0.01).map { ReflectionPicture.held($0, peak: peak, limit: 0.12) }
            #expect(held == held.sorted())
            #expect(held.allSatisfy { $0 <= 0.12 })
        }
    }

    @Test("the main button's words read on it, whatever the dish's color")
    func button() {
        for hue in stride(from: 0.0, to: 360, by: 5) {
            let color = RecipeColor(hue: hue, chroma: 0.15)
            #expect(color.bright.contrast(with: color.onBright) >= 4.5, "hue \(hue)")
        }
        #expect(RecipeColor.cocoa.bright.contrast(with: RecipeColor.cocoa.onBright) >= 4.5)
        #expect(RecipeColor(hue: 28, chroma: 0.2).onBright == .white)
        #expect(RecipeColor(hue: 68, chroma: 0.2).onBright != .white)
    }

    @Test("the photo turns back inside its fade, which ends after the words start", arguments: [84, 130, 268, 330, 560, 900] as [CGFloat])
    func fade(words: CGFloat) {
        let fade = PhotoFade(words: words)
        #expect(fade.start >= 0)
        #expect(fade.mirror > fade.start)
        #expect(fade.mirror < words)
        #expect(fade.mirror.truncatingRemainder(dividingBy: 4) == 0)
        #expect(fade.end > words)
    }

    @Test("past the line, a copy shows the photo it's under, even the part its frame cuts off")
    func placement() {
        let tall = ReflectedPhoto.Placement(photo: CGRect(x: 0, y: 0, width: 400, height: 120), line: 80).copy(of: CGSize(width: 100, height: 100))
        #expect(tall.drawn == CGRect(x: 0, y: -140, width: 400, height: 400))
        #expect(tall.shown == CGRect(x: 0, y: -140, width: 400, height: 220))
        let beside = ReflectedPhoto.Placement(photo: CGRect(x: 420, y: 0, width: 400, height: 400), edge: .leading, line: 420).copy(of: CGSize(width: 100, height: 100))
        #expect(beside.shown == CGRect(x: 420, y: 0, width: 400, height: 400))
    }

    @Test("a reflection is made once for each photo and brightness, from a small picture")
    func cache() async throws {
        let library = try await photoLibrary()
        let recipe = try #require(library.recipes.first { library.hasImage($0.id) })
        let light = PhotoReflection(of: recipe, color: .cocoa, limit: 0.12, in: library)
        let dark = PhotoReflection(of: recipe, color: .cocoa, limit: 0.08, in: library)
        #expect(light != dark)
        let first = try #require(await PhotoReflectionCache.load(light, in: library))
        #expect(max(first.width, first.height) == ReflectionPicture.longSide)
        #expect(PhotoReflectionCache.picture(for: light.key) === first)
        #expect(await PhotoReflectionCache.load(light, in: library) === first)
        #expect(await PhotoReflectionCache.load(dark, in: library) !== first)
    }

    @Test("a video whose thumbnail isn't here keeps its color")
    func video() async {
        let library = SampleData.library()
        let reflection = PhotoReflection(of: SampleData.videoRecipe, isVideo: true, color: .cocoa, limit: 0.12, in: library)
        #expect(await PhotoReflectionCache.load(reflection, in: library) == nil)
    }

    @Test("the cache lets old reflections go at its limit")
    func cacheLimit() throws {
        let picture = try Self.drawn("white") { _, _ in .white }.image
        let cost = picture.bytesPerRow * picture.height, count = PhotoReflectionCache.limit / cost + 50
        // NSCache counts the same object once, so each needs its own.
        for index in 0..<count { PhotoReflectionCache.insert(try #require(picture.copy()), for: "limit \(index)") }
        let kept = (0..<count).count { PhotoReflectionCache.picture(for: "limit \($0)") != nil }
        #expect(kept > 0)
        #expect(kept * cost <= PhotoReflectionCache.limit)
    }

    private func photoLibrary() async throws -> RecipeLibrary {
        let screenshots = try ScreenshotLibrary()
        return RecipeLibrary(recipes: screenshots.recipes, images: screenshots.images)
    }
}

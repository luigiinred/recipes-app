import ImageIO
import RecipeKit
import SwiftUI

/// Colors already worked out, kept while the app runs so coming back to a recipe never flashes the fallback.
@MainActor
enum RecipeColorCache {
    private static var colors: [String: RecipeColor] = [:]
    private static let videoThumbnails: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 20
        return cache
    }()

    /// Changes whenever the picture the color comes from does.
    static func key(for recipe: Recipe, preview: Data? = nil, in library: RecipeLibrary) -> String {
        "\(recipe.id)|\(recipe.video?.link(at: 0) ?? "")|\(preview?.count ?? -1)|\(String(describing: library.imageStamps[recipe.id]))"
    }

    /// The color if it can be had at once, so a page opened from a photo already on screen starts in its own color.
    static func color(for recipe: Recipe, preview: Data? = nil, in library: RecipeLibrary) -> RecipeColor? {
        let key = key(for: recipe, preview: preview, in: library)
        if let known = colors[key] { return known }
        guard recipe.video == nil else { return nil }
        let image = if let preview { RecipeImageProcessing.thumbnail(from: preview, maxPixelSize: 200) } else { library.cachedThumbnail(for: recipe.id, size: .large) }
        guard let image else { return nil }
        let color = HeroTint.recipeColor(from: image)
        colors[key] = color
        return color
    }

    static func isKnown(_ recipe: Recipe, in library: RecipeLibrary) -> Bool { colors[key(for: recipe, in: library)] != nil }

    static func load(for recipe: Recipe, preview: Data? = nil, in library: RecipeLibrary) async -> RecipeColor? {
        let key = key(for: recipe, preview: preview, in: library)
        if let known = preview == nil ? colors[key] : color(for: recipe, preview: preview, in: library) { return known }
        let image: CGImage? = if let video = recipe.video {
            await thumbnail(of: video, recipe: recipe)
        } else {
            await library.loadThumbnail(for: recipe.id)
        }
        guard let image else { return nil }
        if let video = recipe.video { videoThumbnails.setObject(image, forKey: video.link(at: 0) as NSString) }
        let color = await Task.detached(priority: .userInitiated) { HeroTint.recipeColor(from: image) }.value
        colors[key] = color
        return color
    }

    /// Settles a color ahead of time, so snapshots of a video never wait on its thumbnail.
    static func remember(_ color: RecipeColor, for recipe: Recipe, in library: RecipeLibrary) {
        colors[key(for: recipe, in: library)] = color
    }

    /// The picture a video's color came from, while it's still around.
    static func videoThumbnail(for recipe: Recipe) -> CGImage? {
        recipe.video.flatMap { videoThumbnails.object(forKey: $0.link(at: 0) as NSString) }
    }

    private static func thumbnail(of video: RecipeVideo, recipe: Recipe) async -> CGImage? {
        let link: String? = switch video {
        // Cut without the black bars other sizes have, which would count as a dark photo.
        case .youTube(let id): "https://i.ytimg.com/vi/\(id)/mqdefault.jpg"
        case .facebook: recipe.imageURL
        }
        guard let url = link.flatMap(URL.init(string:)),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}

/// Which of a recipe's tones to draw for the current theme, appearance and contrast.
/// Read it outside anything that forces a color scheme, and pass the plain colors down, or two sides of one band won't match.
struct RecipePalette: DynamicProperty {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.appearance) private var appearance

    /// Behind white text.
    func band(_ color: RecipeColor) -> Color {
        color.band(for: scheme, increasedContrast: contrast == .increased).color
    }

    /// Behind white text on a photo. Nil until the photo's own color is known.
    @MainActor
    func reflection(of recipe: Recipe, preview: Data? = nil, isVideo: Bool = false, color: RecipeColor?, in library: RecipeLibrary) -> PhotoReflection? {
        color.map {
            PhotoReflection(of: recipe, preview: preview, isVideo: isVideo, color: $0, limit: RecipeColor.brightest(for: scheme, increasedContrast: contrast == .increased), in: library)
        }
    }

    /// The accent on the page under the band. `page` is the paper when the theme brings none.
    func tint(_ color: RecipeColor, on page: RecipeColor.Tone? = nil) -> Color {
        let canvas = appearance.canvas.map { canvas in
            let resolved = canvas.resolve(in: EnvironmentValues())
            return RecipeColor.Tone(red: Double(resolved.red), green: Double(resolved.green), blue: Double(resolved.blue))
        }
        return color.accent(for: scheme, on: canvas ?? page, minimumContrast: contrast == .increased ? 7 : 4.5).color
    }
}

extension Paper {
    /// A recipe with no photo takes the color of the paper its food lies on.
    var recipeColor: RecipeColor { Self.recipeColors[self] ?? .cocoa }

    private static let recipeColors = Dictionary(uniqueKeysWithValues: allCases.map { paper in
        let fill = paper.fill.color(in: .light).resolve(in: EnvironmentValues())
        let color = OKLCH(RecipeColor.Tone(red: Double(fill.red), green: Double(fill.green), blue: Double(fill.blue)))
        return (paper, RecipeColor(hue: color.hue, chroma: color.chroma))
    })
}

extension View {
    /// Puts a recipe's own color in place of the chosen accent, for everything inside. Nil leaves the accent alone.
    func recipeTinted(_ tint: Color?) -> some View { modifier(RecipeTinted(recipeTint: tint)) }
}

private struct RecipeTinted: ViewModifier {
    @Environment(\.appAccent) private var accent
    let recipeTint: Color?

    func body(content: Content) -> some View {
        content
            .environment(\.appAccent, recipeTint ?? accent)
            .environment(\.recipeTint, recipeTint)
            .tint(recipeTint ?? accent)
    }
}

import RecipeKit
import SwiftUI

/// What the words on a photo sit on: that photo, blurred, washed in the dish's color and no brighter than white words allow.
struct PhotoReflection: Equatable {
    let recipe: Recipe
    var preview: Data?
    let color: RecipeColor
    let limit: Double
    /// A recipe's page shows its video rather than its photo.
    let isVideo: Bool
    /// Changes with the photo, its color or the light it may have.
    let key: String

    @MainActor
    init(of recipe: Recipe, preview: Data? = nil, isVideo: Bool = false, color: RecipeColor, limit: Double, in library: RecipeLibrary) {
        self.recipe = recipe
        self.preview = preview
        self.color = color
        self.limit = limit
        self.isVideo = isVideo
        key = "\(isVideo)|\(RecipeColorCache.key(for: recipe, preview: preview, in: library))|\(color.deep.hex)|\(limit)"
    }

    static func == (a: Self, b: Self) -> Bool { a.key == b.key }
}

/// Reflections already made. Each is small, as it's drawn blurred.
@MainActor
enum PhotoReflectionCache {
    static let limit = 8 << 20

    private static let pictures: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = limit
        return cache
    }()

    static func picture(for key: String) -> CGImage? { pictures.object(forKey: key as NSString) }

    static func insert(_ picture: CGImage, for key: String) {
        pictures.setObject(picture, forKey: key as NSString, cost: picture.bytesPerRow * picture.height)
    }

    static func load(_ reflection: PhotoReflection, in library: RecipeLibrary) async -> CGImage? {
        let key = reflection.key, color = reflection.color, limit = reflection.limit, preview = reflection.preview
        if let known = picture(for: key) { return known }
        let photo: CGImage? = if reflection.isVideo {
            RecipeColorCache.videoThumbnail(for: reflection.recipe)
        } else if preview == nil {
            await library.loadThumbnail(for: reflection.recipe.id, size: .small)
        } else {
            nil
        }
        let made = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            let photo = photo ?? preview.flatMap { RecipeImageProcessing.thumbnail(from: $0, maxPixelSize: PhotoSize.small.maxPixelSize) }
            return photo.flatMap { ReflectionPicture.make(from: $0, color: color, limit: limit) }
        }.value
        if let made { insert(made, for: key) }
        return made
    }
}

enum ReflectionPicture {
    static let longSide = 160
    private static let blur = 3
    private static let saturation = 1.4
    /// How much of a vivid part's color gives way to the dish's, and of a gray one's.
    private static let wash = 0.3...0.85
    /// Keeps a dark photo from going black.
    private static let glow = 0.2

    static func make(from image: CGImage, color: RecipeColor, limit: Double) -> CGImage? {
        let scale = Double(longSide) / Double(max(image.width, image.height, 1))
        let width = max(Int(Double(image.width) * scale), 1), height = max(Int(Double(image.height) * scale), 1)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(bounds)
        context.interpolationQuality = .high
        context.draw(image, in: bounds)
        guard let data = context.data else { return nil }
        let bytes = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        let table = (0..<256).map { RecipeColor.Tone(red: Double($0) / 255, green: 0, blue: 0).linear[0] }
        var pixels = (0..<width * height).map { SIMD3(table[Int(bytes[$0 * 4])], table[Int(bytes[$0 * 4 + 1])], table[Int(bytes[$0 * 4 + 2])]) }
        for _ in 0..<3 {
            pixels = blurred(pixels, count: width, stride: 1, lines: height, lineStride: width)
            pixels = blurred(pixels, count: height, stride: width, lines: width, lineStride: 1)
        }
        let peak = pixels.map(luminance).max() ?? 0
        let deep = SIMD3(color.deep.linear[0], color.deep.linear[1], color.deep.linear[2])
        let dish = deep / max(luminance(deep), 0.001)
        for index in pixels.indices {
            let pixel = pixels[index], light = luminance(pixel)
            let held = held(light, peak: peak, limit: limit)
            let vivid = (light + (pixel - light) * saturation).clamped(lowerBound: .zero, upperBound: .one)
            let own = vivid * (held / max(luminance(vivid), 0.0001))
            let vividness = min((pixel.max() - pixel.min()) / max(pixel.max(), 0.0001) * 1.25, 1)
            let wash = wash.upperBound - (wash.upperBound - wash.lowerBound) * vividness
            let washed = own * (1 - wash) + dish * held * wash
            let final = washed * (1 - glow) + dish * limit * glow
            let tone = RecipeColor.Tone(linear: [final.x, final.y, final.z])
            bytes[index * 4] = UInt8((tone.red * 255).rounded())
            bytes[index * 4 + 1] = UInt8((tone.green * 255).rounded())
            bytes[index * 4 + 2] = UInt8((tone.blue * 255).rounded())
        }
        return context.makeImage()
    }

    /// Brings the photo's brightest part down to the limit and the rest by less. A photo already under it stays as it is.
    static func held(_ light: Double, peak: Double, limit: Double) -> Double {
        peak > limit ? min(light, limit * pow(light / peak, 0.85)) : light
    }

    private static func luminance(_ pixel: SIMD3<Double>) -> Double { (pixel * SIMD3(0.2126, 0.7152, 0.0722)).sum() }

    private static func blurred(_ pixels: [SIMD3<Double>], count: Int, stride: Int, lines: Int, lineStride: Int) -> [SIMD3<Double>] {
        var result = pixels
        for line in 0..<lines {
            let start = line * lineStride
            func pixel(_ index: Int) -> SIMD3<Double> { pixels[start + min(max(index, 0), count - 1) * stride] }
            var sum = (-blur...blur).reduce(SIMD3<Double>.zero) { $0 + pixel($1) }
            for index in 0..<count {
                result[start + index * stride] = sum / Double(2 * blur + 1)
                sum += pixel(index + blur + 1) - pixel(index - blur)
            }
        }
        return result
    }
}

/// A photo with words past its end. It fades into its own blurred copy, which turns back on itself under the words.
struct PhotoBand<Photo: View>: View {
    let band: Color
    let reflection: PhotoReflection?
    /// Vertical has the words under the photo, horizontal beside it.
    let axis: Axis
    /// Where the words start along the axis.
    let words: CGFloat
    /// What a sidebar covers.
    var leading: CGFloat = 0
    /// A page that refreshes has to be measured on the screen; others may be in a sheet.
    var refreshes = true
    /// Only a photo at the top of its page fills the gap a pull opens.
    var grows = true
    @ViewBuilder let photo: Photo

    var body: some View {
        GeometryReader { space in
            let fade = PhotoFade(words: axis == .vertical ? words : words - leading)
            let size = axis == .vertical ? CGSize(width: space.size.width - leading, height: fade.end) : CGSize(width: fade.end, height: space.size.height)
            let anchor = axis == .vertical ? UnitPoint(x: 0.5, y: fade.mirror / max(space.size.height, 1)) : UnitPoint(x: (leading + fade.mirror) / max(space.size.width, 1), y: 1)
            ZStack(alignment: .topLeading) {
                ReflectedPhoto(band: band, reflection: reflection) { _ in
                    .init(photo: CGRect(origin: CGPoint(x: leading, y: 0), size: size), edge: axis == .vertical ? .bottom : .trailing, line: axis == .vertical ? fade.mirror : leading + fade.mirror)
                }
                Color.clear
                    .frame(width: max(size.width, 0), height: max(size.height, 0))
                    .overlay { photo }
                    .clipped()
                    .mask { fade.gradient(axis) }
                    .padding(.leading, leading)
            }
            .growsWhenPulled(from: anchor, refreshes: refreshes, isOn: grows)
            .clipShape(Rectangle().size(width: space.size.width - leading, height: space.size.height + 4000).offset(x: leading, y: -2000))
        }
    }
}

/// How a photo gives way to its reflection, long before the words so there's no line where they meet.
struct PhotoFade {
    /// Little enough of a white plate for the smallest words to read on.
    static let atWords = 0.04
    private static let stops: [(place: Double, opacity: Double)] = [(0, 1), (0.14, 0.96), (0.28, 0.85), (0.42, 0.67), (0.56, 0.46), (0.7, 0.27), (0.84, 0.12), (1, atWords)]

    let start: CGFloat
    let end: CGFloat
    private let words: CGFloat

    init(words: CGFloat) {
        self.words = words
        start = words - min(max(words * 0.45, 60), 180)
        end = max(words + 24, 1)
    }

    /// Inside the fade, so what's left of the photo lines up with the copy. A multiple of 4 keeps the copies' edges on whole pixels.
    var mirror: CGFloat { max(((start + (words - start) * 0.62) / 4).rounded() * 4, 4) }

    func gradient(_ axis: Axis) -> LinearGradient {
        let stops = Self.stops.map { Gradient.Stop(color: .black.opacity($0.opacity), location: max(start + (words - start) * $0.place, 0) / end) }
        return LinearGradient(stops: stops + [.init(color: .clear, location: 1)], startPoint: axis == .vertical ? .top : .leading, endPoint: axis == .vertical ? .bottom : .trailing)
    }
}

/// The dish's color, and over it the blurred photo turned back and forth until it fills the space.
struct ReflectedPhoto: View {
    struct Placement: Equatable {
        /// The frame the photo fills.
        let photo: CGRect
        /// The side of it where it turns back, and where that is.
        var edge = Edge.bottom
        let line: CGFloat

        /// The whole picture as far as the line, its edges on multiples of 4 so copies meet on whole pixels.
        func copy(of picture: CGSize) -> (drawn: CGRect, shown: CGRect) {
            let fill = max(photo.width / max(picture.width, 1), photo.height / max(picture.height, 1))
            let left = ((photo.midX - picture.width * fill / 2) / 4).rounded(.down) * 4, top = ((photo.midY - picture.height * fill / 2) / 4).rounded(.down) * 4
            let right = ((photo.midX + picture.width * fill / 2) / 4).rounded(.up) * 4, bottom = ((photo.midY + picture.height * fill / 2) / 4).rounded(.up) * 4
            let drawn = CGRect(x: left, y: top, width: right - left, height: bottom - top)
            return switch edge {
            case .top: (drawn, CGRect(x: left, y: line, width: drawn.width, height: bottom - line))
            case .leading: (drawn, CGRect(x: line, y: top, width: right - line, height: drawn.height))
            case .bottom: (drawn, CGRect(x: left, y: top, width: drawn.width, height: line - top))
            case .trailing: (drawn, CGRect(x: left, y: top, width: line - left, height: drawn.height))
            }
        }
    }

    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    /// Kept until the next one is made, so saving a recipe never blinks.
    @State private var loaded: CGImage?
    let band: Color
    let reflection: PhotoReflection?
    var placement: (CGSize) -> Placement = { .init(photo: CGRect(origin: .zero, size: $0), line: $0.height) }

    private var picture: CGImage? {
        guard !reduceTransparency, let reflection else { return nil }
        return PhotoReflectionCache.picture(for: reflection.key) ?? loaded
    }

    var body: some View {
        let picture = picture
        GeometryReader { space in
            band
            if let picture { copies(of: picture, in: space.size).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.2), value: picture == nil)
        .task(id: reflection?.key) {
            guard !reduceTransparency, let reflection else { return }
            let picture = await PhotoReflectionCache.load(reflection, in: library)
            if !Task.isCancelled { loaded = picture }
        }
        .accessibilityHidden(true)
    }

    /// Drawn at a quarter of its size, since a blur has no detail to lose.
    private func copies(of picture: CGImage, in size: CGSize) -> some View {
        let scale: CGFloat = 4, (drawn, shown) = placement(size).copy(of: CGSize(width: picture.width, height: picture.height))
        return Canvas { context, _ in
            guard shown.width >= 4, shown.height >= 4 else { return }
            context.scaleBy(x: 1 / scale, y: 1 / scale)
            let image = context.resolve(Image(decorative: picture, scale: 1))
            for column in Self.turns(from: shown.minX, by: shown.width, over: size.width) {
                for row in Self.turns(from: shown.minY, by: shown.height, over: size.height) {
                    var copy = context
                    copy.translateBy(x: shown.minX + CGFloat(column) * shown.width, y: shown.minY + CGFloat(row) * shown.height)
                    if !column.isMultiple(of: 2) { copy.translateBy(x: shown.width, y: 0); copy.scaleBy(x: -1, y: 1) }
                    if !row.isMultiple(of: 2) { copy.translateBy(x: 0, y: shown.height); copy.scaleBy(x: 1, y: -1) }
                    copy.clip(to: Path(CGRect(origin: .zero, size: shown.size)))
                    copy.draw(image, in: drawn.offsetBy(dx: -shown.minX, dy: -shown.minY))
                }
            }
        }
        .frame(width: size.width / scale, height: size.height / scale)
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private static func turns(from start: CGFloat, by length: CGFloat, over space: CGFloat) -> Range<Int> {
        let first = Int((-start / length).rounded(.down))
        return first..<max(Int(((space - start) / length).rounded(.up)), first)
    }
}

extension View {
    /// Fills the gap a pull down would open above it, holding still at `anchor`.
    func growsWhenPulled(from anchor: UnitPoint, refreshes: Bool = true, isOn: Bool = true) -> some View {
        modifier(PullGrowth(anchor: anchor, refreshes: refreshes, isOn: isOn))
    }
}

private struct PullGrowth: ViewModifier {
    @Environment(\.refreshRoom) private var room
    let anchor: UnitPoint
    let refreshes: Bool
    let isOn: Bool

    func body(content: Content) -> some View {
        content.visualEffect { [room] content, proxy in
            // Neither space counts the room made while it refreshes.
            let pulled = !isOn ? 0 : max(refreshes ? proxy.frame(in: .global).minY + room : proxy.frame(in: .scrollView(axis: .vertical)).minY, 0)
            return content.scaleEffect(1 + pulled / max(proxy.size.height * anchor.y, 1), anchor: anchor)
        }
    }
}

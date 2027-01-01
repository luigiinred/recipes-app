import CoreGraphics

enum HeroTint {
    enum Edge: Hashable { case trailing, bottom, center }

    private struct Sample {
        let color: OKLCH
        let luminance: Double
        let weight: Double
    }

    private struct Candidate {
        let hue: Double
        let chroma: Double
        let score: Double
    }

    private static let side = 64
    private static let binWidth = 10.0
    private static let clearColorScore = 0.03
    private static let darkPhotoLuminance = 0.15

    /// The dish's own color: the most vivid part of the hue that covers most of the picture, which an average would gray out.
    static func recipeColor(from image: CGImage) -> RecipeColor {
        guard let samples = samples(from: image) else { return .cocoa }
        return dishColor(samples).onDarkPhoto(medianLuminance(samples) < darkPhotoLuminance)
    }

    private static func medianLuminance(_ samples: [Sample]) -> Double {
        samples.map(\.luminance).sorted()[samples.count / 2]
    }

    private static func dishColor(_ samples: [Sample]) -> RecipeColor {
        let total = samples.reduce(0) { $0 + $1.weight }
        let vivid = samples.filter { $0.color.chroma >= 0.05 && (0.25...0.95).contains($0.color.lightness) }
        let count = Int(360 / binWidth)
        var bins = [[Sample]](repeating: [], count: count)
        for sample in vivid { bins[Int(sample.color.hue / binWidth) % count].append(sample) }
        let best = bins.indices
            .compactMap { candidate(bins[($0 + count - 1) % count] + bins[$0] + bins[($0 + 1) % count], total: total) }
            .max { $0.score < $1.score }
        guard let best, best.score >= clearColorScore else { return .cocoa }
        return RecipeColor(hue: best.hue, chroma: best.chroma)
    }

    private static func candidate(_ group: [Sample], total: Double) -> Candidate? {
        let weight = group.reduce(0) { $0 + $1.weight }
        guard weight > 0 else { return nil }
        var taken = 0.0, chroma = 0.0, x = 0.0, y = 0.0
        for sample in group.sorted(by: { $0.color.chroma > $1.color.chroma }) {
            guard taken < weight / 3 else { break }
            taken += sample.weight
            chroma += sample.color.chroma * sample.weight
            let angle = sample.color.hue * .pi / 180
            x += cos(angle) * sample.color.chroma * sample.weight
            y += sin(angle) * sample.color.chroma * sample.weight
        }
        chroma /= taken
        let degrees = atan2(y, x) * 180 / .pi
        let hue = degrees < 0 ? degrees + 360 : degrees
        var score = (weight / total).squareRoot() * pow(min(chroma, 0.2) / 0.2, 2)
        // Wood, paper and crust are the table, not the dish.
        if (50...95).contains(hue), chroma < 0.13 { score /= 2 }
        return Candidate(hue: hue, chroma: chroma, score: score)
    }

    /// The picture shrunk to a small square, weighted toward its middle where the food is.
    private static func samples(from image: CGImage) -> [Sample]? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let square = CGRect(x: 0, y: 0, width: side, height: side)
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(square)
        context.interpolationQuality = .high
        context.draw(image, in: square)
        guard let data = context.data else { return nil }
        let bytes = data.bindMemory(to: UInt8.self, capacity: side * side * 4)
        return (0..<side * side).map { index in
            let x = (Double(index % side) + 0.5) / Double(side) - 0.5
            let y = (Double(index / side) + 0.5) / Double(side) - 0.5
            let tone = RecipeColor.Tone(red: Double(bytes[index * 4]) / 255, green: Double(bytes[index * 4 + 1]) / 255, blue: Double(bytes[index * 4 + 2]) / 255)
            return Sample(color: OKLCH(tone), luminance: tone.luminance, weight: 1 - 0.6 * min(1, hypot(x, y) / 0.6))
        }
    }
}

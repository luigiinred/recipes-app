import SwiftUI

extension MotionPart {
    @MainActor private static var cutouts: [MotionPart: PaperCutout] = [:]
    @MainActor private static var halves: [MotionPart: [PaperCutout]] = [:]

    /// Cut the first time it's shown, then kept.
    @MainActor
    var cutout: PaperCutout {
        if let known = Self.cutouts[self] { return known }
        let cutout = PaperCutout(cuts)
        Self.cutouts[self] = cutout
        return cutout
    }

    /// The left and right of one slanted cut.
    @MainActor
    var halves: [PaperCutout] {
        if let known = Self.halves[self] { return known }
        let halves = [-900.0, 0].map { x in
            cutout.keeping(Path(CGRect(x: x, y: -900, width: 900, height: 1800)).applying(CGAffineTransform(rotationAngle: SliceMotion.slant)))
        }
        Self.halves[self] = halves
        return halves
    }
}

/// Where moving paper is drawn: each sheet with a hard shadow, a pale lip where the light catches it, then its color. The light never turns with a piece.
struct PaperStage {
    private(set) var context: GraphicsContext
    /// From a drawing's units, centered on zero, to points.
    private(set) var base: CGAffineTransform
    private let scheme: ColorScheme
    private let scale: CGFloat
    /// At small sizes the shadow only blurs the shape.
    let isSmall: Bool
    private let isFlat: Bool

    /// `units` is how much of the drawing fits across `size` points.
    init(_ context: GraphicsContext, center: CGPoint, size: CGFloat, units: CGFloat = PaperCutout.boxSize, scheme: ColorScheme, isFlat: Bool = false) {
        self.context = context
        self.scheme = scheme
        self.isFlat = isFlat
        scale = size / units
        isSmall = size <= 32
        base = CGAffineTransform(translationX: center.x, y: center.y).scaledBy(x: scale, y: scale)
    }

    func draw(_ cutout: PaperCutout, at place: CGAffineTransform = .identity, lift: CGFloat = 1) {
        let shadow = GraphicsContext.Shading.color(Color(red: 25 / 255, green: 10 / 255, blue: 5 / 255).opacity(scheme == .dark ? 0.35 : 0.24))
        let lip = max(3.5, 0.35 / scale)
        for (index, sheet) in cutout.sheets.enumerated() {
            func fill(_ x: CGFloat, _ y: CGFloat, _ shading: GraphicsContext.Shading) {
                var context = context
                context.concatenate(place.concatenating(CGAffineTransform(translationX: x, y: y)).concatenating(base))
                context.fill(sheet.path, with: shading)
            }
            if !isFlat, !sheet.isFlat {
                if !isSmall { index == 0 ? fill(8 * lift, 10 * lift, shadow) : fill(5, 6, shadow) }
                if !isSmall || index == 0 { fill(-lip, -lip * 1.4, .color(PaperColor(hex: 0xFFFBF1).color(in: scheme))) }
            }
            fill(0, 0, .color(PaperColor(hex: sheet.hex).color(in: scheme)))
        }
    }

    @MainActor
    func draw(_ part: MotionPart, at place: CGAffineTransform = .identity, lift: CGFloat = 1) { draw(part.cutout, at: place, lift: lift) }

    /// Everything drawn through it moves by `place` first.
    func moved(by place: CGAffineTransform) -> PaperStage {
        var stage = self
        stage.base = place.concatenating(base)
        return stage
    }

    /// Draws only inside `path`.
    func inside(_ path: Path) -> PaperStage {
        var stage = self
        stage.context.clip(to: path.applying(base))
        return stage
    }

    /// Draws only above a line, like something standing in soup.
    func above(_ y: CGFloat) -> PaperStage { inside(Path(CGRect(x: -900, y: y - 1800, width: 1800, height: 1800))) }

    func faded(_ opacity: Double, draw: @escaping (PaperStage) -> Void) {
        guard opacity < 1 else { return draw(self) }
        guard opacity > 0 else { return }
        var faded = context
        faded.opacity *= opacity
        faded.drawLayer { layer in
            var stage = self
            stage.context = layer
            draw(stage)
        }
    }

    func fill(_ path: Path, at place: CGAffineTransform, _ color: Color) { context.fill(path.applying(place.concatenating(base)), with: .color(color)) }
}

extension PaperCutout {
    private init(sheets: [Sheet]) {
        self.sheets = sheets
        silhouette = sheets.reduce(into: Path()) { $0.addPath($1.path) }
    }

    func keeping(_ area: Path) -> PaperCutout {
        PaperCutout(sheets: sheets.compactMap { sheet in
            let path = sheet.path.intersection(area)
            return path.isEmpty ? nil : Sheet(hex: sheet.hex, isFlat: sheet.isFlat, path: path)
        })
    }
}

/// The curves the scenes are timed with.
enum Ease {
    static func clamp(_ value: Double) -> Double { min(1, max(0, value)) }
    /// How far `time` is from `start` to `end`, 0 to 1.
    static func part(_ time: Double, _ start: Double, _ end: Double) -> Double { clamp((time - start) / (end - start)) }
    static func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
    static func inOut(_ t: Double) -> Double { t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2 }
    static func out(_ t: Double) -> Double { 1 - pow(1 - t, 3) }
    /// Always positive, unlike `truncatingRemainder`.
    static func wrap(_ value: Double, _ length: Double) -> Double { value - (value / length).rounded(.down) * length }

    private static let landing = Spring(response: 0.36, dampingRatio: 0.72), parting = Spring(response: 0.3, dampingRatio: 0.62)
    static func land(_ time: Double) -> Double { time <= 0 ? 0 : landing.value(target: 1.0, time: time) }
    static func apart(_ time: Double) -> Double { time <= 0 ? 0 : parting.value(target: 1.0, time: time) }
}

extension CGAffineTransform {
    func turned(_ degrees: Double) -> CGAffineTransform { rotated(by: degrees * .pi / 180) }
}

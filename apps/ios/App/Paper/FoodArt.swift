import RecipeKit
import SwiftUI

/// A picture as sheets of cut paper, back to front, in a box 860 units wide centered on zero.
struct PaperCutout {
    static let boxSize: CGFloat = 860

    struct Sheet {
        let hex: UInt32
        /// Glued down, so it casts no shadow of its own.
        let isFlat: Bool
        let path: Path
    }

    let sheets: [Sheet]
    /// Every sheet in one path. Outlines wind one way and holes the other, so a nonzero fill covers the whole picture.
    let silhouette: Path

    init(_ cuts: String) {
        var sheets: [Sheet] = [], whole = Path()
        for text in cuts.utf8.split(separator: UInt8(ascii: ";")) {
            let isFlat = text.dropFirst(6).first == UInt8(ascii: "_")
            let path = Self.path(text.dropFirst(isFlat ? 7 : 6))
            sheets.append(Sheet(hex: UInt32(String(Substring(text.prefix(6))), radix: 16) ?? 0, isFlat: isFlat, path: path))
            whole.addPath(path)
        }
        self.sheets = sheets
        silhouette = whole
    }

    /// Reads "m", "l" and "c" with whole numbers told from the last point.
    private static func path(_ text: Substring.UTF8View) -> Path {
        var path = Path(), last = CGPoint.zero, command = UInt8(ascii: "m"), numbers: [CGFloat] = []
        var value = 0, isNegative = false, isReading = false
        func point(_ index: Int) -> CGPoint { CGPoint(x: last.x + numbers[index], y: last.y + numbers[index + 1]) }
        func finishNumber() {
            if isReading { numbers.append(CGFloat(isNegative ? -value : value)) }
            (value, isNegative, isReading) = (0, false, false)
        }
        func finishCommand() {
            finishNumber()
            guard numbers.count >= 2 else { return }
            let end = point(numbers.count - 2)
            switch command {
            case UInt8(ascii: "c"): path.addCurve(to: end, control1: point(0), control2: point(2))
            case UInt8(ascii: "l"): path.addLine(to: end)
            default:
                if !path.isEmpty { path.closeSubpath() }
                path.move(to: end)
            }
            last = end
            numbers.removeAll(keepingCapacity: true)
        }
        for byte in text {
            switch byte {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): (value, isReading) = (value * 10 + Int(byte - UInt8(ascii: "0")), true)
            case UInt8(ascii: "-"): finishNumber(); isNegative = true
            case UInt8(ascii: " "): finishNumber()
            default: finishCommand(); command = byte
            }
        }
        finishCommand()
        path.closeSubpath()
        return path
    }
}

extension Food {
    @MainActor private static var cutouts: [Food: PaperCutout] = [:]

    /// Cut the first time it's shown, then kept.
    @MainActor
    var cutout: PaperCutout {
        if let known = Self.cutouts[self] { return known }
        let cutout = PaperCutout(cuts)
        Self.cutouts[self] = cutout
        return cutout
    }

    /// Where the cut-out lies in a box one unit wide, turned by `angle`. A handle reaching past the box runs off the card, so it isn't counted.
    @MainActor
    func bounds(turned angle: Angle = .zero) -> CGRect {
        let turned = cutout.silhouette.applying(CGAffineTransform(rotationAngle: angle.radians)).cgPath.boundingBoxOfPath
        return CGRect(x: turned.minX / PaperCutout.boxSize + 0.5, y: turned.minY / PaperCutout.boxSize + 0.5,
                      width: turned.width / PaperCutout.boxSize, height: turned.height / PaperCutout.boxSize)
            .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }
}

/// A cut-paper food. `size` is the drawing's box; most foods fill about two thirds of it and a few reach past it.
struct FoodArt: View {
    let food: Food
    let size: CGFloat
    var angle: Angle = .zero

    init(_ food: Food, size: CGFloat, angle: Angle = .zero) {
        self.food = food
        self.size = size
        self.angle = angle
    }

    var body: some View {
        CutoutCanvas(cutout: food.cutout, angle: angle).boxed(size)
    }
}

/// A food at whatever size it's offered.
struct FoodCanvas: View {
    static let bleed = CutoutCanvas.bleed

    let food: Food
    var angle: Angle = .zero

    var body: some View { CutoutCanvas(cutout: food.cutout, angle: angle) }
}

/// A cut-out at whatever size it's offered, with room around its box for what reaches past it.
struct CutoutCanvas: View {
    static let bleed: CGFloat = 1.4

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    let cutout: PaperCutout
    var angle: Angle = .zero

    func boxed(_ size: CGFloat) -> some View {
        frame(width: size * Self.bleed, height: size * Self.bleed).frame(width: size, height: size)
    }

    var body: some View {
        Canvas { context, canvas in
            let size = min(canvas.width, canvas.height) / Self.bleed
            let isPlain = contrast == .increased
            let scale = size / PaperCutout.boxSize
            let place = CGAffineTransform(translationX: canvas.width / 2, y: canvas.height / 2)
                .scaledBy(x: scale, y: scale)
                .rotated(by: isPlain ? 0 : angle.radians)
            func draw(_ path: Path, _ hex: UInt32) { context.fill(path, with: .color(PaperColor(hex: hex).color(in: colorScheme))) }

            // Under 32 points the paper's edge and shadow only blur the shape.
            guard size > 32, !isPlain else {
                for sheet in cutout.sheets { draw(sheet.path.applying(place), sheet.hex) }
                return
            }
            let shadow = GraphicsContext.Shading.color(Color(red: 25 / 255, green: 10 / 255, blue: 5 / 255).opacity(colorScheme == .dark ? 0.35 : 0.24))
            let silhouette = cutout.silhouette.applying(place)
            context.fill(silhouette.offsetBy(dx: 8 * scale, dy: 10 * scale), with: shadow)
            var inside = context
            inside.clip(to: silhouette)
            for (index, sheet) in cutout.sheets.enumerated() {
                let path = sheet.path.applying(place)
                if !sheet.isFlat {
                    if index > 0 { inside.fill(path.offsetBy(dx: 5 * scale, dy: 6 * scale), with: shadow) }
                    draw(path.offsetBy(dx: -3.5 * scale, dy: -5 * scale), 0xFFFBF1)
                }
                draw(path, sheet.hex)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

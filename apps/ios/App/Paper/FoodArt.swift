import RecipeKit
import SwiftUI

/// One straight-cut piece of a food, in a box 860 units wide centered on zero.
struct FoodLayer {
    let hex: UInt32
    let stroke: CGFloat
    let isOpen: Bool
    let path: Path

    /// Each ring is x, y, x, y and so on; a second ring cuts a hole.
    init(_ hex: UInt32, stroke: CGFloat, isOpen: Bool = false, _ rings: [[CGFloat]]) {
        self.hex = hex
        self.stroke = stroke
        self.isOpen = isOpen
        path = Path { path in
            for ring in rings {
                path.addLines(stride(from: 0, to: ring.count, by: 2).map { CGPoint(x: ring[$0], y: ring[$0 + 1]) })
                if !isOpen { path.closeSubpath() }
            }
        }
    }

    /// Everything the layer covers, its stroke included.
    fileprivate var outline: Path {
        path.normalized(eoFill: true).union(path.strokedPath(StrokeStyle(lineWidth: stroke, lineJoin: .round)))
    }
}

extension Food {
    static let boxSize: CGFloat = 860

    @MainActor private static var silhouettes: [Food: Path] = [:]

    /// The whole cut-out as one shape: its paper edge, which is also its shadow.
    @MainActor
    var silhouette: Path {
        if let known = Self.silhouettes[self] { return known }
        let edges = layers.filter { $0.stroke > 40 }.map(\.outline)
        let whole = edges.dropFirst().reduce(edges.first ?? Path()) { $0.union($1) }
        Self.silhouettes[self] = whole
        return whole
    }

    /// Where the cut-out lies in a box one unit wide, turned by `angle`.
    @MainActor
    func bounds(turned angle: Angle = .zero) -> CGRect {
        let turned = silhouette.applying(CGAffineTransform(rotationAngle: angle.radians)).boundingRect
        return CGRect(x: turned.minX / Self.boxSize + 0.5, y: turned.minY / Self.boxSize + 0.5,
                      width: turned.width / Self.boxSize, height: turned.height / Self.boxSize)
    }
}

/// A cut-paper food. `size` is the drawing's box; most foods fill about two thirds of it and a few leaves reach past it.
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
        FoodCanvas(food: food, angle: angle)
            .frame(width: size * FoodCanvas.bleed, height: size * FoodCanvas.bleed)
            .frame(width: size, height: size)
    }
}

/// The drawing at whatever size it's offered, with room around its box for what reaches past it.
struct FoodCanvas: View {
    static let bleed: CGFloat = 1.4

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    let food: Food
    var angle: Angle = .zero

    var body: some View {
        let silhouette = food.silhouette
        Canvas { context, canvas in
            let size = min(canvas.width, canvas.height) / Self.bleed
            let plain = contrast == .increased
            let place = CGAffineTransform(translationX: canvas.width / 2, y: canvas.height / 2)
                .scaledBy(x: size / Food.boxSize, y: size / Food.boxSize)
                .rotated(by: plain ? 0 : angle.radians)
            if size > 32, !plain {
                let shadow = silhouette.applying(place).offsetBy(dx: size * 0.015, dy: size * 0.019)
                context.fill(shadow, with: .color(Color(red: 25 / 255, green: 10 / 255, blue: 5 / 255).opacity(colorScheme == .dark ? 0.35 : 0.22)))
            }
            context.concatenate(place)
            for layer in food.layers {
                let color = GraphicsContext.Shading.color(PaperColor(hex: layer.hex).color(in: colorScheme))
                if !layer.isOpen { context.fill(layer.path, with: color, style: FillStyle(eoFill: true)) }
                if layer.stroke > 0 { context.stroke(layer.path, with: color, style: StrokeStyle(lineWidth: layer.stroke, lineJoin: .round)) }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

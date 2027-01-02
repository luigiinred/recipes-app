import SwiftUI

/// What a recipe is being read from, which decides what lies around it.
enum ImportSource: Equatable { case page, video }

/// A page's clutter as strips of paper. Each is two halves along a slanted cut, which part and fall once it's cut.
struct ImportStrips: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.stillTime) private var stillTime
    var source = ImportSource.page
    var paper = PaperColor(hex: 0xFFF6E6)
    var count = 3
    let isLaid: Bool
    /// How many are cut, from the top.
    let cut: Int
    /// Takes the rest away whole, when there was nothing to find.
    var isGone = false
    /// Far enough to leave the screen.
    var drop: CGFloat = 900
    @State private var sweep = 0.0

    private static let passes = 4

    var body: some View {
        GeometryReader { space in
            ForEach(Array(Strip.laid(count).enumerated()), id: \.offset) { index, strip in
                StripView(strip: strip, index: index, source: source, paper: paper, isLaid: isLaid || stillTime != nil, isCut: index < cut, turn: turn(of: index), isGone: isGone, drop: drop, sweep: sweep)
                    .frame(width: space.size.width * strip.width, height: space.size.height * strip.height)
                    .rotationEffect(.degrees(strip.tilt))
                    .offset(x: space.size.width * strip.x, y: space.size.height * strip.y)
            }
        }
        .task(id: isLaid && cut == 0) {
            guard isLaid, cut == 0, !reduceMotion, stillTime == nil, !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
            try? await Task.sleep(for: .seconds(0.52))
            for _ in 0..<Self.passes {
                guard !Task.isCancelled else { return }
                sweep = 0
                withAnimation(.easeInOut(duration: 0.8)) { sweep = 1 }
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Its place among the strips cut together.
    private func turn(of index: Int) -> Int { cut == count ? index : 0 }
}

/// One strip's place as shares of the whole, and where its cut runs.
private struct Strip {
    var height: Double
    var width: Double
    var x: Double
    var tilt: Double
    var cut: Double
    var y = 0.0

    static func laid(_ count: Int) -> [Strip] {
        let strips = count > 3
            ? [Strip(height: 0.2, width: 1, x: 0, tilt: -1.4, cut: 0.58), Strip(height: 0.34, width: 0.94, x: 0.04, tilt: 1.1, cut: 0.42),
               Strip(height: 0.16, width: 1, x: 0, tilt: -0.8, cut: 0.63), Strip(height: 0.22, width: 0.9, x: 0, tilt: 1.6, cut: 0.46)]
            : [Strip(height: 0.25, width: 1, x: 0, tilt: -1.3, cut: 0.58), Strip(height: 0.42, width: 0.94, x: 0.04, tilt: 1, cut: 0.42),
               Strip(height: 0.27, width: 0.98, x: 0, tilt: -0.8, cut: 0.64)]
        var y = 0.0
        return strips.prefix(count).map { strip in
            var strip = strip
            strip.y = y
            y += strip.height + 0.026
            return strip
        }
    }

    /// Where the cut ends, along the strip's bottom edge.
    var foot: Double { cut - 0.04 }

    /// One side of the cut in `size`, a little out of square like anything cut by hand.
    func half(_ isLeading: Bool, in size: CGSize, overlap: CGFloat = 0) -> Path {
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: size.width * x, y: size.height * y) }
        let seam = overlap / max(size.width, 1)
        let corners = isLeading
            ? [at(0, 0.04), at(cut + 0.03 + seam, 0), at(foot + seam, 1), at(0.01, 0.96)]
            : [at(cut + 0.03, 0), at(0.99, 0.03), at(1, 0.98), at(foot, 1)]
        return Path { $0.addLines(corners); $0.closeSubpath() }
    }
}

private struct StripView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.stillTime) private var stillTime
    let strip: Strip
    let index: Int
    let source: ImportSource
    let paper: PaperColor
    let isLaid: Bool
    let isCut: Bool
    let turn: Int
    let isGone: Bool
    let drop: CGFloat
    let sweep: Double
    @State private var hasLanded = false
    @State private var time = 0.0
    @State private var hasLeft = false

    var body: some View {
        let isUp = !hasLanded && !reduceMotion && stillTime == nil
        ZStack {
            ForEach([true, false], id: \.self) { isLeading in
                StripHalf(strip: strip, index: index, isLeading: isLeading, source: source, paper: paper)
                    .modifier(CutFall(time: time, side: isLeading ? -1 : 1, seam: strip.foot, index: Double(index), drop: drop))
            }
            if time == 0 { sheen }
        }
        // Faded one by one, the halves would show where they overlap.
        .compositingGroup()
        .scaleEffect(isUp ? 0.92 : 1)
        .rotationEffect(.degrees(isUp ? 4 : 0))
        .offset(y: isUp ? -30 : 0)
        .opacity(stillTime == nil ? hasLanded && !hasLeft ? 1 : 0 : isCut || isGone ? 0 : 1)
        .onChange(of: isLaid, initial: true) { _, laid in
            guard laid, !hasLanded else { return }
            withAnimation(reduceMotion ? Motion.reduced : Motion.place.delay(Double(index) * 0.07)) { hasLanded = true }
        }
        .onChange(of: isCut, initial: true) { _, cut in
            guard cut else { return }
            if reduceMotion { return leave() }
            withAnimation(.linear(duration: CutFall.length).delay(Double(turn) * CutFall.stagger)) { time = CutFall.length }
        }
        .onChange(of: isGone) { _, gone in if gone { leave() } }
    }

    private func leave() { withAnimation(Motion.reduced) { hasLeft = true } }

    private var sheen: some View {
        GeometryReader { space in
            LinearGradient(colors: [.clear, .white.opacity(0.75), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: space.size.width / 2)
                .offset(x: space.size.width * (sweep * 2 - 0.7 - Double(index) * 0.08))
        }
        .mask {
            GeometryReader { space in
                Path { path in
                    path.addPath(strip.half(true, in: space.size))
                    path.addPath(strip.half(false, in: space.size))
                }
            }
        }
    }
}

/// The cut opens from the top edge down, and the halves sag apart before they drop. Only a half's place changes, so it's drawn once.
private struct CutFall: GeometryEffect {
    static let length = 1.2
    static let stagger = 0.14
    private static let opening = 0.34
    var time: Double
    let side: Double
    /// Where the cut ends, as a share of the width. Each half hangs from there.
    let seam: Double
    let index: Double
    let drop: CGFloat

    var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let open = Ease.out(Ease.part(time, 0, Self.opening)), falling = pow(Ease.part(time, Self.opening - 0.06, Self.length), 2.1)
        let x = side * (3 * open + (36 + index * 12) * falling), angle = side * (3.2 * open + (20 + index * 7) * falling)
        return ProjectionTransform(CGAffineTransform(translationX: size.width * seam + x, y: size.height + drop * falling).turned(angle).translatedBy(x: -size.width * seam, y: -size.height))
    }
}

/// Half a strip with its shadow, and what the page had printed there.
private struct StripHalf: View {
    private static let margin: CGFloat = 8
    private static let ink = Color(red: 51 / 255, green: 25 / 255, blue: 11 / 255)
    @Environment(\.colorScheme) private var scheme
    let strip: Strip
    let index: Int
    let isLeading: Bool
    let source: ImportSource
    let paper: PaperColor

    var body: some View {
        Canvas { context, canvas in
            let size = CGSize(width: canvas.width - 2 * Self.margin, height: canvas.height - 2 * Self.margin)
            context.translateBy(x: Self.margin, y: Self.margin)
            // Halves that only met would show a hairline between them before the cut.
            let half = strip.half(isLeading, in: size, overlap: 1)
            context.fill(strip.half(isLeading, in: size).offsetBy(dx: 3, dy: 4), with: .color(Color(red: 25 / 255, green: 10 / 255, blue: 5 / 255).opacity(scheme == .dark ? 0.4 : 0.25)))
            context.fill(half, with: .color(paper.color(in: scheme)))
            context.clip(to: half)
            source == .page ? printPage(in: &context, size) : printVideo(in: &context, size)
        }
        .padding(-Self.margin)
    }

    private func line(_ x: Double, _ y: Double, _ width: Double, _ height: CGFloat = 10, in context: inout GraphicsContext, _ size: CGSize, strength: Double = 0.17) {
        let rect = CGRect(x: size.width * x, y: size.height * y, width: size.width * width, height: min(height, size.height * 0.24))
        context.fill(Path(roundedRect: rect, cornerRadius: min(4, rect.height / 2)), with: .color(Self.ink.opacity(strength)))
    }

    private func words(_ text: String, _ x: Double, _ y: Double, in context: inout GraphicsContext, _ size: CGSize) {
        context.draw(Text(text).font(.system(size: 13, weight: .semibold)).foregroundStyle(Self.ink.opacity(0.55)), at: CGPoint(x: size.width * x, y: size.height * y), anchor: .topLeading)
    }

    private func cross(in context: inout GraphicsContext, _ size: CGSize) {
        let center = CGPoint(x: size.width * 0.945, y: size.height * 0.3), arm: CGFloat = 4.5
        let path = Path { path in
            for side in [-1.0, 1] {
                path.move(to: CGPoint(x: center.x - arm, y: center.y - arm * side))
                path.addLine(to: CGPoint(x: center.x + arm, y: center.y + arm * side))
            }
        }
        context.stroke(path, with: .color(Self.ink.opacity(0.5)), lineWidth: 2)
    }

    /// Headings, a picture with its caption, and something asking to be closed.
    private func printPage(in context: inout GraphicsContext, _ size: CGSize) {
        switch index {
        case 0:
            line(0.05, 0.26, 0.7, 12, in: &context, size)
            line(0.05, 0.6, 0.46, 12, in: &context, size)
        case 1:
            context.fill(Path(CGRect(x: size.width * 0.05, y: size.height * 0.16, width: size.width * 0.33, height: size.height * 0.68)), with: .color(Self.ink.opacity(0.13)))
            for (place, width) in [(0.2, 0.46), (0.43, 0.4), (0.66, 0.44)] { line(0.44, place, width, in: &context, size) }
        case 2:
            line(0.05, 0.28, 0.6, in: &context, size)
            line(0.05, 0.6, 0.34, in: &context, size)
            cross(in: &context, size)
        default:
            line(0.05, 0.26, 0.4, 12, in: &context, size)
            line(0.05, 0.58, 0.3, 16, in: &context, size, strength: 0.3)
            cross(in: &context, size)
        }
    }

    /// What surrounds a recipe in a video's description: chapter times, links and hashtags.
    private func printVideo(in context: inout GraphicsContext, _ size: CGSize) {
        switch index {
        case 0:
            line(0.05, 0.26, 0.7, 12, in: &context, size)
            line(0.05, 0.6, 0.46, 12, in: &context, size)
        case 1:
            for (place, time, width) in [(0.15, "0:00", 0.34), (0.41, "2:15", 0.26), (0.67, "6:40", 0.38)] {
                words(time, 0.05, place, in: &context, size)
                line(0.18, place + 0.03, width, in: &context, size)
            }
        case 2:
            for (place, width) in [(0.2, 0.5), (0.56, 0.36)] {
                words("https://", 0.05, place, in: &context, size)
                line(0.26, place + 0.05, width, in: &context, size)
            }
        default:
            for (x, width) in [(0.05, 0.22), (0.31, 0.27), (0.62, 0.2)] {
                let tag = CGRect(x: size.width * x, y: size.height * 0.3, width: size.width * width, height: size.height * 0.4)
                context.fill(Path(roundedRect: tag, cornerRadius: tag.height / 2), with: .color(Self.ink.opacity(0.14)))
                words("#", x + 0.03, 0.38, in: &context, size)
            }
        }
    }
}

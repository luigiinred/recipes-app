import RecipeKit
import SwiftUI
#if os(iOS)
import UIKit
private typealias NativeFont = UIFont
#else
import AppKit
private typealias NativeFont = NSFont
#endif

/// The source's own words on one strip of paper, and the recipe's lines as they're cut out of it.
struct CaptionTape: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.stillTime) private var stillTime
    @Environment(\.spine) private var spine
    let source: [String]
    let ingredients: [String]
    let steps: [String]
    /// The recipe is done, so what's left of the tape drops.
    let isDone: Bool
    /// Where ingredients have a column of their own, steps land beside them.
    var columns: ImportColumns?
    @State private var tape = Tape()
    @State private var width: CGFloat = 0
    @State private var fall = 0.0
    @State private var hasLeft = false

    private static let space = "captionTape"
    private static let bleed: CGFloat = 40

    /// Largest text needs the room, and someone who wants less motion gets none of it.
    private var showsTape: Bool { !reduceMotion && !typeSize.isAccessibilitySize && !source.isEmpty }

    /// Running would cost a phone that's hot or low the time it needs to read.
    private static var isResting: Bool { ProcessInfo.processInfo.isLowPowerModeEnabled || ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue }

    var body: some View {
        lines
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
            .opacity(hasLeft ? 0 : 1)
            .overlay {
                if showsTape { moving.modifier(TapeFall(time: fall)) }
            }
            .coordinateSpace(.named(Self.space))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { new in
                guard width != new else { return }
                width = new
                tape.load(source, width: new + 2 * Self.bleed, isResting: Self.isResting || stillTime != nil)
            }
            .onChange(of: source) { tape.load(source, width: width + 2 * Self.bleed, isResting: Self.isResting || stillTime != nil) }
            .onChange(of: ingredients, initial: true) { _, all in tape.take(all, as: .ingredient, cutsOut: showsTape) }
            .onChange(of: steps, initial: true) { _, all in
                withAnimation(reduceMotion ? Motion.reduced : Motion.settle) { tape.take(all, as: .step, cutsOut: showsTape) }
            }
            .onChange(of: isDone, initial: true) { _, done in
                guard done else { return }
                withAnimation(.linear(duration: TapeFall.length)) { fall = TapeFall.length }
                // Steps lie where the ingredients come in, so they can't wait for the tape.
                let isInTheWay = columns == nil && !steps.isEmpty
                withAnimation(reduceMotion || isInTheWay ? Motion.reduced : Motion.settle.delay(0.3)) { hasLeft = true }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var lines: some View {
        let found = tape.lines.filter { $0.id.kind == .ingredient }, written = tape.lines.filter { $0.id.kind == .step }
        let layout = columns == nil ? AnyLayout(ZStackLayout(alignment: .topLeading)) : AnyLayout(HStackLayout(alignment: .top, spacing: columns?.gutter))
        return layout {
            if columns != nil || written.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    // In the place the real heading has under the tape.
                    SectionHeader(title: "Ingredients").opacity(showsTape ? 0 : 1)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(found) { line in
                            AlignedIngredientLine(text: line.text)
                                .padding(.vertical, typeSize.isAccessibilitySize ? 12 : spine.rowPadding)
                                .modifier(CutOutLine(line: line, tape: tape, space: Self.space))
                        }
                    }
                }
                .frame(width: columns?.side, alignment: .leading)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -240)))
            }
            if columns != nil || !written.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "Steps").opacity(columns != nil && showsTape || written.isEmpty ? 0 : 1)
                    VStack(alignment: .leading, spacing: spine.stepSpacing) {
                        ForEach(written) { line in
                            StepLine(number: line.id.index + 1, text: line.text) { EmptyView() }
                                .modifier(CutOutLine(line: line, tape: tape, space: Self.space))
                        }
                    }
                    .padding(.top, 6)
                }
                .padding(.top, columns == nil && showsTape ? 48 - Tape.rise : 0)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 60)))
            }
        }
    }

    private var moving: some View {
        MovingPaper(start: tape.start, size: 1, units: 1, isStill: { [reel = tape.reel, isResting = tape.isResting] in isResting || reel?.isStill(at: $0) ?? true }) { stage, time in
            tape.draw(in: stage.context, scheme: stage.scheme, at: time, bleed: Self.bleed)
        }
        .padding(.horizontal, -Self.bleed)
        .padding(.top, -Tape.top - Tape.rise)
        .padding(.bottom, -60)
    }
}

/// The columns of a page with room for them.
struct ImportColumns: Equatable {
    var side: CGFloat
    var gutter: CGFloat
}

/// A line comes in where the words cut out for it landed.
private struct CutOutLine: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.stillTime) private var stillTime
    let line: Tape.Line
    let tape: Tape
    let space: String
    @State private var isHere = false

    func body(content: Content) -> some View {
        let rises = !isHere && line.snip == nil && !reduceMotion && stillTime == nil
        content
            .opacity(isHere || stillTime != nil ? 1 : 0)
            .offset(y: rises ? -12 : 0)
            .onGeometryChange(for: CGPoint.self) { [space] in $0.frame(in: .named(space)).origin } action: { tape.rows[line.id] = $0 }
            .onAppear {
                guard let snip = line.snip else { return withAnimation(reduceMotion ? Motion.reduced : Motion.place) { isHere = true } }
                withAnimation(.linear(duration: 0.13).delay(max(0, tape.start.addingTimeInterval(snip.lands).timeIntervalSinceNow))) { isHere = true }
            }
    }
}

private struct TapeFall: GeometryEffect {
    static let length = 0.6
    var time: Double

    var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let falling = pow(Ease.part(time, 0, Self.length), 2)
        return ProjectionTransform(CGAffineTransform(translationX: size.width / 2, y: 900 * falling).turned(9 * falling).translatedBy(x: -size.width / 2, y: 0))
    }
}

/// The tape's words, measured once, and the lines found in them.
@MainActor @Observable
private final class Tape {
    struct Line: Identifiable {
        enum Kind { case ingredient, step }
        struct ID: Hashable {
            let kind: Kind
            let index: Int
        }

        let id: ID
        let text: String
        var snip: TapeReel.Snip?
    }

    /// Room above for the tape's tilt and for what's lifted off it.
    static let top: CGFloat = 24
    /// Clears the first line under it, which is where the recipe's own first line is.
    static let rise: CGFloat = 12
    private static let height: CGFloat = 44
    private static let tilt = -1.2
    private static let ink = Color(red: 51 / 255, green: 25 / 255, blue: 11 / 255)
    private static let font: NativeFont = {
        let plain = NativeFont.systemFont(ofSize: 19, weight: .medium)
        guard let serif = plain.fontDescriptor.withDesign(.serif) else { return plain }
        #if os(iOS)
        return NativeFont(descriptor: serif, size: 19)
        #else
        return NativeFont(descriptor: serif, size: 19) ?? plain
        #endif
    }()

    private(set) var start = Date()
    private(set) var reel: TapeReel?
    private(set) var lines: [Line] = []
    @ObservationIgnored var rows: [Line.ID: CGPoint] = [:]
    @ObservationIgnored private var words = SourceWords([])
    @ObservationIgnored private var width: CGFloat = 0
    private(set) var isResting = false

    func load(_ source: [String], width: CGFloat, isResting: Bool) {
        guard width > 0 else { return }
        self.width = width
        self.isResting = isResting
        words = SourceWords(source)
        var known: [String: CGFloat] = [:]
        let widths = words.words.map { word in
            if let width = known[word] { return width }
            let measured = NSAttributedString(string: word + " ", attributes: [.font: Self.font]).size().width
            known[word] = measured
            return measured
        }
        start = Date()
        reel = TapeReel(widths: widths, starts: words.starts, width: width)
    }

    /// Adds what's new. Words that can't be found, or that there's no time for, are only missed on the tape.
    func take(_ all: [String], as kind: Line.Kind, cutsOut: Bool) {
        let known = lines.filter { $0.id.kind == kind }.count
        guard all.count > known else { return }
        if kind == .step, known == 0 { words.rewind() }
        for index in known..<all.count {
            var line = Line(id: .init(kind: kind, index: index), text: all[index])
            if cutsOut, !isResting, let place = kind == .step ? words.place(ofStep: line.text) : words.place(ofIngredient: line.text) {
                line.snip = reel?.snip(place, at: Date().timeIntervalSince(start))
            }
            lines.append(line)
        }
    }

    func draw(in context: GraphicsContext, scheme: ColorScheme, at time: TimeInterval, bleed: CGFloat) {
        guard let reel else { return }
        // Held still, it lies with its first words in view.
        let time = isResting ? Double(width - 34) / TapeReel.opening : time
        var tape = context
        tape.translateBy(x: width / 2, y: Self.top + Self.height / 2)
        tape.rotate(by: .degrees(Self.tilt))
        tape.translateBy(x: -width / 2, y: -Self.height / 2)
        let next = reel.snips.last { $0.starts <= time && $0.cut > time }
        for stretch in reel.stretches(at: time) {
            let left = reel.word(stretch.lowerBound, at: time).lowerBound, right = reel.word(stretch.upperBound - 1, at: time).upperBound
            paper(CGRect(x: left - 10, y: 0, width: right - left + 14, height: Self.height), in: tape, scheme: scheme)
        }
        for stretch in reel.stretches(at: time) {
            for index in stretch { word(index, x: reel.word(index, at: time).lowerBound, isChosen: next?.place.contains(index) == true, in: tape) }
        }
        for line in lines {
            guard let snip = line.snip, (0..<TapeReel.flight).contains(time - snip.cut), let row = rows[line.id] else { continue }
            fly(snip, line: line, to: CGPoint(x: row.x + bleed + 40, y: row.y + Self.top + Self.rise + 18), passed: (time - snip.cut) / TapeReel.flight, in: context, scheme: scheme)
        }
    }

    private func fly(_ snip: TapeReel.Snip, line: Line, to end: CGPoint, passed: Double, in context: GraphicsContext, scheme: ColorScheme) {
        guard let reel else { return }
        let left = reel.word(snip.place.lowerBound, at: snip.cut).lowerBound, right = reel.word(snip.place.upperBound - 1, at: snip.cut).upperBound
        let size = CGSize(width: right - left + 8, height: Self.height), from = CGPoint(x: left - 4, y: Self.top)
        let lean = (line.id.index.isMultiple(of: 2) ? 1.0 : -1) * Double(4 + line.id.index % 5 * 2) * min(1, 190 / size.width)
        let lift = Ease.out(Ease.part(passed, 0, 0.22)), drop = pow(Ease.part(passed, 0.22, 0.82), 1.8)
        let x = Ease.mix((end.x - from.x) * 0.1 * lift, end.x - from.x, drop), y = Ease.mix(-9 * lift, end.y - Self.height / 2 - from.y, drop)
        var piece = context
        piece.opacity = 1 - Ease.part(passed, 0.82, 1)
        piece.translateBy(x: from.x + x + size.width * 0.2, y: from.y + y + size.height / 2)
        piece.rotate(by: .degrees(Ease.mix(Ease.mix(Self.tilt, lean, lift), -lean / 3, drop)))
        piece.scaleBy(x: Ease.mix(1, 0.86, drop), y: Ease.mix(1, 0.86, drop))
        piece.translateBy(x: -size.width * 0.2, y: -size.height / 2)
        paper(CGRect(origin: .zero, size: size), in: piece, scheme: scheme)
        for index in snip.place { word(index, x: reel.word(index, at: snip.cut).lowerBound - left + 6, isChosen: true, in: piece) }
    }

    /// Cut a little aslant at both ends.
    private func paper(_ rect: CGRect, in context: GraphicsContext, scheme: ColorScheme) {
        let path = Path { path in
            path.addLines([CGPoint(x: rect.minX + 5, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX - 6, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)])
            path.closeSubpath()
        }
        context.fill(path.offsetBy(dx: 3, dy: 4), with: .color(Color(red: 25 / 255, green: 10 / 255, blue: 5 / 255).opacity(scheme == .dark ? 0.4 : 0.25)))
        context.fill(path, with: .color(PaperColor(hex: 0xFFF6E6).color(in: scheme)))
    }

    private func word(_ index: Int, x: CGFloat, isChosen: Bool, in context: GraphicsContext) {
        guard x < width + 80, x > -200 else { return }
        context.draw(Text(words.words[index]).font(Font(Self.font as CTFont)).foregroundStyle(Self.ink.opacity(isChosen ? 1 : 0.7)), at: CGPoint(x: x, y: Self.height / 2), anchor: .leading)
    }
}

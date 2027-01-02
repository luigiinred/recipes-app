import RecipeKit
import SwiftUI

/// The small one: fruit being sliced. For short waits and ones with nothing to count.
struct SliceScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let size: CGFloat
    let since: Date
    var ended: Date?
    /// On red, a tomato would vanish.
    var isOnRed = false
    /// Which fruit comes first.
    @State private var first: Int
    @Environment(\.stillTime) private var stillTime

    init(size: CGFloat, since: Date, ended: Date? = nil, isOnRed: Bool = false, first: Int = .random(in: 0..<4)) {
        self.size = size
        self.since = since
        self.ended = ended
        self.isOnRed = isOnRed
        _first = State(initialValue: first)
    }

    var body: some View {
        let fruits = isOnRed ? SliceMotion.Fruit.onRed : SliceMotion.Fruit.usual, skip = Double(stillTime == nil ? first : 0)
        let end = ended?.timeIntervalSince(since)
        MovingPaper(start: since, size: size, units: SliceMotion.units, isStill: { time in
            if let end { return time > end + SliceMotion.drop }
            return reduceMotion ? SliceMotion.isStillCalm(at: time) : time > 0.7 && SliceMotion.isStill(at: time)
        }) { stage, time in
            let working = min(time, end ?? time), left = end.map { max(0, time - $0) }
            if reduceMotion {
                SliceMotion.drawCalm(at: working + skip * 4, fruits: fruits, opacity: min(Ease.part(time, 0, 0.2), 1 - Ease.part(left ?? 0, 0, 0.2)), in: stage)
            } else {
                SliceMotion.draw(SliceMotion.pose(at: working + skip * SliceMotion.length), fruits: fruits, landing: Ease.land(time), end: left, in: stage)
            }
        }
        // Halves fall past the box, and the biggest fruit reaches its edge.
        .frame(width: size * 2, height: size * 2)
        .frame(width: size, height: size)
    }
}

/// A symbol that becomes sliced fruit while its row or button works.
struct WorkingIcon: View {
    let symbol: String?
    let isWorking: Bool
    var size: CGFloat = 24
    var isOnRed = false
    @State private var isShown = false
    @Environment(\.stillTime) private var stillTime

    var body: some View {
        ZStack {
            if let symbol { Image(systemName: symbol).opacity(isShown || (isWorking && stillTime != nil) ? 0 : 1) }
            Waiting(isWorking: isWorking, ending: SliceMotion.drop) { since, ended in
                SliceScene(size: size, since: since, ended: ended, isOnRed: isOnRed)
                    .onAppear { isShown = true }
                    .onDisappear { isShown = false }
                    .onChange(of: ended) { _, ended in if ended != nil { withAnimation(Motion.settle) { isShown = false } } }
            }
            .frame(width: symbol == nil ? size : 0, height: symbol == nil ? size : 0)
        }
        .accessibilityHidden(true)
    }
}

/// A pot being stirred, for long work that makes one thing out of many.
struct PotScene: View {
    /// Room above the pot for food to fall through.
    private static let air = 0.34
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var size: CGFloat = 220
    let since: Date
    var ended: Date?
    /// What the work has really found so far, in order. The pot keeps a few vegetables of its own until there's something.
    var found: [Food] = []
    @State private var drops: [PotMotion.Drop] = []
    @Environment(\.stillTime) private var stillTime

    var body: some View {
        let drops = stillTime == nil ? drops : found.map { PotMotion.Drop(time: -9, food: $0) }
        let end = ended?.timeIntervalSince(since)
        MovingPaper(start: since, size: size, offset: size * Self.air / 2, isStill: { time in
            if let end, time > end { return time > end + PotMotion.closing }
            return reduceMotion && PotMotion.isStillCalm(at: time, drops: drops)
        }) { stage, time in
            stage.faded(Ease.part(time, 0, 0.15)) {
                PotMotion.draw(at: time, landing: reduceMotion ? 1 : Ease.land(time), drops: drops,
                               lid: end.flatMap { time > $0 ? reduceMotion ? 9 : time - $0 : nil }, isCalm: reduceMotion, in: $0)
            }
        }
        .frame(width: size * 1.06, height: size * (0.96 + Self.air))
        .padding(.top, -size * Self.air)
        .onChange(of: found, initial: true) { old, found in
            let now = max(0, Date().timeIntervalSince(since))
            // What was found before the pot showed is in it already.
            guard now > 0.05 || old.count < found.count else { return drop(found, from: -9, apart: 0) }
            drop(found, from: now, apart: 0.25)
        }
    }

    private func drop(_ found: [Food], from time: Double, apart: Double) {
        guard found.count >= drops.count else { drops = []; return drop(found, from: -9, apart: 0) }
        for food in found.dropFirst(drops.count) { drops.append(.init(time: max(time, (drops.last?.time ?? -9) + apart), food: food)) }
    }
}

/// A carrot being cut, for work with a real count.
struct CarrotScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var size: CGFloat = 220
    let since: Date
    let done: Int
    let total: Int
    @State private var cuts: [Double] = []
    @Environment(\.stillTime) private var stillTime

    var body: some View {
        let cuts = stillTime == nil ? cuts : CarrotMotion.cuts([], done: done, of: total, at: -9)
        MovingPaper(start: since, size: size, isStill: { CarrotMotion.isStill(at: $0, cuts: cuts) }) { stage, time in
            stage.faded(Ease.part(time, 0, 0.15)) { CarrotMotion.draw(at: time, landing: reduceMotion ? 1 : Ease.land(time), cuts: cuts, isCalm: reduceMotion, in: $0) }
        }
        .frame(width: size * 1.06, height: size * 1.04)
        .padding(.vertical, -size * 0.05)
        .onChange(of: done, initial: true) { _, done in
            let now = Date().timeIntervalSince(since)
            self.cuts = CarrotMotion.cuts(self.cuts, done: done, of: total, at: self.cuts.isEmpty && now < 0.1 ? -9 : now)
        }
    }
}

/// A pan tossed once each time `tosses` changes.
struct TossScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var size: CGFloat = 220
    let tosses: Int
    @State private var start: Date?

    var body: some View {
        ZStack {
            if let start {
                MovingPaper(start: start, size: size, isStill: { $0 > TossMotion.length }) { stage, time in
                    stage.faded(min(Ease.part(time, 0, 0.12), 1 - Ease.part(time, TossMotion.length - 0.25, TossMotion.length))) { TossMotion.draw(at: time, in: $0) }
                }
                .frame(width: size * 1.1, height: size)
            }
        }
        .allowsHitTesting(false)
        .onChange(of: tosses) { if !reduceMotion { start = Date() } }
        .task(id: start) {
            guard start != nil, (try? await Task.sleep(for: .seconds(TossMotion.length + 0.05))) != nil else { return }
            start = nil
        }
    }
}

/// The pot with what it's making and how far it has come.
struct PotWaiting<More: View>: View {
    @Environment(\.isShortScreen) private var isBeside
    let title: String
    var detail: String?
    var found: [Food] = []
    var size: CGFloat = 220
    var since: Date?
    var ended: Date?
    @ViewBuilder var more: More
    @State private var opened = Date()

    var body: some View {
        let layout = isBeside ? AnyLayout(HStackLayout(spacing: 24)) : AnyLayout(VStackLayout(spacing: 16))
        layout {
            PotScene(size: isBeside ? min(size, 180) : size, since: since ?? opened, ended: ended, found: found)
            VStack(alignment: isBeside ? .leading : .center, spacing: 16) {
                VStack(alignment: isBeside ? .leading : .center, spacing: 4) {
                    Text(title).appFont(.title3, weight: .bold)
                    if let detail { Text(detail).appFont(.subheadline).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText()) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityValue(detail ?? "")
                .accessibilityAddTraits(.updatesFrequently)
                more
            }
            .multilineTextAlignment(isBeside ? .leading : .center)
            // The result is on screen by now, and these words aren't true any more.
            .opacity(ended == nil ? 1 : 0)
            .accessibilityHidden(ended != nil)
        }
    }
}

extension PotWaiting where More == EmptyView {
    init(title: String, detail: String? = nil, found: [Food] = [], size: CGFloat = 220, since: Date? = nil, ended: Date? = nil) {
        self.init(title: title, detail: detail, found: found, size: size, since: since, ended: ended) { EmptyView() }
    }
}

/// Equal parts of something countable, filled in as they're done.
struct SegmentBar: View {
    @Environment(\.appAccent) private var accent
    let done: Int
    let total: Int

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<max(1, total), id: \.self) { index in
                Capsule().fill(index < done ? AnyShapeStyle(accent) : AnyShapeStyle(.well)).frame(height: 4)
            }
        }
        .animation(Motion.turn, value: done)
        .accessibilityHidden(true)
    }
}

/// A carrot cut as far as a count has come. The words beside it say the number.
struct CarrotCount: View {
    let done: Int
    let total: Int
    var size: CGFloat = 220
    @State private var opened = Date()

    var body: some View { CarrotScene(size: size, since: opened, done: done, total: total) }
}

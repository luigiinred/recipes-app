import CoreGraphics
import Foundation

/// Where a tape of words is at any time: running, going to the words a line came from, or closing up after they're cut out.
/// Times are seconds since it began; places along the tape are points from its start.
struct TapeReel {
    struct Snip {
        let place: Range<Int>
        /// When the tape sets off for the words, and when they're cut out.
        let starts: TimeInterval
        var cut: TimeInterval { starts + TapeReel.reach }
        /// When the line they became is in its place.
        var lands: TimeInterval { cut + 0.36 }
    }

    private struct Move {
        let at: TimeInterval
        let from: CGFloat
        /// Nil while it only runs.
        var to: CGFloat?
        var ease = 0.095
        var speed: CGFloat = 0
    }

    static let reach = 0.33
    static let flight = 0.47
    /// Lines that come faster than this land without being cut out.
    static let pace = 0.5
    /// When it has run in and lies across the page.
    static let arrival = 0.9
    /// While nothing has been found, and between what has.
    private static let searching: CGFloat = 60
    private static let reading: CGFloat = 22
    private static let pause: CGFloat = 22

    private let edges: [CGFloat]
    private let ends: [CGFloat]
    private let width: CGFloat
    private var moves: [Move]
    private(set) var snips: [Snip] = []

    /// `widths` are the words with their spaces; `starts` begin a caption and stand a little apart.
    init(widths: [CGFloat], starts: Set<Int>, width: CGFloat) {
        var x: CGFloat = 0, edges: [CGFloat] = [], ends: [CGFloat] = []
        for (index, word) in widths.enumerated() {
            if starts.contains(index) { x += Self.pause }
            edges.append(x)
            x += word
            ends.append(x)
        }
        self.edges = edges
        self.ends = ends
        self.width = width
        let first = width / 2 - 64
        moves = [Move(at: 0, from: -width / 2 - 30, to: first, ease: 0.2), Move(at: Self.arrival, from: first, speed: Self.searching)]
    }

    var count: Int { edges.count }
    private var total: CGFloat { (ends.last ?? 0) + Self.pause }

    /// Nil when there's no time to cut it out.
    mutating func snip(_ place: Range<Int>, at now: TimeInterval) -> Snip? {
        let starts = max(now, (snips.last?.starts ?? -1) + Self.pace)
        guard !place.isEmpty, place.upperBound <= count, starts - now <= Self.pace else { return nil }
        moves.removeAll { $0.at > starts }
        let middle = (edges[place.lowerBound] + ends[place.upperBound - 1]) / 2 - snips.filter { $0.place.lowerBound < place.lowerBound }.reduce(0) { $0 + length($1) }
        moves.append(Move(at: starts, from: position(at: starts), to: middle))
        let snip = Snip(place: place, starts: starts)
        let rests = snip.cut + 0.42
        moves.append(Move(at: rests, from: position(at: rests), speed: Self.reading))
        snips.append(snip)
        return snip
    }

    private func length(_ snip: Snip) -> CGFloat { ends[snip.place.upperBound - 1] - edges[snip.place.lowerBound] }

    /// The place along the tape that's in the middle of the view.
    func position(at time: TimeInterval) -> CGFloat {
        guard let move = moves.last(where: { $0.at <= time }) ?? moves.first else { return 0 }
        let passed = max(0, time - move.at)
        if let to = move.to { return to + (move.from - to) * exp(-passed / move.ease) }
        return min(move.from + move.speed * passed, max(move.from, end(at: time)))
    }

    /// It stops with its last words still in view.
    private func end(at time: TimeInterval) -> CGFloat {
        let left = total - snips.reduce(0) { $0 + length($1) * closed($1, at: time) }
        return max(left - width / 2 + 24, left / 2)
    }

    private func closed(_ snip: Snip, at time: TimeInterval) -> CGFloat { Ease.inOut(Ease.part(time, snip.cut + 0.14, snip.cut + 0.49)) }

    /// A word's two edges in the view.
    func word(_ index: Int, at time: TimeInterval) -> ClosedRange<CGFloat> {
        let shift = width / 2 - position(at: time) - snips.reduce(0) { $0 + ($1.place.upperBound <= index ? length($1) * closed($1, at: time) : 0) }
        return edges[index] + shift...ends[index] + shift
    }

    /// The words that show, in unbroken stretches of paper.
    func stretches(at time: TimeInterval) -> [Range<Int>] {
        let gone = snips.filter { $0.cut <= time }.map(\.place)
        let shift = width / 2 - position(at: time)
        var result: [Range<Int>] = []
        for index in 0..<count {
            // Nothing further along can have closed up by more than what's been cut out.
            if edges[index] + shift - snips.reduce(0, { $0 + length($1) }) > width + 80 { break }
            guard ends[index] + shift > -80, !gone.contains(where: { $0.contains(index) }) else { continue }
            if let last = result.last, last.upperBound == index { result[result.count - 1] = last.lowerBound..<index + 1 } else { result.append(index..<index + 1) }
        }
        return result
    }

    func isStill(at time: TimeInterval) -> Bool {
        if let last = snips.last, time < last.cut + 0.6 { return false }
        return position(at: time) == position(at: time + 0.1)
    }
}

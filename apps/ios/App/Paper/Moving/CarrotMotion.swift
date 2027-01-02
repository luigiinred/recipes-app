import SwiftUI

/// A carrot that is the work: each slice is a twelfth of it that's really done.
@MainActor
enum CarrotMotion {
    nonisolated static let slices = 12
    /// The knife can't keep up with more than this.
    nonisolated static let pace = 0.16
    private nonisolated static let chop = 0.11

    /// When each slice falls, once `done` of `total` is finished at `time`. Slices already cut keep their times.
    nonisolated static func cuts(_ cuts: [Double], done: Int, of total: Int, at time: Double) -> [Double] {
        guard total > 0 else { return cuts }
        let target = min(slices, max(0, done) * slices / total)
        var cuts = cuts
        while cuts.count < target { cuts.append(max(time + chop, (cuts.last ?? -.infinity) + pace)) }
        return cuts
    }

    static func isStill(at time: Double, cuts: [Double]) -> Bool {
        time > 0.7 && !cuts.contains { (-chop - 0.05...0.75).contains(time - $0) }
    }

    static func draw(at time: Double, landing: Double = 1, cuts: [Double], isCalm: Bool = false, in stage: PaperStage) {
        let scale = 0.91 * Ease.mix(0.9, 1, landing), table = stage.moved(by: CGAffineTransform(rotationAngle: -4 * .pi / 180).scaledBy(x: scale, y: scale))
        let done = cuts.prefix { $0 <= time }.count
        /// Where the carrot ends after a number of cuts.
        func end(_ count: Int) -> Double { 366 - Double(count) * 47 }

        table.draw(.board)
        table.draw(.carrotTop)
        table.inside(Path(CGRect(x: -900, y: -900, width: 900 + end(done) + (done == 0 ? 60 : 0), height: 1800))).draw(.carrot)
        for index in 0..<done {
            let x = end(index + 1), since = time - cuts[index], fallen = isCalm ? 1 : Ease.land(since - 0.03)
            let size = max(16, 98 * (1 - pow(max(0, x + 250) / 612, 2.1))) / 100
            table.faded(isCalm ? Ease.part(since, 0, 0.2) : 1) {
                $0.draw(.coin, at: CGAffineTransform(translationX: Ease.mix(x + 14, x + 48, fallen), y: 0)
                    .scaledBy(x: size * Ease.mix(0.2, 1, min(1.12, fallen)), y: size), lift: 1 + (1 - min(1, fallen)) * 1.5)
            }
        }

        // It comes down just before a slice falls, then goes up to the next place.
        let since = done > 0 ? time - cuts[done - 1] : 9, next = cuts.dropFirst(done).first
        let falling = next.map { pow(Ease.part(time, $0 - chop, $0), 2) } ?? 0
        var down = max(falling, done > 0 ? 1 - Ease.out(Ease.part(since, 0.05, 0.24)) : 0)
        var aside = done >= slices ? Ease.inOut(Ease.part(since, 0.25, 0.6)) : 0
        var x = Ease.mix(end(done), end(min(done + 1, slices)), done > 0 ? Ease.inOut(Ease.part(since, 0.12, 0.3)) : 1) + 4
        if isCalm { (down, aside, x) = (0, done >= slices ? 1 : 0, end(min(done + 1, slices)) + 4) }
        let up = (1 - down) * (1 - aside), flat = max(down, aside)
        let knife = CGAffineTransform(translationX: Ease.mix(x, 404, aside) + up * 12, y: -22 * up + aside * 6).turned(up * 7)
            .scaledBy(x: Ease.mix(1.07, 1, flat), y: Ease.mix(1.07, 1, flat))
        let lift = Ease.mix(3.4, 0.7, flat)
        table.draw(.blade, at: knife.scaledBy(x: Ease.mix(0.95, 0.42, down), y: 1), lift: lift)
        table.draw(.handle, at: knife.scaledBy(x: Ease.mix(0.95, 0.72, down), y: 1), lift: lift)
    }
}

import SwiftUI

/// A fruit is cut, its halves turn over and show the inside, close, and turn into the next fruit.
/// Only ever two pieces of paper, so it can stop at any moment.
@MainActor
enum SliceMotion {
    enum Fruit: CaseIterable {
        case orange, watermelon, lemon, tomato, lime

        var whole: MotionPart {
            switch self {
            case .orange: .orange
            case .watermelon: .watermelon
            case .lemon: .lemon
            case .tomato: .tomato
            case .lime: .lime
            }
        }

        var cut: MotionPart {
            switch self {
            case .orange: .orangeCut
            case .watermelon: .watermelonCut
            case .lemon: .lemonCut
            case .tomato: .tomatoCut
            case .lime: .limeCut
            }
        }

        static let usual: [Fruit] = [.orange, .watermelon, .lemon, .tomato]
        static let onRed: [Fruit] = [.orange, .watermelon, .lemon, .lime]
    }

    struct Half: Equatable {
        /// -1 on the left, 1 on the right.
        let side: Double
        var x = 0.0, y = 0.0, turn = 0.0
        /// 0 is the skin, 1 the inside, 2 the next fruit's skin.
        var flip = 0.0
        var lift = 1.0, scale = 1.0
    }

    struct Pose: Equatable {
        var fruit: Int
        var slit: Double
        var halves: [Half]

        var isWhole: Bool { halves.allSatisfy { $0.x == 0 && ($0.flip == 0 || $0.flip > 1.02) } }
    }

    nonisolated static let slant = 14 * Double.pi / 180
    /// How much of the drawing is across one size, so the fruit fills it.
    nonisolated static let units: CGFloat = 730
    static let length = 2.0
    /// Where the loop goes on after a pull: cut and apart, about to turn over.
    static let pulled = 0.58
    static let drop = 0.42

    static func pose(at time: Double) -> Pose {
        let count = (time / length).rounded(.down), t = time - count * length
        let shut = Ease.inOut(Ease.part(t, 1, 1.18)), turn = Ease.inOut(Ease.part(t, 1.62, 1.98)), apart = Ease.apart(t - 0.42) * (1 - shut)
        return Pose(fruit: Int(count), slit: Ease.part(t, 0.28, 0.42), halves: [-1.0, 1].map { side in
            let flip = Ease.inOut(side < 0 ? Ease.part(t, 0.58, 0.92) : Ease.part(t, 0.7, 1.02))
            return Half(side: side, x: side * (52 * apart + 7 * shut * (1 - Ease.part(t, 1.6, 1.66))), y: side * 16 * apart, turn: side * 5 * apart, flip: flip + turn,
                        lift: 1 + 1.1 * sin(.pi * flip) + 1.4 * sin(.pi * turn), scale: 1 + 0.05 * sin(.pi * turn))
        })
    }

    /// The cut goes as far as the page has been pulled, then the halves come apart.
    static func pose(pulled: Double) -> Pose {
        let apart = Ease.part(pulled, 0.8, 1)
        return Pose(fruit: 0, slit: Ease.part(pulled, 0.22, 0.78), halves: [-1.0, 1].map { Half(side: $0, x: $0 * 52 * apart, y: $0 * 16 * apart, turn: $0 * 5 * apart) })
    }

    /// Whole, or whole again with its cut showing: nothing moves, so nothing needs drawing.
    static func isStill(at time: Double) -> Bool {
        let t = Ease.wrap(time, length)
        return t < 0.27 || (1.2..<1.6).contains(t)
    }

    /// `end` is the time since it was told to stop: both halves drop from wherever they are.
    static func draw(_ pose: Pose, fruits: [Fruit] = Fruit.usual, landing: Double = 1, scale: Double = 1, end: Double? = nil, in stage: PaperStage) {
        let tilt = -8 - 6 * (1 - landing), size = Ease.mix(0.9, 1, landing) * scale
        let fruit = fruits[pose.fruit % fruits.count], next = fruits[(pose.fruit + 1) % fruits.count]
        let isWhole = pose.isWhole && end == nil
        for (index, half) in pose.halves.enumerated() where index == 0 || !isWhole {
            let part = half.flip < 0.5 ? fruit.whole : half.flip < 1.5 ? fruit.cut : next.whole
            let fall = end.map { max(0, $0 - (half.side > 0 ? 0.05 : 0)) } ?? 0
            let place = CGAffineTransform(translationX: half.side * 300 * fall * size, y: (-144 * fall * (1 - fall) + 3150 * fall * fall) * size)
                .turned(half.side * 70 * fall)
                .scaledBy(x: size, y: size).turned(tilt).rotated(by: slant)
                .translatedBy(x: half.x, y: half.y).turned(half.turn)
                .scaledBy(x: half.scale, y: max(0.05, abs(cos(.pi * half.flip))) * half.scale)
                .rotated(by: -slant)
            stage.faded(end == nil ? 1 : 1 - Ease.part(fall, 0.24, 0.36)) { stage in
                stage.draw(isWhole ? part.cutout : part.halves[index], at: place, lift: half.lift)
            }
        }
        if end == nil, pose.slit > 0, pose.halves[0].x == 0, pose.halves[0].flip == 0 {
            let y = -345 + 690 * pose.slit, width: CGFloat = stage.isSmall ? 26 : 11
            var slit = Path()
            slit.move(to: CGPoint(x: -2, y: -350))
            slit.addLine(to: CGPoint(x: width / 2, y: -350))
            slit.addLine(to: CGPoint(x: width / 2, y: Ease.mix(-350, y, 0.6)))
            slit.addLine(to: CGPoint(x: 0, y: y))
            slit.addLine(to: CGPoint(x: -width / 2, y: Ease.mix(-350, y, 0.5)))
            slit.closeSubpath()
            stage.fill(slit, at: CGAffineTransform(scaleX: size, y: size).turned(tilt).rotated(by: slant), Color(red: 0.16, green: 0.055, blue: 0.024).opacity(0.7))
        }
    }

    /// One fruit lying open, fading to the next every four seconds.
    static func drawCalm(at time: Double, fruits: [Fruit] = Fruit.usual, opacity: Double = 1, in stage: PaperStage) {
        func open(_ index: Int) -> Pose { Pose(fruit: index, slit: 1, halves: [-1.0, 1].map { Half(side: $0, x: $0 * 26, y: $0 * 8, turn: $0 * 3, flip: 1) }) }
        let index = Int(time / 4), fade = Ease.part(Ease.wrap(time, 4), 3.8, 4)
        stage.faded(opacity * Ease.part(time, 0, 0.2) * (1 - fade)) { draw(open(index), fruits: fruits, in: $0) }
        stage.faded(opacity * fade) { draw(open(index + 1), fruits: fruits, in: $0) }
    }

    static func isStillCalm(at time: Double) -> Bool { time > 0.25 && Ease.wrap(time, 4) < 3.76 && Ease.wrap(time, 4) > 0.04 }
}

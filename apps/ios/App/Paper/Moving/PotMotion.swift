import RecipeKit
import SwiftUI

/// A pot being stirred. Food falls in when something is really found; the lid lands when the work is done.
@MainActor
enum PotMotion {
    struct Drop: Equatable {
        var time: Double
        var food: Food
    }

    static let turn = 2.4
    /// Seconds from the spoon lifting out to the lid lying still.
    static let closing = 0.7
    private static let fall = 0.42
    /// More than these sink, oldest first.
    private static let most = 6

    private static let usual: [(part: MotionPart, scale: Double, place: Double, reach: Double)] = [
        (.coin, 0.56, 0.02, 176), (.mushroomBit, 0.95, 0.27, 214), (.peaBit, 0.9, 0.5, 188), (.onionBit, 0.95, 0.77, 120),
    ]

    /// Where the spoon is, in radians. A little faster on one side, like a wrist.
    static func angle(at time: Double) -> Double {
        let u = Ease.wrap(time / turn, 1)
        return 2 * .pi * u + 0.16 * sin(2 * .pi * u) + .pi * 0.2
    }

    /// Something in the pot, drawn in order of how near it is.
    private struct Layer {
        let y: Double
        let draw: (PaperStage) -> Void
    }

    /// `lid` is the time since the work finished. `isCalm` holds everything still and fades the food in.
    static func draw(at time: Double, landing: Double = 1, drops: [Drop] = [], lid: Double? = nil, isCalm: Bool = false, in stage: PaperStage) {
        let angle = isCalm ? 1.05 : angle(at: time), tip = CGPoint(x: cos(angle) * 176, y: 18 + sin(angle) * 46)
        let away = lid.map { Ease.inOut(Ease.part($0, 0, 0.26)) } ?? 0, landed = lid.map { $0 - 0.24 } ?? 0
        let knock = landed > 0.16 && landed < 0.6 ? sin((landed - 0.16) * 16) * exp(-(landed - 0.16) * 11) * 0.05 : 0
        let sway = isCalm ? 0 : cos(angle) * 0.55 * (1 - away)
        let pot = stage.moved(by: CGAffineTransform(translationX: 0, y: 400)
            .scaledBy(x: Ease.mix(0.9, 1, landing), y: Ease.mix(0.9, 1, landing)).turned(sway - 6 * (1 - landing))
            .scaledBy(x: 1 + knock, y: 1 - knock).translatedBy(x: 0, y: -330))

        pot.draw(.potEars)
        pot.draw(.potBack)
        pot.inside(Path(CGRect(x: -900, y: -918, width: 1800, height: 900))).draw(.potRim)
        pot.draw(.broth)
        pot.inside(Path(ellipseIn: CGRect(x: -268, y: -55, width: 536, height: 146)))
            .draw(.swirl, at: CGAffineTransform(translationX: 0, y: 18).scaledBy(x: 1, y: 0.272).rotated(by: angle).turned(-9))

        var layers = drops.isEmpty ? usual.map { item in
            floating(item.part.cutout, scale: item.scale, place: item.place, reach: item.reach, height: 104, since: 9, time: time, isCalm: isCalm)
        } : found(drops, at: time, isCalm: isCalm)
        if away < 0.9 {
            let lean = atan2(tip.x * 0.42 + 62 - tip.x, 430) * 180 / .pi
            layers.append(Layer(y: tip.y) { pot in
                if away == 0 { pot.draw(.ripple, at: CGAffineTransform(translationX: tip.x, y: tip.y + 6).scaledBy(x: 1.25, y: 1.15)) }
                pot.above(tip.y + 12).draw(.spoon, at: CGAffineTransform(translationX: tip.x, y: tip.y - 230 * away).turned(lean)
                    .scaledBy(x: (0.8 + 0.2 * abs(cos(angle))) * (1 - away), y: 1 + 0.05 * sin(angle)), lift: 1.5)
            })
        }
        if !isCalm, (lid ?? 0) < 0.2 { steam(at: time, in: pot.above(-8)) }
        for layer in layers.sorted(by: { $0.y < $1.y }) { layer.draw(pot) }

        pot.draw(.potFront)
        pot.inside(Path(CGRect(x: -900, y: -21, width: 1800, height: 900))).draw(.potRim, lift: 0.7)
        pot.draw(.potShine)
        if landed > 0 {
            let down = Ease.part(landed, 0, 0.16), bounce = landed > 0.16 ? abs(sin((landed - 0.16) * 15)) * exp(-(landed - 0.16) * 9) * 34 : 0
            pot.draw(.lid, at: CGAffineTransform(translationX: 0, y: Ease.mix(-330, 2, down * down) - bounce).turned(Ease.mix(-16, 0, down) + bounce * 0.06)
                .scaledBy(x: 1, y: Ease.mix(0.25, 1, min(1, down * 1.6))), lift: 1 + 2 * (1 - down))
        }
    }

    private static func found(_ drops: [Drop], at time: Double, isCalm: Bool) -> [Layer] {
        let reached = drops.enumerated().filter { $0.element.time <= time }
        return reached.suffix(most + 1).map { index, drop in
            let newer = index + most
            let sinking = drops.indices.contains(newer) ? 1 - Ease.part(time - drops[newer].time, 0, 0.4) : 1
            return floating(drop.food.cutout, scale: 0.245 * sinking, place: Double(index) * 0.382 + 0.3, reach: [204, 150, 212, 176, 208, 140][index % 6],
                            height: 150, since: time - drop.time, time: time, isCalm: isCalm)
        }
    }

    private static func floating(_ cutout: PaperCutout, scale: Double, place: Double, reach: Double, height: Double,
                                 since: Double, time: Double, isCalm: Bool) -> Layer {
        // A third of the spoon's speed, so the food trails behind it.
        let around = 2 * .pi * (place + (isCalm ? 0 : time / (turn * 3)))
        let x = cos(around) * reach, y = 18 + sin(around) * reach * 0.26
        let isFalling = since < fall && !isCalm, age = since - fall
        let bob = isCalm ? 0 : sin(2 * .pi * time / turn + place * 17) * 9
        let dip = isCalm || since > 3 ? 0 : -sin(min(1, max(0, age) / 0.5) * .pi * 2) * 26 * exp(-max(0, age) * 3)
        let drop = Ease.clamp(since / fall), height = height
        let top = isFalling ? Ease.mix(-560, y, drop * drop) : y + dip + bob
        let tilt = (isCalm ? 8 : sin(2 * .pi * time / turn + place * 9) * 8) + (isFalling ? (1 - drop) * -50 : 0)
        let body = CGAffineTransform(translationX: x, y: top - height * 0.24 * (isFalling ? 0.6 : 0.35)).turned(tilt).scaledBy(x: scale, y: scale)
        return Layer(y: y) { pot in
            guard !isFalling else { return pot.draw(cutout, at: body, lift: 2) }
            if age < 0.48, !isCalm {
                pot.draw(.ripple, at: CGAffineTransform(translationX: x, y: y + 6).scaledBy(x: 0.7 + age / 0.48 * 1.1, y: 0.7 + age / 0.48 * 1.1))
                let splash = Ease.part(age, 0, 0.44)
                if splash < 1 {
                    for (side, rise, size) in [(-1.0, 1.0, 0.7), (0.2, 1.35, 0.9), (1.1, 0.9, 0.6)] {
                        pot.draw(.drop, at: CGAffineTransform(translationX: x + side * 78 * splash, y: y - 680 * rise * splash * (1 - splash)).turned(side * 40).scaledBy(x: size, y: size))
                    }
                }
            } else {
                pot.draw(.ripple, at: CGAffineTransform(translationX: x, y: y + 8).scaledBy(x: height / 150, y: height / 150))
            }
            pot.above(y + 12).faded(isCalm ? Ease.part(since, 0, 0.2) : 1) { $0.draw(cutout, at: body, lift: 0.8) }
        }
    }

    /// Two curls of paper that rise, turn edge-on and slip away.
    private static func steam(at time: Double, in stage: PaperStage) {
        for (index, (x, offset)) in [(-176.0, 0.0), (-62, 0.5)].enumerated() {
            let u = Ease.wrap(time / 3.6 + offset, 1), leaving = Ease.part(u, 0.66, 0.94), width = cos(leaving * .pi / 2)
            guard width > 0.14 else { continue }
            stage.draw(.steam, at: CGAffineTransform(translationX: x + sin(u * 7) * 12 + leaving * 58, y: Ease.mix(150, -118, Ease.out(Ease.part(u, 0, 0.62))) + leaving * leaving * 120)
                .turned(sin(u * 9 + Double(index)) * 7 + leaving * 34).scaledBy(x: width, y: min(1, Ease.part(u, 0, 0.3) + 0.08)), lift: 1.2)
        }
    }

    /// With Reduce Motion only new food changes the picture.
    static func isStillCalm(at time: Double, drops: [Drop]) -> Bool {
        time > 0.1 && !drops.contains { (-0.1...0.3).contains(time - $0.time) }
    }
}

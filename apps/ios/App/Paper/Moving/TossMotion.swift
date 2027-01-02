import SwiftUI

/// A pan tossed once, when someone asks for another idea.
@MainActor
enum TossMotion {
    static let length = 1.5

    private struct Piece {
        let part: MotionPart
        let x: Double, y: Double, turn: Double
        let delay: Double, height: Double, scale: Double
    }

    private static let pieces = [
        Piece(part: .pepperBit, x: -226, y: 64, turn: -12, delay: 0, height: 300, scale: 1.15),
        Piece(part: .mushroomBit, x: -138, y: 48, turn: 8, delay: 0.05, height: 420, scale: 1.15),
        Piece(part: .coin, x: -58, y: 72, turn: 20, delay: 0.02, height: 350, scale: 0.63),
        Piece(part: .peaBit, x: 26, y: 52, turn: -6, delay: 0.07, height: 440, scale: 1.15),
        Piece(part: .onionBit, x: 100, y: 66, turn: 14, delay: 0.03, height: 330, scale: 1.09),
    ]

    static func draw(at time: Double, in stage: PaperStage) {
        let dip = Ease.inOut(Ease.part(time, 0.02, 0.2)) - Ease.inOut(Ease.part(time, 0.2, 0.33))
        let kick = Ease.out(Ease.part(time, 0.22, 0.36)) - Ease.inOut(Ease.part(time, 0.36, 0.6))
        let caught = time > 0.86 ? sin((time - 0.86) * 17) * exp(-(time - 0.86) * 9) : 0
        let pan = CGAffineTransform(translationX: -34 - 26 * dip + 30 * kick, y: 110 + 34 * dip - 46 * kick + 30 * caught)
            .translatedBy(x: 240, y: 40).turned(-7 * dip + 10 * kick + 2 * caught).translatedBy(x: -240, y: -40)
        let moved = stage.moved(by: pan)
        func flight(_ piece: Piece) -> Double { Ease.part(time, 0.31 + piece.delay, 0.9 + piece.delay * 0.8) }

        moved.draw(.panHandle)
        moved.draw(.panBack)
        moved.inside(Path(CGRect(x: -900, y: -838, width: 1800, height: 900))).draw(.panRim)
        for piece in pieces.sorted(by: { $0.y < $1.y }) where flight(piece) <= 0 || flight(piece) >= 1 {
            moved.draw(piece.part, at: CGAffineTransform(translationX: piece.x, y: piece.y - 16).turned(piece.turn).scaledBy(x: piece.scale, y: piece.scale * 0.7), lift: 0.7)
        }
        moved.draw(.panFront)
        moved.inside(Path(CGRect(x: -900, y: 59, width: 1800, height: 900))).draw(.panRim, lift: 0.7)
        for (index, piece) in pieces.enumerated() {
            let v = flight(piece)
            guard v > 0, v < 1 else { continue }
            let high = sin(.pi * v), turns = Double(index % 3 + 1)
            stage.draw(piece.part, at: CGAffineTransform(translationX: piece.x + (piece.x + 50) * 0.42 * high + Ease.mix(-9, -34, v),
                                                         y: piece.y - 16 + Ease.mix(71, 110, v) - piece.height * 4 * v * (1 - v))
                .turned(piece.turn + (index % 2 == 0 ? -360 : 360) * v)
                .scaledBy(x: piece.scale, y: piece.scale * max(0.09, Ease.mix(0.7, 1, high) * abs(cos(.pi * v * turns)))), lift: 2)
        }
    }
}

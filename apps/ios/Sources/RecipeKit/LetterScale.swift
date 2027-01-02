import Foundation

/// Where letters sit down the side of a list, and which one a finger is over. Safe for any height, and for no letters.
public struct LetterScale: Equatable, Sendable {
    public let row: Double
    public let count: Int
    /// On a short screen only every `step`th letter fits; dragging still passes each one.
    public let step: Int

    public init(height: Double, count: Int, tallest: Double = 24, legible: Double = 13) {
        self.count = count
        row = height.isFinite && height > 0 && count > 0 ? min(max(height / Double(count), 1), tallest) : tallest
        step = max(1, Int((legible / row).rounded(.up)))
    }

    public var height: Double { row * Double(count) }

    public func middle(of index: Int) -> Double { row * (Double(index) + 0.5) }

    public func index(at y: Double) -> Int? {
        guard count > 0, !y.isNaN else { return nil }
        return Int(min(max(y / row, 0), Double(count - 1)))
    }
}

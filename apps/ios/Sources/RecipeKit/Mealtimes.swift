import Foundation

/// When each meal is usually eaten, in minutes after midnight. Keeps only the ones that were changed.
public struct Mealtimes: RawRepresentable, Equatable, Sendable {
    private var changed: [Meal: Int] = [:]

    public init() {}

    public init(rawValue: String) {
        for part in rawValue.split(separator: ",") {
            let pair = part.split(separator: ":")
            guard pair.count == 2, let meal = Meal(rawValue: String(pair[0])), let minutes = Int(pair[1]) else { continue }
            self[meal] = minutes
        }
    }

    public var rawValue: String {
        Meal.allCases.compactMap { meal in changed[meal].map { "\(meal.rawValue):\($0)" } }.joined(separator: ",")
    }

    public subscript(meal: Meal) -> Int {
        get { changed[meal] ?? Self.usual(meal) }
        set {
            guard (0..<1440).contains(newValue) else { return }
            changed[meal] = newValue == Self.usual(meal) ? nil : newValue
        }
    }

    public static func usual(_ meal: Meal) -> Int {
        switch meal {
        case .breakfast: 8 * 60
        case .lunch: 12 * 60
        case .snack: 15 * 60
        case .dinner: 18 * 60
        }
    }
}

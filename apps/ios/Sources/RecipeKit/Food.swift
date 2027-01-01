import Foundation

/// The foods the app has a drawing of.
public enum Food: String, CaseIterable, Sendable {
    case avocado, basil, berry, bowl, bread, broccoli, cake, carrot, cheese, chili, clam, cookie, corn, cucumber, drumstick
    case egg, farfalle, fish, garlic, glass, jar, kiwi, lemon, mushroom, onion, pancakes, peas, pepper, radish, soap, steak, strawberry, tomato
}

extension GroceryAisle {
    public var food: Food {
        switch self {
        case .produce: .carrot
        case .bakery: .bread
        case .meat: .steak
        case .seafood: .fish
        case .dairy: .cheese
        case .frozen: .peas
        case .pantry: .jar
        case .spices: .chili
        case .drinks: .glass
        case .household: .soap
        case .other: .bowl
        }
    }
}

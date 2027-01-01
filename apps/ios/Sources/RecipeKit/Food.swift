import Foundation

/// The foods the app has a drawing of.
public enum Food: String, CaseIterable, Sendable {
    case apple, asparagus, avocado, avocadoToast
    case bacon, banana, basil, beans, beet, berry, biscuits, boiledEgg, bowl, bread, broccoli, brownie, burger, burrito
    case cabbage, cake, carrot, casserole, cauliflower, cheese, cheesecake, chili, chiliBowl, chocolate, chocolateCake, cinnamon, cinnamonRoll, cocktail, coconut, cookie, corn, crab, croissant, cucumber, cupcake, curry
    case donut, drumstick, dumplings
    case egg, eggplant, empanada, enchiladas
    case farfalle, fig, fish, flatbread, friedRice, fries, fritters
    case garlic, ginger, glass, grainBowl, greenBeans, greens, groceryBag
    case ham, herbs, hotDog, hummus
    case iceCream
    case jar
    case kebab, kiwi
    case lasagna, layerCake, lemon, lime, loaf, loafCake
    case macaroni, mango, mash, meatballs, meatloaf, muffin, mug, mushroom
    case noodles, nuts
    case oatmeal, onion, orange
    case paella, pancakes, peach, pear, peas, penne, pepper, pie, pieSlice, pineapple, pizza, pizzaWhole, pot, potPie, potato, pudding, pumpkin
    case quesadilla
    case radish, ramen, ribs, rice, roastChicken
    case salad, saladPlate, salmon, samosa, sandwich, sauce, sausage, scallion, scallop, shakshuka, shrimp, skillet, smoothie, soap, soup, spaghetti, springRolls, squash, steak, stew, stirFry, strawberry, stuffedPepper, sushi, sweetPotato
    case taco, tagine, tart, tofu, tomato
    case vegetableSoup
    case waffle, watermelon, whisk
    case zucchini

    public static let clam = scallop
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
        case .spices: .cinnamon
        case .drinks: .glass
        case .household: .soap
        case .other: .groceryBag
        }
    }
}

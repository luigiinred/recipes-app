import Foundation

public struct Cocktail: Identifiable, Hashable, Sendable {
    public struct Ingredient: Hashable, Sendable {
        public var name: String
        public var measure: String?
    }

    public var id: String
    public var name: String
    public var category: String?
    public var isAlcoholic: Bool
    public var glass: String?
    public var instructions: String
    public var imageURL: URL?
    /// A photo saved on this device, when there is one.
    public var localPhotoURL: URL?
    public var ingredients: [Ingredient]

    public static let tag = "Cocktails"

    public var sourceURL: String { "https://www.thecocktaildb.com/drink/\(id)" }

    public var recipe: Recipe {
        let lines = ingredients.map { [$0.measure, $0.name].compactMap { $0 }.joined(separator: " ") }
        var pieces: [String] = []
        instructions.enumerateSubstrings(in: instructions.startIndex..., options: .bySentences) { text, _, _, _ in
            if let text { pieces.append(RecipeStandards.standardStep(text)) }
        }
        let steps = pieces.filter { !$0.isEmpty }
        return Recipe(
            title: name,
            summary: [glass.map { "Served in a \($0.lowercased())." }, isAlcoholic ? nil : "Non-alcoholic."].compactMap { $0 }.joined(separator: " "),
            servings: 1,
            ingredients: lines,
            steps: steps.isEmpty && !instructions.isEmpty ? [instructions] : steps,
            tags: [Self.tag],
            sourceURL: sourceURL,
            imageURL: imageURL?.absoluteString
        )
    }
}

/// A drink from a browse list, which carries only a name and photo until it is looked up.
public struct CocktailSummary: Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var imageURL: URL?
    public var localPhotoURL: URL?
    /// Ingredient names, when the list they came from carried them.
    public var ingredients: [String]

    public init(_ cocktail: Cocktail) {
        id = cocktail.id
        name = cocktail.name
        imageURL = cocktail.imageURL
        localPhotoURL = cocktail.localPhotoURL
        ingredients = cocktail.ingredients.map(\.name)
    }

    public init(id: String, name: String, imageURL: URL? = nil, localPhotoURL: URL? = nil, ingredients: [String] = []) {
        self.id = id
        self.name = name
        self.imageURL = imageURL
        self.localPhotoURL = localPhotoURL
        self.ingredients = ingredients
    }
}

/// What browsing offers: each choice is one or more ingredient names the API filters by.
public struct CocktailBrowseChoice: Identifiable, Hashable, Sendable {
    public var title: String
    public var ingredients: [String]
    public var id: String { title }

    public init(title: String, ingredients: [String]) {
        self.title = title
        self.ingredients = ingredients
    }

    /// Whatever the API calls `name`, for an ingredient typed in rather than picked.
    public static func ingredient(named name: String) -> CocktailBrowseChoice {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return CocktailBrowseChoice(title: name.capitalized, ingredients: [name])
    }

    public static let spirits = [
        CocktailBrowseChoice(title: "Rum", ingredients: ["Light rum", "Dark rum", "Spiced rum"]),
        CocktailBrowseChoice(title: "Vodka", ingredients: ["Vodka"]),
        CocktailBrowseChoice(title: "Gin", ingredients: ["Gin"]),
        CocktailBrowseChoice(title: "Tequila", ingredients: ["Tequila"]),
        CocktailBrowseChoice(title: "Whiskey", ingredients: ["Bourbon", "Scotch", "Blended whiskey"]),
    ]

    public static let pantry = [
        CocktailBrowseChoice(title: "Lime", ingredients: ["Lime", "Lime juice"]),
        CocktailBrowseChoice(title: "Lemon", ingredients: ["Lemon", "Lemon juice"]),
        CocktailBrowseChoice(title: "Orange", ingredients: ["Orange", "Orange juice"]),
        CocktailBrowseChoice(title: "Pineapple", ingredients: ["Pineapple", "Pineapple juice"]),
        CocktailBrowseChoice(title: "Strawberry", ingredients: ["Strawberries"]),
        CocktailBrowseChoice(title: "Peach", ingredients: ["Peach", "Peach schnapps"]),
        CocktailBrowseChoice(title: "Mint", ingredients: ["Mint"]),
        CocktailBrowseChoice(title: "Sugar", ingredients: ["Sugar", "Powdered sugar", "Sugar syrup"]),
        CocktailBrowseChoice(title: "Ginger beer", ingredients: ["Ginger beer", "Ginger ale"]),
        CocktailBrowseChoice(title: "Tonic water", ingredients: ["Tonic water"]),
        CocktailBrowseChoice(title: "Cranberry juice", ingredients: ["Cranberry juice"]),
        CocktailBrowseChoice(title: "Triple sec", ingredients: ["Triple sec"]),
    ]
}


public struct CocktailDB: Sendable {
    public enum Failure: Error, LocalizedError {
        case unreachable
        case unreadable

        public var errorDescription: String? {
            switch self {
            case .unreachable: "Couldn't reach TheCocktailDB."
            case .unreadable: "TheCocktailDB sent something unexpected."
            }
        }
    }

    public typealias Fetch = @Sendable (URL) async throws -> Data

    let apiKey: String
    let fetch: Fetch

    /// "1" is the key TheCocktailDB publishes for development; a supporter key replaces it.
    public init(apiKey: String = "1", fetch: @escaping Fetch = CocktailDB.download) {
        self.apiKey = apiKey
        self.fetch = fetch
    }

    public static let live = CocktailDB()

    public func search(_ name: String) async throws -> [Cocktail] {
        try await drinks("search.php", ["s": name]).compactMap(Self.cocktail)
    }

    public func lookup(_ id: String) async throws -> Cocktail? {
        try await drinks("lookup.php", ["i": id]).compactMap(Self.cocktail).first
    }

    public func random() async throws -> Cocktail? {
        try await drinks("random.php", [:]).compactMap(Self.cocktail).first
    }

    /// Drinks made with any of the choice's ingredients, each once, in name order.
    public func browse(_ choice: CocktailBrowseChoice) async throws -> [CocktailSummary] {
        var found: [String: CocktailSummary] = [:]
        var failures = 0
        for ingredient in choice.ingredients {
            do {
                for item in try await drinks("filter.php", ["i": ingredient]).compactMap(Self.summary) { found[item.id] = item }
            } catch {
                failures += 1
            }
        }
        if failures == choice.ingredients.count { throw Failure.unreachable }
        return found.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Drinks made with something from every choice, in name order.
    public func browse(all choices: [CocktailBrowseChoice]) async throws -> [CocktailSummary] {
        var common: [CocktailSummary]?
        for choice in choices {
            let found = try await browse(choice)
            let ids = Set(found.map(\.id))
            common = common.map { $0.filter { ids.contains($0.id) } } ?? found
        }
        return common ?? []
    }

    /// Drinks whose name or any ingredient contains the text, in name order.
    public func drinks(matching text: String) async throws -> [CocktailSummary] {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        var found: [String: CocktailSummary] = [:]
        for drink in try await search(text) { found[drink.id] = CocktailSummary(drink) }
        // Only the saved copy answers partial ingredient names; the live API matches whole ones.
        var byIngredient = (try? await drinks("filter.php", ["ic": text]).compactMap(Self.summary)) ?? []
        if byIngredient.isEmpty { byIngredient = (try? await browse(.ingredient(named: text))) ?? [] }
        for item in byIngredient where found[item.id] == nil { found[item.id] = item }
        return found.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func drinks(_ path: String, _ query: [String: String]) async throws -> [[String: Any]] {
        var parts = URLComponents(string: "https://www.thecocktaildb.com/api/json/v1/\(apiKey)/\(path)")
        parts?.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = parts?.url else { throw Failure.unreadable }
        let data: Data
        do { data = try await fetch(url) } catch { throw Failure.unreachable }
        return try Self.drinks(in: data)
    }

    /// The API answers "no matches" with null, an empty list, or the text "None Found".
    static func drinks(in data: Data) throws -> [[String: Any]] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Failure.unreadable }
        return object["drinks"] as? [[String: Any]] ?? []
    }

    static func summary(_ drink: [String: Any]) -> CocktailSummary? {
        guard let id = text(drink["idDrink"]), let name = text(drink["strDrink"]) else { return nil }
        return CocktailSummary(
            id: id, name: name, imageURL: text(drink["strDrinkThumb"]).flatMap(URL.init(string:)),
            localPhotoURL: text(drink["localPhoto"]).map { URL(fileURLWithPath: $0) },
            ingredients: (1...15).compactMap { text(drink["strIngredient\($0)"]) }
        )
    }

    static func cocktail(_ drink: [String: Any]) -> Cocktail? {
        guard let summary = summary(drink) else { return nil }
        let ingredients = (1...15).compactMap { number -> Cocktail.Ingredient? in
            guard let name = text(drink["strIngredient\(number)"]) else { return nil }
            return Cocktail.Ingredient(name: name, measure: text(drink["strMeasure\(number)"]))
        }
        return Cocktail(
            id: summary.id, name: summary.name, category: text(drink["strCategory"]),
            isAlcoholic: text(drink["strAlcoholic"])?.lowercased() != "non alcoholic",
            glass: text(drink["strGlass"]), instructions: text(drink["strInstructions"]) ?? "",
            imageURL: summary.imageURL, localPhotoURL: summary.localPhotoURL, ingredients: ingredients
        )
    }

    private static func text(_ value: Any?) -> String? {
        let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return text?.isEmpty == false ? text : nil
    }

    public static func download(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.unreachable }
        return data
    }
}

extension CocktailDB {
    /// Answers the API's requests from a saved copy of its drinks, so browsing needs no network. Nil when the file can't be read.
    /// Photos named `<id>.jpg` in `photos` (beside the file by default) come back as `localPhotoURL`.
    public static func saved(at file: URL, photos: URL? = nil) -> CocktailDB? {
        guard let data = try? Data(contentsOf: file), let drinks = try? drinks(in: data), !drinks.isEmpty else { return nil }
        let folder = photos ?? file.deletingLastPathComponent().appendingPathComponent("images")
        let copy = SavedDrinks(drinks.map { drink in
            var drink = drink
            if let id = drink["idDrink"] as? String {
                let photo = folder.appendingPathComponent("\(id).jpg")
                if FileManager.default.fileExists(atPath: photo.path) { drink["localPhoto"] = photo.path }
            }
            return drink
        })
        return CocktailDB { url in copy.answer(url) }
    }
}

private final class SavedDrinks: @unchecked Sendable {
    private let drinks: [[String: Any]]

    init(_ drinks: [[String: Any]]) { self.drinks = drinks }

    func answer(_ url: URL) -> Data {
        let query = Dictionary(
            (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") },
            uniquingKeysWith: { first, _ in first }
        )
        func name(_ drink: [String: Any]) -> String { (drink["strDrink"] as? String ?? "").lowercased() }
        let found: [[String: Any]]
        switch url.lastPathComponent {
        case "search.php":
            if let text = query["s"]?.lowercased() {
                found = drinks.filter { name($0).contains(text) }
            } else if let letter = query["f"]?.lowercased().first {
                found = drinks.filter { name($0).first == letter }
            } else {
                found = []
            }
        case "lookup.php":
            found = drinks.filter { ($0["idDrink"] as? String) == query["i"] }
        case "filter.php":
            if let part = query["ic"]?.lowercased(), !part.isEmpty {
                found = drinks.filter { drink in
                    (1...15).contains { (drink["strIngredient\($0)"] as? String)?.lowercased().contains(part) == true }
                }
            } else {
                let wanted = query["i"]?.lowercased() ?? ""
                found = drinks.filter { drink in
                    (1...15).contains { (drink["strIngredient\($0)"] as? String)?.lowercased() == wanted }
                }
            }
        case "random.php":
            found = drinks.randomElement().map { [$0] } ?? []
        default:
            found = []
        }
        let body: [String: Any] = ["drinks": found.isEmpty ? NSNull() : found]
        return (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    }
}

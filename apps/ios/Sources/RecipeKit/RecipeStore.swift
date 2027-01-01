import Foundation

public enum RecipeError: LocalizedError, Equatable {
    case notFound(String)
    case ambiguous(String, [String])
    case invalid(String)

    public var errorDescription: String? {
        switch self {
        case .notFound(let query):
            return "No recipe matches \"\(query)\"."
        case .ambiguous(let query, let matches):
            return "\"\(query)\" matches several recipes:\n" + matches.map { "  \($0)" }.joined(separator: "\n")
        case .invalid(let reason):
            return reason
        }
    }
}

public struct RecipeStore: Sendable {
    public var directory: URL { documents.directory }
    private let documents: DocumentStore<Recipe>

    public init(directory: URL) {
        documents = DocumentStore(directory: directory)
    }

    public func list(progress: (_ done: Int, _ total: Int) -> Void = { _, _ in }, found: ([Recipe]) -> Void = { _ in },
                     coordinated: Bool = true) throws -> [Recipe] {
        try listing(progress: progress, found: found, coordinated: coordinated).items
    }

    public func listing(progress: (_ done: Int, _ total: Int) -> Void = { _, _ in }, found: ([Recipe]) -> Void = { _ in },
                        coordinated: Bool = true) throws -> DocumentListing<Recipe> {
        var listing = try documents.listing(progress: progress, found: { found($0.sorted(by: Self.byTitle)) }, coordinated: coordinated)
        listing.items.sort(by: Self.byTitle)
        return listing
    }

    private static func byTitle(_ a: Recipe, _ b: Recipe) -> Bool { a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending }

    @discardableResult
    public func save(_ recipe: Recipe) throws -> Recipe {
        var recipe = recipe.standardized()
        guard !recipe.title.isEmpty else { throw RecipeError.invalid("A recipe needs a title.") }
        recipe.updatedAt = Date()
        try documents.save(recipe)
        return recipe
    }

    /// The copy on disk, or `shown` when iCloud hasn't downloaded it. Throws once the recipe has been deleted.
    func stored(_ shown: Recipe) throws -> Recipe {
        let url = fileURL(for: shown.id)
        if let data = FileIO.readIfLocal(url) { return try RecipeCoding.makeDecoder().decode(Recipe.self, from: data) }
        guard FileIO.exists(url) else { throw RecipeError.notFound(shown.title) }
        return shown
    }

    public func delete(_ recipe: Recipe) throws {
        try documents.delete(recipe)
    }

    public func fileURL(for id: UUID) -> URL {
        documents.fileURL(for: id)
    }

    public func find(_ query: String) throws -> Recipe {
        let recipes = try list()
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = q.lowercased()

        if let exact = recipes.first(where: { $0.id.uuidString.lowercased() == lowered }) { return exact }
        let titleMatches = recipes.filter { $0.title.lowercased() == lowered }
        if titleMatches.count == 1 { return titleMatches[0] }

        let idPrefix = recipes.filter { $0.id.uuidString.lowercased().hasPrefix(lowered) }
        let candidates = titleMatches.isEmpty
            ? (idPrefix.isEmpty ? recipes.filter { $0.title.localizedCaseInsensitiveContains(q) } : idPrefix)
            : titleMatches
        switch candidates.count {
        case 0: throw RecipeError.notFound(query)
        case 1: return candidates[0]
        default:
            throw RecipeError.ambiguous(query, candidates.map { "\($0.id.uuidString.prefix(8).lowercased())  \($0.title)" })
        }
    }
}

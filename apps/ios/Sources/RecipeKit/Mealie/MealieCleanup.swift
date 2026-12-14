import Foundation

/// Finds the default placeholder recipes that failed syncs left in Mealie, and removes them only when a real recipe with the same name exists.
public struct MealieCleanup: Sendable {
    public struct Candidate: Codable, Equatable, Sendable {
        public var id: String
        public var slug: String
        public var name: String
        public var originalSlug: String
    }

    public struct Plan: Codable, Equatable, Sendable {
        public var total = 0
        /// Untouched placeholders whose real recipe is also in Mealie. Safe to delete after a backup.
        public var duplicates: [Candidate] = []
        /// Untouched placeholders with no real recipe of that name. Left alone: they may be recipes you just started.
        public var unmatchedPlaceholders: [String] = []
    }

    struct Fetched: Sendable {
        var id: String
        var slug: String
        var name: String
        var placeholder: Bool
        var raw: Data
    }

    let api: any MealieAPI
    private static let parallelism = 8

    public init(api: any MealieAPI) {
        self.api = api
    }

    /// Reads every recipe from Mealie. Returns the plan and each recipe's full JSON, for the backup.
    public func plan() async throws -> (plan: Plan, backup: [Data]) {
        let summaries = try await api.recipeList()
        var fetched: [Fetched] = []
        for start in stride(from: 0, to: summaries.count, by: Self.parallelism) {
            let batch = summaries[start..<min(start + Self.parallelism, summaries.count)]
            let api = api
            let results = try await withThrowingTaskGroup(of: Fetched?.self) { group in
                for summary in batch {
                    group.addTask {
                        let detail = try await api.recipe(slug: summary.slug)
                        guard let raw = try? JSONSerialization.data(withJSONObject: detail) else { return nil }
                        return Fetched(
                            id: summary.id, slug: summary.slug, name: detail.string("name") ?? summary.slug,
                            placeholder: MealieRecipeMapping.isUntouchedPlaceholder(detail), raw: raw
                        )
                    }
                }
                return try await group.reduce(into: [Fetched]()) { if let item = $1 { $0.append(item) } }
            }
            fetched += results
        }
        return (Self.plan(from: fetched), fetched.map(\.raw))
    }

    static func plan(from fetched: [Fetched]) -> Plan {
        var originals: [String: String] = [:]
        for item in fetched where !item.placeholder {
            let key = baseName(item.name)
            if originals[key] == nil || item.slug.count < originals[key]!.count { originals[key] = item.slug }
        }
        var plan = Plan()
        plan.total = fetched.count
        for item in fetched.sorted(by: { $0.slug < $1.slug }) where item.placeholder {
            if let original = originals[baseName(item.name)] {
                plan.duplicates.append(Candidate(id: item.id, slug: item.slug, name: item.name, originalSlug: original))
            } else {
                plan.unmatchedPlaceholders.append(item.slug)
            }
        }
        return plan
    }

    /// The name without Mealie's trailing "(2)" style suffixes, lowercased.
    static func baseName(_ name: String) -> String {
        var text = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while let range = text.range(of: #"\s*\(\d+\)$"#, options: .regularExpression) { text.removeSubrange(range) }
        return text
    }

    /// Writes every recipe, then deletes the planned duplicates. Returns how many were deleted.
    public func apply(_ plan: Plan, backup: [Data], to backupURL: URL) async throws -> Int {
        let objects = backup.compactMap { try? JSONSerialization.jsonObject(with: $0) }
        let data = try JSONSerialization.data(withJSONObject: objects, options: [.prettyPrinted, .sortedKeys])
        try FileManager.default.createDirectory(at: backupURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: backupURL, options: .atomic)
        guard objects.count == backup.count else { throw MealieError.notMealie }
        var deleted = 0
        for candidate in plan.duplicates {
            try await api.deleteRecipe(slug: candidate.slug)
            deleted += 1
        }
        return deleted
    }
}

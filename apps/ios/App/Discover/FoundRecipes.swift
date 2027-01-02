import Foundation
import RecipeKit

/// The one way a recipe found in Discover, in search or by a link gets into My Recipes, Up Next or the plan.
@MainActor @Observable
final class FoundRecipes {
    enum State: Equatable {
        case idle
        case saving
        case saved(Recipe.ID)
    }

    enum Failure: Error { case unreadable, offline, cancelled }

    typealias Reader = @MainActor () async throws -> ImportResult

    /// What one action changed, so undoing it takes back that and nothing else.
    struct Change {
        fileprivate final class Work {
            var task: Task<Void, Never>?
            var added: Recipe?
            var queued: Recipe?
            var isUndone = false
        }

        fileprivate let work = Work()
        fileprivate var requeued: (before: Recipe, after: Recipe)?
        fileprivate var note: UpNextNote?
        fileprivate var entry: MealPlanEntry?
        fileprivate var moved: [(before: MealPlanEntry, after: MealPlanEntry)] = []

        @MainActor var added: Recipe? { work.added }
        /// Nothing happened, because it was already so.
        @MainActor var isEmpty: Bool { work.added == nil && work.task == nil && requeued == nil && note == nil && entry == nil }
    }

    private(set) var saving: Set<String> = []
    /// Recipes saved under another address than they were found at, or with none. Kept on this device only.
    private var links: [String: String]
    @ObservationIgnored private var tasks: [String: Task<(recipe: Recipe, isNew: Bool), Error>] = [:]
    @ObservationIgnored private unowned let library: RecipeLibrary
    @ObservationIgnored private let defaults: UserDefaults
    private static let linksKey = "savedFoundRecipes"

    init(library: RecipeLibrary, defaults: UserDefaults = .standard) {
        self.library = library
        self.defaults = defaults
        links = defaults.dictionary(forKey: Self.linksKey) as? [String: String] ?? [:]
    }

    // MARK: Is it saved?

    func recipe(for found: FoundRecipe) -> Recipe? {
        for key in found.keys {
            if let recipe = library.recipe(atKey: key) { return recipe }
            if let id = links[key].flatMap(UUID.init(uuidString:)), let recipe = library.recipe(id: id) { return recipe }
        }
        return nil
    }

    func state(of found: FoundRecipe) -> State {
        if let recipe = recipe(for: found) { return .saved(recipe.id) }
        return saving.isDisjoint(with: found.keys) ? .idle : .saving
    }

    // MARK: Changes

    /// Saves it once: a recipe you have is left alone, and a second request while the first is running joins it.
    @discardableResult
    func save(_ found: FoundRecipe, read: @escaping Reader) async throws -> Change {
        let change = Change()
        let (recipe, isNew) = try await saved(found, read: read)
        if isNew { change.work.added = recipe }
        return change
    }

    /// Puts its name in Up Next at once, and its recipe there once it's read.
    func queue(_ found: FoundRecipe, at index: Int? = nil, read: @escaping Reader, failed: @escaping @MainActor (Failure) -> Void = { _ in }) async -> Change {
        var change = Change()
        if let recipe = recipe(for: found) {
            if !recipe.wantToCook { await library.setQueued(recipe, true) }
            if let index { await library.moveQueued(recipe.id, to: index) }
            if !recipe.wantToCook, let after = library.recipe(id: recipe.id) { change.requeued = (recipe, after) }
            return change
        }
        let note = await library.queueNote(titled: found.title)
        if let index { await library.moveQueued(note.id, to: index) }
        change.note = note
        run(change.work, found, read: read, failed: failed) { [library] recipe in
            guard let placed = library.upNextNotes.first(where: { $0.id == note.id }) else { return }
            await library.use(recipe, for: placed)
            change.work.queued = library.recipe(id: recipe.id)
        }
        return change
    }

    /// Plans its name at once, and links the meal to its recipe once it's read.
    func plan(_ found: FoundRecipe, on day: Date, meal: Meal, before target: MealPlanEntry? = nil,
              read: @escaping Reader, failed: @escaping @MainActor (Failure) -> Void = { _ in }) async -> Change {
        var change = Change()
        let earlier = library.mealPlan
        let known = recipe(for: found)
        let entry = if let known {
            await library.plan(known, on: day, meal: meal, before: target)
        } else {
            await library.plan(text: found.title, on: day, meal: meal, before: target)
        }
        if let known, known.wantToCook, let after = library.recipe(id: known.id) { change.requeued = (known, after) }
        change.entry = entry
        change.moved = earlier.compactMap { before in
            guard let after = library.mealPlan.first(where: { $0.id == before.id }), after != before else { return nil }
            return (before, after)
        }
        guard known == nil else { return change }
        run(change.work, found, read: read, failed: failed) { [library] recipe in
            guard var planned = library.mealPlan.first(where: { $0.id == entry.id }) else { return }
            planned.recipeID = recipe.id
            planned.title = recipe.title
            await library.update(planned)
        }
        return change
    }

    /// Takes back one change. A recipe edited since it was saved stays, and the answer is false.
    @discardableResult
    func undo(_ change: Change) async -> Bool {
        change.work.isUndone = true
        change.work.task?.cancel()
        if let note = change.note, let waiting = library.upNextNotes.first(where: { $0.id == note.id }) { await library.remove(waiting) }
        if let entry = change.entry, let planned = library.mealPlan.first(where: { $0.id == entry.id }) { await library.remove(planned) }
        let moved = change.moved.filter { pair in library.mealPlan.contains { $0.isSame(as: pair.after) } }.map(\.before)
        if !moved.isEmpty { await library.restore(moved) }
        if let (before, _) = change.requeued, var current = library.recipe(id: before.id) {
            current.wantToCook = before.wantToCook
            current.queuedAt = before.queuedAt
            await library.save(current)
        }
        if let queued = change.work.queued, var current = library.recipe(id: queued.id), current.wantToCook {
            current.wantToCook = false
            current.queuedAt = nil
            if change.added == nil { await library.save(current) }
        }
        return await removeAdded(by: change.work)
    }

    /// Waits for the reading an action started.
    func finish(_ change: Change) async { await change.work.task?.value }

    private func removeAdded(by work: Change.Work) async -> Bool {
        guard let added = work.added, let current = library.recipe(id: added.id) else { return true }
        guard current.isUnchanged(since: added) else {
            if current.wantToCook { await library.setQueued(current, false) }
            return false
        }
        await library.delete(current)
        links = links.filter { $0.value != added.id.uuidString }
        defaults.set(links, forKey: Self.linksKey)
        return true
    }

    // MARK: Saving

    private func run(_ work: Change.Work, _ found: FoundRecipe, read: @escaping Reader, failed: @escaping @MainActor (Failure) -> Void,
                     then use: @escaping @MainActor (Recipe) async -> Void) {
        work.task = Task {
            do {
                let (recipe, isNew) = try await saved(found, read: read)
                if isNew { work.added = recipe }
                guard !work.isUndone else {
                    _ = await removeAdded(by: work)
                    return
                }
                await use(recipe)
            } catch {
                if !work.isUndone, let failure = error as? Failure, failure != .cancelled { failed(failure) }
            }
        }
    }

    /// Only ever throws a `Failure`.
    private func saved(_ found: FoundRecipe, read: @escaping Reader) async throws -> (recipe: Recipe, isNew: Bool) {
        if let recipe = recipe(for: found) { return (recipe, false) }
        let keys = found.keys
        if let running = keys.lazy.compactMap({ self.tasks[$0] }).first {
            do { return (try await running.value.recipe, false) } catch { throw Self.failure(error) }
        }
        let task = Task { () throws -> (recipe: Recipe, isNew: Bool) in
            let result = try await self.result(for: found, read: read)
            try Task.checkCancellation()
            // The page can turn out to be one you have, as when a pin leads to a blog you saved from.
            if let known = RecipeAddress.key(result.recipe.sourceURL).flatMap({ self.library.recipe(atKey: $0) }) {
                self.link(keys, to: known)
                return (known, false)
            }
            guard let saved = await self.library.add(result) else { throw Failure.unreadable }
            self.link(keys, to: saved)
            if saved.isIdea { VideoRecipeFinder.keepLooking(for: saved.id, in: self.defaults) }
            return (saved, true)
        }
        saving.formUnion(keys)
        for key in keys { tasks[key] = task }
        defer {
            saving.subtract(keys)
            for key in keys { tasks[key] = nil }
        }
        do {
            return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        } catch {
            throw Self.failure(error)
        }
    }

    /// The recipe as it will be saved: new, yours, and with its maker's name and link.
    private func result(for found: FoundRecipe, read: Reader) async throws -> ImportResult {
        var result: ImportResult
        do {
            result = try await read()
            guard !result.recipe.isIdea || found.isVideo else { throw Failure.unreadable }
        } catch where found.isVideo && Self.failure(error) == .unreadable {
            let idea = Recipe(title: found.title, imageURL: found.imageURL?.absoluteString)
            result = ImportResult(recipe: idea, imageData: await RecipeImageProcessing.download(found.imageURL?.absoluteString))
        }
        let now = Date()
        result.recipe.id = UUID()
        result.recipe.createdAt = now
        result.recipe.updatedAt = now
        if result.recipe.sourceURL?.isEmpty != false { result.recipe.sourceURL = found.address?.absoluteString }
        if result.recipe.sourceName == nil || found.credit.kind != .web { result.recipe.sourceName = found.credit.name }
        return result
    }

    private func link(_ keys: [String], to recipe: Recipe) {
        let own = RecipeAddress.key(recipe.sourceURL)
        let missing = keys.filter { $0 != own && links[$0] != recipe.id.uuidString }
        guard !missing.isEmpty else { return }
        for key in missing { links[key] = recipe.id.uuidString }
        defaults.set(links, forKey: Self.linksKey)
    }

    static func failure(_ error: Error) -> Failure {
        if let failure = error as? Failure { return failure }
        if error is CancellationError || (error as? URLError)?.code == .cancelled { return .cancelled }
        return error.isOffline || Connection.shared.isOffline ? .offline : .unreadable
    }
}

extension Error {
    var isOffline: Bool {
        guard let code = (self as? URLError)?.code else { return false }
        return [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff].contains(code)
    }
}

private extension MealPlanEntry {
    /// The same meal in the same place. Saving rounds its dates.
    func isSame(as other: MealPlanEntry) -> Bool {
        (id, day, position ?? -1, title) == (other.id, other.day, other.position ?? -1, other.title) && meal == other.meal && recipeID == other.recipeID
    }
}

private extension Recipe {
    /// Nothing of the recipe itself was changed; its place in Up Next doesn't count, and saving rounds its dates.
    func isUnchanged(since other: Recipe) -> Bool {
        func plain(_ recipe: Recipe) -> Recipe {
            var recipe = recipe
            (recipe.createdAt, recipe.updatedAt, recipe.queuedAt, recipe.wantToCook) = (.distantPast, .distantPast, nil, false)
            return recipe
        }
        return plain(self) == plain(other)
    }
}

import Foundation
import RecipeKit
import Testing
@testable import Recipes

/// Saving, queueing and planning recipes that aren't yours, on a library on disk.
@Suite("Found recipes", .serialized)
@MainActor
final class FoundRecipesTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let suite = "FoundRecipesTests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private var library: RecipeLibrary
    private var finds: FoundRecipes
    private var reads = 0

    private static let page = "https://saltandstove.example.com/squash-soup"
    private let post = FoundRecipe(
        entry: FeedEntry(title: "Roasted Squash Soup", link: URL(string: page + "/?utm_source=rss")!),
        feed: Feed(url: "https://saltandstove.example.com/feed", title: "Salt and Stove")
    )

    init() {
        defaults = UserDefaults(suiteName: suite)!
        library = RecipeLibrary(opening: Library(root: root))
        finds = FoundRecipes(library: library, defaults: defaults)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
        UserDefaults().removePersistentDomain(forName: suite)
    }

    private func read(_ recipe: Recipe? = nil, after delay: Duration = .zero) -> FoundRecipes.Reader {
        {
            self.reads += 1
            if delay > .zero { try await Task.sleep(for: delay) }
            return ImportResult(recipe: recipe ?? Recipe(title: "Roasted Squash Soup", ingredients: ["1 squash"], steps: ["Roast it."], sourceURL: Self.page))
        }
    }

    private func fail(_ code: URLError.Code = .badServerResponse) -> FoundRecipes.Reader { { throw URLError(code) } }

    private func restart() async {
        library = RecipeLibrary(opening: Library(root: root))
        finds = FoundRecipes(library: library, defaults: defaults)
        await library.reload()
    }

    // MARK: One copy

    @Test("a post saved twice, and found again in search, is one recipe")
    func savedOnce() async throws {
        let first = try await finds.save(post, read: read())
        #expect(first.added != nil)
        let second = try await finds.save(post, read: read())
        #expect(second.isEmpty)
        let result = FoundRecipe(link: URL(string: "http://www.saltandstove.example.com/squash-soup#recipe")!)
        #expect(try await finds.save(result, read: read()).isEmpty)
        #expect(library.recipes.count == 1)
        #expect(reads == 1)
    }

    @Test("taps while the first save is still reading join it")
    func savedOnceAtOnce() async throws {
        async let one = finds.save(post, read: read(after: .milliseconds(80)))
        async let two = finds.save(post, read: read(after: .milliseconds(80)))
        async let three = finds.save(post, read: read(after: .milliseconds(80)))
        let added = try await [one, two, three].compactMap(\.added)
        #expect(added.count == 1)
        #expect(library.recipes.count == 1)
        #expect(reads == 1)
        #expect(finds.saving.isEmpty)
    }

    @Test("an address that leads to a recipe you have adds nothing, and shows its check")
    func redirected() async throws {
        try await finds.save(post, read: read())
        let pin = FoundRecipe(link: URL(string: "https://pins.example.com/123")!)
        #expect(try await finds.save(pin, read: read()).isEmpty)
        #expect(library.recipes.count == 1)
        #expect(finds.state(of: pin) == .saved(library.recipes[0].id))
    }

    // MARK: The check

    @Test("the check is still there after a restart")
    func checkSurvivesRestart() async throws {
        let cookbook = FoundRecipe(recipe: Recipe(title: "Smoky Chili"), in: DiscoverSource(server: "https://mealie.example.com", token: "secret-key", label: "Sam's Cookbook"))
        try await finds.save(post, read: read())
        try await finds.save(cookbook, read: read(Recipe(title: "Smoky Chili", ingredients: ["Beans"], sourceURL: "https://mealie.example.com/g/home/r/smoky-chili")))
        #expect(library.recipes.count == 2)
        await restart()
        for found in [post, cookbook] {
            guard case .saved = finds.state(of: found) else { Issue.record("\(found.title) lost its check"); continue }
            #expect(try await finds.save(found, read: read()).isEmpty)
        }
        #expect(library.recipes.count == 2)
    }

    @Test("deleting your copy brings the plus back")
    func deletedCopy() async throws {
        try await finds.save(post, read: read())
        await library.delete(try #require(library.recipes.first))
        #expect(finds.state(of: post) == .idle)
    }

    // MARK: Credit

    @Test("the maker's name and link stay with the recipe, on disk")
    func keepsCredit() async throws {
        try await finds.save(post, read: read(Recipe(title: "Soup", ingredients: ["1 squash"])))
        await restart()
        let saved = try #require(library.recipes.first)
        #expect(saved.sourceName == "Salt and Stove")
        #expect(saved.sourceURL.flatMap(RecipeAddress.key) == RecipeAddress.key(Self.page))
        let credit = try #require(FoundCredit(saved: saved))
        #expect(credit.name == "Salt and Stove")
        #expect(credit.link != nil)
    }

    @Test("a recipe saved before names were kept is credited to its site's address")
    func oldCredit() {
        #expect(FoundCredit(saved: Recipe(title: "Soup", sourceURL: "https://www.example.com/soup"))?.name == "example.com")
        #expect(FoundCredit(saved: Recipe(title: "Soup")) == nil)
    }

    // MARK: Undo

    private func snapshot() -> [String] {
        library.recipes.map { "\($0.title) \($0.wantToCook)" }.sorted()
            + library.upNext.map(\.title)
            + library.mealPlan.sorted { ($0.day, $0.position ?? 0) < ($1.day, $1.position ?? 0) }.map { "\($0.day) \($0.title) \($0.position ?? -1) \($0.recipeID?.uuidString ?? "")" }
    }

    @Test("undoing a save takes only that recipe back")
    func undoSave() async throws {
        await library.save(Recipe(title: "Pancakes"))
        let before = snapshot()
        let change = try await finds.save(post, read: read())
        #expect(await finds.undo(change))
        #expect(snapshot() == before)
        #expect(finds.state(of: post) == .idle)
    }

    @Test("undoing a save leaves a recipe you've edited since")
    func undoKeepsEdits() async throws {
        let change = try await finds.save(post, read: read())
        var edited = try #require(library.recipes.first)
        edited.notes = "More sage"
        await library.save(edited)
        #expect(await finds.undo(change) == false)
        #expect(library.recipes.first?.notes == "More sage")
    }

    @Test("undoing a save that added nothing removes nothing")
    func undoExisting() async throws {
        try await finds.save(post, read: read())
        let second = try await finds.save(post, read: read())
        await finds.undo(second)
        #expect(library.recipes.count == 1)
    }

    @Test("Up Next takes its place at once, keeps it once read, and Undo puts the list back")
    func undoQueue() async throws {
        for title in ["Pancakes", "Chili"] { await library.setQueued(Recipe(title: title), true) }
        let before = snapshot()
        let change = await finds.queue(post, at: 1, read: read(after: .milliseconds(50)))
        #expect(library.upNext.map(\.title)[1] == "Roasted Squash Soup")
        #expect(library.recipes.count == 2)
        await finds.finish(change)
        #expect(library.recipes.count == 3)
        #expect(library.upNext.map(\.title)[1] == "Roasted Squash Soup")
        #expect(library.upNextNotes.isEmpty)
        await finds.undo(change)
        #expect(snapshot() == before)
    }

    @Test("undoing while it's still being read leaves nothing behind")
    func undoWhileReading() async throws {
        let before = snapshot()
        let change = await finds.queue(post, read: read(after: .milliseconds(80)))
        await finds.undo(change)
        await finds.finish(change)
        try await Task.sleep(for: .milliseconds(150))
        #expect(snapshot() == before)
    }

    @Test("planning goes where it was put, and Undo puts every meal back in order")
    func undoPlan() async throws {
        let day = Date()
        let first = await library.plan(text: "Pancakes", on: day, meal: .dinner)
        let second = await library.plan(text: "Chili", on: day, meal: .dinner)
        let before = snapshot()
        let change = await finds.plan(post, on: day, meal: .dinner, before: second, read: read())
        await finds.finish(change)
        let planned = library.mealPlan.sorted { ($0.position ?? 0) < ($1.position ?? 0) }
        #expect(planned.map(\.title) == ["Pancakes", "Roasted Squash Soup", "Chili"])
        #expect(planned[1].recipeID == library.recipes.first?.id)
        await finds.undo(change)
        #expect(snapshot() == before)
        #expect(library.mealPlan.contains { $0.id == first.id })
    }

    @Test("planning a recipe that waits in Up Next, then Undo, puts it back there")
    func undoPlanFromUpNext() async throws {
        try await finds.save(post, read: read())
        await library.setQueued(try #require(library.recipes.first), true)
        let before = snapshot()
        let change = await finds.plan(post, on: Date(), meal: .dinner, read: read())
        #expect(library.upNext.isEmpty)
        await finds.undo(change)
        #expect(snapshot() == before)
    }

    // MARK: Failures

    @Test("a page with no recipe saves nothing, and the plus comes back")
    func unreadable() async {
        for reader in [fail(), read(Recipe(title: "How to Keep Basil Alive", sourceURL: Self.page))] {
            await #expect(throws: FoundRecipes.Failure.unreadable) { try await self.finds.save(self.post, read: reader) }
        }
        #expect(library.recipes.isEmpty)
        #expect(finds.state(of: post) == .idle)
    }

    @Test("offline says so, rather than that there was no recipe")
    func offline() async {
        await #expect(throws: FoundRecipes.Failure.offline) { try await self.finds.save(self.post, read: self.fail(.notConnectedToInternet)) }
    }

    @Test("its name stays in Up Next and the plan when its page can't be read")
    func failedQueue() async {
        var failures: [FoundRecipes.Failure] = []
        let change = await finds.queue(post, read: fail()) { failures.append($0) }
        await finds.finish(change)
        #expect(failures == [.unreadable])
        #expect(library.upNext.map(\.title) == ["Roasted Squash Soup"])
        #expect(library.recipes.isEmpty)
    }

    @Test("a video with no written recipe keeps its title, maker and link")
    func videoIdea() async throws {
        let video = FoundRecipe(entry: FeedEntry(title: "Soup in 10 Minutes", link: URL(string: "https://www.youtube.com/watch?v=abcdefghijk")!),
                                feed: Feed(url: "https://www.youtube.com/feeds/videos.xml?channel_id=x", title: "Little Burner"))
        let change = try await finds.save(video, read: fail())
        let idea = try #require(change.added)
        #expect(idea.isIdea)
        #expect(idea.sourceName == "Little Burner")
        #expect(idea.sourceURL == "https://www.youtube.com/watch?v=abcdefghijk")
        #expect(finds.state(of: video) == .saved(idea.id))
    }

    // MARK: Cookbooks

    @Test("no key reaches a saved recipe")
    func noKey() async throws {
        let source = DiscoverSource(server: "https://mealie.example.com", token: "secret-key", label: "Sam's Cookbook")
        let theirs = Recipe(title: "Smoky Chili", ingredients: ["Beans"], steps: ["Simmer."])
        let catalog = DiscoverCatalog(previewing: source, recipes: [theirs])
        let found = FoundRecipe(recipe: theirs, in: source)
        try await finds.save(found) { try await catalog.copy(of: theirs.id) }
        let saved = try #require(library.recipes.first)
        #expect(saved.id != theirs.id)
        #expect(saved.sourceName == "Sam's Cookbook")
        let written = String(decoding: try JSONEncoder().encode(saved), as: UTF8.self) + "\(found)"
        #expect(!written.contains("secret-key"))
    }
}

/// The list under New to You.
@Suite("Search for recipes that aren't yours")
@MainActor
struct FoundSearchTests {
    private func found(_ path: String, _ name: String = "Web") -> FoundRecipe {
        var found = FoundRecipe(link: URL(string: "https://example.com/\(path)")!, title: path)
        found.credit.name = name
        return found
    }

    private func run(_ search: FoundSearch, local: [FoundRecipe] = [], services: [(FoundSearch.Service, FoundSearch.Answer)],
                     patience: Duration = .seconds(5), isMine: (FoundRecipe) -> Bool = { _ in false }) async {
        await search.run("soup", local: local, services: services, isMine: isMine, pause: .zero, patience: patience)
    }

    @Test("what you follow comes first, and the same address once")
    func order() async {
        let search = FoundSearch()
        let (a, b, c, copy) = (found("a", "Followed"), found("b"), found("c"), found("a"))
        await run(search, local: [a], services: [(.web, { [copy, b] }), (.youTube, { [c] })])
        #expect(search.results.map(\.title) == ["a", "b", "c"])
        #expect(search.results.first?.credit.name == "Followed")
        #expect(!search.isSearching)
    }

    @Test("one you have is left to My Recipes")
    func mine() async {
        let search = FoundSearch()
        let (a, b) = (found("a"), found("b"))
        await run(search, services: [(.web, { [a, b] })]) { $0.title == "a" }
        #expect(search.results.map(\.title) == ["b"])
    }

    @Test("a slow place can't hold up the rest, and what it finds joins the end")
    func slow() async {
        let search = FoundSearch()
        let (a, b) = (found("a"), found("b"))
        let running = Task { await run(search, services: [
            (.web, { try await Task.sleep(for: .milliseconds(400)); return [a] }), (.youTube, { [b] }),
        ], patience: .milliseconds(50)) }
        try? await Task.sleep(for: .milliseconds(200))
        #expect(search.results.map(\.title) == ["b"])
        #expect(search.isSearching)
        await running.value
        #expect(search.results.map(\.title) == ["b", "a"])
    }

    @Test("a place that failed is named, never read as nothing found")
    func failed() async {
        let search = FoundSearch()
        await run(search, services: [(.web, { [] }), (.youTube, { throw URLError(.badServerResponse) })])
        #expect(!search.foundNothing)
        #expect(search.failureLine == "Couldn't reach YouTube.")
    }

    @Test("nothing found is said only when every place answered")
    func nothing() async {
        let search = FoundSearch()
        await run(search, services: [(.web, { [] }), (.youTube, { [] })])
        #expect(search.foundNothing)
    }

    @Test("offline is offline")
    func offline() async {
        let search = FoundSearch()
        await run(search, services: [(.web, { throw URLError(.notConnectedToInternet) })])
        #expect(search.isOffline)
        #expect(!search.foundNothing)
        #expect(search.failureLine == nil)
    }
}

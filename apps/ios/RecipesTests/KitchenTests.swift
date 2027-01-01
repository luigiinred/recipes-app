import Foundation
import RecipeKit
import Testing
@testable import Recipes

@Suite("Kitchen", .serialized)
@MainActor
struct KitchenTests {
    private let tabs = TabItem.allCases
    private let oldDefault = "page.feeds,page.plan,page.groceries,page.recipes,page.drinks,today,upNext,recent,favorites,tags,discover,feeds,drinks,recipes"

    private func shown(_ order: String, hidden: String = "", tabs: [TabItem]? = nil) -> [HomeSection] {
        let off = HomeSection.hidden(hidden, order: order, tabs: tabs ?? self.tabs)
        return HomeSection.order(order, tabs: tabs ?? self.tabs).filter { !off.contains($0) }
    }

    @Test("a new Kitchen starts with the next meal and the week")
    func newSetup() {
        #expect(Array(shown("").prefix(4)) == [.today, .week, .groceriesPage, .discoverPage])
        #expect(HomeSection.hidden("", order: "") == [.planPage, .recipesPage, .discover])
    }

    @Test("Today under the page tiles was the old default, so it moves to the top")
    func oldDefaultOrder() {
        #expect(Array(HomeSection.order(oldDefault, tabs: tabs).prefix(4)) == [.today, .week, .discoverPage, .planPage])
        #expect(!shown(oldDefault).contains(.planPage))
    }

    @Test("a Today someone moved stays where it was put, with the week after it")
    func movedToday() {
        let order = HomeSection.order("page.groceries,favorites,today,tags", tabs: tabs)
        let today = order.firstIndex(of: .today)
        #expect(today == order.firstIndex(of: .favorites).map { $0 + 1 })
        #expect(today.map { order[$0 + 1] } == .week)
    }

    @Test("hidden sections stay hidden, and the week is off only when both Today and Plan were")
    func hiddenStaysHidden() {
        #expect(HomeSection.hidden("today,tags", order: oldDefault, tabs: tabs).isSuperset(of: [.today, .tags, .planPage]))
        #expect(!HomeSection.hidden("today", order: oldDefault, tabs: tabs).contains(.week))
        #expect(HomeSection.hidden("today,page.plan", order: oldDefault, tabs: tabs).contains(.week))
    }

    @Test("everything else keeps its order")
    func keepsOrder() {
        let old = "page.recipes,page.groceries,today,tags,recipes,feeds,upNext,favorites"
        let order = HomeSection.order(old, tabs: tabs).filter { old.contains($0.rawValue) && $0 != .today && $0 != .discover }
        #expect(order.map(\.rawValue) == ["page.recipes", "page.groceries", "tags", "recipes", "feeds", "upNext", "favorites"])
    }

    @Test("the first edit saves the upgraded setup, and reading it again changes nothing")
    func upgradeOnce() {
        let before = shown(oldDefault, hidden: "tags")
        let (order, hidden) = HomeSection.showing(.favorites, false, order: oldDefault, hidden: "tags")
        #expect(shown(order, hidden: hidden) == before.filter { $0 != .favorites })
    }

    @Test("moving a listed row leaves rows that aren't listed by their neighbors")
    func movingRows() {
        let listed = HomeSection.allCases.filter { !$0.isPage && !$0.needsDrinks }
        let (order, _) = HomeSection.moving(listed, from: [0], to: 2, order: "", hidden: "")
        let moved = HomeSection.order(order, tabs: tabs)
        #expect(moved.filter(listed.contains) == [.week, .today] + listed.dropFirst(2))
        #expect(Set(moved) == Set(HomeSection.allCases))
    }

    @Test("with room, two short lists share a row")
    func pairs() {
        let blocks = HomeSection.blocks([.upNext, .recent, .favorites, .tags], pairs: true)
        #expect(blocks.map(\.id) == ["upNext+recent", "favorites", "tags"])
    }

    @Test("every planning change undoes to exactly what was there")
    func undo() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "kitchen-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = Library(root: folder)
        let model = RecipeLibrary(opening: store, cache: LocalLibraryCache(directory: folder.appending(path: "cache")))
        await model.reload()
        let queued = Date(timeIntervalSince1970: 1_700_000_000)
        var soup = Recipe(title: "Soup", steps: ["Cook."]), salad = Recipe(title: "Salad", steps: ["Mix."])
        (soup.wantToCook, soup.queuedAt) = (true, queued)
        (salad.wantToCook, salad.queuedAt) = (true, queued.addingTimeInterval(60))
        await model.save(soup)
        await model.save(salad)
        let day = Date()
        await model.plan(Recipe(title: "Typed"), on: day, meal: .dinner)
        let entry = try #require(model.mealPlan.first)
        func state() -> ([String], [UUID], [Date?], [Int]) {
            (model.mealPlan.map { "\($0.id) \($0.day) \($0.meal) \($0.position ?? -1)" }.sorted(), model.upNext.map(\.id), model.recipes.sorted { $0.title < $1.title }.map(\.queuedAt), model.recipes.map(\.timeline.count))
        }
        let before = state()
        let changes: [() async -> Void] = [
            { await model.plan(soup, on: day, meal: .dinner) },
            { await model.plan(soup, on: day, meal: .dinner, before: entry); await model.remove(entry) },
            { await model.place(entry, on: "2030-01-01", before: nil) },
            { await model.unplan(entry) },
            { await model.logMade(salad) },
        ]
        for change in changes {
            let undo = await model.undoable(change)
            await undo()
            #expect(state() == before)
        }
        await model.reload()
        #expect(state() == before)
    }

    @Test("cooking survives a restart at the right step, and ends when finished")
    func cookingSurvives() throws {
        let defaults = try #require(UserDefaults(suiteName: "cook-\(UUID().uuidString)"))
        let recipe = Recipe(title: "Soup", steps: ["One", "Two", "Three"])
        let session = CookSession(restoringFrom: defaults)
        #expect(session.cooking(timers: []) == nil)
        session.start(recipe)
        session.stepIndex[recipe.id] = 2
        let back = CookSession(restoringFrom: defaults)
        #expect(back.cooking(timers: [])?.recipeID == recipe.id)
        #expect(back.cooking(timers: [])?.step == 2)
        let saved = try #require(back.finish())
        #expect(CookSession(restoringFrom: defaults).cooking(timers: []) == nil)
        back.restore(saved)
        #expect(CookSession(restoringFrom: defaults).cooking(timers: [])?.step == 2)
    }
}

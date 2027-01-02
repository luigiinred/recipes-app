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

    @Test("a new Kitchen starts with the next meal, every page, and the week")
    func newSetup() {
        #expect(Array(shown("").prefix(7)) == [.today, .groceriesPage, .discoverPage, .planPage, .recipesPage, .drinksPage, .week])
        #expect(HomeSection.hidden("", order: "", recentStartsOff: false) == [.discover])
        #expect(HomeSection.hidden("", order: "", tabs: [.home, .feeds, .plan, .groceries], recentStartsOff: false) == [.discover])
    }

    @Test("Today under the pages was the old default, so it moves over them and the week follows")
    func oldDefaultOrder() {
        #expect(Array(HomeSection.order(oldDefault, tabs: tabs).prefix(7)) == [.today, .discoverPage, .planPage, .groceriesPage, .recipesPage, .drinksPage, .week])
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
        #expect(HomeSection.hidden("today,tags", order: oldDefault, tabs: tabs) == [.today, .tags])
        #expect(HomeSection.hidden("page.plan,page.recipes", order: oldDefault, tabs: tabs) == [.planPage])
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

    @Test("Recently Viewed starts off for new people without turning off Where You Left Off")
    func recentStartsOff() {
        #expect(HomeSection.hidden("", order: "", tabs: tabs, recentStartsOff: true).contains(.recent))
        #expect(!HomeSection.hidden("", order: "", tabs: tabs, recentStartsOff: false).contains(.recent))
        #expect(HomeSection.highlightsOff(nil, hidden: "").isEmpty)
        #expect(HomeSection.keptHighlights(nil, hidden: "") == "")
    }

    @Test("sections someone hid start off on top, and bringing back Highlights brings back the rest")
    func hiddenSectionsOnTop() {
        #expect(HomeSection.highlightsOff(nil, hidden: "upNext,tags") == [.upNext])
        #expect(HomeSection.highlightsOff(nil, hidden: "today") == Set(Highlights.Kind.allCases))
        #expect(HomeSection.keptHighlights(nil, hidden: "today,recent") == "leftOff")
        #expect(HomeSection.keptHighlights("upNext", hidden: "recent") == "upNext")
    }

    @Test("a dish can go on any empty dinner in the next seven days, and not on one that's past")
    func openDays() throws {
        let noon = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 4, hour: 12)))
        let taken = MealPlanEntry(title: "Pizza", day: "2026-11-06", meal: .dinner)
        func days(_ now: Date) -> [String] {
            KitchenPlanner.openDays(for: .dinner, plan: [taken], mealtimes: Mealtimes(), now: now).map { DayKey.string(from: $0) }
        }
        #expect(days(noon) == ["2026-11-04", "2026-11-05", "2026-11-07", "2026-11-08", "2026-11-09", "2026-11-10"])
        #expect(days(noon.addingTimeInterval(9 * 3600)).first == "2026-11-05")
    }

    @Test("a day past the coming week is named with its date")
    func namesDays() throws {
        let noon = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 4, hour: 12)))
        func name(_ offset: Int) -> String { KitchenPlanner.name(of: Calendar.current.date(byAdding: .day, value: offset, to: noon)!, now: noon) }
        #expect(name(0) == "Wednesday")
        #expect(name(6) == "Tuesday")
        #expect(name(7).contains("11"))
    }

    @Test("the page links and the week end above the floating buttons where the words leave room", arguments: [844.0, 874, 956])
    func clearsTheButtons(screen: Double) {
        let buttons = CGFloat(screen) - 74, room = BandRoom(end: 416, buttons: buttons)
        #expect(room.height(words: 220) + 416 <= buttons)
        #expect(room.height(words: 400) == 486)
    }

    @Test("with room, two short lists share a row, but a row that scrolls sideways never does")
    func pairs() {
        #expect(HomeSection.blocks([.recent, .upNext, .favorites, .tags], pairs: true).map(\.id) == ["recent", "upNext+favorites", "tags"])
        #expect(HomeSection.blocks([.upNext, .recent, .favorites], pairs: true).map(\.id) == ["upNext", "recent", "favorites"])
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

    @Test("a look at the first step isn't cooking, unless a timer was started")
    func aLookIsNotCooking() {
        let session = CookSession(), recipe = Recipe(title: "Soup", steps: ["One", "Two"])
        session.start(recipe)
        #expect(session.cooking(timers: []) != nil)
        session.isPresented = false
        #expect(session.cooking(timers: []) == nil)
        let timer = CookTimer(label: "Soup", recipeID: recipe.id, duration: 600, endsAt: Date(timeIntervalSinceNow: 600))
        #expect(session.cooking(timers: [timer]) != nil)
        session.isPresented = true
        session.stepIndex[recipe.id] = 1
        session.isPresented = false
        #expect(session.cooking(timers: [])?.step == 1)
    }
}

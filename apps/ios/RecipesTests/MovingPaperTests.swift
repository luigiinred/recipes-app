import RecipeKit
import SwiftUI
import Testing
@testable import Recipes

@Suite("Waiting")
struct WaitClockTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    @Test("a short wait never shows")
    func short() {
        var clock = WaitClock()
        #expect(clock.begin() == 0.4)
        #expect(clock.remaining(at: start) == nil)
    }

    @Test("one that shows is seen for its minimum, ending and all")
    func minimum() {
        var clock = WaitClock()
        _ = clock.begin()
        clock.show(at: start)
        #expect(clock.remaining(at: start + 0.1, ending: 0.4).map { abs($0 - 0.4) < 0.001 } == true)
        #expect(clock.remaining(at: start + 5, ending: 0.4) == 0)
    }

    @Test("starting again while it ends carries on")
    func again() {
        var clock = WaitClock()
        _ = clock.begin()
        clock.show(at: start)
        clock.end(at: start + 1)
        #expect(clock.begin() == nil)
        #expect(clock.ended == nil && clock.shown == start)
    }

    @Test("still frames are skipped, and the first of them is drawn")
    func frames() {
        let schedule = MovingFrames(start: start, rate: 10) { (0.25..<0.75).contains($0) }
        let times = schedule.entries(from: start, mode: .normal).prefix(6).map { ($0.timeIntervalSince(start) * 10).rounded() }
        #expect(times == [0, 1, 2, 3, 8, 9])
    }

    @Test("nothing more is drawn once it's still for good")
    func stops() {
        let schedule = MovingFrames(start: start, rate: 10) { $0 > 0.45 }
        #expect(Array(schedule.entries(from: start, mode: .normal)).count == 6)
    }
}

@Suite("Moving paper")
@MainActor
struct MovingPaperTests {
    @Test("what a post's reading found stays while the pot closes")
    func progressStays() async throws {
        let entry = FeedEntry(title: "Soup", link: URL(string: "https://example.com/soup")!)
        let loader = FeedLoader(seed: [:]) { _ in ImportResult(recipe: Recipe(title: "Soup")) }
        let model = loader.progress(for: entry)
        _ = try await loader.recipe(for: entry)
        #expect(loader.progress(for: entry) === model)
    }

    @Test("the fruit pulled over a dish isn't its color")
    func pulledFruit() {
        #expect(DishLook(food: .cookie, scheme: .light).pulledFruit == .watermelon)
        #expect(DishLook(food: .soup, scheme: .light).pulledFruit == .orange)
    }

    @Test("the carrot is cut by twelfths of what's done")
    func carrot() {
        #expect(CarrotMotion.cuts([], done: 0, of: 640, at: 1).isEmpty)
        #expect(CarrotMotion.cuts([], done: 53, of: 640, at: 1).isEmpty)
        #expect(CarrotMotion.cuts([], done: 54, of: 640, at: 1).count == 1)
        #expect(CarrotMotion.cuts([], done: 640, of: 640, at: 1).count == 12)
        #expect(CarrotMotion.cuts([1], done: 5, of: 0, at: 2) == [1])
    }

    @Test("slices fall one at a time, and never come back")
    func pace() {
        let cuts = CarrotMotion.cuts([], done: 3, of: 12, at: 1)
        #expect(zip(cuts, cuts.dropFirst()).allSatisfy { $1 - $0 > 0.159 })
        #expect(CarrotMotion.cuts(cuts, done: 1, of: 12, at: 2) == cuts)
    }

    @Test("the sliced fruit ends each turn where the next begins")
    func seam() {
        for turn in 1...4 {
            let pose = SliceMotion.pose(at: Double(turn) * SliceMotion.length)
            #expect(pose.fruit == turn && pose.isWhole && pose.slit == 0)
        }
        #expect(SliceMotion.pose(at: 1.99).halves.allSatisfy { $0.flip == 2 && $0.x == 0 })
    }

    @Test("letting go of a pull carries on from where the cut was")
    func pull() {
        let pulled = SliceMotion.pose(pulled: 1), loop = SliceMotion.pose(at: SliceMotion.pulled)
        #expect(zip(pulled.halves, loop.halves).allSatisfy { abs($0.x - $1.x) < 8 && $0.flip == 0 && $1.flip == 0 })
        #expect(SliceMotion.pose(pulled: 0).isWhole)
    }

    @Test("a pot holds only food that was found")
    func found() {
        let model = ImportProgressModel()
        model.apply(.plan(["Fetching the page", SlowImportStep.titles.sorted()[0]]))
        model.apply(.began(1))
        #expect(model.isWriting && model.foundText == nil)
        model.apply(.found("crushed tomatoes"))
        model.apply(.found("a thing nobody draws"))
        #expect(model.found == [.tomato] && model.foundText == "2 ingredients so far")
        model.apply(.finished(1))
        #expect(!model.isWriting && model.foundText == nil)
        model.reset()
        #expect(model.found.isEmpty && model.foundCount == 0)
    }
}

@Suite("Moving paper, held still", .serialized)
@MainActor
struct MovingPaperSnapshotTests {
    private func frames(_ times: [Double], size: CGFloat, @ViewBuilder _ scene: @escaping () -> some View) -> some View {
        HStack(spacing: 8) { ForEach(times, id: \.self) { scene().environment(\.stillTime, $0) } }.frame(height: size)
    }

    private var sheet: some View {
        VStack(spacing: 20) {
            ForEach([24, 36, 48], id: \.self) { size in
                frames([0, 0.36, 0.56, 0.8, 1.3, 1.8], size: size) { SliceScene(size: size, since: .distantPast) }
            }
            frames([0.2, 1, 1.9], size: 150) { PotScene(size: 110, since: .distantPast) }
            frames([1], size: 200) { PotScene(size: 180, since: .distantPast, found: [.tomato, .salmon, .broccoli, .mushroom]) }
            frames([1], size: 160) { HStack { CarrotScene(size: 150, since: .distantPast, done: 1, total: 12); CarrotScene(size: 150, since: .distantPast, done: 7, total: 12) } }
        }
        .padding(16)
    }

    @Test("every scene through its motion")
    func scenes() {
        assertPageSnapshots(of: sheet, inNavigationStack: false, macSize: CGSize(width: 480, height: 860))
    }

    @Test("import loading, part way through")
    func importLoading() {
        let model = ImportProgressModel()
        model.apply(.plan(["Fetching the page", "Reading the recipe", "Downloading photos"]))
        model.apply(.finished(0)); model.apply(.began(1))
        let page = ImportLoadingView(title: "Importing recipe…", subtitle: "allrecipes.com", model: model, cancel: {})
        assertPageSnapshots(of: page.paperBackground(), inNavigationStack: false, macSize: SnapshotEnvironment.macSheetSize)
    }

    @Test("a long first read from iCloud, part way through")
    func firstRead() {
        let library = RecipeLibrary(recipes: [], isLoaded: false, firstRead: LoadProgress(done: 412, total: 640))
        assertPageSnapshots(of: KitchenStart(pages: [.groceriesPage, .discoverPage, .planPage, .recipesPage], margin: 20, refresh: {}).environmentObject(library), coverage: .adaptive)
    }

    @Test("empty states")
    func emptyStates() {
        let page = VStack {
            EmptyStateView(symbol: "book.closed", title: "No recipes yet", message: "Tap + to add one, or share one from Safari.")
            EmptyStateView(symbol: "cart", title: "Nothing to buy", message: "Add ingredients from any recipe.")
        }
        assertPageSnapshots(of: page.paperBackground(), inNavigationStack: false, macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }
}

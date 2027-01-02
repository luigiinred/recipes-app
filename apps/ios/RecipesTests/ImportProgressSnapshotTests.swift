import RecipeKit
import SwiftUI
import Testing
@testable import Recipes

@Suite("Import moment, held still", .serialized)
@MainActor
struct ImportProgressSnapshotTests {
    private func progress(_ steps: [String], done: Int) -> ImportProgressModel {
        let model = ImportProgressModel()
        model.apply(.plan(steps))
        for index in 0..<done { model.apply(.finished(index)) }
        model.apply(.began(done))
        return model
    }

    private func page(_ entry: FeedEntry, _ progress: ImportProgressModel, source: ImportSource, opened: TimeInterval) -> some View {
        let play = ImportPlay(progress, source: source, at: Date(timeIntervalSinceNow: -opened))
        if progress.isWriting { play.writes(at: Date(timeIntervalSinceNow: -1)) }
        let endless = FeedLoader(seed: [:]) { _ in
            try await Task.sleep(for: .seconds(600))
            throw CancellationError()
        }
        return FoundRecipePage(found: FoundRecipe(entry: entry, feed: SampleData.feeds[0]), play: play).environmentObject(endless)
    }

    @Test("a page under its clutter")
    func paper() {
        let model = progress(["Fetching the page", "Reading the recipe", "Downloading photos"], done: 1)
        assertPageSnapshots(of: page(SampleData.feedEntries[1], model, source: .page, opened: 1))
    }

    @Test("a video's captions, with what's been cut out of them")
    func tape() {
        let model = progress(["Finding the video and captions", "Reading the recipe", "Writing it up with the on-device model", "Downloading the photo"], done: 2)
        model.apply(.source(["so today it's shakshuka, all in one pan", "start with two tablespoons of olive oil", "then one onion, sliced nice and thin", "and a red pepper same thing", "let that go for about ten minutes", "now three cloves of garlic and a teaspoon of cumin"]))
        for line in ["2 tbsp olive oil", "1 onion, sliced", "1 red pepper"] { model.apply(.found(line)) }
        assertPageSnapshots(of: page(SampleData.feedEntries[1], model, source: .video, opened: 5))
    }

    @Test("a sheet reading a link")
    func sheet() {
        let model = progress(["Fetching the page", "Reading the recipe", "Downloading photos"], done: 1)
        let page = ImportLoadingView(title: "Reading recipe…", subtitle: "example.com", play: ImportPlay(model, source: .page, at: Date(timeIntervalSinceNow: -1)), cancel: {})
        assertPageSnapshots(of: page.paperBackground(), inNavigationStack: false, macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }
}

@Suite("Import moment")
@MainActor
struct ImportMomentTests {
    private let opened = Date(timeIntervalSinceReferenceDate: 0)
    private func at(_ seconds: TimeInterval) -> Date { opened + seconds }

    @Test("a fast import waits for the beat, and a slow one doesn't wait at all", arguments: [0, 0.3, 1, 1.59, 1.61, 7, 20])
    func cut(read: TimeInterval) {
        var moment = ImportMoment(opened: opened)
        moment.read = at(read)
        let shown = max(read, 1.6)
        #expect(moment.shown == at(shown))
        #expect(moment.phase(at: at(shown - 0.001)) == .paper)
        #expect(moment.phase(at: at(shown)) == .recipe)
        #expect(moment.phase(at: at(shown + ImportMoment.leaving)) == .settled)
    }

    @Test("an answer before the paper lands shows none")
    func earlyFailure() {
        var moment = ImportMoment(opened: opened)
        moment.ended = at(0.1)
        #expect(moment.phase(at: at(0.05)) == .opening && moment.phase(at: at(0.1)) == .nothing)
        #expect(moment.gone == at(0.1))
    }

    @Test("paper that landed for nothing stays long enough to be seen", arguments: [(0.5, 1.2), (3, 3)])
    func failure(ended: TimeInterval, gone: TimeInterval) {
        var moment = ImportMoment(opened: opened)
        moment.ended = at(ended)
        #expect(moment.gone == at(gone))
        #expect(moment.phase(at: at(gone - 0.01)) == .paper && moment.phase(at: at(gone)) == .nothing)
    }

    @Test("the tape runs from the model's start until the recipe is read")
    func tape() {
        var moment = ImportMoment(opened: opened)
        moment.writing = at(1)
        #expect(moment.phase(at: at(1.5)) == .paper && moment.phase(at: at(1.6)) == .tape && moment.phase(at: at(30)) == .tape)
        moment.read = at(9)
        #expect(moment.phase(at: at(8.9)) == .tape && moment.phase(at: at(9)) == .recipe)
    }

    @Test("each change is known ahead, and then there are none")
    func changes() {
        var moment = ImportMoment(opened: opened)
        #expect(moment.change(after: opened) == at(0.35) && moment.change(after: at(0.35)) == nil)
        moment.read = at(1)
        #expect(moment.change(after: at(1)) == at(1.6) && moment.change(after: at(1.6)) == at(1.6 + ImportMoment.leaving))
        #expect(moment.change(after: at(5)) == nil)
    }

    @Test("a play passes through its phases on its own")
    func play() async throws {
        let model = ImportProgressModel(), play = ImportPlay(model, source: .page, at: Date(timeIntervalSinceNow: -1.5))
        play.reads()
        play.ends()
        try await play.uncovers()
        #expect(play.phase == .recipe && !play.hasTape)
        try await Task.sleep(for: .seconds(0.7))
        #expect(play.phase == .settled)
    }

    @Test("what's known fills in as it's read")
    func model() {
        let model = ImportProgressModel()
        model.apply(.plan(["Fetching the page", SlowImportStep.titles.sorted()[0]]))
        #expect(model.writingText == nil && model.fraction == 0)
        model.apply(.skipped(0)); model.apply(.began(1))
        #expect(model.isWriting && model.writingText == "Reading every word" && model.fraction == 0.75)
        model.apply(.found("2 tbsp olive oil"))
        #expect(model.writingText == "1 ingredient so far")
        model.apply(.wrote("Fry the onion."))
        #expect(model.writingText == "Writing step 2")
        model.apply(.finished(1))
        #expect(!model.isWriting && model.writingText == nil && model.doneCount == 2)
    }
}

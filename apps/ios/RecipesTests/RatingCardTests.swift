import RecipeKit
import SwiftUI
import Testing
@testable import Recipes

@Suite("Rating card", .serialized)
@MainActor
struct RatingCardTests {
    private final class Clock { var now = Date(timeIntervalSince1970: 1_800_000_000) }

    private let clock = Clock()
    private let defaults: UserDefaults = {
        let name = "RatingCardTests"
        UserDefaults.standard.removePersistentDomain(forName: name)
        return UserDefaults(suiteName: name)!
    }()

    private func store() -> RatingStore { RatingStore(defaults: defaults) { [clock] in clock.now } }
    private func wait(_ days: Int) { clock.now = Calendar.current.date(byAdding: .day, value: days, to: clock.now)! }

    private func opened(_ store: RatingStore, saved: Int = 1, isBusy: Bool = false) -> RatingStore.Card? {
        store.kitchenOpened(savedRecipes: saved, isBusy: isBusy)
        return store.card
    }

    @Test("someone updating waits a day, and someone who answered the old banner waits 180", arguments: [
        (false, false, 3), (true, false, 1), (false, true, 180), (true, true, 180),
    ])
    func updating(onboarded: Bool, answered: Bool, days: Int) {
        defaults.set(onboarded, forKey: AppSettings.Key.onboardingCompleted)
        defaults.set(answered, forKey: AppSettings.Key.reviewPromptDismissed)
        _ = store()
        defaults.set(true, forKey: AppSettings.Key.onboardingCompleted)
        wait(days - 1)
        #expect(opened(store()) == nil)
        wait(1)
        #expect(opened(store()) == .ask)
        #expect(defaults.bool(forKey: AppSettings.Key.reviewPromptDismissed) == answered, "older versions still read it")
    }

    @Test("rating thanks them once, then the card is gone for good")
    func rating() {
        let ratings = store()
        wait(3)
        #expect(opened(ratings) == .ask)
        #expect(ratings.rate(isTestFlight: false) == .dialog)
        #expect(ratings.card == .rated(.dialog))
        ratings.close()
        #expect(ratings.card == nil)
        #expect(ratings.ask.cardClosed.isEmpty)
        wait(400)
        #expect(opened(store()) == nil)
    }

    @Test("on TestFlight, rating opens the App Store")
    func testFlight() {
        let ratings = store()
        #expect(ratings.rate(isTestFlight: true) == .writeReview)
        #expect(ratings.ask.requests.isEmpty)
    }

    @Test("sharing and closing both bring it back once, 180 days on", arguments: [true, false])
    func closing(shares: Bool) {
        var ratings = store()
        wait(3)
        #expect(opened(ratings) == .ask)
        if shares { ratings.shared() } else { ratings.close() }
        #expect(ratings.card == (shares ? .shared : nil))
        #expect(opened(ratings) == nil)
        wait(180)
        ratings = store()
        #expect(opened(ratings) == .ask)
        ratings.close()
        wait(1000)
        #expect(opened(store()) == nil)
    }

    @Test("cooking sends it away without counting as closed")
    func steppingAside() {
        let ratings = store()
        wait(3)
        #expect(opened(ratings, isBusy: true) == nil)
        #expect(opened(ratings, saved: 0) == nil)
        #expect(opened(ratings) == .ask)
        ratings.seen()
        ratings.stepAside()
        #expect(ratings.card == nil)
        #expect(ratings.ask.cardClosed.isEmpty)
        #expect(opened(ratings) == .ask)
        ratings.had(.failedImport)
        #expect(ratings.card == nil)
        wait(1)
        #expect(opened(ratings) == .ask)
    }

    @Test("Made It asks once, never after an undo, a past date, or the card")
    func madeIt() {
        let ratings = store()
        ratings.madeIt()
        #expect(ratings.pendingMadeIt == nil, "too soon after first use")
        wait(3)
        ratings.madeIt()
        ratings.undoMadeIt()
        #expect(!ratings.takeRequest())
        ratings.madeIt(on: clock.now.addingTimeInterval(-3 * 86_400))
        #expect(ratings.pendingMadeIt == nil)
        ratings.madeIt(on: clock.now.addingTimeInterval(-86_400))
        #expect(ratings.takeRequest())
        #expect(!ratings.takeRequest())
        #expect(opened(ratings) == nil, "the card waits its turn")
        wait(30)
        #expect(opened(ratings) == .ask)
        ratings.madeIt()
        #expect(ratings.pendingMadeIt == nil)
    }

    @Test("a review left from Settings counts as rating")
    func settings() {
        let ratings = store()
        wait(3)
        #expect(opened(ratings) == .ask)
        ratings.leftReview()
        #expect(ratings.card == nil)
        #expect(opened(ratings) == nil)
    }

    @Test("words on the card and its buttons read under any dish, on every page", arguments: [Shade.white, .sepia, .gray, .darkSepia, .black])
    func contrast(shade: Shade) {
        let resolved = shade.page.resolve(in: EnvironmentValues())
        let page = RecipeColor.Tone(red: Double(resolved.red), green: Double(resolved.green), blue: Double(resolved.blue))
        let words: RecipeColor.Tone = shade.scheme == .dark ? .white : .black
        for hue in stride(from: 0.0, to: 360, by: 5) {
            for chroma in [0.02, 0.1, 0.25] {
                let wash = RatingWash(RecipeColor(hue: hue, chroma: chroma), scheme: shade.scheme)
                let card = page.mixed(with: wash.tone, by: wash.card)
                #expect(card.contrast(with: card.mixed(with: words, by: 0.7)) >= 4.5)
                #expect(card.mixed(with: wash.tone, by: wash.quietButton).contrast(with: words) >= 4.5)
                #expect(wash.button.contrast(with: .white) >= 4.5)
            }
        }
    }
}

@Suite("Rating card pictures", .serialized)
@MainActor
struct RatingCardSnapshotTests {
    private static let dishes: [RecipeColor?] = [RecipeColor(hue: 50, chroma: 0.15), RecipeColor(hue: 135, chroma: 0.12), RecipeColor(hue: 28, chroma: 0.15).onDarkPhoto(true), nil]

    private func store(_ card: RatingStore.Card) -> RatingStore {
        let defaults = UserDefaults(suiteName: "RatingCardSnapshotTests")!
        let ratings = RatingStore(defaults: defaults)
        ratings.showNow()
        switch card {
        case .ask: break
        case .rated(let destination): _ = ratings.rate(isTestFlight: destination == .writeReview)
        case .shared: ratings.shared()
        }
        return ratings
    }

    private func cards(_ card: RatingStore.Card, _ dishes: [RecipeColor?] = dishes, isRow: Bool = false) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach(dishes.indices, id: \.self) { RatingCard(card: card, color: dishes[$0], isRow: isRow) }
            }
            .padding(20)
        }
        .themedCanvas()
        .environment(store(card))
    }

    @Test("the card under an orange, a green and a dark red dish, and with none")
    func ask() { assertPageSnapshots(of: cards(.ask)) }

    @Test("with room, everything is on one line")
    func row() {
        #if os(iOS)
        assertPageSnapshots(of: cards(.ask, isRow: true), coverage: .iPad)
        #else
        assertPageSnapshots(of: cards(.ask, isRow: true))
        #endif
    }

    @Test("thanks after rating and after sharing")
    func thanks() {
        assertPageSnapshots(of: cards(.rated(.dialog), [Self.dishes[0], nil]), named: "rated")
        assertPageSnapshots(of: cards(.shared, [Self.dishes[1], nil]), named: "shared")
    }

    #if os(iOS)
    @Test("at the largest text size the buttons stack")
    func largestText() { assertPageSnapshots(of: cards(.ask, [Self.dishes[0]]).dynamicTypeSize(.accessibility5)) }

    @Test("in the Kitchen, under tonight's dish")
    func kitchen() {
        assertPageSnapshots(of: RootView(tab: .recipes).environmentObject(TimerCenter(seed: [])).environmentObject(CookSession()).environment(store(.ask)), inNavigationStack: false, coverage: .adaptive)
    }
    #endif
}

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

    /// Someone new, who then finishes the welcome tour.
    private func store() -> RatingStore {
        let ratings = RatingStore(defaults: defaults) { [clock] in clock.now }
        defaults.set(true, forKey: AppSettings.Key.onboardingCompleted)
        return ratings
    }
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
        #expect(ratings.card == (RatingStore.canTellIfOpened ? .rated : .offersStore(after: .dialog)))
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
    }

    #if os(iOS)
    @Test("after Rate, the App Store is only offered when nothing opened", arguments: [false, true])
    func nothingOpened(isTestFlight: Bool) {
        let ratings = store()
        let destination = ratings.rate(isTestFlight: isTestFlight)
        #expect(ratings.card == .rated)
        ratings.watchEnded()
        #expect(ratings.card == .offersStore(after: destination))
        ratings.saw(.leftApp)
        #expect(ratings.card == .offersStore(after: destination), "going elsewhere later isn't the dialog")
        ratings.openStore()
        #expect(ratings.card == .rated)
        ratings.saw(.leftApp)
        ratings.watchEnded()
        #expect(ratings.card == .rated)
    }

    @Test("a dialog over the app, or leaving it, keeps the plain thanks", arguments: [RatingStore.Sign.newWindow, .leftApp], [false, true])
    func opened(sign: RatingStore.Sign, isTestFlight: Bool) {
        let ratings = store()
        _ = ratings.rate(isTestFlight: isTestFlight)
        ratings.saw(sign)
        ratings.watchEnded()
        #expect(ratings.card == .rated)
    }

    @Test("a slow dialog takes the offer back")
    func openedLate() {
        let ratings = store()
        _ = ratings.rate(isTestFlight: false)
        ratings.watchEnded()
        ratings.saw(.newWindow)
        #expect(ratings.card == .rated)
        ratings.watchEnded()
        #expect(ratings.card == .rated)
    }
    #endif

    @Test("closing the card while it watches ends it, and signs before Rate mean nothing")
    func closedWhileWatching() {
        let ratings = store()
        wait(3)
        #expect(opened(ratings) == .ask)
        ratings.saw(.newWindow)
        ratings.saw(.leftApp)
        ratings.watchEnded()
        #expect(ratings.card == .ask)
        _ = ratings.rate(isTestFlight: false)
        ratings.close()
        ratings.watchEnded()
        ratings.saw(.newWindow)
        #expect(ratings.card == nil)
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
        ratings.seen(true)
        ratings.stepAside()
        #expect(ratings.card == nil)
        #expect(ratings.ask.cardClosed.isEmpty)
        #expect(opened(ratings) == .ask)
        ratings.importFailed()
        #expect(ratings.card == nil)
        wait(1)
        #expect(opened(ratings) == .ask)
    }

    @Test("never behind the welcome tour, however long it takes")
    func welcomeTour() {
        let ratings = RatingStore(defaults: defaults) { [clock] in clock.now }
        wait(10)
        #expect(opened(ratings) == nil)
        defaults.set(true, forKey: AppSettings.Key.onboardingCompleted)
        #expect(opened(ratings) == .ask)
    }

    @Test("left open for days, each day in view still counts toward leaving")
    func staysOpen() {
        let ratings = store()
        wait(3)
        for day in 1...5 {
            #expect(opened(ratings) == .ask)
            ratings.seen(true)
            #expect(ratings.ask.cardDays.count == day)
            wait(1)
            if day < 5 {
                #expect(opened(ratings) == .ask)
                #expect(ratings.ask.cardDays.count == day + 1, "nothing on screen changed, so only the Kitchen can count it")
            }
        }
        #expect(opened(ratings) == nil)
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
        #expect(RatingWash(Paper.tomato.recipeColor, scheme: shade.scheme).button.contrast(with: .white) >= 4.5, "with no dish's color")
    }
}

@Suite("Rating card pictures", .serialized)
@MainActor
struct RatingCardSnapshotTests {
    private static let dishes: [RecipeColor?] = [RecipeColor(hue: 50, chroma: 0.15), RecipeColor(hue: 135, chroma: 0.12), RecipeColor(hue: 28, chroma: 0.15).onDarkPhoto(true), nil]

    private func store(_ card: RatingStore.Card) -> RatingStore {
        let defaults = UserDefaults(suiteName: "RatingCardSnapshotTests")!
        defaults.set(true, forKey: AppSettings.Key.onboardingCompleted)
        let ratings = RatingStore(defaults: defaults)
        ratings.showNow()
        switch card {
        case .ask: break
        case .rated, .offersStore: _ = ratings.rate(isTestFlight: false)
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
        assertPageSnapshots(of: cards(.rated, [Self.dishes[0], nil]), named: "rated")
        assertPageSnapshots(of: cards(.offersStore(after: .dialog), [Self.dishes[0], nil]), named: "nothingOpened")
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

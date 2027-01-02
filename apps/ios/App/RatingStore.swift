import Foundation
import RecipeKit

/// Keeps this device's `RatingAsk`, and what the Kitchen's card is showing now.
@MainActor
@Observable
final class RatingStore {
    static let shared = RatingStore()

    enum Destination { case dialog, writeReview }

    enum Card: Equatable {
        case ask
        case rated
        /// Nothing seemed to open, or nobody can tell, so the way to the App Store stays.
        case offersStore(after: Destination)
        case shared
    }

    private(set) var card: Card? { didSet { if card == nil { isInView = false } } }
    @ObservationIgnored private(set) var ask: RatingAsk { didSet { save() } }
    @ObservationIgnored private var isInView = false
    @ObservationIgnored private var destination: Destination?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.now = now
        if let saved = defaults.data(forKey: AppSettings.Key.ratingAsk), var ask = try? JSONDecoder().decode(RatingAsk.self, from: saved) {
            ask.repair(now: now())
            self.ask = ask
        } else {
            ask = RatingAsk(startingAt: now(), wasHere: defaults.bool(forKey: AppSettings.Key.onboardingCompleted),
                            answeredBanner: defaults.bool(forKey: AppSettings.Key.reviewPromptDismissed))
        }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(ask) { defaults.set(data, forKey: AppSettings.Key.ratingAsk) }
    }

    /// Called when the Kitchen opens, and only then, so the card never arrives under someone's thumb.
    /// The Kitchen is also open behind the welcome tour.
    func kitchenOpened(savedRecipes: Int, isBusy: Bool) {
        let isBusy = isBusy || !defaults.bool(forKey: AppSettings.Key.onboardingCompleted)
        card = RatingCard.isOffered && ask.showsCard(savedRecipes: savedRecipes, isBusy: isBusy, now: now()) ? .ask : nil
        // A card still in view from an earlier day says nothing new about being seen.
        if isInView { seen(true) }
    }

    func seen(_ isInView: Bool) {
        self.isInView = isInView && card != nil
        if isInView, card == .ask { ask.seen(now: now()) }
    }

    /// Makes way for cooking or trouble, without counting as closed.
    func stepAside() { card = nil }

    func close() {
        if card == .ask { ask.close(now: now()) }
        card = nil
    }

    func shared() {
        ask.close(now: now())
        card = .shared
    }

    func rate(isTestFlight: Bool) -> Destination {
        send(to: isTestFlight ? .writeReview : .dialog)
    }

    /// From the card's second try.
    func openStore() { send(to: .writeReview) }

    @discardableResult
    private func send(to destination: Destination) -> Destination {
        ask.rate(now: now())
        self.destination = destination
        card = Self.canTellIfOpened ? .rated : .offersStore(after: destination)
        return destination
    }

    /// How long Apple's dialog or the App Store has to show a sign of opening.
    static let watchesFor = Duration.seconds(2)

    #if os(iOS)
    static let canTellIfOpened = true
    #else
    static let canTellIfOpened = false
    #endif

    enum Sign { case leftApp, newWindow }

    /// Apple never says whether its dialog appeared. Leaving the app or a new window over it means something did.
    func saw(_ sign: Sign) {
        switch card {
        case .rated: destination = nil
        // The dialog can be slow. Leaving this late is more likely someone going elsewhere.
        case .offersStore(after: .dialog) where sign == .newWindow && Self.canTellIfOpened: card = .rated
        default: break
        }
    }

    func watchEnded() {
        guard card == .rated, let destination else { return }
        self.destination = nil
        card = .offersStore(after: destination)
    }

    /// From Settings, straight to the App Store.
    func leftReview() {
        ask.rate(now: now())
        stepAside()
    }

    func importFailed() {
        ask.hold(now: now())
        stepAside()
    }

    // MARK: Developer Tools

    func showNow() {
        ask = RatingAsk(firstUsed: Calendar.current.date(byAdding: .day, value: -RatingAsk.startsAfter, to: now()) ?? now())
        card = .ask
    }

    func reset() {
        ask = RatingAsk(firstUsed: now())
        card = nil
    }
}

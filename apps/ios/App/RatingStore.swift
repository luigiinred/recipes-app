import Foundation
import RecipeKit

/// Keeps this device's `RatingAsk`, and what the Kitchen's card is showing now.
@MainActor
@Observable
final class RatingStore {
    static let shared = RatingStore()

    enum Card: Equatable {
        case ask
        case rated(RatingAsk.Destination)
        case shared
    }

    /// Someone marked a recipe Made It, and the app is waiting for a quiet moment.
    struct MadeIt: Equatable {
        let id = UUID()
        let at: Date
    }

    private(set) var card: Card?
    private(set) var pendingMadeIt: MadeIt?
    @ObservationIgnored private(set) var ask: RatingAsk { didSet { save() } }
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
        #if os(iOS) && !DEBUG
        if defaults.bool(forKey: AppSettings.Key.ratingIsOpen) { ask.hold(after: .crash, now: now()) }
        defaults.removeObject(forKey: AppSettings.Key.ratingIsOpen)
        #endif
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(ask) { defaults.set(data, forKey: AppSettings.Key.ratingAsk) }
    }

    // MARK: The card

    /// Called when the Kitchen opens, and only then, so the card never arrives under someone's thumb.
    func kitchenOpened(savedRecipes: Int, isBusy: Bool) {
        card = RatingCard.isOffered && ask.showsCard(savedRecipes: savedRecipes, isBusy: isBusy, now: now()) ? .ask : nil
    }

    func seen() { if card == .ask { ask.seen(now: now()) } }

    /// Makes way for cooking or trouble, without counting as closed.
    func stepAside() { if card == .ask { card = nil } }

    func close() {
        if card == .ask { ask.close(now: now()) }
        card = nil
    }

    func shared() {
        ask.close(now: now())
        card = .shared
    }

    func rate(isTestFlight: Bool) -> RatingAsk.Destination {
        let destination = ask.rateOpens(isTestFlight: isTestFlight, now: now())
        ask.rate(opening: destination, now: now())
        card = .rated(destination)
        return destination
    }

    /// From Settings, straight to the App Store.
    func leftReview() {
        ask.rate(opening: .writeReview, now: now())
        pendingMadeIt = nil
        stepAside()
    }

    // MARK: Made It

    func madeIt(on date: Date? = nil, calendar: Calendar = .current) {
        let now = now(), day = date ?? now
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)), day >= yesterday,
              ask.mayRequest(version: Self.version, isBusy: card != nil, now: now) else { return }
        pendingMadeIt = MadeIt(at: now)
    }

    func undoMadeIt() { pendingMadeIt = nil }

    /// Whether to show Apple's dialog now. It's written down first, as the dialog never says if it appeared.
    func takeRequest() -> Bool {
        guard pendingMadeIt != nil else { return false }
        pendingMadeIt = nil
        guard ask.mayRequest(version: Self.version, isBusy: card != nil, now: now()) else { return false }
        ask.requested(version: Self.version, now: now())
        return true
    }

    private static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    // MARK: Trouble

    func had(_ trouble: RatingAsk.Trouble) {
        ask.hold(after: trouble, now: now())
        pendingMadeIt = nil
        stepAside()
    }

    /// Still marked as open at the next launch means the app ended badly. Stopping it from Xcode looks the same, so only release builds look.
    func isOpen(_ isOpen: Bool) {
        #if os(iOS) && !DEBUG
        defaults.set(isOpen, forKey: AppSettings.Key.ratingIsOpen)
        #endif
    }

    // MARK: Developer Tools

    func showNow() {
        ask = RatingAsk(firstUsed: Calendar.current.date(byAdding: .day, value: -RatingAsk.startsAfter, to: now()) ?? now())
        card = .ask
    }

    func reset() {
        ask = RatingAsk(firstUsed: now())
        (card, pendingMadeIt) = (nil, nil)
    }
}

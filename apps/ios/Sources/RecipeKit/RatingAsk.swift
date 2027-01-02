import Foundation

/// When someone may be asked to help: with the Kitchen's card, or with Apple's own rating dialog.
/// Both count in calendar days on this device, and read one record so they never come close together.
public struct RatingAsk: Codable, Equatable, Sendable {
    public enum Destination: Equatable, Sendable { case dialog, writeReview }

    public enum Trouble: Sendable {
        case crash, failedSave, failedImport, failedSync

        var days: Int {
            switch self {
            case .crash, .failedSave: 7
            case .failedImport, .failedSync: 1
            }
        }
    }

    public static let startsAfter = 3
    public static let betweenAsks = 30
    public static let afterClosing = 180
    public static let showings = 2
    public static let daysPerShowing = 5
    /// Apple shows its dialog at most three times a year, and says nothing when it doesn't.
    public static let dialogsPerYear = 3
    /// The last of Apple's three is kept for someone who taps Rate the App.
    public static let automaticPerYear = 2
    private static let year = 365

    public private(set) var firstUsed: Date
    /// The days the card was seen in the showing under way, as `DayKey`s.
    public private(set) var cardDays: [String] = []
    public private(set) var cardClosed: [Date] = []
    public private(set) var rated: Date?
    /// Every time Apple's dialog was asked for.
    public private(set) var requests: [Date] = []
    public private(set) var requestVersion: String?
    public private(set) var holdUntil: Date?

    public init(firstUsed: Date) { self.firstUsed = firstUsed }

    /// Someone who was here before this record waits a day, as an update should show its problems first.
    /// Having answered the old banner counts as closing the card.
    public init(startingAt now: Date, wasHere: Bool, answeredBanner: Bool, calendar: Calendar = .current) {
        firstUsed = wasHere ? calendar.date(byAdding: .day, value: 1 - Self.startsAfter, to: now) ?? now : now
        if answeredBanner { cardClosed = [now] }
    }

    // MARK: Asking

    public func showsCard(savedRecipes: Int, isBusy: Bool, now: Date, calendar: Calendar = .current) -> Bool {
        let closed = closings(now: now, calendar: calendar)
        guard hasStarted(now, calendar), !isBusy, savedRecipes > 0, rated == nil, closed.count < Self.showings else { return false }
        if let last = closed.max(), days(since: last, to: now, calendar) < Self.afterClosing { return false }
        if let last = requests.max(), days(since: last, to: now, calendar) < Self.betweenAsks { return false }
        return true
    }

    public func mayRequest(version: String, isBusy: Bool, now: Date, calendar: Calendar = .current) -> Bool {
        guard hasStarted(now, calendar), !isBusy, requestVersion != version else { return false }
        guard requestsThisYear(now, calendar) < Self.automaticPerYear else { return false }
        if let rated, days(since: rated, to: now, calendar) < Self.year { return false }
        let asks = cardClosed + requests + [cardDays.max().flatMap { DayKey.date(from: $0, calendar: calendar) }].compactMap(\.self)
        return asks.allSatisfy { days(since: $0, to: now, calendar) >= Self.betweenAsks }
    }

    /// The App Store when Apple's dialog is known not to appear.
    public func rateOpens(isTestFlight: Bool, now: Date, calendar: Calendar = .current) -> Destination {
        isTestFlight || requestsThisYear(now, calendar) >= Self.dialogsPerYear ? .writeReview : .dialog
    }

    // MARK: Keeping track

    public mutating func seen(now: Date, calendar: Calendar = .current) {
        let today = DayKey.string(from: now, calendar: calendar)
        guard !cardDays.contains(today) else { return }
        let closed = closings(now: now, calendar: calendar)
        if closed.count > cardClosed.count { (cardClosed, cardDays) = (closed, []) }
        cardDays.append(today)
    }

    /// Also after sharing, which follows the same dates.
    public mutating func close(now: Date) {
        cardClosed.append(now)
        cardDays = []
    }

    public mutating func rate(opening destination: Destination, now: Date) {
        rated = now
        cardDays = []
        if destination == .dialog { requests.append(now) }
    }

    public mutating func requested(version: String, now: Date) {
        requests.append(now)
        requestVersion = version
    }

    public mutating func hold(after trouble: Trouble, now: Date, calendar: Calendar = .current) {
        guard let until = calendar.date(byAdding: .day, value: trouble.days, to: now) else { return }
        holdUntil = max(holdUntil ?? until, until)
    }

    /// Dates a changed clock left in the future become now, or they'd hold everything back until they came around.
    public mutating func repair(now: Date, calendar: Calendar = .current) {
        let today = DayKey.string(from: now, calendar: calendar)
        firstUsed = min(firstUsed, now)
        cardDays = cardDays.map { min($0, today) }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        cardClosed = cardClosed.map { min($0, now) }
        rated = rated.map { min($0, now) }
        requests = requests.map { min($0, now) }
        if let holdUntil, let longest = calendar.date(byAdding: .day, value: Trouble.crash.days, to: now) { self.holdUntil = min(holdUntil, longest) }
    }

    // MARK: Counting

    private func hasStarted(_ now: Date, _ calendar: Calendar) -> Bool {
        days(since: firstUsed, to: now, calendar) >= Self.startsAfter && holdUntil.map { $0 <= now } ?? true
    }

    /// A showing seen on enough days ends by itself, and counts as closed on the last of them.
    private func closings(now: Date, calendar: Calendar) -> [Date] {
        guard cardDays.count >= Self.daysPerShowing, !cardDays.contains(DayKey.string(from: now, calendar: calendar)),
              let last = cardDays.max().flatMap({ DayKey.date(from: $0, calendar: calendar) }) else { return cardClosed }
        return cardClosed + [last]
    }

    private func requestsThisYear(_ now: Date, _ calendar: Calendar) -> Int {
        requests.count { days(since: $0, to: now, calendar) < Self.year }
    }

    private func days(since date: Date, to now: Date, _ calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
    }
}

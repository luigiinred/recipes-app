import Foundation

/// When the Kitchen's card may ask someone to rate or share the app. Counts in calendar days on this device.
public struct RatingAsk: Codable, Equatable, Sendable {
    public static let startsAfter = 3
    public static let afterClosing = 180
    public static let showings = 2
    public static let daysPerShowing = 5

    public private(set) var firstUsed: Date
    /// The days the card was seen in the showing under way, as `DayKey`s.
    public private(set) var cardDays: [String] = []
    public private(set) var cardClosed: [Date] = []
    public private(set) var rated: Date?
    public private(set) var holdUntil: Date?

    public init(firstUsed: Date) { self.firstUsed = firstUsed }

    /// Someone who was here before this record waits a day, as an update should show its problems first.
    /// Having answered the old banner counts as closing the card.
    public init(startingAt now: Date, wasHere: Bool, answeredBanner: Bool, calendar: Calendar = .current) {
        firstUsed = wasHere ? calendar.date(byAdding: .day, value: 1 - Self.startsAfter, to: now) ?? now : now
        if answeredBanner { cardClosed = [now] }
    }

    public func showsCard(savedRecipes: Int, isBusy: Bool, now: Date, calendar: Calendar = .current) -> Bool {
        let closed = closings(now: now, calendar: calendar)
        guard !isBusy, savedRecipes > 0, rated == nil, closed.count < Self.showings,
              days(since: firstUsed, to: now, calendar) >= Self.startsAfter, holdUntil.map({ $0 <= now }) ?? true else { return false }
        return closed.max().map { days(since: $0, to: now, calendar) >= Self.afterClosing } ?? true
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

    public mutating func rate(now: Date) {
        rated = now
        cardDays = []
    }

    /// Nobody wants to be asked for a favor the day something failed.
    public mutating func hold(now: Date, calendar: Calendar = .current) {
        holdUntil = calendar.date(byAdding: .day, value: 1, to: now)
    }

    /// Dates a changed clock left in the future become now, or they'd hold everything back until they came around.
    public mutating func repair(now: Date, calendar: Calendar = .current) {
        let today = DayKey.string(from: now, calendar: calendar)
        firstUsed = min(firstUsed, now)
        cardDays = cardDays.map { min($0, today) }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        cardClosed = cardClosed.map { min($0, now) }
        rated = rated.map { min($0, now) }
        if let holdUntil, let longest = calendar.date(byAdding: .day, value: 1, to: now) { self.holdUntil = min(holdUntil, longest) }
    }

    // MARK: Counting

    /// A showing seen on enough days ends by itself, and counts as closed on the last of them.
    private func closings(now: Date, calendar: Calendar) -> [Date] {
        guard cardDays.count >= Self.daysPerShowing, !cardDays.contains(DayKey.string(from: now, calendar: calendar)),
              let last = cardDays.max().flatMap({ DayKey.date(from: $0, calendar: calendar) }) else { return cardClosed }
        return cardClosed + [last]
    }

    private func days(since date: Date, to now: Date, _ calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
    }
}

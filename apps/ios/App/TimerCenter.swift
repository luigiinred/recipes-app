import Foundation
import UserNotifications

struct CookTimer: Identifiable, Hashable, Codable {
    let id: UUID
    var label: String
    var recipeID: UUID?
    let duration: Int
    let endsAt: Date
    /// The time the step asks for, which stays the same when the timer is turned to another.
    private(set) var asked: Int?

    init(id: UUID = UUID(), label: String, recipeID: UUID? = nil, duration: Int, endsAt: Date, asked: Int? = nil) {
        self.id = id
        self.label = label
        self.recipeID = recipeID
        self.duration = duration
        self.endsAt = endsAt
        self.asked = asked
    }

    func remaining(at now: Date) -> Int {
        max(0, Int(endsAt.timeIntervalSince(now).rounded(.up)))
    }

    /// Counted from now, because a permission prompt can hold up the scheduling.
    var ringsIn: TimeInterval { max(1, endsAt.timeIntervalSinceNow) }
}

extension CookTimer {
    /// "Burrata in Tomato Sauce · step 2" split into its dish and "Step 2"; a label in any other form is all dish.
    private var labelParts: (dish: String, step: String?) {
        guard let separator = label.range(of: " · ", options: .backwards), label[separator.upperBound...].hasPrefix("step ") else { return (label, nil) }
        return (String(label[..<separator.lowerBound]), label[separator.upperBound...].capitalized)
    }

    var dish: String { labelParts.dish }
    var step: String? { labelParts.step }
    var stepAndDish: String { [step, dish].compactMap { $0 }.joined(separator: " · ") }
}

/// What makes timers ring, apart from the list so tests can stand in for the system.
@MainActor
struct TimerRinger {
    enum Outcome { case alarm, notification, nothing }

    var schedule: (CookTimer) async -> Outcome
    var cancel: (UUID) -> Void
    var liveAlarms: () -> Set<UUID>
    var pendingNotifications: () async -> Set<UUID>
    var isDenied: () -> Bool

    static var system: TimerRinger {
        TimerRinger(
            schedule: { timer in
                #if os(iOS)
                if await TimerAlarms.schedule(timer) { return .alarm }
                #endif
                return await TimerNotifications.schedule(timer) ? .notification : .nothing
            },
            cancel: { id in
                TimerNotifications.cancel(id)
                #if os(iOS)
                TimerAlarms.cancel(id)
                #endif
            },
            liveAlarms: {
                #if os(iOS)
                TimerAlarms.current
                #else
                []
                #endif
            },
            pendingNotifications: { await TimerNotifications.pending },
            isDenied: {
                #if os(iOS)
                TimerAlarms.isDenied
                #else
                false
                #endif
            }
        )
    }

    static let silent = TimerRinger(schedule: { _ in .alarm }, cancel: { _ in }, liveAlarms: { [] }, pendingNotifications: { [] }, isDenied: { false })
}

@MainActor
final class TimerCenter: ObservableObject {
    @Published private(set) var timers: [CookTimer] = []
    /// The user turned alarms off for the app, so timers only send a notification.
    @Published private(set) var alarmsDenied = false
    /// The newest timer got neither an alarm nor a notification.
    @Published private(set) var isSilent = false
    private var scheduled: [UUID: CookTimer] = [:]
    private var alarmBacked: Set<UUID> = []
    private var ringing: Task<Void, Never>?
    private let ringer: TimerRinger
    private let defaults: UserDefaults?
    private static let storeKey = "cookTimers"

    /// A seeded center is for previews and tests, so it neither restores nor saves.
    init(seed: [CookTimer]? = nil, defaults: UserDefaults = .standard, alarmsDenied: Bool = false, isSilent: Bool = false) {
        self.defaults = seed == nil ? defaults : nil
        ringer = seed == nil ? .system : .silent
        timers = seed ?? []
        self.alarmsDenied = alarmsDenied
        self.isSilent = isSilent
        if seed == nil { Task { await restoreAndFollowAlarms() } }
    }

    init(ringer: TimerRinger, defaults: UserDefaults) {
        self.ringer = ringer
        self.defaults = defaults
    }

    func running(label: String, recipeID: UUID?, asked: Int) -> CookTimer? {
        let now = Date()
        return timers.first { $0.label == label && $0.recipeID == recipeID && ($0.asked ?? $0.duration) == asked && $0.remaining(at: now) > 0 }
    }

    /// A time that is already counting down comes back as it is, so starting it again can't set a second alarm.
    /// `asked` is the step's own time, when the timer was turned to another before it started.
    @discardableResult
    func start(label: String, recipeID: UUID? = nil, seconds: Int, asked: Int? = nil) -> CookTimer {
        if let running = running(label: label, recipeID: recipeID, asked: asked ?? seconds) { return running }
        let timer = CookTimer(label: label, recipeID: recipeID, duration: seconds, endsAt: Date().addingTimeInterval(Double(seconds)), asked: asked ?? seconds)
        timers.append(timer)
        save()
        syncRinging()
        return timer
    }

    /// Alarms can't be changed, so a new time is a new timer in the old one's place.
    @discardableResult
    func reschedule(_ timer: CookTimer, seconds: Int) -> CookTimer? {
        guard let index = timers.firstIndex(where: { $0.id == timer.id }) else { return nil }
        let now = Date(), left = timer.remaining(at: now)
        let elapsed = left > 0 ? max(0, timer.duration - left) : 0
        let replacement = CookTimer(
            label: timer.label, recipeID: timer.recipeID, duration: elapsed + seconds,
            endsAt: now.addingTimeInterval(Double(seconds)), asked: timer.asked ?? timer.duration
        )
        timers[index] = replacement
        save()
        syncRinging()
        return replacement
    }

    func cancel(_ timer: CookTimer) {
        timers.removeAll { $0.id == timer.id }
        save()
        syncRinging()
    }

    /// Schedules what's missing before cancelling what's stale, so a changed timer always has an alarm.
    /// Runs are queued: a cancel can't overtake the schedule it is meant to undo.
    private func syncRinging() {
        ringing = Task { [previous = ringing] in
            await previous?.value
            for timer in timers where scheduled[timer.id] == nil {
                guard timers.contains(where: { $0.id == timer.id }) else { continue }
                // Counted before it's set, so quitting during the wait can't leave an alarm that was never saved.
                scheduled[timer.id] = timer
                let outcome = await ringer.schedule(timer)
                if outcome == .alarm { alarmBacked.insert(timer.id) }
                isSilent = outcome == .nothing
                alarmsDenied = ringer.isDenied()
            }
            save()
            for id in scheduled.keys where !timers.contains(where: { $0.id == id }) {
                ringer.cancel(id)
                scheduled[id] = nil
                alarmBacked.remove(id)
            }
            save()
        }
    }

    func ringingSettled() async { await ringing?.value }

    /// A replaced timer stays on disk until its alarm is cancelled, so quitting midway can't leave an alarm no timer shows.
    private func save() {
        guard let defaults else { return }
        let stale = scheduled.values.filter { old in !timers.contains { $0.id == old.id } }
        defaults.set(try? JSONEncoder().encode(timers + stale), forKey: Self.storeKey)
    }

    /// Alarms and notifications outlive the app, so their timers do too.
    func restore() async {
        let saved = defaults?.data(forKey: Self.storeKey).flatMap { try? JSONDecoder().decode([CookTimer].self, from: $0) } ?? []
        let pending = await ringer.pendingNotifications(), alarms = ringer.liveAlarms()
        let restored = saved.filter { saved in
            (alarms.contains(saved.id) || pending.contains(saved.id)) && !timers.contains { $0.id == saved.id }
        }
        for timer in restored { scheduled[timer.id] = timer }
        alarmBacked.formUnion(restored.map(\.id).filter(alarms.contains))
        timers = restored + timers
        alarmsDenied = ringer.isDenied()
        save()
    }

    /// An update can be older than the newest alarm, so an alarm only counts as gone when the system agrees right now.
    func alarmsChanged(to ids: Set<UUID>) {
        let gone = alarmBacked.subtracting(ids).subtracting(ringer.liveAlarms())
        guard !gone.isEmpty else { return }
        alarmBacked.subtract(gone)
        for id in gone { scheduled[id] = nil }
        timers.removeAll { gone.contains($0.id) }
        save()
    }

    /// A timer stopped from the Lock Screen is dropped here.
    private func restoreAndFollowAlarms() async {
        await restore()
        #if os(iOS)
        for await ids in TimerAlarms.ids { alarmsChanged(to: ids) }
        #endif
    }
}

private enum TimerNotifications {
    static func schedule(_ timer: CookTimer) async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let content = UNMutableNotificationContent()
        content.title = "Timer done"
        content.body = timer.label
        content.sound = .default
        if let recipeID = timer.recipeID { content.userInfo = [NotificationDelegate.recipeKey: recipeID.uuidString] }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: timer.ringsIn, repeats: false)
        return (try? await center.add(UNNotificationRequest(identifier: timer.id.uuidString, content: content, trigger: trigger))) != nil
    }

    static func cancel(_ id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id.uuidString])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id.uuidString])
    }

    static var pending: Set<UUID> {
        get async { Set(await UNUserNotificationCenter.current().pendingNotificationRequests().compactMap { UUID(uuidString: $0.identifier) }) }
    }
}

func formatTimer(_ seconds: Int) -> String {
    let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
}

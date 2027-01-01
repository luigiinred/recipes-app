import Foundation
import Testing
@testable import Recipes

@Suite("Turning the timer dial")
struct DialAngleTests {
    /// Turns from `start` seconds through each minute mark the finger passes.
    private func turned(_ seconds: Int, from mark: Double, through marks: [Double]) -> Int? {
        var dial = DialAngle(seconds: seconds, turn: mark / 60)
        for mark in marks { dial.move(to: mark / 60) }
        return dial.minutes
    }

    @Test("angles run clockwise from 12", arguments: [
        (CGPoint(x: 50, y: 0), 0.0), (CGPoint(x: 100, y: 50), 0.25), (CGPoint(x: 50, y: 100), 0.5), (CGPoint(x: 0, y: 50), 0.75),
    ])
    func angle(point: CGPoint, turn: Double) {
        #expect(abs(DialAngle.turn(at: point, in: CGSize(width: 100, height: 100)) - turn) < 0.0001)
    }

    @Test("the first movement goes to the next whole minute in its direction")
    func firstMovement() {
        #expect(turned(443, from: 7.4, through: [7.7]) == 8)
        #expect(turned(443, from: 7.4, through: [7.1]) == 7)
    }

    @Test("a still or trembling finger changes nothing")
    func strayTouch() {
        #expect(turned(443, from: 30, through: []) == nil)
        #expect(turned(443, from: 30, through: [30.1, 29.9, 30.2]) == nil)
    }

    @Test("turning back to the start leaves the timer alone")
    func backToStart() {
        #expect(turned(1200, from: 20, through: [25, 20]) == nil)
    }

    @Test("it turns by as much as the finger does, wherever it lands")
    func relative() {
        #expect(turned(1200, from: 40, through: [45]) == 25)
        #expect(turned(1200, from: 20, through: [25]) == 25)
    }

    @Test("crossing 12 forward adds an hour")
    func crossForward() {
        #expect(turned(55 * 60, from: 55, through: [58, 1]) == 61)
        #expect(turned(55 * 60, from: 55, through: [58, 0]) == 60)
        #expect(turned(50 * 60, from: 50, through: [5, 20, 35, 50, 5]) == 125)
    }

    @Test("crossing 12 backward removes one")
    func crossBackward() {
        #expect(turned(65 * 60, from: 5, through: [2, 58]) == 58)
        #expect(turned(125 * 60, from: 5, through: [50, 35, 20, 5, 50]) == 50)
    }

    @Test("it stops at one minute and at 5:59")
    func clamping() {
        #expect(turned(5 * 60, from: 5, through: [55]) == 1)
        #expect(turned(350 * 60, from: 50, through: [5]) == 359)
    }

    @Test("coming back from past the end meets the finger again")
    func returnFromEnd() {
        #expect(turned(5 * 60, from: 5, through: [50, 3]) == 3)
        #expect(turned(350 * 60, from: 50, through: [10, 55]) == 355)
    }

    @Test("winding far past the end is forgotten")
    func slackIsBounded() {
        #expect(turned(5 * 60, from: 5, through: [45, 25, 5, 45, 25, 45, 5]) == 11)
    }

    @Test("under a minute it can only go up")
    func underAMinute() {
        #expect(turned(45, from: 0.75, through: [59]) == nil)
        #expect(turned(45, from: 0.75, through: [1.1]) == 1)
        #expect(turned(0, from: 0, through: [3]) == 3)
    }

    @Test("a timer longer than the dial can come down but not up")
    func longTimer() {
        #expect(turned(480 * 60, from: 0, through: [5]) == nil)
        #expect(turned(480 * 60, from: 0, through: [59]) == 479)
    }

    @Test("a step is exactly a minute, within range")
    func steps() {
        #expect(DialAngle.stepped(443, by: 1) == 503)
        #expect(DialAngle.stepped(443, by: -1) == 383)
        #expect(DialAngle.stepped(60, by: -1) == nil)
        #expect(DialAngle.stepped(0, by: 1) == 60)
        #expect(DialAngle.stepped(359 * 60, by: 1) == nil)
    }
}

@Suite("Rescheduling timers")
@MainActor
struct TimerCenterTests {
    private final class System {
        var log: [String] = []
        var live: Set<UUID> = []
        var pending: Set<UUID> = []
        var takesAlarms = true
        var notifies = true
        var names: [UUID: String] = [:]
        var onSchedule: (() -> Void)?

        @MainActor var ringer: TimerRinger {
            TimerRinger(
                schedule: { [self] timer in
                    await Task.yield()
                    let rings = Int(timer.ringsIn.rounded())
                    log.append("schedule \(rings)")
                    names[timer.id] = "\(rings)"
                    if takesAlarms { live.insert(timer.id) } else if notifies { pending.insert(timer.id) }
                    onSchedule?()
                    return takesAlarms ? .alarm : notifies ? .notification : .nothing
                },
                cancel: { [self] id in
                    log.append("cancel \(names[id] ?? "?")")
                    live.remove(id)
                    pending.remove(id)
                },
                liveAlarms: { [self] in live },
                pendingNotifications: { [self] in pending },
                isDenied: { [self] in !takesAlarms }
            )
        }
    }

    private let system = System()
    private let defaults = UserDefaults(suiteName: "TimerCenterTests-\(UUID().uuidString)")!

    private func center() -> TimerCenter { TimerCenter(ringer: system.ringer, defaults: defaults) }

    private var saved: [CookTimer] {
        defaults.data(forKey: "cookTimers").flatMap { try? JSONDecoder().decode([CookTimer].self, from: $0) } ?? []
    }

    @Test("the new alarm is set before the old one is cancelled")
    func order() async throws {
        let center = center()
        let timer = center.start(label: "Burrata · step 2", seconds: 1200)
        await center.ringingSettled()
        let changed = try #require(center.reschedule(timer, seconds: 1500))
        await center.ringingSettled()
        #expect(system.log == ["schedule 1200", "schedule 1500", "cancel 1200"])
        #expect(system.live == [changed.id])
        #expect(changed.id != timer.id)
    }

    @Test("it keeps its label, recipe and place")
    func place() async throws {
        let center = center(), recipe = UUID()
        center.start(label: "One", seconds: 60)
        let middle = center.start(label: "Two", recipeID: recipe, seconds: 120)
        center.start(label: "Three", seconds: 180)
        let changed = try #require(center.reschedule(middle, seconds: 300))
        #expect(center.timers.map(\.label) == ["One", "Two", "Three"])
        #expect(center.timers[1] == changed)
        #expect(changed.recipeID == recipe)
        await center.ringingSettled()
        #expect(saved == center.timers)
    }

    @Test("quick changes end with exactly one alarm")
    func rapid() async throws {
        let center = center()
        var timer = center.start(label: "Tea", seconds: 60)
        for seconds in [120, 180, 240] { timer = try #require(center.reschedule(timer, seconds: seconds)) }
        await center.ringingSettled()
        #expect(system.live == [timer.id])
        #expect(center.timers == [timer])
    }

    @Test("cancelling while the alarm is being set leaves none behind")
    func cancelEarly() async {
        let center = center()
        let timer = center.start(label: "Tea", seconds: 60)
        system.onSchedule = { center.cancel(timer) }
        await center.ringingSettled()
        await center.ringingSettled()
        #expect(system.live.isEmpty)
        #expect(center.timers.isEmpty)
        #expect(saved.isEmpty)
    }

    @Test("until the old alarm is cancelled, both are on disk")
    func savedMidway() async throws {
        let center = center()
        let timer = center.start(label: "Tea", seconds: 60)
        await center.ringingSettled()
        var midway: [CookTimer] = []
        system.onSchedule = { midway = saved }
        let changed = try #require(center.reschedule(timer, seconds: 120))
        await center.ringingSettled()
        #expect(Set(midway.map(\.id)) == [timer.id, changed.id])
        #expect(saved == [changed])
    }

    @Test("without alarms it still replaces the notification, and says so")
    func notifications() async throws {
        system.takesAlarms = false
        let center = center()
        let timer = center.start(label: "Tea", seconds: 60)
        center.reschedule(timer, seconds: 120)
        await center.ringingSettled()
        #expect(system.log.last != "schedule 60")
        #expect(center.timers.map(\.asked) == [60])
        #expect(center.alarmsDenied)
        #expect(!center.isSilent)
    }

    @Test("with alarms and notifications off, it says the timer won't ring")
    func silent() async {
        system.takesAlarms = false
        system.notifies = false
        let center = center()
        center.start(label: "Tea", seconds: 60)
        await center.ringingSettled()
        #expect(center.isSilent)
    }

    @Test("tapping a time that is counting down opens its timer, even after it was turned")
    func sameTimeAgain() async throws {
        let center = center(), recipe = UUID()
        let timer = center.start(label: "Burrata · step 2", recipeID: recipe, seconds: 1200)
        #expect(center.start(label: "Burrata · step 2", recipeID: recipe, seconds: 1200) == timer)
        let changed = try #require(center.reschedule(timer, seconds: 1500))
        #expect(center.start(label: "Burrata · step 2", recipeID: recipe, seconds: 1200) == changed)
        center.start(label: "Burrata · step 2", recipeID: recipe, seconds: 540)
        center.start(label: "Burrata · step 3", recipeID: recipe, seconds: 1200)
        await center.ringingSettled()
        #expect(center.timers.count == 3)
        #expect(system.live.count == 3)
    }

    @Test("a timer turned before it starts is still the step's timer")
    func startedAtAnotherTime() {
        let center = TimerCenter(seed: []), recipe = UUID()
        let timer = center.start(label: "Burrata · step 2", recipeID: recipe, seconds: 1500, asked: 1200)
        #expect(timer.duration == 1500)
        #expect(center.running(label: "Burrata · step 2", recipeID: recipe, asked: 1200) == timer)
        #expect(center.running(label: "Burrata · step 2", recipeID: recipe, asked: 1500) == nil)
    }

    @Test("a finished time can be started again")
    func finishedTimeAgain() {
        let center = TimerCenter(seed: [CookTimer(label: "Tea", duration: 60, endsAt: .now.addingTimeInterval(-1))])
        center.start(label: "Tea", seconds: 60)
        #expect(center.timers.count == 2)
    }

    @Test("adding a minute keeps the share of time already gone")
    func elapsed() throws {
        let timer = CookTimer(label: "Tea", duration: 1200, endsAt: .now.addingTimeInterval(443))
        let center = TimerCenter(seed: [timer])
        #expect(try #require(center.reschedule(timer, seconds: 503)).duration == 1260)
    }

    @Test("a wait before scheduling doesn't push the alarm back")
    func lateScheduling() {
        #expect(abs(CookTimer(label: "Tea", duration: 60, endsAt: .now.addingTimeInterval(40)).ringsIn - 40) < 1)
        #expect(CookTimer(label: "Tea", duration: 60, endsAt: .now.addingTimeInterval(-5)).ringsIn == 1)
    }

    @Test("quitting while a changed timer's first alarm is being set keeps both on disk")
    func savedWhileScheduling() async throws {
        let center = center()
        let timer = center.start(label: "Tea", seconds: 60)
        var midway: [CookTimer] = []
        system.onSchedule = { [system] in
            system.onSchedule = nil
            center.reschedule(timer, seconds: 120)
            midway = saved
        }
        await center.ringingSettled()
        await center.ringingSettled()
        #expect(midway.contains { $0.id == timer.id })
        #expect(saved == center.timers)
        #expect(system.live == Set(center.timers.map(\.id)))
    }

    @Test("a relaunch brings back timers that only have a notification, and can still cancel them")
    func restoreNotifications() async throws {
        system.takesAlarms = false
        let first = center()
        let kept = first.start(label: "Tea", seconds: 60)
        let rang = first.start(label: "Rice", seconds: 90)
        await first.ringingSettled()
        system.pending.remove(rang.id)
        let second = center()
        await second.restore()
        #expect(second.timers == [kept])
        second.alarmsChanged(to: [])
        #expect(second.timers == [kept])
        second.cancel(kept)
        await second.ringingSettled()
        #expect(system.pending.isEmpty)
        #expect(saved.isEmpty)
    }

    @Test("timers saved by the version before the dial still load")
    func olderSave() async throws {
        let id = UUID()
        system.live = [id]
        defaults.set(Data(#"[{"id":"\#(id.uuidString)","label":"Tea","duration":600,"endsAt":\#(Date.now.addingTimeInterval(300).timeIntervalSinceReferenceDate)}]"#.utf8), forKey: "cookTimers")
        let center = center()
        await center.restore()
        let timer = try #require(center.timers.first)
        #expect(timer.id == id)
        #expect(center.start(label: "Tea", seconds: 600) == timer)
        #expect(center.reschedule(timer, seconds: 660)?.asked == 600)
    }

    @Test("an update from before the change doesn't drop the new timer")
    func staleUpdate() async throws {
        let center = center()
        let timer = center.start(label: "Tea", seconds: 60)
        await center.ringingSettled()
        let changed = try #require(center.reschedule(timer, seconds: 120))
        await center.ringingSettled()
        center.alarmsChanged(to: [timer.id])
        #expect(center.timers == [changed])
        system.live = []
        center.alarmsChanged(to: [])
        #expect(center.timers.isEmpty)
    }

    @Test("a relaunch brings back the timers that still have an alarm")
    func restore() async {
        let first = center()
        let kept = first.start(label: "Tea", seconds: 60)
        let stopped = first.start(label: "Rice", seconds: 90)
        await first.ringingSettled()
        system.live.remove(stopped.id)
        let second = center()
        await second.restore()
        #expect(second.timers == [kept])
    }

    @Test("a timer that is gone can't be changed")
    func missing() {
        let center = center()
        #expect(center.reschedule(CookTimer(label: "Tea", duration: 60, endsAt: .now), seconds: 120) == nil)
        #expect(center.timers.isEmpty)
    }

    @Test("labels split into step and dish")
    func labels() {
        func timer(_ label: String) -> CookTimer { CookTimer(label: label, duration: 60, endsAt: .now) }
        #expect(timer("Burrata in Tomato Sauce · step 2").stepAndDish == "Step 2 · Burrata in Tomato Sauce")
        #expect(timer("Mac · Cheese · step 10").dish == "Mac · Cheese")
        #expect(timer("Pasta water").stepAndDish == "Pasta water")
        #expect(timer("Salt · Pepper").step == nil)
    }
}

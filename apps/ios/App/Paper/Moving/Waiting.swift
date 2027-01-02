import SwiftUI

/// When a wait is worth showing. Short ones never are, and one that shows stays long enough to be seen.
struct WaitClock: Equatable {
    static let delay = 0.4, minimum = 0.9

    /// When it came on screen, and when it was told to finish.
    private(set) var shown: Date?
    private(set) var ended: Date?

    /// How long until it may appear, or nil when it's already there.
    mutating func begin(delay: TimeInterval = Self.delay) -> TimeInterval? {
        ended = nil
        return shown == nil ? delay : nil
    }

    mutating func show(at now: Date) { shown = now }

    /// How long until its ending may play, or nil when it never appeared. The ending counts as being seen.
    func remaining(at now: Date, ending: TimeInterval = 0) -> TimeInterval? { shown.map { max(0, Self.minimum - ending - now.timeIntervalSince($0)) } }

    mutating func end(at now: Date) { ended = now }
    mutating func hide() { (shown, ended) = (nil, nil) }
}

/// Shows what moves while something works. Nothing waits for it: results and taps go through while it finishes.
struct Waiting<Content: View>: View {
    let isWorking: Bool
    /// The ending says it worked. Work that was stopped or came to nothing just fades.
    var hasFailed = false
    var delay = WaitClock.delay
    /// How long the ending plays.
    var ending: TimeInterval
    @ViewBuilder let content: (_ since: Date, _ ended: Date?) -> Content
    @State private var clock = WaitClock()
    @Environment(\.stillTime) private var stillTime

    var body: some View {
        ZStack {
            if stillTime != nil, isWorking {
                content(.distantPast, nil)
            } else if let shown = clock.shown {
                content(shown, clock.ended)
            }
        }
        .allowsHitTesting(clock.ended == nil)
        .task(id: isWorking) {
            do {
                if isWorking {
                    guard let wait = clock.begin(delay: delay) else { return }
                    try await Task.sleep(for: .seconds(wait))
                    withAnimation(Motion.turn) { clock.show(at: Date()) }
                } else if hasFailed {
                    withAnimation(Motion.turn) { clock.hide() }
                } else if let left = clock.remaining(at: Date(), ending: ending) {
                    try await Task.sleep(for: .seconds(left))
                    clock.end(at: Date())
                    try await Task.sleep(for: .seconds(ending))
                    withAnimation(Motion.turn) { clock.hide() }
                }
            } catch {}
        }
    }
}

extension EnvironmentValues {
    /// Holds every moving picture at one moment, for snapshots and previews.
    @Entry var stillTime: TimeInterval?
    /// Something else on screen is moving, so placeholders don't.
    @Entry var holdsShimmer = false
    /// The room a scroll view has made at its top while it refreshes.
    @Entry var refreshRoom: CGFloat = 0

    /// A phone on its side.
    var isShortScreen: Bool {
        #if os(iOS)
        verticalSizeClass == .compact
        #else
        false
        #endif
    }
}

/// The times worth drawing: the frames where something moves, and none in between.
struct MovingFrames: TimelineSchedule {
    let start: Date
    let rate: Double
    let isStill: (TimeInterval) -> Bool
    /// Nothing moves again once it has been still this long, until what it shows changes.
    private static let horizon = 9.0

    func entries(from date: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        let step = 1 / (mode == .lowFrequency ? 1 : rate), first = max(0, date.timeIntervalSince(start))
        return AnySequence(sequence(first: first) { last in
            var next = last + step
            guard isStill(next) else { return next }
            // The first still frame is drawn, so nothing stops a frame short.
            if !isStill(last) { return next }
            let limit = last + Self.horizon
            while isStill(next) {
                next += step
                if next > limit { return nil }
            }
            return next
        }.lazy.map { start.addingTimeInterval($0) })
    }
}

/// Draws a scene for as long as it's on screen, and stops when it isn't.
struct MovingPaper: View {
    @Environment(\.stillTime) private var stillTime
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.scenePhase) private var scenePhase
    @State private var isOnScreen = true
    @State private var isAway = false
    let start: Date
    /// The drawing's box, which the canvas may reach past.
    let size: CGFloat
    var units = PaperCutout.boxSize
    /// Where the box's middle is, from the canvas's.
    var offset: CGFloat = 0
    var isStill: (TimeInterval) -> Bool = { _ in false }
    let draw: @MainActor (PaperStage, TimeInterval) -> Void

    var body: some View {
        Group {
            if let stillTime {
                canvas(stillTime)
            } else if isOnScreen, !isAway {
                TimelineView(MovingFrames(start: start, rate: Self.rate, isStill: isStill)) { canvas(max(0, $0.date.timeIntervalSince(start))) }
            } else {
                Color.clear
            }
        }
        .onAppear { isOnScreen = true }
        .onDisappear { isOnScreen = false }
        .onScrollVisibilityChange(threshold: 0.01) { isOnScreen = $0 }
        .onChange(of: scenePhase) { _, phase in isAway = phase == .background }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func canvas(_ time: TimeInterval) -> some View {
        Canvas { context, canvas in
            MainActor.assumeIsolated {
                draw(PaperStage(context, center: CGPoint(x: canvas.width / 2, y: canvas.height / 2 + offset), size: size, units: units, scheme: scheme, isFlat: contrast == .increased), time)
            }
        }
    }

    private static var rate: Double { ProcessInfo.processInfo.isLowPowerModeEnabled ? 15 : 30 }
}

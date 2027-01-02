import SwiftUI

enum Motion {
    /// A piece of paper lands.
    static let place = Animation.spring(response: 0.36, dampingFraction: 0.72)
    /// Selection, filters and rows moving.
    static let turn = Animation.snappy
    /// Color and photo fades.
    static let settle = Animation.smooth(duration: 0.4)
    /// The dial winding to its time.
    static let wind = Animation.spring(response: 0.6, dampingFraction: 0.82)
    static let reduced = Animation.easeInOut(duration: 0.2)
    /// Words leaving before others take their place.
    static let out = Animation.easeOut(duration: 0.12)
}

extension AnyTransition {
    /// One set of words goes before the next comes, so the two are never read on top of each other.
    static var swap: AnyTransition {
        .asymmetric(insertion: .opacity.animation(.easeIn(duration: 0.18).delay(0.12)), removal: .opacity.animation(Motion.out))
    }
}

extension View {
    /// Sets a card or a piece of paper down when it first comes into view. Without an `order`, neighbors stagger themselves.
    /// It's visible from the start: nothing may wait on this animation to be seen.
    /// Pieces in a scrolling page need a `once` name, or they'd land again each time they came back.
    func lands(order: Int? = nil, once name: String? = nil, tilt: Double = -6) -> some View {
        modifier(Arrival(order: order, name: name, from: .init(scale: 1 - abs(tilt) / 60, angle: tilt)))
    }

    /// Slides a list row in from its trailing side the first time it comes into view.
    func slidesIn(once name: String) -> some View { modifier(Arrival(order: nil, name: name, from: .init(offset: CGSize(width: 36, height: 0), opacity: 0.4))) }

    /// Lifts a heading, a strip or a line of words into place the first time it comes into view.
    func rises(once name: String) -> some View { modifier(Arrival(order: nil, name: name, from: .init(offset: CGSize(width: 0, height: 14), opacity: 0.4))) }
}

extension View {
    /// With Reduce Motion on, every change inside fades in place of springing.
    func calmsMotion() -> some View { modifier(CalmMotion()) }
}

private struct CalmMotion: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.transaction { if reduceMotion, $0.animation != nil { $0.animation = Motion.reduced } }
    }
}

private struct Arrival: ViewModifier {
    struct Start {
        var scale: Double = 1
        var angle: Double = 0
        var offset = CGSize.zero
        var opacity: Double = 1
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @Environment(\.windowHeight) private var windowHeight
    let order: Int?
    let name: String?
    let start: Start
    @State private var arrived: Bool
    @MainActor private static var done: Set<String> = []
    @MainActor private static var nextTurn = Date.distantPast

    init(order: Int?, name: String?, from start: Start) {
        self.order = order
        self.name = name
        self.start = start
        _arrived = State(initialValue: !Self.isAnimated || name.map { Self.done.contains($0) } ?? false)
    }

    @MainActor private static var isAnimated: Bool {
        #if os(iOS)
        UIView.areAnimationsEnabled
        #else
        true
        #endif
    }

    /// A short wait behind whatever arrived just before, so a full screen comes in one after another.
    @MainActor private static func turn() -> TimeInterval {
        let now = Date(), at = min(max(now, nextTurn), now.addingTimeInterval(0.3))
        nextTurn = at.addingTimeInterval(0.04)
        return at.timeIntervalSince(now)
    }

    func body(content: Content) -> some View {
        let still = arrived || reduceMotion
        content
            .onGeometryChange(for: Bool.self) { [windowHeight] in $0.isOnScreen(windowHeight) } action: { if $0 { arrive() } }
            .scaleEffect(still ? 1 : start.scale)
            .rotationEffect(.degrees(still ? 0 : start.angle))
            .offset(x: still ? 0 : start.offset.width * (direction == .rightToLeft ? -1 : 1), y: still ? 0 : start.offset.height)
            .opacity(still ? 1 : start.opacity)
    }

    private func arrive() {
        guard !arrived else { return }
        if let name { Self.done.insert(name) }
        guard !reduceMotion else { arrived = true; return }
        withAnimation(Motion.place.delay(order.map { 0.03 * Double(min($0, 5)) } ?? Self.turn())) { arrived = true }
    }
}

private extension GeometryProxy {
    /// Whether any of it shows in the window, and in a sideways scroll view around it.
    /// A scroll view's own bounds leave out what its bars float over, where content still shows.
    func isOnScreen(_ windowHeight: CGFloat) -> Bool {
        let place = frame(in: .global)
        guard place.maxY > 0, place.minY < windowHeight else { return false }
        return bounds(of: .scrollView(axis: .horizontal))?.intersects(CGRect(origin: .zero, size: size)) ?? true
    }
}

extension EnvironmentValues {
    @Entry var windowHeight = CGFloat.infinity
}

extension View {
    func readsWindowHeight() -> some View { modifier(WindowHeight()) }
}

private struct WindowHeight: ViewModifier {
    @State private var height = CGFloat.infinity

    func body(content: Content) -> some View {
        content
            .environment(\.windowHeight, height)
            .background { Color.clear.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }.ignoresSafeArea() }
    }
}

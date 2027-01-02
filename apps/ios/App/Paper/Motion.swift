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
}

extension View {
    /// Sets a piece of paper down when its screen first appears. `order` staggers neighbors; the sixth and later land together.
    /// It's visible from the start: nothing may wait on this animation to be seen.
    /// Pieces in a scrolling list need a `once` name, or they'd land again each time their row came back.
    func lands(order: Int = 0, once name: String? = nil) -> some View { modifier(Landing(order: order, name: name)) }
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

private struct Landing: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let order: Int
    let name: String?
    @State private var landed: Bool
    @MainActor private static var done: Set<String> = []

    init(order: Int, name: String?) {
        self.order = order
        self.name = name
        _landed = State(initialValue: name.map { Self.done.contains($0) } ?? false)
    }

    private var animates: Bool {
        #if os(iOS)
        UIView.areAnimationsEnabled && !reduceMotion
        #else
        !reduceMotion
        #endif
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(landed || reduceMotion ? 1 : 0.9)
            .rotationEffect(.degrees(landed || reduceMotion ? 0 : -6))
            .onAppear {
                guard !landed else { return }
                if let name { Self.done.insert(name) }
                guard animates else { landed = true; return }
                withAnimation(Motion.place.delay(0.03 * Double(min(order, 5)))) { landed = true }
            }
    }
}

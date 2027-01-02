import SwiftUI

extension View {
    /// Pull to refresh that cuts a fruit as far as the page is pulled. Goes on the scroll view itself.
    /// `inset` is how far its page runs up under the clock and buttons, and `fruit` the only one that stands out on what's there.
    func fruitRefreshable(inset: CGFloat = 0, fruit: SliceMotion.Fruit? = nil, _ refresh: @escaping @MainActor () async -> Void) -> some View {
        modifier(FruitRefresh(inset: inset, fruit: fruit, refresh: refresh))
    }
}

/// The system still does the pulling, so its feel, its haptic and its VoiceOver action stay. Only its spinner is hidden.
private struct FruitRefresh: ViewModifier {
    let inset: CGFloat
    let fruit: SliceMotion.Fruit?
    let refresh: @MainActor () async -> Void

    #if os(iOS)
    private static let size: CGFloat = 48
    /// How far a page is pulled before it refreshes.
    private static let reach = 110.0
    /// What the system holds open at the top while it refreshes.
    private static let room: CGFloat = 60

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Below zero when the page is scrolled up during a refresh.
    @State private var pulled = 0.0
    @State private var started: Date?
    @State private var ended: Date?
    /// This pull has refreshed already, and its page is still coming back up.
    @State private var isSpent = false

    init(inset: CGFloat, fruit: SliceMotion.Fruit?, refresh: @escaping @MainActor () async -> Void) {
        self.inset = inset
        self.fruit = fruit
        self.refresh = refresh
        _ = Self.hidesSpinner
    }

    private static let hidesSpinner: Void = { UIRefreshControl.appearance().tintColor = .clear }()

    func body(content: Content) -> some View {
        content
            .environment(\.refreshRoom, started != nil || isSpent ? Self.room : 0)
            .refreshable {
                (started, ended, isSpent) = (Date(), nil, true)
                // Redrawing the page cancels the system's task, and the refresh with it.
                await Task { await refresh() }.value
                let now = Date()
                ended = now
                Task {
                    try? await Task.sleep(for: .seconds(SliceMotion.drop))
                    if ended == now { (started, ended) = (nil, nil) }
                }
            }
            .onScrollGeometryChange(for: Double.self) { max(started == nil ? 0 : -Self.reach - inset, -($0.contentOffset.y + $0.contentInsets.top)) } action: { _, now in
                pulled = now
                if now < 4 { isSpent = false }
            }
            .overlay(alignment: .top) {
                ZStack { slices.transition(.identity) }
                    .frame(width: Self.size, height: Self.size)
                    .offset(y: inset + (started == nil ? min(6, pulled - Self.size - 6) : 6 + min(0, pulled)))
                    .accessibilityHidden(true)
            }
    }

    @ViewBuilder
    private var slices: some View {
        let fruits = fruit.map { [$0] } ?? SliceMotion.Fruit.usual
        if let started {
            SliceScene(size: Self.size, since: started.addingTimeInterval(-SliceMotion.pulled), ended: ended, fruits: fruits, first: 0)
        } else if pulled > 4, !isSpent {
            let share = min(1, pulled / Self.reach)
            MovingPaper(start: .distantPast, size: Self.size, units: SliceMotion.units, isStill: { _ in true }) { stage, _ in
                stage.faded(Ease.part(share, 0.15, 0.45)) {
                    SliceMotion.draw(SliceMotion.pose(pulled: reduceMotion ? 0 : share), fruits: fruits, scale: Ease.mix(0.5, 1, Ease.out(Ease.part(share, 0, 0.3))), in: $0)
                }
            }
            .frame(width: Self.size * 2, height: Self.size * 2)
            .frame(width: Self.size, height: Self.size)
        }
    }
    #else
    func body(content: Content) -> some View { content.refreshable { await refresh() } }
    #endif
}

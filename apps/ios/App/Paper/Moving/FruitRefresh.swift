import SwiftUI

extension View {
    /// Pull to refresh that cuts a fruit as far as the page is pulled. Goes on the scroll view itself.
    /// `inset` is how far its page runs up under the clock and buttons.
    func fruitRefreshable(inset: CGFloat = 0, _ refresh: @escaping @MainActor () async -> Void) -> some View { modifier(FruitRefresh(inset: inset, refresh: refresh)) }
}

/// The system still does the pulling, so its feel, its haptic and its VoiceOver action stay. Only its spinner is hidden.
private struct FruitRefresh: ViewModifier {
    let inset: CGFloat
    let refresh: @MainActor () async -> Void

    #if os(iOS)
    private static let size: CGFloat = 48
    /// How far a page is pulled before it refreshes.
    private static let reach = 110.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulled = 0.0
    @State private var started: Date?
    @State private var ended: Date?
    /// This pull has refreshed already, and its page is still coming back up.
    @State private var isSpent = false

    init(inset: CGFloat, refresh: @escaping @MainActor () async -> Void) {
        self.inset = inset
        self.refresh = refresh
        _ = Self.hidesSpinner
    }

    private static let hidesSpinner: Void = { UIRefreshControl.appearance().tintColor = .clear }()

    func body(content: Content) -> some View {
        content
            .refreshable {
                (started, ended, isSpent) = (Date(), nil, true)
                await refresh()
                let now = Date()
                ended = now
                Task {
                    try? await Task.sleep(for: .seconds(SliceMotion.drop))
                    if ended == now { (started, ended) = (nil, nil) }
                }
            }
            .onScrollGeometryChange(for: Double.self) { max(0, -($0.contentOffset.y + $0.contentInsets.top)) } action: { _, now in
                pulled = now
                if now < 4 { isSpent = false }
            }
            .overlay(alignment: .top) {
                ZStack { fruit.transition(.identity) }
                    .frame(width: Self.size, height: Self.size)
                    .offset(y: inset + (started == nil ? min(6, pulled - Self.size - 6) : 6))
                    .accessibilityHidden(true)
            }
    }

    @ViewBuilder
    private var fruit: some View {
        if let started {
            SliceScene(size: Self.size, since: started.addingTimeInterval(-SliceMotion.pulled), ended: ended, first: 0)
        } else if pulled > 4, !isSpent {
            let share = min(1, pulled / Self.reach)
            MovingPaper(start: .distantPast, size: Self.size, units: SliceMotion.units, isStill: { _ in true }) { stage, _ in
                stage.faded(Ease.part(share, 0.15, 0.45)) {
                    SliceMotion.draw(SliceMotion.pose(pulled: reduceMotion ? 0 : share), scale: Ease.mix(0.5, 1, Ease.out(Ease.part(share, 0, 0.3))), in: $0)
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

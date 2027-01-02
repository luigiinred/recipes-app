import RecipeKit
import SwiftUI

extension View {
    /// The found recipe's menu from a long press, each choice as a VoiceOver action, and on iPhone and iPad a swipe right to save or left to mark it viewed.
    func foundActions(_ found: FoundRecipe, swipes: Bool) -> some View { modifier(FoundGestures(found: found, swipes: swipes)) }
}

private struct FoundGestures: ViewModifier {
    private let finds = Finds()
    @EnvironmentObject private var loader: FeedLoader
    let found: FoundRecipe
    let swipes: Bool
    @State private var planning = false

    #if os(iOS)
    @State private var offset: CGFloat = 0
    private let threshold: CGFloat = 90
    #endif

    init(found: FoundRecipe, swipes: Bool) {
        self.found = found
        self.swipes = swipes
    }

    private var drags: Bool {
        #if os(iOS)
        !swipes
        #else
        true
        #endif
    }

    private var post: FeedEntry? { if case .post(let entry) = found.origin { entry } else { nil } }

    func body(content: Content) -> some View {
        content
            #if os(iOS)
            .offset(x: offset)
            .background { if swipes, offset != 0 { swipeBackground } }
            .gesture(HorizontalPan(isEnabled: swipes) { offset = post == nil ? max(0, $0) : $0 } ended: { ended($0) })
            .sensoryFeedback(.impact(weight: .light), trigger: abs(offset) > threshold)
            #endif
            .contextMenu { FoundActions(found: found, planning: $planning) }
            .panel(isPresented: $planning) { PlanFoundSheet(found: found) }
            .modifier(Dragging(found: found, drags: drags))
            .accessibilityActions {
                if finds.state(of: found) == .idle { Button("Save to My Recipes") { finds.save(found) } }
                Button("Add to Up Next") { finds.queue(found) }
                Button("Add to Plan") { planning = true }
                if let post { Button(loader.isViewed(post) ? "Mark as New" : "Mark as Viewed") { toggleViewed(post) } }
            }
    }

    private func toggleViewed(_ post: FeedEntry) {
        if loader.isViewed(post) { loader.markNew([post.id]) } else { loader.markViewed([post.id]) }
    }

    #if os(iOS)
    private func ended(_ translation: CGFloat) {
        if translation < -threshold, let post { toggleViewed(post) } else if translation > threshold, finds.state(of: found) == .idle { finds.save(found) }
        withAnimation(Motion.turn) { offset = 0 }
    }

    private var swipeBackground: some View {
        HStack {
            if offset > 0 {
                Image(systemName: finds.state(of: found) == .idle ? "plus" : "checkmark").padding(.leading, 24)
                Spacer()
            } else {
                Spacer()
                Image(systemName: post.map(loader.isViewed) == true ? "circle" : "checkmark.circle").padding(.trailing, 24)
            }
        }
        .appFont(.title3, weight: .semibold)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.well, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        .opacity(min(1, abs(offset) / threshold))
    }
    #endif
}

/// Drops onto the plan or Up Next by its web address.
private struct Dragging: ViewModifier {
    let found: FoundRecipe
    /// Off where a sideways swipe does something, on a touch screen.
    let drags: Bool

    func body(content: Content) -> some View {
        if let address = found.address, drags {
            content.draggable(BoardCard.web(address, found.title)) {
                Text(found.title).appFont(.subheadline, weight: .semibold).lineLimit(2).padding(12).frame(width: 220, alignment: .leading)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
            }
        } else {
            content
        }
    }
}

#if os(iOS)
/// A pan that only starts when the finger moves sideways, so vertical scrolling stays with the scroll view.
private struct HorizontalPan: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let changed: (CGFloat) -> Void
    let ended: (CGFloat) -> Void

    init(isEnabled: Bool, changed: @escaping (CGFloat) -> Void, ended: @escaping (CGFloat) -> Void) {
        self.isEnabled = isEnabled
        self.changed = changed
        self.ended = ended
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.isEnabled = isEnabled
        pan.delegate = context.coordinator
        return pan
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let x = recognizer.translation(in: recognizer.view).x
        switch recognizer.state {
        case .changed: changed(x)
        case .ended, .cancelled, .failed: ended(x)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y) * 1.5
        }
    }
}
#endif

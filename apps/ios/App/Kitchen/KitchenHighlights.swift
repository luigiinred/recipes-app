import RecipeKit
import SwiftUI

/// One page of the Kitchen's top, ready to draw.
struct KitchenPage: Identifiable {
    let id: Highlights.Kind
    let dish: KitchenDish
    let look: DishLook
}

extension Highlights.Kind {
    /// Its switch in Edit Kitchen, and its name to VoiceOver.
    var title: String {
        switch self {
        case .now: "Next Meal"
        case .leftOff: "Where You Left Off"
        case .upNext: "Up Next"
        case .site: "New from Sites"
        case .makeAgain: "Make It Again"
        }
    }

    static let switches: [Highlights.Kind] = [.now, .leftOff, .upNext, .makeAgain]
}

/// A place in the row of pages. The first page is repeated after the last, so going past the end comes around to it.
private enum PageSlot: Hashable {
    case page(Highlights.Kind)
    case around
}

/// The pages at the top of the Kitchen. Each slides as one piece in its own color; the dots stay put.
/// They turn by themselves, except while someone is busy with them or would rather they didn't.
struct KitchenHighlights<RecipeMenu: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.referenceDate) private var fixedNow
    /// Off only where a test needs a page to stay.
    @AppStorage("kitchenTurnsItself") private var mayTurn = true
    @State private var isSwapping = false
    @State private var position = ScrollPosition(idType: PageSlot.self)
    /// On its way from the last page to the first one's copy.
    @State private var isGoingAround = false
    @State private var isVisible = false
    /// Turns someone made, which are felt; the ones the pages make themselves aren't.
    @State private var turns = 0
    /// Only a finger changes the page from here; jumps pass over the pages between.
    @State private var isDragged = false
    @State private var travel = PagerTravel()
    @FocusState private var isFocused: Bool
    let pages: [KitchenPage]
    @Binding var showing: Highlights.Kind
    let style: NextMealView.Style
    let width: CGFloat
    let now: Date
    let insets: EdgeInsets
    let margin: CGFloat
    var room: BandRoom?
    var isPaused = false
    @ViewBuilder let recipeMenu: (Recipe) -> RecipeMenu

    private var slots: [(id: PageSlot, page: KitchenPage)] {
        pages.map { (.page($0.id), $0) } + (pages.count > 1 ? [(.around, pages[0])] : [])
    }

    private var turnsItself: Bool {
        mayTurn && pages.count > 1 && isVisible && !isPaused && !isDragged && !isFocused && !pages[index].dish.showsTimer
            && !reduceMotion && !isVoiceOverOn && scenePhase == .active && fixedNow == nil
    }

    private struct Dwell: Equatable {
        let page: Highlights.Kind
        let isOn: Bool
    }

    private var index: Int { pages.firstIndex { $0.id == showing } ?? 0 }
    /// Beside a photo the dots go under the words, as they'd vanish over a pale plate.
    private var shift: CGFloat { (style.isWide ? WideBand.picture(in: width, words: WideBand.words(at: typeSize)) / 2 : 0) - (style.isSide ? 0 : insets.trailing / 2) }

    var body: some View {
        ZStack(alignment: .bottom) {
            scroller
            if pages.count > 1 { dots }
        }
        .onKeyPress(.leftArrow) { step(-1) }
        .onKeyPress(.rightArrow) { step(1) }
        .haptic(.tick, trigger: turns)
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
        .task(id: Dwell(page: showing, isOn: turnsItself)) {
            guard turnsItself, (try? await Task.sleep(for: .seconds(7))) != nil else { return }
            turn(to: index + 1, with: .smooth(duration: 0.7))
        }
    }

    /// Keeps a page to its own width, but lets a pulled photo grow past the top.
    private var column: some Shape { Rectangle().size(width: width, height: 4000).offset(y: -2000) }

    private var scroller: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(slots, id: \.id) { slot, page in
                    NextMealView(dish: page.dish, look: page.look, style: style, now: now, insets: insets, margin: margin, room: room)
                        .frame(width: width)
                        .frame(maxHeight: .infinity)
                        .clipShape(column)
                        .modifier(PageMenu(recipe: page.dish.recipe, isCooking: page.dish.showsTimer, menu: recipeMenu))
                        .accessibilityHidden(slot != .page(showing))
                        .transformEnvironment(\.recipeZoom) { if slot == .around { $0 = nil } }
                }
            }
            .scrollTargetLayout()
            .fixedSize(horizontal: false, vertical: true)
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition($position)
        .onAppear { settle() }
        .onChange(of: width) { settle() }
        .onChange(of: pages.map(\.id)) { settle() }
        .onChange(of: showing) { if !isDragged, !isGoingAround { position.scrollTo(id: PageSlot.page(showing)) } }
        .onScrollPhaseChange { _, phase in
            isDragged = phase == .tracking || phase == .interacting || phase == .decelerating
            if isDragged { isGoingAround = false }
            if phase == .idle, pages.count > 1, Int((travel.offset / max(width, 1)).rounded()) == pages.count { settle() }
        }
        .onScrollGeometryChange(for: Int.self) { Int(($0.contentOffset.x / max($0.containerSize.width, 1)).rounded()) } action: { _, index in
            guard isDragged, slots.indices.contains(index), slots[index].page.id != showing else { return }
            showing = slots[index].page.id
            turns += 1
        }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { travel.offset = $1 }
        .scrollIndicators(.hidden)
        .scrollDisabled(pages.count < 2)
        .scrollClipDisabled()
        .frame(width: width)
        .clipShape(column)
        .opacity(isSwapping ? 0 : 1)
        .background { ReflectedPhoto(band: pages[index].look.band, reflection: pages[index].look.reflection) }
    }

    // MARK: Dots

    private var dots: some View {
        HStack(spacing: 9) {
            ForEach(pages) { page in
                Circle().opacity(page.id == showing ? 1 : 0.6).frame(width: 7, height: 7)
            }
        }
        .animation(reduceMotion ? Motion.reduced : Motion.turn, value: showing)
        .modifier(PagerTint(colors: slots.map(\.page.look.label), width: width, shift: shift, travel: travel))
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .overlay {
            HStack(spacing: 0) {
                Color.clear.contentShape(Rectangle()).onTapGesture { step(-1) }
                Color.clear.contentShape(Rectangle()).onTapGesture { step(1) }
            }
        }
        .background(pages[index].look.label.opacity(isFocused ? 0.18 : 0), in: Capsule())
        // The tint behind the dots is as wide as every page.
        .contentShape(.accessibility, Rectangle())
        .accessibilityElement()
        .accessibilityLabel("Highlights")
        .accessibilityValue("Page \(index + 1) of \(pages.count), \(pages[index].id.title)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(1)
            case .decrement: step(-1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("kitchen.pages")
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .padding(.bottom, style.isSide ? 12 : Radius.page + 8)
        .offset(x: shift)
    }

    @discardableResult
    private func step(_ by: Int) -> KeyPress.Result {
        guard slots.indices.contains(index + by) else { return .ignored }
        turns += 1
        guard reduceMotion else {
            turn(to: index + by, with: Motion.turn)
            return .handled
        }
        let next = slots[index + by].page.id
        withAnimation(.easeIn(duration: 0.1)) { isSwapping = true } completion: {
            showing = next
            withAnimation(.easeOut(duration: 0.1)) { isSwapping = false }
        }
        return .handled
    }

    private func turn(to next: Int, with animation: Animation) {
        guard slots.indices.contains(next) else { return }
        isGoingAround = slots[next].id == .around
        withAnimation(animation) {
            showing = slots[next].page.id
            if isGoingAround { position.scrollTo(id: PageSlot.around) }
        }
    }

    /// Goes straight to the page that's showing, which from the first page's copy looks like nothing moved.
    private func settle() {
        isGoingAround = false
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { position.scrollTo(id: PageSlot.page(showing)) }
    }
}

/// Kept out of the pager's own state, so a swipe redraws only the dots.
@Observable
private final class PagerTravel {
    var offset: CGFloat = 0
}

/// Fills its content with the color of whichever page is behind each part of it.
private struct PagerTint: ViewModifier {
    let colors: [Color]
    let width: CGFloat
    /// How far the content is from the middle of the page.
    let shift: CGFloat
    let travel: PagerTravel

    func body(content: Content) -> some View {
        content.opacity(0).overlay {
            HStack(spacing: 0) {
                ForEach(colors.indices, id: \.self) { Rectangle().fill(colors[$0]).frame(width: width) }
            }
            .fixedSize(horizontal: true, vertical: false)
            .offset(x: CGFloat(colors.count - 1) * width / 2 - shift - travel.offset)
            .allowsHitTesting(false)
        }
        .mask { content }
    }
}

/// The recipe's usual menu, with its picture rather than the whole band lifted off the page.
private struct PageMenu<Menu: View>: ViewModifier {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var cook: CookSession
    let recipe: Recipe?
    let isCooking: Bool
    let menu: (Recipe) -> Menu

    func body(content: Content) -> some View {
        if let recipe {
            content.contextMenu {
                if isCooking { Button("Stop Cooking", systemImage: "stop.circle") { cook.finish() } }
                menu(recipe)
            } preview: {
                RecipeImageView(recipe: recipe).frame(width: 280, height: 210).environmentObject(library)
            }
        } else {
            content
        }
    }
}

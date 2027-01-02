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

/// The pages at the top of the Kitchen. Each slides as one piece in its own color; the dots stay put.
struct KitchenHighlights<RecipeMenu: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isSwapping = false
    @State private var position = ScrollPosition(idType: Highlights.Kind.self)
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
    @ViewBuilder let recipeMenu: (Recipe) -> RecipeMenu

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
        .sensoryFeedback(.selection, trigger: showing)
    }

    /// Keeps a page to its own width, but lets a pulled photo grow past the top.
    private var column: some Shape { Rectangle().size(width: width, height: 4000).offset(y: -2000) }

    private var scroller: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(pages) { page in
                    NextMealView(dish: page.dish, look: page.look, style: style, now: now, insets: insets, margin: margin, room: room)
                        .frame(width: width)
                        .frame(maxHeight: .infinity)
                        .clipShape(column)
                        .modifier(PageMenu(recipe: page.dish.recipe, isCooking: page.dish.showsTimer, menu: recipeMenu))
                        .accessibilityHidden(page.id != showing)
                }
            }
            .scrollTargetLayout()
            .fixedSize(horizontal: false, vertical: true)
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition($position)
        .onAppear { position.scrollTo(id: showing) }
        .onChange(of: width) { position.scrollTo(id: showing) }
        .onChange(of: pages.map(\.id)) { position.scrollTo(id: showing) }
        .onChange(of: showing) { if !isDragged { position.scrollTo(id: showing) } }
        .onScrollPhaseChange { _, phase in isDragged = phase == .tracking || phase == .interacting || phase == .decelerating }
        .onScrollGeometryChange(for: Int.self) { Int(($0.contentOffset.x / max($0.containerSize.width, 1)).rounded()) } action: { _, index in
            if isDragged, pages.indices.contains(index) { showing = pages[index].id }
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
        .modifier(PagerTint(colors: pages.map(\.look.label), width: width, shift: shift, travel: travel))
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
        guard pages.indices.contains(index + by) else { return .ignored }
        let next = pages[index + by].id
        guard reduceMotion else {
            withAnimation(Motion.turn) { showing = next }
            return .handled
        }
        withAnimation(.easeIn(duration: 0.1)) { isSwapping = true } completion: {
            showing = next
            withAnimation(.easeOut(duration: 0.1)) { isSwapping = false }
        }
        return .handled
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

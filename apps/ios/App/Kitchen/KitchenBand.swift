import RecipeKit
import SwiftUI

/// A picture running into a band of color, with words on it. The dish and the first-recipe page are both one of these.
struct KitchenBand<Words: View, Photo: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let style: NextMealView.Style
    let look: DishLook
    /// Bars, and the sides the page keeps clear of.
    var insets = EdgeInsets()
    var margin: CGFloat = 20
    var room: BandRoom?
    @ViewBuilder let words: Words
    @ViewBuilder let photo: Photo
    var open: () -> Void = {}

    /// Under the buttons, with room for a row of page dots.
    private static var foot: CGFloat { 39 }

    var body: some View {
        switch style {
        case .wide(let height):
            WideBand(height: height, topClearance: insets.top + 12) {
                picture
                words
                    .padding(.leading, 28)
                    .padding(.trailing, margin)
                    .padding(.bottom, Self.foot)
            }
            .padding(.bottom, Radius.page)
            .background(look.band)
        default:
            let side: CGFloat? = if case .side(let height) = style { height } else { nil }
            TallBand(height: side ?? 446, photoRoom: side != nil ? 84 : typeSize.isAccessibilitySize ? 310 : 190,
                     room: side == nil && !typeSize.isAccessibilitySize ? room : nil, top: look.food == nil ? 0 : max(insets.top - 8, 24)) {
                picture
                words
                    .padding(.leading, margin + (side == nil ? 0 : insets.leading))
                    .padding(.trailing, side == nil ? margin : 14 + insets.trailing)
                    .padding(.bottom, side == nil ? Self.foot : max(insets.bottom, Self.foot + 4))
            }
            .padding(.bottom, side == nil ? Radius.page : 0)
            .background(look.band)
        }
    }

    private var picture: some View {
        Group {
            if let food = look.food {
                GeometryReader { space in
                    let size = min(max(min(space.size.height * 1.15, 214), 120), space.size.width * 0.7)
                    FoodArt(food, size: size, angle: look.tilt)
                        .position(x: space.size.width * (style.isWide ? 0.5 : 0.64), y: space.size.height / 2)
                }
            } else {
                // A photo fills past its frame, so it's held to the band before it fades.
                Color.clear.overlay { photo }.clipped().mask { fade }
            }
        }
        .id(look.dishID)
        .transition(.opacity)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .accessibilityHidden(true)
    }

    /// Fades the picture itself, so what shows through is the one layer of color behind it.
    @ViewBuilder
    private var fade: some View {
        if style.isWide {
            HStack(spacing: -1) {
                Color.black
                LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .leading, endPoint: .trailing).frame(width: 110)
            }
        } else {
            VStack(spacing: -1) {
                Color.black
                LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.72), location: 0.23),
                                       .init(color: .black.opacity(0.32), location: 0.44), .init(color: .black.opacity(0.07), location: 0.62),
                                       .init(color: .black.opacity(0), location: 1)],
                               startPoint: .top, endPoint: .bottom).frame(height: TallBand.fade + TallBand.settle)
            }
        }
    }
}

/// A button on a band: the main one is filled, the rest are quiet.
struct BandButton: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    var symbol: String?
    let look: DishLook
    let isMain: Bool

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        HStack(spacing: 8) {
            if let symbol { Image(systemName: symbol) }
            Text(title).lineLimit(1).minimumScaleFactor(0.8)
        }
        .appFont(.body, weight: .bold)
        .foregroundStyle(isMain ? look.onButton : look.label)
        .padding(.horizontal, 20)
        .frame(maxWidth: isLarge ? .infinity : isMain ? 260 : nil, minHeight: 50)
        .background(isMain ? look.button : look.quietButton, in: Capsule())
        .contentShape(Capsule())
    }
}

/// Keeps the tiles under the week clear of the buttons floating over the page's foot, by how tall the band is.
struct BandRoom: Equatable {
    /// The least photo above the words that still shows a dish.
    private static let least: CGFloat = 110
    private static let most: CGFloat = 520

    /// The tallest band that leaves the tiles above the buttons.
    let above: CGFloat
    /// The shortest that puts them below, when there isn't room for that.
    let below: CGFloat

    /// `tiles` is where they are on the page, and `buttons` the top of the buttons on the screen.
    init(tiles: ClosedRange<CGFloat>, buttons: CGFloat) {
        above = buttons - 12 - tiles.upperBound
        below = buttons + Self.buttonGap - Self.extraGap - tiles.lowerBound
    }

    private static let buttonGap: CGFloat = 55
    /// What the gap over the tiles grows by when they're below, so the buttons rest in it.
    static let extraGap: CGFloat = buttonGap - KitchenSpace.section

    func isBelow(band: CGFloat) -> Bool { band > above + 1 }

    func height(words: CGFloat) -> CGFloat {
        let needed = words + Self.least
        return needed <= above ? min(above, max(Self.most, needed)) : max(below, needed)
    }
}

private extension ProposedViewSize {
    /// What a taller page beside it asks this one to match.
    var finiteHeight: CGFloat { height.map { $0.isFinite ? $0 : 0 } ?? 0 }
}

/// A picture that fades out behind the words at the foot, which the band grows with.
private struct TallBand: Layout {
    static let fade: CGFloat = 84
    static let settle: CGFloat = 50

    let height: CGFloat
    /// What the picture keeps above the words.
    let photoRoom: CGFloat
    let room: BandRoom?
    /// Where a drawn food may start, clear of the bars. A photo starts at the top edge.
    let top: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 402, words = words(subviews, width)
        let usual = room?.height(words: words) ?? max(height, words + photoRoom)
        return CGSize(width: width, height: max(usual, proposal.finiteHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let words = words(subviews, bounds.width)
        let start = bounds.height - words
        let picture = top == 0 ? start + Self.settle : max(start - top + 8, 60)
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + top), proposal: ProposedViewSize(width: bounds.width, height: picture))
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + start), proposal: ProposedViewSize(width: bounds.width, height: words))
    }

    private func words(_ subviews: Subviews, _ width: CGFloat) -> CGFloat {
        subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
    }
}

/// A picture on the leading 48% and words beside it, clear of the bars above them.
private struct WideBand: Layout {
    let height: CGFloat
    let topClearance: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 984
        return CGSize(width: width, height: max(height, words(subviews, width).height + topClearance, proposal.finiteHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width * 0.48, height: bounds.height))
        let size = words(subviews, bounds.width)
        // Centered in what's left under the bars, so a one-line dish doesn't sink to the page.
        let y = topClearance + max((bounds.height - topClearance - size.height) / 2, 0)
        subviews[1].place(at: CGPoint(x: bounds.minX + bounds.width * 0.48, y: bounds.minY + y), proposal: ProposedViewSize(width: bounds.width * 0.52, height: size.height))
    }

    private func words(_ subviews: Subviews, _ width: CGFloat) -> CGSize {
        subviews[1].sizeThatFits(ProposedViewSize(width: width * 0.52, height: nil))
    }
}

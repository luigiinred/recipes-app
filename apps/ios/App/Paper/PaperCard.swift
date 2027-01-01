import RecipeKit
import SwiftUI

/// A recipe card without a photo: its food cut out on paper, over its title. The same size as a `PhotoCard`.
struct PaperCard<Detail: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.redactionReasons) private var redaction
    var kicker: String?
    let title: String
    let food: Food
    var paper: Paper?
    var angle: Angle = .zero
    var aspectRatio: CGFloat = 4 / 3
    @ViewBuilder let detail: Detail

    var body: some View {
        let paper = paper ?? food.paper
        let isLoading = redaction.contains(.placeholder)
        PaperCardLayout(art: food.bounds(turned: angle), aspectRatio: aspectRatio, stacks: typeSize.isAccessibilitySize) {
            FoodCanvas(food: food, angle: angle).opacity(isLoading ? 0 : 1)
            VStack(alignment: .leading, spacing: 4) {
                if let kicker, !kicker.isEmpty { Text(kicker).appFont(.caption, weight: .bold).textCase(.uppercase).lineLimit(1) }
                Text(title).appFont(.title3, weight: .bold).lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
                detail
            }
            .foregroundStyle(isLoading ? Color.primary : paper.label)
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(isLoading ? AnyShapeStyle(.well) : AnyShapeStyle(paper.fill))
        .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Places the food at the top right and the caption at the foot, lifting the food off the top edge before it can meet the title.
/// On an upright card the food is centered above the caption.
private struct PaperCardLayout: Layout {
    /// Where the food lies in its box. SwiftUI may run a layout off the main thread, so this is measured before.
    let art: CGRect
    let aspectRatio: CGFloat
    /// Largest text: the card grows so the food keeps its size above the title.
    let stacks: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 260, height: 0)).width
        let height = width / aspectRatio
        guard stacks else { return CGSize(width: width, height: height) }
        let caption = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        return CGSize(width: width, height: max(height, caption + height * 0.62))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let caption = subviews[1].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.maxY - caption), proposal: ProposedViewSize(width: bounds.width, height: caption))

        let height = bounds.width / aspectRatio
        let tight = bounds.height - caption < height * 0.58
        let room = bounds.height - caption - 6
        // A tall food shrinks rather than losing more than its tip past the top edge.
        let box: CGRect
        if aspectRatio < 1 {
            let size = min(bounds.width * 0.72, room * 0.9 / art.height)
            box = CGRect(x: bounds.midX - art.midX * size, y: bounds.minY + room / 2 - art.midY * size, width: size, height: size)
        } else {
            let size = min(height * (tight ? 0.67 : 0.77), room * 1.15 / art.height)
            let top = min(tight ? -14 : 2, room - art.maxY * size)
            box = CGRect(x: bounds.maxX - size - (tight ? 2 : 8), y: bounds.minY + top, width: size, height: size)
        }
        let canvas = box.width * FoodCanvas.bleed
        subviews[0].place(at: CGPoint(x: box.midX, y: box.midY), anchor: .center, proposal: ProposedViewSize(width: canvas, height: canvas))
    }
}

/// A tile that opens a place: a food pushed past its top right corner, a name, and an optional line under it.
struct PaperTile: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    var detail: String?
    let food: Food
    var paper: Paper?
    var height: CGFloat = 108
    var foodSize: CGFloat = 92
    var overhang = CGSize(width: 18, height: 18)
    var style: Font.TextStyle = .headline

    var body: some View {
        let paper = paper ?? food.paper
        Group {
            if typeSize.isAccessibilitySize {
                HStack(spacing: 12) {
                    words.padding(.vertical, 16)
                    Spacer(minLength: 0)
                    FoodArt(food, size: 72)
                }
                .padding(.leading, 16)
                .padding(.trailing, 8)
                .frame(maxWidth: .infinity, minHeight: 72)
            } else {
                words
                    .padding(16)
                    .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .bottomLeading)
                    .background(alignment: .topTrailing) { FoodArt(food, size: foodSize).offset(x: overhang.width, y: -overhang.height) }
            }
        }
        .foregroundStyle(paper.label)
        .background(paper.fill)
        .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).appFont(style, weight: .bold).lineLimit(typeSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.8)
            if let detail { Text(detail).appFont(.subheadline).lineLimit(1) }
        }
    }
}

/// A food on its paper, filling the frame it's given: a thumbnail, or the space a photo would take.
struct PaperPicture: View {
    @Environment(\.redactionReasons) private var redaction
    let food: Food
    var paper: Paper?
    var angle: Angle = .zero
    /// The food's box as a share of the shorter side.
    var scale: CGFloat = 0.8

    var body: some View {
        let isLoading = redaction.contains(.placeholder)
        Rectangle().fill(isLoading ? AnyShapeStyle(.well) : AnyShapeStyle((paper ?? food.paper).fill))
            .overlay {
                GeometryReader { space in
                    FoodArt(food, size: min(space.size.width, space.size.height) * scale, angle: angle)
                        .frame(width: space.size.width, height: space.size.height)
                        .opacity(isLoading ? 0 : 1)
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

/// A food in a circle of its paper, beside a heading or a planned meal.
struct FoodDisc: View {
    let food: Food
    var paper: Paper?
    var size: CGFloat = 28

    var body: some View {
        FoodCapsule(food: food, paper: paper, width: size, height: size)
    }
}

/// A strip of paper with its food at the top. As tall as it is wide, it's a disc.
struct FoodCapsule: View {
    let food: Food
    var paper: Paper?
    var width: CGFloat = 44
    var height: CGFloat = 44

    var body: some View {
        Capsule().fill((paper ?? food.paper).fill)
            .frame(width: width, height: height)
            .overlay(alignment: .top) { FoodArt(food, size: width * 0.9).padding(.top, width * 0.05) }
            .clipShape(Capsule())
            .accessibilityHidden(true)
    }
}

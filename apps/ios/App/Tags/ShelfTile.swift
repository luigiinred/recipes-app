import RecipeKit
import SwiftUI

/// A shelf: its food cut out on its paper, its name and how many recipes are on it.
struct ShelfTile: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let name: String
    let count: Int
    let style: ShelfStyle

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                HStack(spacing: 12) {
                    words(lines: 3).padding(.vertical, 16)
                    Spacer(minLength: 0)
                    FoodArt(style.food, size: 88)
                }
                .padding(.leading, 20)
                .padding(.trailing, 12)
                .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
            } else {
                // A name too long for one line gets two, and a smaller food to leave it room.
                ViewThatFits(in: .horizontal) {
                    tile(foodSize: 92, overhang: CGSize(width: 14, height: 24)) { words(lines: 1).fixedSize() }
                    tile(foodSize: 72, overhang: CGSize(width: 14, height: 22)) { words(lines: 2) }
                }
            }
        }
        .foregroundStyle(style.paper.label)
        .background(style.paper.fill)
        .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
    }

    private func words(lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name).appFont(.title3, weight: .bold).lineLimit(lines).multilineTextAlignment(.leading)
            Text(count, format: .number).appFont(.subheadline).monospacedDigit()
        }
    }

    private func tile(foodSize: CGFloat, overhang: CGSize, @ViewBuilder words: () -> some View) -> some View {
        words()
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, minHeight: 116, maxHeight: 116, alignment: .bottomLeading)
            .background(alignment: .topTrailing) { FoodArt(style.food, size: foodSize).offset(x: overhang.width, y: -overhang.height) }
    }
}

/// The cook's shelves as tiles to open, drop recipes on, nest and reorder. Past `limit` the rest wait behind Show All.
struct ShelfGrid: View {
    static let limit = 8

    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.openRecipesRoute) private var open
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StoredTagKinds private var kinds
    @State private var showsAll = false
    var limit = ShelfGrid.limit

    private var minimum: CGFloat {
        if typeSize.isAccessibilitySize { return 320 }
        #if os(iOS)
        return sizeClass == .regular ? 170 : 150
        #else
        return 170
        #endif
    }

    var body: some View {
        let shelves = kinds.shelves(in: library.categoryTree)
        let styles = ShelfStyle.assign(to: shelves, recipes: library.recipes)
        let shown = showsAll || shelves.count <= limit ? shelves : Array(shelves.prefix(limit))
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Shelves", accessory: shelves.count > limit ? toggle : nil)
                .categoryRootDrop()
            GridSection(title: nil, minimum: minimum, spacing: 12) {
                ForEach(shown) { shelf in
                    let count = RecipeCollection.category(shelf.path).filter(library.recipes).count
                    Button { open(.tag(shelf.path)) } label: {
                        ShelfTile(name: shelf.name, count: count, style: styles[shelf.path.lowercased()] ?? .plain)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(shelf.name), \(RecipesHomeView.countText(count))")
                    .accessibilityAddTraits(.isButton)
                    .lands(order: shown.firstIndex(of: shelf) ?? 0, once: "shelf.\(shelf.path)")
                    .categoryDragAndDrop(shelf.path, axis: .horizontal, cornerRadius: Radius.large)
                    .contextMenu {
                        if shelf.children.isEmpty {
                            Button("Show as Fact", systemImage: "text.magnifyingglass") { $kinds.show(shelf.name, asFact: true) }
                        }
                    }
                }
            }
        }
    }

    private var toggle: SectionHeader.Accessory {
        .init(title: showsAll ? "Show Less" : "Show All", symbol: "chevron.down", turned: showsAll,
              accessibilityLabel: showsAll ? "Show Fewer Shelves" : "Show All Shelves") {
            withAnimation(reduceMotion ? Motion.reduced : Motion.turn) { showsAll.toggle() }
        }
    }
}

/// Browse before the first recipes are in.
struct BrowseSkeleton: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    let margin: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            Text("Show me anything\nfor any meal\nin any time").appFont(.title, weight: .semibold).lineSpacing(8)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                ForEach(0..<4, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: Radius.large, style: .continuous).fill(.well).frame(height: 116)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<4, id: \.self) { _ in RecipeRow(recipe: .placeholder) }
            }
        }
        .padding(.horizontal, margin)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .loadingPlaceholder()
        .allowsHitTesting(false)
    }
}

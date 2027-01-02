import RecipeKit
import SwiftUI

/// Up to three favorites: one large, two small.
struct FavoritesMosaic<RecipeMenu: View>: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.openRecipesRoute) private var openRoute
    @Environment(\.dynamicTypeSize) private var typeSize
    let recipes: [Recipe]
    var linkBesideTitle = false
    let open: (UUID) -> Void
    @ViewBuilder let recipeMenu: (Recipe) -> RecipeMenu

    private static var height: CGFloat { 252 }
    private static var gap: CGFloat { 10 }

    var body: some View {
        let shown = Array(recipes.prefix(3))
        VStack(alignment: .leading, spacing: KitchenSpace.heading) {
            SectionHeader(title: HomeSection.favorites.title,
                          accessory: .init(title: "View All", accessibilityLabel: "View All Favorites") { openRoute(.collection(.favorites)) },
                          linkBesideTitle: linkBesideTitle)
            if typeSize.isAccessibilitySize {
                VStack(spacing: Self.gap) { ForEach(shown) { tile($0, isLarge: true).frame(minHeight: Self.height) } }
            } else if shown.count == 3 {
                Mosaic(gap: Self.gap) { ForEach(Array(shown.enumerated()), id: \.element.id) { tile($1, isLarge: $0 == 0) } }.frame(height: Self.height)
            } else {
                HStack(spacing: Self.gap) { ForEach(shown) { tile($0, isLarge: true) } }.frame(height: shown.count == 1 ? Self.height : 200)
            }
        }
        .animation(.snappy, value: shown.map(\.id))
    }

    private func tile(_ recipe: Recipe, isLarge: Bool) -> some View {
        let food = library.isLoaded && !library.hasImage(recipe.id) ? FoodMatcher.match(recipe) : nil
        return Button { open(recipe.id) } label: {
            Color.clear
                .overlay {
                    if let food {
                        Rectangle().fill(food.paper.fill).overlay(alignment: .topTrailing) {
                            FoodArt(food, size: isLarge ? 150 : 74, angle: Food.tilt(for: recipe.id)).padding(isLarge ? 12 : 4)
                        }
                    } else {
                        RecipeImageView(recipe: recipe)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    Text(recipe.title)
                        .appFont(isLarge ? .headline : .footnote, weight: .bold)
                        .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(food?.paper.label ?? .white)
                        .padding(isLarge ? 14 : 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 36)
                        .background { if food == nil { LinearGradient(colors: [.black.opacity(0), .black.opacity(0.68)], startPoint: .top, endPoint: .bottom) } }
                }
                .clipShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .recipeZoomSource(recipe.id, in: "favorite", cornerRadius: Radius.medium)
        .draggable(RecipeDragItem(id: recipe.id))
        .contextMenu { recipeMenu(recipe) }
        .lands(once: "favorite.\(recipe.id)", tilt: -3)
    }
}

private struct Mosaic: Layout {
    let gap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let large = (bounds.width - gap) * 0.62, small = bounds.width - gap - large, half = (bounds.height - gap) / 2
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: large, height: bounds.height))
        for index in subviews.indices.dropFirst() {
            subviews[index].place(at: CGPoint(x: bounds.minX + large + gap, y: bounds.minY + CGFloat(index - 1) * (half + gap)), proposal: ProposedViewSize(width: small, height: half))
        }
    }
}

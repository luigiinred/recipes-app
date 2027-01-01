import RecipeKit
import SwiftUI

/// A recipe's photo, or its food on paper when it has none.
struct RecipeImageView: View {
    @EnvironmentObject private var library: RecipeLibrary
    let recipe: Recipe
    /// The food's largest size where the picture leads the page, and where it lands as the page opens.
    var heroFoodSize: CGFloat?
    /// The parts of the picture that bars, a sidebar or a button cover; the food is centered clear of them.
    var heroInsets = EdgeInsets()

    @State private var loaded: CGImage?
    /// Stays true while a photo just added loads, so it fades in over the paper.
    @State private var showedPaper = false

    private var hasPaper: Bool { library.isLoaded && !library.hasImage(recipe.id) }

    var body: some View {
        let image = library.cachedThumbnail(for: recipe.id) ?? loaded
        ZStack {
            if hasPaper || showedPaper { paper } else { Rectangle().fill(.well) }
            if let image, !hasPaper {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            }
        }
        .animation(showedPaper ? Motion.settle : nil, value: image == nil || hasPaper)
        .clipped()
        .onChange(of: hasPaper, initial: true) { _, paper in if paper { showedPaper = true } }
        .task(id: library.imageStamps[recipe.id]) {
            loaded = await library.loadThumbnail(for: recipe.id)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var paper: some View {
        let food = FoodMatcher.match(recipe)
        if let heroFoodSize {
            Rectangle().fill(food.paper.fill).overlay {
                GeometryReader { space in
                    FoodArt(food, size: min(heroFoodSize, space.size.width, space.size.height), angle: Food.tilt(for: recipe.id))
                        .lands()
                        .frame(width: space.size.width, height: space.size.height)
                }
                .padding(heroInsets)
            }
        } else {
            PaperPicture(food: food, angle: Food.tilt(for: recipe.id))
        }
    }
}

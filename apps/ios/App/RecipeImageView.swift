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

    private struct Request: Equatable {
        let id: UUID
        let stamp: Date?
        var isLarge = false
    }

    @Environment(\.displayScale) private var displayScale
    @State private var loaded: (photo: Request, image: CGImage)?
    @State private var isLarge = true
    /// Stays true while a photo just added loads, so it fades in over the paper.
    @State private var showedPaper = false

    private var hasPaper: Bool { library.isLoaded && !library.hasImage(recipe.id) }

    private var image: CGImage? {
        let cached = (isLarge ? nil : library.cachedThumbnail(for: recipe.id, size: .small)) ?? library.cachedThumbnail(for: recipe.id)
        guard let loaded, loaded.photo.id == recipe.id else { return cached }
        guard let cached else { return loaded.image }
        return loaded.photo.stamp == library.imageStamps[recipe.id] && loaded.image.width > cached.width ? loaded.image : cached
    }

    var body: some View {
        let image = self.image
        ZStack {
            Group { if hasPaper || showedPaper { paper } else { Rectangle().fill(.well) } }
                .onGeometryChange(for: Bool.self) { PhotoSize.filling(max($0.size.width, $0.size.height) * displayScale) == .large } action: { isLarge = $0 }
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
        .task(id: Request(id: recipe.id, stamp: library.imageStamps[recipe.id], isLarge: isLarge)) {
            let photo = Request(id: recipe.id, stamp: library.imageStamps[recipe.id])
            // A row has its large photo readied too, so the page it opens starts with its photo and color.
            for size in PhotoSize.allCases {
                guard let image = await library.loadThumbnail(for: recipe.id, size: size), !Task.isCancelled else { return }
                if isLarge || size == .small { loaded = (photo, image) }
            }
        }
        // A lazy list keeps the state of what scrolled away, which would hold on to every photo seen.
        .onDisappear { loaded = nil }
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

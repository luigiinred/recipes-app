import CoreTransferable
import RecipeKit
import SwiftUI
import UniformTypeIdentifiers

/// What a dragged recipe row carries, so a category can file it by id.
struct RecipeDragItem: Codable, Transferable {
    let id: UUID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .data)
    }
}

extension AppSettings {
    static var ratingStyle: RatingStyle {
        RatingStyle(rawValue: UserDefaults.standard.string(forKey: Key.ratingStyle) ?? "") ?? .favorites
    }
}

struct StarRatingView: View {
    @Environment(\.appAccent) private var accent
    let rating: Int?
    var size: CGFloat = 22
    var emptyColor = Color.secondary.opacity(0.5)
    var onChange: ((Int?) -> Void)?

    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...5, id: \.self) { star in
                let filled = star <= (rating ?? 0)
                Image(systemName: filled ? "star.fill" : "star")
                    .font(.system(size: size))
                    .foregroundStyle(filled ? accent : emptyColor)
                    .contentShape(Rectangle())
                    .onTapGesture { onChange?(rating == star ? nil : star) }
                    .symbolEffect(.bounce, value: rating == star)
            }
        }
        .animation(.snappy, value: rating)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rating")
        .accessibilityValue(rating.map { "\($0) of 5 stars" } ?? "Not rated")
        .accessibilityAdjustableAction { direction in
            guard let onChange else { return }
            let current = rating ?? 0
            switch direction {
            case .increment: onChange(min(current + 1, 5))
            case .decrement: onChange(current <= 1 ? nil : current - 1)
            @unknown default: break
            }
        }
    }
}

/// The liked-recipe and queue actions shared by context menus.
struct RecipeQuickActions: View {
    @EnvironmentObject private var library: RecipeLibrary
    let recipe: Recipe

    var body: some View {
        Button(recipe.isFavorite ? "Remove Favorite" : "Favorite", systemImage: recipe.isFavorite ? "heart.slash" : "heart") {
            Haptic.snap.play()
            Task { await library.setFavorite(recipe, !recipe.isFavorite) }
        }
        RatingMenu(recipe: recipe)
        Button(recipe.wantToCook ? "Remove from Up Next" : "Add to Up Next", systemImage: recipe.wantToCook ? "minus.circle" : "text.line.first.and.arrowtriangle.forward") {
            Haptic.snap.play()
            Task { await library.setQueued(recipe, !recipe.wantToCook) }
        }
    }
}

/// Swipe a recipe row left for Up Next, Favorite and, when turned on in Settings, Delete. The buttons stay open until tapped.
/// Inside a category, Remove Tag takes the recipe out of it.
struct RecipeSwipeActions: ViewModifier {
    @Environment(\.appAccent) private var accent
    @EnvironmentObject private var library: RecipeLibrary
    @AppStorage(AppSettings.Key.ratingStyle) private var styleRaw = RatingStyle.favorites.rawValue
    @AppStorage(AppSettings.Key.showDeleteSwipe) private var showsDelete = false
    @State private var confirmingDelete = false
    let recipe: Recipe
    var category: String?

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if let category {
                    Button { Task { await library.removeTags(recipe, in: category) } } label: {
                        Label("Remove Tag", systemImage: "tag.slash")
                    }
                    .tint(.gray)
                }
                if showsDelete {
                    Button { confirmingDelete = true } label: { Label("Delete", systemImage: "trash") }
                        .tint(.red)
                }
                if (RatingStyle(rawValue: styleRaw) ?? .favorites) == .favorites {
                    Button {
                        Haptic.snap.play()
                        Task { await library.setFavorite(recipe, !recipe.isFavorite) }
                    } label: {
                        Label(recipe.isFavorite ? "Unfavorite" : "Favorite", systemImage: recipe.isFavorite ? "heart.slash" : "heart")
                    }
                    .tint(accent)
                }
                Button {
                    Haptic.snap.play()
                    Task { await library.setQueued(recipe, !recipe.wantToCook) }
                } label: {
                    Label("Up Next", systemImage: recipe.wantToCook ? "text.badge.minus" : "text.badge.plus")
                }
                .tint(.orange)
                .accessibilityLabel(recipe.wantToCook ? "Remove from Up Next" : "Add to Up Next")
            }
            .confirmationDialog("Delete “\(recipe.title)”?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete Recipe", role: .destructive) { Task { await library.delete(recipe) } }
            } message: {
                Text("This can't be undone. The recipe and its photo are removed from all your devices.")
            }
    }
}

extension View {
    func recipeSwipeActions(for recipe: Recipe, removingTagFrom category: String? = nil) -> some View {
        modifier(RecipeSwipeActions(recipe: recipe, category: category))
    }
}

extension View {
    /// Lets rows in a plain scroll view swipe, where the system can; elsewhere their menus hold the same actions.
    @ViewBuilder
    func swipeActionsOutsideLists() -> some View {
        #if os(iOS)
        if #available(iOS 27.0, *) { swipeActionsContainer() } else { self }
        #else
        self
        #endif
    }
}

struct RatingMenu: View {
    @EnvironmentObject private var library: RecipeLibrary
    let recipe: Recipe

    var body: some View {
        Menu("Rate", systemImage: recipe.rating == nil ? "star" : "star.fill") {
            ForEach((1...5).reversed(), id: \.self) { stars in
                Button {
                    Haptic.tick.play()
                    Task { await library.setRating(recipe, stars) }
                } label: {
                    if recipe.rating == stars { Label("\(stars) Stars", systemImage: "checkmark") } else { Text("\(stars) \(stars == 1 ? "Star" : "Stars")") }
                }
            }
            if recipe.rating != nil {
                Divider()
                Button("Clear Rating", systemImage: "star.slash") {
                    Haptic.tick.play()
                    Task { await library.setRating(recipe, nil) }
                }
            }
        }
    }
}

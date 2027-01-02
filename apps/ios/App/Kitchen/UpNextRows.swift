import RecipeKit
import SwiftUI

/// The first few things waiting to be cooked, as short rows.
struct UpNextRows<RecipeMenu: View>: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var cook: CookSession
    @Environment(\.openRecipesRoute) private var openRoute
    let limit: Int
    var columns = 1
    var linkBesideTitle = false
    let open: (UUID) -> Void
    @ViewBuilder let recipeMenu: (Recipe) -> RecipeMenu

    var body: some View {
        let items = library.upNext.prefix(limit)
        VStack(alignment: .leading, spacing: KitchenSpace.heading) {
            SectionHeader(title: HomeSection.upNext.title,
                          accessory: .init(title: "View All", accessibilityLabel: "View All of Up Next") { openRoute(.plan) }, linkBesideTitle: linkBesideTitle)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 40, alignment: .top), count: columns), spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    VStack(spacing: 0) {
                        row(item).slidesIn(once: "upNext.\(item.id)")
                        if index + columns < items.count { Divider().padding(.leading, 70) }
                    }
                    .transition(.asymmetric(insertion: .identity, removal: .opacity))
                }
            }
            .padding(.vertical, -8)
        }
        .animation(.snappy, value: items.map(\.id))
    }

    @ViewBuilder
    private func row(_ item: UpNextItem) -> some View {
        switch item {
        case .recipe(let recipe):
            Button { open(recipe.id) } label: {
                ShortRow(title: recipe.title, detail: recipe.totalMinutes.map(NextMeal.duration)) {
                    RecipeImageView(recipe: recipe)
                }
            }
            .buttonStyle(.plain)
            .recipeZoomSource(recipe.id, in: "upNext", cornerRadius: Radius.small)
            .recipeSwipeActions(for: recipe)
            .draggable(RecipeDragItem(id: recipe.id))
            .contextMenu {
                Button("Made It", systemImage: "checkmark.circle") { KitchenPlanner(library: library, cook: cook).madeIt(recipe) }
                Button("Cook", systemImage: "frying.pan") { cook.start(recipe) }.disabled(recipe.steps.isEmpty)
                Divider()
                recipeMenu(recipe)
            }
        case .note(let note):
            Button { open(note.id) } label: {
                ShortRow(title: note.title, detail: "Note") { PaperPicture(food: FoodMatcher.food(named: note.title) ?? .bowl) }
            }
            .buttonStyle(.plain)
            .contextMenu { Button("Remove from Up Next", systemImage: "minus.circle") { remove(item) } }
        }
    }

    private func remove(_ item: UpNextItem) {
        Task {
            await library.removeFromUpNext(item)
            ToastCenter.shared.show("Removed “\(item.title)” from Up Next", symbol: "minus.circle.fill") { await library.restoreToUpNext(item) }
        }
    }
}

/// A thumbnail, a name and a line, 72 tall.
struct ShortRow<Picture: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    var detail: String?
    @ViewBuilder let picture: Picture

    var body: some View {
        HStack(spacing: 14) {
            picture
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).appFont(.body, weight: .semibold).lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
                if let detail { Text(detail).appFont(.subheadline).foregroundStyle(.secondary) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 72)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

import RecipeKit
import SwiftUI

/// The end of a shelf: recipes from elsewhere in the library that belong on it.
struct ShelfOffer: View {
    static let shown = 3

    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.appearance) private var appearance
    @Environment(\.dynamicTypeSize) private var typeSize
    @StoredTagKinds private var kinds
    let recipes: [Recipe]
    let name: String
    let paper: Paper
    let isWide: Bool
    let open: (Recipe) -> Void
    let add: ([Recipe]) -> Void
    let decline: ([Recipe]) -> Void
    let seeAll: () -> Void

    private var shownRecipes: [Recipe] { Array(recipes.prefix(Self.shown)) }

    var body: some View {
        let stacks = typeSize.isAccessibilitySize
        VStack(alignment: .leading, spacing: 8) {
            if isWide, !stacks {
                HStack(alignment: .center, spacing: 16) {
                    heading
                    Spacer(minLength: 0)
                    if recipes.count > 1 { HStack(spacing: 10) { buttons }.fixedSize() }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 24), count: Self.shown), spacing: 0) { ForEach(shownRecipes, content: row) }
            } else {
                heading
                VStack(spacing: 0) {
                    ForEach(shownRecipes) { recipe in
                        if recipe.id != shownRecipes.first?.id { Divider() }
                        row(recipe)
                    }
                }
                if recipes.count > 1 {
                    if stacks { VStack(spacing: 10) { buttons } } else { HStack(spacing: 10) { buttons } }
                }
            }
        }
        .padding(16)
        .background(.well, in: RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Self.title(recipes.count, name: name)).appFont(.title3, weight: .bold).accessibilityAddTraits(.isHeader)
            Text("Already in your recipes, not on this shelf").appFont(.subheadline).foregroundStyle(.secondary)
        }
    }

    static func title(_ count: Int, name: String) -> String {
        let readsAsMany = count > 1 && name.split(separator: " ").count == 1
        return readsAsMany ? "\(count) more look like \(name.lowercased())" : "\(count) more could go in \(name)"
    }

    @ViewBuilder
    private func row(_ recipe: Recipe) -> some View {
        let picture = RecipeImageView(recipe: recipe).frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
        let words = VStack(alignment: .leading, spacing: 2) {
            Text(recipe.title).appFont(.body, weight: .semibold).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            Text(place(recipe)).appFont(.subheadline).foregroundStyle(.secondary)
        }
        HStack(spacing: 4) {
            Button { open(recipe) } label: {
                Group {
                    if typeSize.isAccessibilitySize { VStack(alignment: .leading, spacing: 8) { picture; words } } else { HStack(spacing: 12) { picture; words } }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { decline([recipe]) } label: {
                Image(systemName: "xmark").appFont(.footnote, weight: .bold).foregroundStyle(.secondary).frame(width: 40, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Don't Suggest \(recipe.title) for \(name)")
            Button { add([recipe]) } label: {
                Image(systemName: "plus")
                    .appFont(.body, weight: .bold)
                    .foregroundStyle(paper.label)
                    .frame(width: 44, height: 44)
                    .background(paper.fill, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add \(recipe.title) to \(name)")
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var buttons: some View {
        let count = recipes.count
        if count > Self.shown {
            button("See All \(count)", isMain: true, action: seeAll)
            button("Not These \(Self.shown)", isMain: false) { decline(shownRecipes) }
        } else {
            button("Add All \(count)", isMain: true) { add(recipes) }
            button("Not \(name)", isMain: false) { decline(recipes) }
        }
    }

    private func button(_ title: String, isMain: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .appFont(.body, weight: .bold)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity, minHeight: 46)
                .foregroundStyle(isMain ? appearance.canvas.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
                .background(isMain ? AnyShapeStyle(.primary) : AnyShapeStyle(.well), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func place(_ recipe: Recipe) -> String {
        let shelves = Set(kinds.shelves(in: library.categoryTree).map { $0.name.lowercased() })
        return HomeFilter.shelfNote(recipe, in: .all, shelves: shelves).map { "In \($0)" } ?? "Not on a shelf"
    }
}

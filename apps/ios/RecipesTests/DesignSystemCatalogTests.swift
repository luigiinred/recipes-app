#if os(iOS)
import Foundation
import RecipeKit
import SnapshotTesting
import SwiftUI
import Testing
import UIKit
@testable import Recipes

/// Renders each shared component, at the width the app uses it, into `Design/System/components` for the design system page.
/// Run with `bin/design-system.sh`; it is skipped in normal test runs.
@Suite("Design system catalog", .serialized, .enabled(if: ProcessInfo.processInfo.environment["DESIGN_CATALOG"] != nil))
@MainActor
struct DesignSystemCatalogTests {
    struct Entry: Encodable {
        let id: String
        let group: String
        let title: String
        let width: CGFloat
        let source: String
        let note: String
    }

    private static let phoneContent: CGFloat = 402 - 32
    private static let homeTile: CGFloat = (phoneContent - 12) / 2

    private static var drink: CocktailSummary {
        CocktailSummary(id: "11000", name: "Mojito", ingredients: ["White rum", "Lime", "Mint", "Sugar", "Soda water"])
    }

    private static var feedEntry: FeedEntry { SampleData.feedEntries[0] }

    private struct Item {
        let entry: Entry
        let view: AnyView
    }

    private static func item(_ id: String, _ group: String, _ title: String, width: CGFloat, source: String, note: String = "", @ViewBuilder _ view: () -> some View) -> Item {
        Item(entry: Entry(id: id, group: group, title: title, width: width, source: source, note: note), view: AnyView(view()))
    }

    private static var items: [Item] {
        let recipe = SampleData.shakshuka
        let header = SectionHeader.Accessory(title: "View All") {}
        return [
            item("card-hero", "Cards", "Hero card (Today, Up Next, Favorites)", width: phoneContent, source: "RecipesHomeView.swift · HeroCard",
                 note: "PhotoCard, 4:3, corner 24.") { HeroCard(pick: HeroPick(recipe: recipe, kicker: "Today")) },
            item("card-recipe", "Cards", "Recipe card (grids)", width: 260, source: "RecipeListView.swift · RecipeCard",
                 note: "PhotoCard, 4:3, corner 24.") { RecipeCard(recipe: recipe) },
            item("card-drink-shelf", "Cards", "Drink card in a shelf", width: 260, source: "DrinksView.swift · DrinkCard",
                 note: "Home and Drinks shelves use 260; the Drinks page uses 280.") { DrinkCard(drink: drink) },
            item("card-drink-grid", "Cards", "Drink card in a grid", width: homeTile, source: "DrinksView.swift · DrinkCard(aspectRatio: 1.2)") {
                DrinkCard(drink: drink, aspectRatio: 1.2)
            },
            item("card-feed", "Cards", "Feed post card", width: 260, source: "FeedStreamView.swift · FeedCard",
                 note: "FeedShelf is 260 wide (300 on iPad); FeedRow uses 240.") { FeedCard(entry: feedEntry, source: "Smitten Kitchen") },
            item("tile-page", "Tiles", "Home page tile", width: phoneContent, source: "RecipesHomeView.swift · HomePages",
                 note: "PaperTile: 108 tall, corner 24, 10 apart, two or three to a row.") { HomePages(pages: [.planPage, .groceriesPage]) },
            item("tile-tag", "Tiles", "Tag tile", width: 84, source: "RecipesHomeView.swift · TagTile",
                 note: "Minimum 84 wide, 16 apart.") {
                TagTile(title: "Dinner", collection: .category("Dinner"), count: 12, width: 84)
            },
            item("tile-folder", "Tiles", "Folder tile", width: phoneContent, source: "RecipeListView.swift · FolderTile",
                 note: "Corner 16, padding 16.") {
                FolderTile(route: .allRecipes, title: "All Recipes", detail: "7 recipes", symbol: "book.closed")
            },
            item("tile-mealie", "Tiles", "Mealie server tile", width: 260, source: "DiscoverView.swift · MealieServerTile") {
                MealieServerTile(title: "mealie.example.com", detail: "142 recipes", symbol: "server.rack")
            },
            item("row-recipe", "Rows", "Recipe row", width: phoneContent, source: "RecipeListView.swift · RecipeRow",
                 note: "ThumbnailRow: 64 thumbnail, 14 gap, 8 vertical padding.") { RecipeRow(recipe: recipe) },
            item("row-feed", "Rows", "Feed post row", width: phoneContent, source: "FeedStreamView.swift · FeedEntryRow") {
                FeedEntryRow(entry: feedEntry)
            },
            item("row-server", "Rows", "Mealie server row", width: phoneContent, source: "MealieSettingsPage.swift · MealieServerRow") {
                List { MealieServerRow(name: "mealie.example.com", detail: "Syncing · timmy", isSyncServer: true) }
                    .frame(height: 88).scrollDisabled(true)
            },
            item("chip-tag", "Chips", "Tag chip", width: 140, source: "TagEditor.swift · TagChip", note: "12 × 6 padding, capsule.") {
                Text("Dinner").appFont(.subheadline, weight: .medium).tagChip().fixedSize()
            },
            item("chip-filter", "Chips", "Filter chip, off", width: 140, source: "FilterChip.swift · FilterChip") {
                FilterChip(title: "Rum") {}.fixedSize()
            },
            item("chip-filter-on", "Chips", "Filter chip, on", width: 140, source: "FilterChip.swift · FilterChip(selected:)") {
                FilterChip(title: "Rum", selected: true) {}.fixedSize()
            },
            item("header-section", "Headers", "Section header (the one standard heading)", width: phoneContent, source: "SectionHeader.swift · SectionHeader") {
                SectionHeader(title: "Favorites", accessory: header)
            },
            item("loading-rows", "Loading", "Recipe rows skeleton", width: phoneContent, source: "Shimmer.swift · RecipeRowsSkeleton") {
                RecipeRowsSkeleton(count: 2).frame(height: 170, alignment: .top).clipped()
            },
            item("loading-drinks", "Loading", "Drink grid skeleton", width: phoneContent, source: "DrinksView.swift · DrinkCardGridSkeleton") {
                DrinkCardGridSkeleton().frame(height: 260, alignment: .top).clipped()
            },
        ]
    }

    private static var directory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Design/System/components")
    }

    struct Catalog: Encodable {
        let themes: [[String: String]]
        let components: [Entry]
    }

    private static let themes: [ColorTheme] = [.classic, .paper, .tomato, .pear, .blueberry, .plum]

    @Test("render every component in every theme")
    func render() throws {
        MascotCast.deterministic = true
        UIView.setAnimationsEnabled(false)
        try FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
        let keys = [AppSettings.Key.appearance, AppSettings.Key.colorTheme]
        let saved = keys.map { SampleData.defaults.object(forKey: $0) }
        defer { for (key, value) in zip(keys, saved) { SampleData.defaults.set(value, forKey: key) } }
        SampleData.defaults.set(Appearance.system.rawValue, forKey: AppSettings.Key.appearance)
        for theme in Self.themes {
            SampleData.defaults.set(theme.rawValue, forKey: AppSettings.Key.colorTheme)
            for item in Self.items { try render(item, theme: theme) }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let themes = Self.themes.map { ["id": $0.rawValue, "title": $0.title] }
        try encoder.encode(Catalog(themes: themes, components: Self.items.map(\.entry)))
            .write(to: Self.directory.appendingPathComponent("catalog.json"))
    }

    private func render(_ item: Item, theme: ColorTheme) throws {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let view = item.view
                .frame(maxWidth: item.entry.width)
                .withSampleEnvironment()
                .themedCanvas()
            let traits = UITraitCollection(traitsFrom: [
                UITraitCollection(userInterfaceIdiom: .phone), UITraitCollection(displayScale: 3),
                UITraitCollection(horizontalSizeClass: .compact), UITraitCollection(userInterfaceStyle: style),
            ])
            // Photo cards size by aspect ratio, so measure them at their width instead of letting them fit.
            let measured = UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: item.entry.width, height: 2000))
            _ = verifySnapshot(
                of: AnyView(view),
                as: .wait(for: 0.4, on: .image(drawHierarchyInKeyWindow: true, layout: .fixed(width: ceil(measured.width), height: ceil(measured.height)), traits: traits)),
                named: "\(theme.rawValue)-\(style == .dark ? "dark" : "light")",
                record: .all,
                snapshotDirectory: Self.directory.path,
                testName: item.entry.id
            )
        }
    }
}
#endif

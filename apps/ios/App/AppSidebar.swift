import SwiftUI

enum AppSection: Hashable {
    case home, recipes, feeds, plan, groceries, discover, settings

    init(_ item: TabItem) {
        self = switch item {
        case .home: .home
        case .recipes: .recipes
        case .feeds: .feeds
        case .plan: .plan
        case .groceries: .groceries
        case .settings: .settings
        }
    }

    init(_ page: MainTab) { self.init(TabItem(page)) }

    init(_ destination: AppDestination) {
        self = switch destination {
        case .plan: .plan
        case .groceries: .groceries
        case .feeds: .feeds
        }
    }
}

/// The pages of the app, beside them on iPad and Mac. Tags and collections live in the Kitchen.
struct AppSidebar: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var discover: DiscoverController
    @EnvironmentObject private var feeds: FeedLoader
    @Environment(\.appAccent) private var accent
    @Environment(\.appearance) private var appearance
    @AppStorage(AppSettings.Key.tabOrder) private var tabOrderRaw = ""
    @Binding var section: AppSection?

    var body: some View {
        List(selection: $section) {
            Section {
                ForEach(AppSettings.tabs(tabOrderRaw).filter { $0 != .settings }) { item in
                    row(item.title, symbol: item.symbol, section: AppSection(item), badge: badge(for: item))
                }
            }
            Section {
                if !discover.sources.isEmpty {
                    row("Shared Recipes", symbol: "binoculars", section: .discover)
                }
                row("Settings", symbol: "gearshape", section: .settings)
            }
        }
        .listStyle(.sidebar)
        .accessibilityIdentifier("sidebar")
        #if os(macOS)
        .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
        #else
        .navigationSplitViewColumnWidth(210)
        // Solid, because pages run their photo and color beneath it.
        .scrollContentBackground(.hidden)
        .background { Rectangle().fill(.well).background(appearance.canvas ?? Color(.systemBackground)).ignoresSafeArea() }
        #endif
    }

    private func row(_ title: String, symbol: String, section: AppSection, badge: Text? = nil) -> some View {
        Label(title, systemImage: symbol)
            .lineLimit(1)
            .badge(badge)
            .listItemTint(accent)
            .tag(section)
    }

    /// New posts on Discover, and what's left to buy on Groceries; nothing shows at zero.
    private func badge(for item: TabItem) -> Text? {
        let count = switch item {
        case .feeds: feeds.items(for: library.feeds).count { !feeds.isViewed($0.entry) }
        case .groceries: library.groceries.count { !$0.isChecked }
        default: 0
        }
        guard count > 0 else { return nil }
        return Text(count > 99 ? "99+" : "\(count)")
    }
}

private struct SidebarVisibilityKey: EnvironmentKey {
    static let defaultValue: Binding<NavigationSplitViewVisibility>? = nil
}

extension EnvironmentValues {
    var sidebarVisibility: Binding<NavigationSplitViewVisibility>? {
        get { self[SidebarVisibilityKey.self] }
        set { self[SidebarVisibilityKey.self] = newValue }
    }
}

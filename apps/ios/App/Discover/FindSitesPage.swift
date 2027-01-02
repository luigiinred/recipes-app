import RecipeKit
import SwiftUI

extension PopularFeed.Kind {
    static let shelves: [Self] = [.weeknight, .baking, .vegetarian, .healthy, .asian, .latin, .mediterranean, .grilling, .publications, .reddit]

    var art: (food: Food, paper: Paper) {
        switch self {
        case .weeknight: (.farfalle, .tomato)
        case .baking: (.cookie, .radish)
        case .vegetarian: (.carrot, .berry)
        case .healthy: (.avocado, .carrot)
        case .asian: (.bowl, .lemon)
        case .latin: (.corn, .basil)
        case .mediterranean: (.tomato, .sky)
        case .grilling: (.steak, .pea)
        case .publications: (.pepper, .oat)
        case .reddit: (.garlic, .plum)
        }
    }
}

/// Everything to follow, by kind of cooking, by name or by address. With nobody followed yet, it's Discover itself.
struct FindSitesPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var discover: DiscoverController
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var sizeClass
    var isStart = false
    @State private var query: String
    @State private var finder: SiteFinder
    @State private var connecting: ConnectTarget?

    private struct ConnectTarget: Identifiable {
        let address: String
        var id: String { address }
    }

    init(isStart: Bool = false, query: String = "", finder: SiteFinder? = nil) {
        self.isStart = isStart
        _query = State(initialValue: query)
        _finder = State(initialValue: finder ?? SiteFinder())
    }

    private var text: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                #if os(macOS)
                TextField("Name or address", text: $query).textFieldStyle(.roundedBorder).onSubmit(check).frame(maxWidth: 420).padding(.top, 12)
                #endif
                if text.isEmpty { shelves } else { results }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .themedCanvas()
        .navigationTitle(text.isEmpty ? "" : "Find Sites")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Name or address")
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .onSubmit(of: .search, check)
        #endif
        .task(id: text) { await finder.look(for: text) }
        .panel(item: $connecting) { ConnectCookbookSheet(address: $0.address) }
    }

    private func check() { Task { await finder.check(text) } }

    private var shelves: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(isStart ? "What do you like to cook?" : "Find Sites").displayTitle().accessibilityAddTraits(.isHeader)
                Text(isStart ? "Follow a few sites. Their new recipes show up here." : "Their new recipes show up in Discover.")
                    .appFont(.body).foregroundStyle(.secondary)
            }
            if let following { NavigationLink { FollowingPage() } label: { LinkTile(symbol: "checkmark", title: following.title, detail: following.detail) }.buttonStyle(.plain) }
            LazyVGrid(columns: typeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: sizeClass == .regular ? 200 : 158, maximum: 260), spacing: 12)], spacing: 12) {
                ForEach(PopularFeed.Kind.shelves, id: \.self) { kind in
                    NavigationLink { SiteShelfPage(kind: kind) } label: { KindTile(kind: kind) }.buttonStyle(.plain)
                }
            }
        }
    }

    private var following: (title: String, detail: String)? {
        let sites = library.feeds.count, cookbooks = discover.sources.map(\.name)
        guard sites + cookbooks.count > 0 else { return nil }
        let parts = (sites > 0 ? [sites == 1 ? "1 site" : "\(sites) sites"] : [])
            + (cookbooks.count > 2 ? ["\(cookbooks.count) cookbooks"] : cookbooks)
        return ("Following \(sites + cookbooks.count)", parts.formatted(.list(type: .and)))
    }

    // MARK: Results

    @ViewBuilder
    private var results: some View {
        if let address = SiteFinder.address(in: text) {
            switch finder.answer {
            case .site(let site): SiteRow(site: site)
            case .cookbook(let server):
                VStack(alignment: .leading, spacing: 12) {
                    Text("This is a Mealie cookbook").appFont(.title3, weight: .bold)
                    Text("Follow it to look through its recipes and save the ones you like.").foregroundStyle(.secondary)
                    Button("Follow") { connecting = ConnectTarget(address: server) }.buttonStyle(FollowButtonStyle(isFollowing: false))
                }
            case .nothing(let message): WarningLabel(message: message)
            case nil:
                if finder.isChecking {
                    SiteRowSkeleton()
                } else {
                    Button(action: check) { LinkTile(symbol: "globe", title: "Look at \(FoundCredit.host(of: address))", detail: "Recipe site, channel, subreddit or a friend's cookbook") }
                        .buttonStyle(.plain)
                }
            }
        } else {
            let known = SiteFinder.catalog(text)
            let urls = Set(known.map(\.url))
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(known + finder.channels.filter { !urls.contains($0.url) }) { site in
                    SiteRow(site: site, photos: false)
                    Divider()
                }
                if finder.isSearching { ForEach(0..<2, id: \.self) { _ in SiteRowSkeleton(photos: false) } }
            }
            if finder.channelsFailed {
                HStack {
                    Text("Couldn't reach YouTube.").appFont(.subheadline).foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Button("Try Again") { Task { await finder.look(for: text, pause: .zero) } }
                        .appFont(.subheadline, weight: .semibold).foregroundStyle(.tint).buttonStyle(.borderless)
                }
            } else if !finder.isSearching, known.isEmpty, finder.channels.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("No sites found").appFont(.title3, weight: .bold)
                    Text("Try the site's address, such as example.com.").appFont(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// A kind of cooking as a food on its paper.
private struct KindTile: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let kind: PopularFeed.Kind

    var body: some View {
        let art = kind.art
        Text(kind.rawValue)
            .appFont(.headline, weight: .bold)
            .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
            .minimumScaleFactor(0.8)
            .multilineTextAlignment(.leading)
            .padding(.trailing, typeSize.isAccessibilitySize ? 96 : 0)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 116, alignment: .bottomLeading)
            .background(alignment: .topTrailing) { FoodArt(art.food, size: 80).offset(x: 14, y: -14) }
            .foregroundStyle(art.paper.label)
            .background(art.paper.fill)
            .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
            .lands(once: "kind.\(kind.rawValue)")
    }
}

/// One kind of cooking: its sites, each with its newest photos and Follow.
struct SiteShelfPage: View {
    let kind: PopularFeed.Kind

    var body: some View {
        let art = kind.art
        ScrollView {
            VStack(spacing: 0) {
                HStack(alignment: .bottom) {
                    Text(kind.rawValue).displayTitle().lineLimit(3).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    FoodArt(art.food, size: 120).offset(x: 24, y: 6)
                }
                .foregroundStyle(art.paper.label)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, Radius.page + 16)
                .frame(maxWidth: .infinity)
                .background { Rectangle().fill(art.paper.fill).padding(.top, -1000) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 28, alignment: .top)], alignment: .leading, spacing: 0) {
                    ForEach(PopularFeed.all.filter { $0.kind == kind }) { site in
                        VStack(spacing: 0) {
                            SiteRow(site: .init(site))
                            Divider()
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 32)
                .background { UnevenRoundedRectangle(topLeadingRadius: Radius.page, topTrailingRadius: Radius.page, style: .continuous).fill(.background) }
                .overlay(alignment: .top) { PageEdge() }
                .padding(.top, -Radius.page)
            }
        }
        .themedCanvas()
        .navigationTitle("")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// A site to follow: who they are, three of their newest photos, and Follow. The row opens their posts.
struct SiteRow: View {
    @EnvironmentObject private var loader: FeedLoader
    @Environment(\.dynamicTypeSize) private var typeSize
    let site: SiteFinder.Site
    var photos = true

    var body: some View {
        let stacks = typeSize.isAccessibilitySize
        let layout = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        VStack(alignment: .leading, spacing: 10) {
            layout {
                NavigationLink { SitePage(url: site.url, title: site.title) } label: {
                    HStack(spacing: 12) {
                        CreditMark(credit: FoundCredit(name: site.title, kind: site.url.contains("youtube.com/") ? .channel : .site), scale: 1.8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(site.title).appFont(.headline).lineLimit(2)
                            Text(site.detail).appFont(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows its recipes")
                FollowButton(url: site.url, title: site.title)
            }
            if photos { strip }
        }
        .padding(.vertical, 12)
        .task { if photos { await loader.load(url: site.url) } }
        .slidesIn(once: "site.\(site.url)")
    }

    @ViewBuilder
    private var strip: some View {
        let state = loader.states[site.url]
        let images = Array((state?.entries ?? []).compactMap(\.imageURL).prefix(3))
        if state == nil || !images.isEmpty || state?.isLoading == true {
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { index in
                    Color.clear.aspectRatio(4 / 3, contentMode: .fit)
                        .overlay {
                            if index < images.count { FeedPhoto(url: images[index]) } else if images.isEmpty { Rectangle().fill(.well).loadingPlaceholder() }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                }
            }
            .accessibilityHidden(true)
        }
    }
}

private struct SiteRowSkeleton: View {
    var photos = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Circle().fill(.well).frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 8) {
                    Capsule().fill(.well).frame(width: 150, height: 15)
                    Capsule().fill(.well).frame(width: 200, height: 12)
                }
            }
            if photos {
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { _ in RoundedRectangle(cornerRadius: Radius.small, style: .continuous).fill(.well).aspectRatio(4 / 3, contentMode: .fit) }
                }
            }
        }
        .padding(.vertical, 12)
        .loadingPlaceholder()
    }
}

extension FeedLoader.State {
    var isLoading: Bool { if case .loading = self { true } else { false } }
}

struct FollowButton: View {
    @EnvironmentObject private var library: RecipeLibrary
    let url: String
    let title: String

    private var feed: Feed? { library.feeds.first { $0.url == url } }

    var body: some View {
        let isFollowing = feed != nil
        Button {
            if let feed { library.unfollow(feed) } else {
                Task {
                    let feed = Feed(url: url, title: title)
                    await library.add(feed)
                    ToastCenter.shared.show("Following \(title)") { await library.remove(feed) }
                }
            }
        } label: {
            if isFollowing { Label("Following", systemImage: "checkmark") } else { Text("Follow") }
        }
        .buttonStyle(FollowButtonStyle(isFollowing: isFollowing))
        .haptic(.snap, trigger: isFollowing)
        .accessibilityLabel(isFollowing ? "Following \(title)" : "Follow \(title)")
        .accessibilityHint(isFollowing ? "Unfollows" : "")
    }
}

struct FollowButtonStyle: ButtonStyle {
    @Environment(\.appAccent) private var accent
    let isFollowing: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .appFont(.subheadline, weight: .semibold)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 16)
            .frame(minHeight: 36)
            .foregroundStyle(isFollowing ? AnyShapeStyle(.primary) : AnyShapeStyle(Theme.onAccent))
            .background { if isFollowing { Capsule().fill(.well) } else { Capsule().fill(accent) } }
            .opacity(configuration.isPressed ? 0.7 : 1)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}

/// A site's posts, to look at before or after following it.
struct SitePage: View {
    let url: String
    let title: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(title).displayTitle().lineLimit(3).accessibilityAddTraits(.isHeader)
                FollowButton(url: url, title: title)
                SiteRecipes(url: url, title: title)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
        .themedCanvas()
        .navigationTitle("")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// A friend's cookbook on a page of its own.
struct CookbookPage: View {
    @EnvironmentObject private var discover: DiscoverController
    let id: UUID
    @State private var category = RecipeCollection.all

    var body: some View {
        ScrollView {
            if let catalog = discover.catalog(for: id) {
                VStack(alignment: .leading, spacing: 16) {
                    Text(catalog.source.name).displayTitle().lineLimit(3).accessibilityAddTraits(.isHeader)
                    CookbookRecipes(catalog: catalog, category: $category)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
        }
        .themedCanvas()
        .navigationTitle("")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// Everything you follow: open it, unfollow it, and for a cookbook rename it, share it or replace its key.
struct FollowingPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var discover: DiscoverController
    @State private var renaming: DiscoverSource?
    @State private var newName = ""
    @State private var replacing: DiscoverSource?

    private var sites: [Feed] { library.feeds.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending } }

    var body: some View {
        List {
            if !discover.sources.isEmpty {
                Section("Cookbooks") {
                    ForEach(discover.sources) { source in
                        NavigationLink { CookbookPage(id: source.id) } label: {
                            row(FoundCredit(name: source.name, kind: .cookbook), detail: source.label == nil ? source.username : source.host)
                        }
                        .contextMenu { menu(source) }
                        .swipeActions {
                            Button("Unfollow", role: .destructive) { discover.unfollow(source) }
                            Button("Rename") { rename(source) }
                        }
                        .accessibilityActions {
                            Button("Replace Key") { replacing = source }
                        }
                        .themedRow(raised: true)
                    }
                    .onMove { discover.move(from: $0, to: $1) }
                }
            }
            if !sites.isEmpty {
                Section("Sites") {
                    ForEach(sites) { feed in
                        NavigationLink { SitePage(url: feed.url, title: feed.title) } label: {
                            row(FoundCredit(name: feed.title, kind: feed.isYouTube ? .channel : .site), detail: FoundCredit.host(of: URL(string: feed.url)))
                        }
                        .contextMenu { Button("Unfollow", systemImage: "minus.circle", role: .destructive) { library.unfollow(feed) } }
                        .swipeActions { Button("Unfollow", role: .destructive) { library.unfollow(feed) } }
                        .themedRow(raised: true)
                    }
                }
            }
        }
        .overlay {
            if sites.isEmpty, discover.sources.isEmpty {
                EmptyStateView(symbol: "globe", title: "You don't follow anyone yet", message: "Their new recipes show up in Discover.") {
                    NavigationLink("Find Sites") { FindSitesPage() }
                }
            }
        }
        .themedCanvas()
        .navigationTitle("Following")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { ToolbarItem(placement: .primaryAction) { NavigationLink { FindSitesPage() } label: { Label("Find Sites", systemImage: "plus") } } }
        .panel(item: $replacing) { ConnectCookbookSheet(replacing: $0) }
        .alert("Rename Cookbook", isPresented: Binding { renaming != nil } set: { if !$0 { renaming = nil } }) {
            TextField("Name", text: $newName)
            Button("Save") { if let renaming { discover.rename(renaming, to: newName) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func row(_ credit: FoundCredit, detail: String?) -> some View {
        HStack(spacing: 12) {
            CreditMark(credit: credit, scale: 1.5)
            VStack(alignment: .leading, spacing: 2) {
                Text(credit.name).appFont(.headline).lineLimit(2)
                if let detail, !detail.isEmpty { Text(detail).appFont(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func menu(_ source: DiscoverSource) -> some View {
        Button("Rename", systemImage: "pencil") { rename(source) }
        if let link = source.link { ShareLink(item: link.url) { Label("Share", systemImage: "square.and.arrow.up") } }
        Button("Replace Key", systemImage: "key") { replacing = source }
        Button("Unfollow", systemImage: "minus.circle", role: .destructive) { discover.unfollow(source) }
    }

    private func rename(_ source: DiscoverSource) {
        newName = source.label ?? ""
        renaming = source
    }
}

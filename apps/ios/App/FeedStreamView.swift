import RecipeKit
import SwiftUI

struct PopularFeed: Identifiable {
    enum Kind: String, CaseIterable {
        case publications = "Magazines & Newspapers"
        case weeknight = "Weeknight & Family"
        case baking = "Baking & Desserts"
        case vegetarian = "Vegetarian & Vegan"
        case healthy = "Healthy & Low-Carb"
        case asian = "Asian & Indian"
        case latin = "Latin American"
        case mediterranean = "Mediterranean & Middle Eastern"
        case grilling = "Grilling & BBQ"
        case reddit = "Reddit"
    }

    let name: String
    let detail: String
    let url: String
    let kind: Kind
    var id: String { url }

    /// Feeds that load with images. Some blogs block non-browser imports, so their posts may only open in the browser.
    static let all: [PopularFeed] = [
        PopularFeed(name: "Bon Appétit", detail: "Recipes", url: "https://www.bonappetit.com/feed/recipes-rss-feed/rss", kind: .publications),
        PopularFeed(name: "Epicurious", detail: "Recipes and cooking", url: "https://www.epicurious.com/feed/rss", kind: .publications),
        PopularFeed(name: "BBC Good Food", detail: "Recipes and guides", url: "https://www.bbcgoodfood.com/rss", kind: .publications),
        PopularFeed(name: "Delish", detail: "Recipes and food news", url: "https://www.delish.com/rss/all.xml/", kind: .publications),
        PopularFeed(name: "Taste of Home", detail: "Home-style recipes", url: "https://www.tasteofhome.com/feed/", kind: .publications),
        PopularFeed(name: "The Guardian", detail: "Food", url: "https://www.theguardian.com/food/rss", kind: .publications),
        PopularFeed(name: "Saveur", detail: "Recipes and food culture", url: "https://www.saveur.com/feed/", kind: .publications),
        PopularFeed(name: "Tasting Table", detail: "Recipes and cooking tips", url: "https://www.tastingtable.com/feed/", kind: .publications),
        PopularFeed(name: "olive", detail: "BBC olive magazine", url: "https://www.olivemagazine.com/feed/", kind: .publications),
        PopularFeed(name: "RecipeTin Eats", detail: "Nagi Maehashi", url: "https://www.recipetineats.com/feed/", kind: .weeknight),
        PopularFeed(name: "Pinch of Yum", detail: "Lindsay Ostrom", url: "https://pinchofyum.com/feed", kind: .weeknight),
        PopularFeed(name: "Once Upon a Chef", detail: "Jennifer Segal", url: "https://www.onceuponachef.com/feed", kind: .weeknight),
        PopularFeed(name: "Half Baked Harvest", detail: "Tieghan Gerard", url: "https://www.halfbakedharvest.com/feed/", kind: .weeknight),
        PopularFeed(name: "Spend With Pennies", detail: "Budget comfort food", url: "https://www.spendwithpennies.com/feed/", kind: .weeknight),
        PopularFeed(name: "Cafe Delites", detail: "Karina Carrington", url: "https://cafedelites.com/feed/", kind: .weeknight),
        PopularFeed(name: "Tastes Better From Scratch", detail: "Lauren Allen", url: "https://tastesbetterfromscratch.com/feed/", kind: .weeknight),
        PopularFeed(name: "The Recipe Critic", detail: "Alyssa Rivers", url: "https://therecipecritic.com/feed/", kind: .weeknight),
        PopularFeed(name: "Jo Cooks", detail: "Jo Bourne", url: "https://www.jocooks.com/feed/", kind: .weeknight),
        PopularFeed(name: "Mel's Kitchen Cafe", detail: "Family dinners", url: "https://www.melskitchencafe.com/feed/", kind: .weeknight),
        PopularFeed(name: "Dinner at the Zoo", detail: "Easy family meals", url: "https://www.dinneratthezoo.com/feed/", kind: .weeknight),
        PopularFeed(name: "Dinner, then Dessert", detail: "Copycat and comfort food", url: "https://dinnerthendessert.com/feed/", kind: .weeknight),
        PopularFeed(name: "Iowa Girl Eats", detail: "Kristin Porter", url: "https://iowagirleats.com/feed/", kind: .weeknight),
        PopularFeed(name: "Nicky's Kitchen Sanctuary", detail: "British family cooking", url: "https://www.kitchensanctuary.com/feed/", kind: .weeknight),
        PopularFeed(name: "foodiecrush", detail: "Heidi Larsen", url: "https://www.foodiecrush.com/feed/", kind: .weeknight),
        PopularFeed(name: "Two Peas & Their Pod", detail: "Maria Lichty", url: "https://www.twopeasandtheirpod.com/feed/", kind: .weeknight),
        PopularFeed(name: "Bowl of Delicious", detail: "Quick weeknight meals", url: "https://www.bowlofdelicious.com/feed/", kind: .weeknight),
        PopularFeed(name: "Kevin Is Cooking", detail: "Kevin Lynch", url: "https://www.keviniscooking.com/feed/", kind: .weeknight),
        PopularFeed(name: "Platings + Pairings", detail: "Dinners and drinks", url: "https://www.platingsandpairings.com/feed/", kind: .weeknight),
        PopularFeed(name: "King Arthur Baking", detail: "Baking blog", url: "https://www.kingarthurbaking.com/blog/feed", kind: .baking),
        PopularFeed(name: "Handle the Heat", detail: "Tessa Arias", url: "https://handletheheat.com/feed/", kind: .baking),
        PopularFeed(name: "Broma Bakery", detail: "Sarah Fennel", url: "https://bromabakery.com/feed", kind: .baking),
        PopularFeed(name: "Joy the Baker", detail: "Joy Wilson", url: "https://joythebaker.com/feed/", kind: .baking),
        PopularFeed(name: "Baker by Nature", detail: "Ashley Manila", url: "https://www.bakerbynature.com/feed/", kind: .baking),
        PopularFeed(name: "Live Well Bake Often", detail: "Lindsay Grimes", url: "https://www.livewellbakeoften.com/feed/", kind: .baking),
        PopularFeed(name: "Love and Olive Oil", detail: "Lindsay and Taylor", url: "https://www.loveandoliveoil.com/feed", kind: .baking),
        PopularFeed(name: "David Lebovitz", detail: "Desserts from Paris", url: "https://www.davidlebovitz.com/feed/", kind: .baking),
        PopularFeed(name: "Love and Lemons", detail: "Vegetarian", url: "https://www.loveandlemons.com/feed/", kind: .vegetarian),
        PopularFeed(name: "Minimalist Baker", detail: "Simple plant-based", url: "https://minimalistbaker.com/feed/", kind: .vegetarian),
        PopularFeed(name: "Rainbow Plant Life", detail: "Nisha Vora", url: "https://rainbowplantlife.com/feed/", kind: .vegetarian),
        PopularFeed(name: "Oh She Glows", detail: "Angela Liddon", url: "https://ohsheglows.com/feed/", kind: .vegetarian),
        PopularFeed(name: "Vegan Richa", detail: "Richa Hingle", url: "https://www.veganricha.com/feed/", kind: .vegetarian),
        PopularFeed(name: "Nora Cooks", detail: "Vegan comfort food", url: "https://www.noracooks.com/feed/", kind: .vegetarian),
        PopularFeed(name: "Connoisseurus Veg", detail: "Alissa Saenz", url: "https://www.connoisseurusveg.com/feed/", kind: .vegetarian),
        PopularFeed(name: "101 Cookbooks", detail: "Heidi Swanson", url: "https://www.101cookbooks.com/feed", kind: .vegetarian),
        PopularFeed(name: "Skinnytaste", detail: "Lighter recipes", url: "https://www.skinnytaste.com/feed/", kind: .healthy),
        PopularFeed(name: "Well Plated", detail: "Erin Clarke", url: "https://www.wellplated.com/feed/", kind: .healthy),
        PopularFeed(name: "Ambitious Kitchen", detail: "Monique Volz", url: "https://www.ambitiouskitchen.com/feed/", kind: .healthy),
        PopularFeed(name: "Eating Bird Food", detail: "Brittany Mullins", url: "https://www.eatingbirdfood.com/feed/", kind: .healthy),
        PopularFeed(name: "Fit Foodie Finds", detail: "Lee Funke", url: "https://fitfoodiefinds.com/feed/", kind: .healthy),
        PopularFeed(name: "Wholesome Yum", detail: "Low-carb and keto", url: "https://www.wholesomeyum.com/feed/", kind: .healthy),
        PopularFeed(name: "Low Carb Yum", detail: "Keto recipes", url: "https://www.lowcarbyum.com/feed/", kind: .healthy),
        PopularFeed(name: "Thinlicious", detail: "Low-carb family meals", url: "https://www.ditchthecarbs.com/feed/", kind: .healthy),
        PopularFeed(name: "Just One Cookbook", detail: "Japanese home cooking", url: "https://www.justonecookbook.com/feed/", kind: .asian),
        PopularFeed(name: "The Woks of Life", detail: "Chinese home cooking", url: "https://thewoksoflife.com/feed/", kind: .asian),
        PopularFeed(name: "Red House Spice", detail: "Sichuan and Chinese", url: "https://redhousespice.com/feed/", kind: .asian),
        PopularFeed(name: "Hot Thai Kitchen", detail: "Pailin Chongchitnant", url: "https://hot-thai-kitchen.com/feed/", kind: .asian),
        PopularFeed(name: "Rasa Malaysia", detail: "Asian weeknight dishes", url: "https://rasamalaysia.com/feed/", kind: .asian),
        PopularFeed(name: "Hebbar's Kitchen", detail: "Indian vegetarian", url: "https://hebbarskitchen.com/feed/", kind: .asian),
        PopularFeed(name: "Tea for Turmeric", detail: "Pakistani and Indian", url: "https://www.teaforturmeric.com/feed/", kind: .asian),
        PopularFeed(name: "Isabel Eats", detail: "Mexican home cooking", url: "https://www.isabeleats.com/feed/", kind: .latin),
        PopularFeed(name: "Muy Bueno", detail: "Mexican family recipes", url: "https://muybuenoblog.com/feed/", kind: .latin),
        PopularFeed(name: "Dominican Cooking", detail: "Dominican recipes", url: "https://www.dominicancooking.com/feed", kind: .latin),
        PopularFeed(name: "The Mediterranean Dish", detail: "Suzy Karadsheh", url: "https://www.themediterraneandish.com/feed/", kind: .mediterranean),
        PopularFeed(name: "Feel Good Foodie", detail: "Yumna Jawad", url: "https://feelgoodfoodie.net/feed/", kind: .mediterranean),
        PopularFeed(name: "Cleobuttera", detail: "Egyptian and Middle Eastern", url: "https://cleobuttera.com/feed/", kind: .mediterranean),
        PopularFeed(name: "Hey Grill, Hey", detail: "Susie Bulloch", url: "https://heygrillhey.com/feed/", kind: .grilling),
        PopularFeed(name: "Girls Can Grill", detail: "Christie Vanover", url: "https://girlscangrill.com/feed/", kind: .grilling),
        PopularFeed(name: "Vindulge", detail: "Smoking and wine pairing", url: "https://www.vindulge.com/feed/", kind: .grilling),
        PopularFeed(name: "r/recipes", detail: "Recipes shared on Reddit", url: "https://www.reddit.com/r/recipes/.rss", kind: .reddit),
        PopularFeed(name: "r/Cooking", detail: "Home cooking questions and wins", url: "https://www.reddit.com/r/Cooking/.rss", kind: .reddit),
        PopularFeed(name: "r/EatCheapAndHealthy", detail: "Budget-friendly healthy eating", url: "https://www.reddit.com/r/EatCheapAndHealthy/.rss", kind: .reddit),
        PopularFeed(name: "r/MealPrepSunday", detail: "Cooking for the week ahead", url: "https://www.reddit.com/r/MealPrepSunday/.rss", kind: .reddit),
        PopularFeed(name: "r/Baking", detail: "Bakes and how they turned out", url: "https://www.reddit.com/r/Baking/.rss", kind: .reddit),
        PopularFeed(name: "r/slowcooking", detail: "Slow cooker recipes", url: "https://www.reddit.com/r/slowcooking/.rss", kind: .reddit),
        PopularFeed(name: "r/veganrecipes", detail: "Plant-based recipes", url: "https://www.reddit.com/r/veganrecipes/.rss", kind: .reddit),
        PopularFeed(name: "r/AsianEats", detail: "Asian home cooking", url: "https://www.reddit.com/r/AsianEats/.rss", kind: .reddit),
    ]
}

struct FeedStreamItem: Identifiable {
    let entry: FeedEntry
    let source: String
    var id: String { entry.id }
    var found: FoundRecipe { FoundRecipe(entry: entry, source: source) }
}

#if os(iOS)
struct FeedStreamTab: View {
    @EnvironmentObject private var router: AppRouter
    @State private var path: [RecipesRoute] = []
    @State private var selection: Recipe.ID?

    var body: some View {
        NavigationStack(path: $path) {
            DiscoverPage()
                .navigationDestination(for: RecipesRoute.self) { route in
                    RecipesRouteDestination(route: route, selection: $selection) { path.append($0) }
                }
        }
        .recipeZoomScope()
        .environment(\.openRecipesRoute) { path.append($0) }
        .onChange(of: selection) { _, id in
            guard let id else { return }
            path.append(.recipe(id))
            selection = nil
        }
        .onChange(of: router.cookbook) { _, id in if id != nil { path = [] } }
        .onChange(of: router.feedPost, initial: true) { _, entry in
            guard let entry else { return }
            path = [.feedPost(entry)]
            router.feedPost = nil
        }
    }
}
#endif

/// How posts are laid out. Only `swipe` still changes anything; the others were lists.
enum FeedLayout: String {
    case stream, swipe, grouped
}

extension FeedLoader {
    func isLoading(_ feeds: [Feed]) -> Bool {
        feeds.contains { feed in
            switch states[feed.url] {
            case .loading, nil: true
            default: false
            }
        }
    }

    func hasMore(_ feeds: [Feed]) -> Bool {
        feeds.contains { !exhausted.contains($0.url) }
    }

    /// Pages in older posts from every feed that has more.
    func loadMore(_ feeds: [Feed]) async {
        await withTaskGroup(of: Void.self) { group in
            for feed in feeds where !exhausted.contains(feed.url) {
                group.addTask { await self.loadMore(url: feed.url) }
            }
        }
    }

    /// Posts from `feeds` merged newest first, without repeats.
    func items(for feeds: [Feed]) -> [FeedStreamItem] {
        var seen = Set<String>()
        return feeds
            .flatMap { feed -> [FeedStreamItem] in
                guard let entries = states[feed.url]?.entries else { return [] }
                return entries.map { FeedStreamItem(entry: $0, source: feed.title) }
            }
            .filter { seen.insert($0.id).inserted }
            .sorted { ($0.entry.published ?? .distantPast) > ($1.entry.published ?? .distantPast) }
    }

    func loadAll(_ feeds: [Feed], force: Bool = false) async {
        await withTaskGroup(of: Void.self) { group in
            for feed in feeds {
                group.addTask { await self.load(feed, force: force) }
            }
        }
    }
}

/// The newest followed posts as a swipeable row, for the Recipes home.
struct FeedShelf: View {
    static let limit = 10

    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var loader: FeedLoader
    @Environment(\.openRecipesRoute) private var openRoute
    @AppStorage(AppSettings.Key.feedShowViewed) private var showViewed = false
    let margin: CGFloat
    var cardWidth: CGFloat = 260

    var body: some View {
        let all = loader.items(for: library.feeds)
        let items = Array(all.filter { showViewed || !loader.isViewed($0.entry) }.prefix(Self.limit))
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 16) {
                if !all.isEmpty, items.isEmpty {
                    Label("You're all caught up", systemImage: "checkmark.circle")
                        .appFont(.subheadline, weight: .medium)
                        .foregroundStyle(.secondary)
                        .frame(width: cardWidth, height: cardWidth * 10 / 16)
                        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
                } else if items.isEmpty {
                    ForEach(0..<2, id: \.self) { index in
                        FoundCell(found: FoundRecipe(entry: .placeholder(index), source: "Recipe site")).frame(width: cardWidth).loadingPlaceholder()
                    }
                }
                ForEach(items) { item in
                    FoundCell(found: item.found).frame(width: cardWidth)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, margin, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled()
        .task(id: library.feeds.map(\.id)) { await loader.loadAll(library.feeds) }
    }
}

/// A post's photo, from the offline cache when it's saved there.
struct FeedPhoto<Blank: View>: View {
    let url: URL?
    @ViewBuilder let blank: () -> Blank
    @State private var saved: CGImage?
    @State private var checked: URL?

    var body: some View {
        Group {
            if let saved {
                Image(decorative: saved, scale: 1).resizable().scaledToFill()
            } else if let url, checked != url {
                Rectangle().fill(.well)
            } else {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else if url == nil || phase.error != nil {
                        blank()
                    } else {
                        Rectangle().fill(.well)
                    }
                }
            }
        }
        .task(id: url) {
            guard let url else { return }
            saved = await Task.detached {
                FeedCache.standard.photo(for: url).flatMap { RecipeImageProcessing.thumbnail(from: $0, maxPixelSize: FeedCache.photoSize) }
            }.value
            checked = url
        }
    }
}

/// The parts of Discover that Settings holds: whether it shows, how posts open, and offline copies.
struct RecipeFeedsPage: View {
    var showsTabToggle = false

    var body: some View {
        ThemedForm {
            if showsTabToggle { TabVisibilitySection(tab: .feeds) }
            Section { NavigationLink { FindSitesPage() } label: { Label("Find Sites", systemImage: "globe") } }
            ReadingFeedsSection()
            OfflineFeedsSection()
        }
        .formStyle(.grouped)
        .settingsSpacing()
        .themedCanvas()
        .navigationTitle("Discover")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// How posts open, and when they count as viewed.
private struct ReadingFeedsSection: View {
    @AppStorage(AppSettings.Key.feedReader) private var opensInReader = true
    @AppStorage(AppSettings.Key.feedMarkViewed) private var markMode = FeedMarkMode.onClose

    var body: some View {
        Section {
            Toggle(isOn: $opensInReader) { Label("Open Articles in Reader", systemImage: "doc.plaintext") }
            Picker(selection: $markMode) {
                ForEach(FeedMarkMode.allCases, id: \.self) { Text($0.title).tag($0) }
            } label: {
                Label("Mark as Viewed", systemImage: "checkmark.circle")
            }
        } header: {
            Text("Reading")
        } footer: {
            Text("Posts with a recipe open as the recipe. Other posts open in Reader, without the site's ads, or as the full web page when Reader is off.")
        }
    }
}

/// Whether followed feeds are kept on the device, when they were last saved, and a way to free the space.
private struct OfflineFeedsSection: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var loader: FeedLoader
    @AppStorage(AppSettings.Key.feedsOffline) private var savesOffline = true
    @State private var lastUpdated: Date?
    @State private var byteCount = 0

    var body: some View {
        Section {
            Toggle(isOn: $savesOffline) { Label("Save for Offline Reading", systemImage: "arrow.down.circle") }
            if savesOffline, let lastUpdated {
                LabeledContent("Last Saved") { Text(lastUpdated, format: .relative(presentation: .named)) }
            }
            if byteCount > 0 {
                Button("Remove Saved Posts (\(byteCount.formatted(.byteCount(style: .file))))", role: .destructive) {
                    FeedCache.standard.clear()
                    Task { await measure() }
                }
            }
        } header: {
            Text("Offline")
        } footer: {
            Text("Keeps the newest posts and photos from the sites you follow on this device. They refresh when you open Recipes and now and then in the background.")
        }
        .task(id: savesOffline) {
            if savesOffline { await loader.refreshOffline(library.feeds) }
            #if os(iOS)
            FeedRefresh.schedule()
            #endif
            await measure()
        }
    }

    private func measure() async {
        let cache = FeedCache.standard
        let (date, bytes) = await Task.detached { (cache.lastUpdated, cache.byteCount) }.value
        lastUpdated = date
        byteCount = bytes
    }
}


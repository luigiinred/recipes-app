import RecipeKit
import SwiftUI
import WebKit

/// What the recipe page shows in place of your own controls while a recipe isn't yours.
struct FoundSlot {
    var credit: FoundCredit
    var state: FoundRecipes.State
    var isReading = false
    /// Off while even the title is still on its way.
    var isTitled = true
    var isOffline = false
    /// What lies in the photo's place when none is coming.
    var paper: Cutout?
    /// The reading goes on without this page.
    var canLeave = false
    var openSite: (() -> Void)?
    let save: () -> Void

    struct Cutout: Equatable {
        let food: Food
        let color: Paper
    }
}

/// The one button on a found recipe: the dish's bright color on its photo, the accent on a plain page.
struct FoundSaveButton: View {
    let slot: FoundSlot
    /// The dish's color, when the button is on its photo.
    let band: RecipeColor?
    @Environment(\.appAccent) private var accent
    @Environment(\.onAccent) private var onAccent

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: slot.save) {
                Label(slot.state == .saving ? "Saving" : "Save to My Recipes", systemImage: slot.state == .saving ? "checkmark" : "plus")
                    .contentTransition(.symbolEffect(.replace))
                    .appFont(.headline)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .frame(maxWidth: 420, minHeight: 52)
                    .foregroundStyle(slot.paper == nil ? band?.onBright.color ?? onAccent : band?.deep.color ?? accent)
                    .background(slot.paper == nil ? band?.bright.color ?? accent : PaperColor(hex: 0xFFF6E6).color(in: .light), in: Capsule())
                    .geometryGroup()
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(slot.isOffline || slot.state == .saving)
            .opacity(slot.isOffline ? 0.5 : 1)
            .haptic(.done, trigger: slot.state) { $1 == .saving }
            .accessibilityIdentifier("found.save")
            if slot.isOffline {
                Label("You're offline. The recipe loads here when you're back.", systemImage: "wifi.slash").appFont(.subheadline)
            }
        }
    }
}

extension View {
    @ViewBuilder
    func reading(_ isReading: Bool) -> some View {
        if isReading { loadingPlaceholder().allowsHitTesting(false) } else { self }
    }
}

/// A recipe you found: its photo, maker and title at once, the rest as it's read. Saving it turns this same page into yours.
struct FoundRecipePage: View {
    private let finds = Finds()
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var loader: FeedLoader
    @EnvironmentObject private var discover: DiscoverController
    @Environment(\.openURL) private var openURL
    @AppStorage(AppSettings.Key.feedMarkViewed) private var markMode = FeedMarkMode.onClose
    @AppStorage(AppSettings.Key.feedReader) private var opensInReader = true
    let found: FoundRecipe
    /// A pasted link that's being read already, and what to do with what comes of it.
    private let reading: LinkReading?
    private let finished: (Result<ImportResult, Error>) -> Void

    @State private var result: ImportResult?
    @State private var photo: Data?
    @State private var triedPhoto = false
    @State private var failure: FoundRecipes.Failure?
    @State private var play: ImportPlay?
    /// A photo that came with the recipe waits for the paper to be out of its way.
    @State private var isClear = false
    @State private var planning = false
    @State private var attempt = 0

    init(found: FoundRecipe, reading: LinkReading? = nil, result: ImportResult? = nil, play: ImportPlay? = nil, finished: @escaping (Result<ImportResult, Error>) -> Void = { _ in }) {
        self.found = found
        self.reading = reading
        self.finished = finished
        _result = State(initialValue: result)
        _play = State(initialValue: play)
    }

    private var read: ImportResult? { found.entry.flatMap { loader.results[$0.id] } ?? result }

    /// The photo the post or the cookbook came with; a page that has none may bring one.
    private var image: Data? { photo ?? (play == nil || isClear ? read?.imageData : nil) }

    private var expectsPhoto: Bool {
        if case .cookbook(let source, let id) = found.origin { return discover.catalog(for: source)?.library.hasImage(id) == true }
        return found.imageURL != nil
    }

    var body: some View {
        let mine = finds.recipe(for: found)
        Group {
            if mine == nil, failure == .unreadable, !found.isVideo {
                unreadable
            } else {
                page(mine)
            }
        }
        .recipeZoomDestination(found.zoomID)
        .animation(Motion.settle, value: read != nil)
        .animation(Motion.turn, value: mine?.id)
        .calmsMotion()
        .follows(play, isWanted: isNews)
        .onAppear(perform: startPlay)
        .task(id: attempt) { await open() }
        .onChange(of: Connection.shared.isOffline) { _, isOffline in
            guard !isOffline, failure == .offline else { return }
            failure = nil
            attempt += 1
        }
        .onAppear {
            guard case .post(let entry) = found.origin else { return }
            loader.opened(entry)
            if markMode == .onOpen { loader.markViewed([entry.id]) }
        }
        .onDisappear {
            guard case .post(let entry) = found.origin, markMode == .onClose, !loader.isViewed(entry), !loader.keptNew.contains(entry.id) else { return }
            loader.markViewed([entry.id])
        }
    }

    private func page(_ mine: Recipe?) -> some View {
        let isReading = mine == nil && read == nil && failure == nil
        let paper = mine == nil && image == nil ? cutout : nil
        return RecipeDetailView(
            recipe: mine ?? shown, previewSave: mine == nil ? {} : nil, previewImage: mine == nil ? image : nil, previewSaveInToolbar: false,
            reservesArtwork: paper != nil || mine == nil && image == nil && expectsPhoto && failure == nil && !(triedPhoto && read != nil),
            found: mine == nil ? FoundSlot(
                credit: found.credit, state: finds.state(of: found), isReading: isReading && play == nil || failure == .offline,
                isTitled: found.isTitled || !isReading || play?.progress.title != nil, isOffline: failure == .offline,
                paper: paper, canLeave: reading == nil, openSite: found.address.map { url in { openURL(url) } }, save: save
            ) : nil,
            play: play
        )
        .toolbar {
            if mine == nil {
                ToolbarItem {
                    Menu { FoundActions(found: found, planning: $planning) } label: { Label("More", systemImage: "ellipsis") }
                }
            }
        }
        .panel(isPresented: $planning) { PlanFoundSheet(found: found) }
    }

    /// The recipe's food, where no photo is expected.
    private var cutout: FoundSlot.Cutout? {
        if case .cookbook = found.origin { return nil }
        guard !found.isVideo, !expectsPhoto || triedPhoto && read != nil else { return nil }
        // The same id throughout, so the food it's given doesn't change as more of it is known.
        var recipe = read?.recipe ?? play?.progress.recipe ?? Recipe(title: "")
        recipe.id = found.zoomID
        if let title = found.isTitled ? found.title : play?.progress.title { recipe.title = title }
        guard !recipe.title.isEmpty else { return .init(food: .bowl, color: .tomato) }
        let food = FoodMatcher.match(recipe)
        return .init(food: food, color: food.paper)
    }

    private func save() {
        finds.save(found, read: reading.map { reading in { try await reading.result() } })
    }

    /// What's known so far, in the shape of a whole recipe where nothing lies over the rest.
    private var shown: Recipe {
        if var recipe = read?.recipe ?? play?.progress.recipe {
            if read == nil { recipe.id = found.zoomID }
            if recipe.sourceURL?.isEmpty != false { recipe.sourceURL = found.address?.absoluteString }
            return recipe
        }
        let isBlank = failure == .offline || failure == nil && play == nil
        var recipe = isBlank ? Recipe.placeholder : Recipe(title: found.title)
        recipe.id = found.zoomID
        if found.isTitled || failure != nil {
            recipe.title = found.title
        } else {
            recipe.title = play?.progress.title ?? Recipe.placeholder.title
        }
        recipe.tags = []
        recipe.sourceURL = found.address?.absoluteString
        return recipe
    }

    /// An article, or a page with no recipe in it.
    @ViewBuilder
    private var unreadable: some View {
        if case .cookbook = found.origin {
            EmptyStateView(symbol: "exclamationmark.triangle", title: "Couldn't open this recipe", message: "\(found.credit.name) didn't answer.") {
                Button("Try Again") { failure = nil; attempt += 1 }
            }
            .themedCanvas()
        } else if let entry = found.entry {
            if opensInReader {
                ArticleReader(entry: entry)
            } else {
                WebView(url: entry.link)
                    .navigationTitle(entry.title)
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) {
                            Link(destination: entry.link) { Label("Open in Browser", systemImage: "safari") }
                        }
                    }
            }
        }
    }

    /// Whether this page will show the recipe. A link's goes to the editor when parts are missing, or to the one you have.
    private func isNews(_ recipe: Recipe) -> Bool {
        guard !recipe.isIdea else { return false }
        guard reading != nil, finds.recipe(for: found) == nil else { return true }
        return library.recipe(at: recipe.sourceURL.flatMap(URL.init(string:))) == nil
    }

    /// A page or a video has something to cut away. A cookbook's recipe is only fetched.
    private func startPlay() {
        guard play == nil, read == nil, finds.recipe(for: found) == nil else { return }
        guard let progress = reading?.progress ?? found.entry.map(loader.progress(for:)) else { return }
        play = ImportPlay(progress, source: found.isVideo ? .video : .page)
    }

    private func open() async {
        guard finds.recipe(for: found) == nil else {
            play?.reads()
            return await loadPhoto()
        }
        startPlay()
        async let picture: Void = loadPhoto()
        do {
            let isBack = read != nil
            let read = if let read { read } else if let reading { try await reading.result() } else { try await finds.read(found)() }
            if isNews(read.recipe), reading == nil || read.isComplete {
                play?.reads()
            } else {
                play?.ends()
                try await play?.clears()
            }
            result = read
            if !isBack { finished(.success(read)) }
            try await play?.uncovers()
            withAnimation(Motion.settle) { isClear = true }
        } catch {
            let reason = FoundRecipes.failure(error)
            if reason != .cancelled {
                play?.ends()
                guard (try? await play?.clears()) != nil || play == nil else { return }
            }
            guard reading == nil else { return finished(.failure(error)) }
            if reason == .offline { play = nil }
            if reason != .cancelled {
                failure = reason
                RatingStore.shared.had(.failedImport)
            }
        }
        await picture
    }

    private func loadPhoto() async {
        guard photo == nil else { return }
        defer { triedPhoto = true }
        if case .cookbook(let source, let id) = found.origin {
            photo = await discover.catalog(for: source)?.photo(for: id)
        } else if let url = found.imageURL, url.isWeb {
            if let saved = await Task.detached(operation: { FeedCache.standard.photo(for: url) }).value { photo = saved; return }
            guard let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse).map({ $0.statusCode < 400 }) ?? true else { return }
            photo = data
        }
    }
}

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
    let save: () -> Void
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
                    .frame(maxWidth: 420, minHeight: 52)
                    .foregroundStyle(band?.onBright.color ?? onAccent)
                    .background(band?.bright.color ?? accent, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(slot.isOffline || slot.state == .saving)
            .opacity(slot.isOffline ? 0.5 : 1)
            .sensoryFeedback(.impact(weight: .medium), trigger: slot.state) { _, new in new == .saving }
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
    @Environment(\.verticalSizeClass) private var height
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
    @State private var isSlow = false
    @State private var planning = false
    @State private var attempt = 0

    init(found: FoundRecipe, reading: LinkReading? = nil, result: ImportResult? = nil, finished: @escaping (Result<ImportResult, Error>) -> Void = { _ in }) {
        self.found = found
        self.reading = reading
        self.finished = finished
        _result = State(initialValue: result)
    }

    private var read: ImportResult? { found.entry.flatMap { loader.results[$0.id] } ?? result }

    /// The photo the post or the cookbook came with; a page that has none may bring one.
    private var image: Data? { photo ?? read?.imageData }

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
        return RecipeDetailView(
            recipe: mine ?? shown, previewSave: mine == nil ? {} : nil, previewImage: mine == nil ? image : nil, previewSaveInToolbar: false,
            reservesArtwork: mine == nil && image == nil && expectsPhoto && failure == nil && !(triedPhoto && read != nil),
            found: mine == nil ? FoundSlot(credit: found.credit, state: finds.state(of: found), isReading: isReading || failure == .offline,
                                           isTitled: found.isTitled || !isReading, isOffline: failure == .offline, save: save) : nil
        )
        .toolbar {
            if mine == nil {
                ToolbarItem {
                    Menu { FoundActions(found: found, planning: $planning) } label: { Label("More", systemImage: "ellipsis") }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if isReading, reading == nil, ToastCenter.shared.current == nil {
                ReadingPill(openSite: isSlow ? found.address.map { url in { openURL(url) } } : nil).transition(.opacity)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isReading, let reading {
                ImportProgressBar(model: reading.progress)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                    .frame(maxWidth: height == .compact ? 300 : 480)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity, alignment: height == .compact ? .leading : .center)
                    .transition(.opacity)
            }
        }
        .panel(isPresented: $planning) { PlanFoundSheet(found: found) }
    }

    private func save() {
        finds.save(found, read: reading.map { reading in { try await reading.result() } })
    }

    /// What's known so far, in the shape of a whole recipe while the rest is on its way.
    private var shown: Recipe {
        if var recipe = read?.recipe {
            if recipe.sourceURL?.isEmpty != false { recipe.sourceURL = found.address?.absoluteString }
            return recipe
        }
        var recipe = failure == nil || failure == .offline ? Recipe.placeholder : Recipe(title: found.title)
        recipe.id = found.zoomID
        if found.isTitled || failure != nil { recipe.title = found.title }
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

    private func open() async {
        guard finds.recipe(for: found) == nil, read == nil else { return await loadPhoto() }
        let slow = Task {
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { withAnimation(Motion.turn) { isSlow = true } }
        }
        defer { slow.cancel() }
        async let picture: Void = loadPhoto()
        do {
            let read = if let reading { try await reading.result() } else { try await finds.read(found)() }
            result = read
            finished(.success(read))
        } catch {
            guard reading == nil else { return finished(.failure(error)) }
            let reason = FoundRecipes.failure(error)
            if reason != .cancelled { failure = reason }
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

/// Says the recipe is on its way; after a while it offers the site itself.
struct ReadingPill: View {
    var openSite: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            Text("Reading the recipe").appFont(.subheadline, weight: .semibold)
            if let openSite {
                Button("Open Site", action: openSite).appFont(.subheadline, weight: .semibold).foregroundStyle(.tint).buttonStyle(.borderless)
            }
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 44)
        .glassEffect(.regular, in: Capsule())
        .padding(.bottom, 16)
        .accessibilityIdentifier("found.reading")
    }
}

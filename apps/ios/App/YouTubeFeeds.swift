import RecipeKit
import SwiftUI

/// Search YouTube for cooking channels by name and follow them as feeds.
struct YouTubeChannelSearch: View {
    @State private var query = ""
    @State private var results: [YouTubeChannel] = []
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var searched = false

    var body: some View {
        Section {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Channel name, like Pasta Grannies", text: $query)
                    #if os(iOS)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.search)
                    #endif
                    .autocorrectionDisabled()
                    .onSubmit(search)
                if isSearching { ProgressView().controlSize(.small) }
            }
        } footer: {
            Text("Their newest videos show up in Discover. Tap one to read its recipe, or save it to find the recipe later.")
        }
        if let errorMessage { WarningLabel(message: errorMessage) }
        if !results.isEmpty {
            Section("Channels") {
                ForEach(results) { channel in
                    HStack(spacing: 12) {
                        AsyncImage(url: channel.thumbnailURL) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            Color.secondary.opacity(0.15).overlay(Image(systemName: "play.rectangle").foregroundStyle(.secondary))
                        }
                        .frame(width: 44, height: 44)
                        .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(channel.title).lineLimit(1)
                            if !channel.detail.isEmpty {
                                Text(channel.detail).appFont(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer()
                        FollowFeedButton(url: channel.feedURL.absoluteString, title: channel.title)
                    }
                }
            }
        } else if searched, !isSearching, errorMessage == nil {
            Text("No channels found.").foregroundStyle(.secondary)
        }
    }

    private func search() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isSearching else { return }
        isSearching = true
        errorMessage = nil
        Task {
            do {
                results = try await YouTubeChannels.search(text)
            } catch {
                results = []
                errorMessage = error.localizedDescription
            }
            searched = true
            isSearching = false
        }
    }
}

/// Fills in videos that were saved before their recipe could be read.
@MainActor
enum VideoRecipeFinder {
    private static let waitingKey = "videosAwaitingRecipe"
    private static let tries = 5
    private static let pause: TimeInterval = 6 * 60 * 60

    nonisolated static func isVideo(_ link: URL) -> Bool { YouTubeImporter.videoID(from: link) != nil }

    /// Looks again later, as the app opens, a few times.
    static func keepLooking(for id: Recipe.ID, in defaults: UserDefaults = .standard, now: Date = Date()) {
        var waiting = waiting(in: defaults)
        waiting[id.uuidString] = [now.timeIntervalSinceReferenceDate]
        defaults.set(waiting, forKey: waitingKey)
    }

    static func lookAgain(in library: RecipeLibrary, defaults: UserDefaults = .standard, now: Date = Date()) async {
        guard library.isLoaded else { return }
        for (key, looked) in waiting(in: defaults) {
            guard let id = UUID(uuidString: key), let idea = library.recipe(id: id), idea.isIdea, looked.count <= tries else {
                setLooks(nil, for: key, in: defaults)
                continue
            }
            guard now.timeIntervalSinceReferenceDate - (looked.last ?? 0) > pause else { continue }
            setLooks(looked + [now.timeIntervalSinceReferenceDate], for: key, in: defaults)
            if await findRecipe(for: idea, in: library, quietly: true) { setLooks(nil, for: key, in: defaults) }
        }
    }

    private static func waiting(in defaults: UserDefaults) -> [String: [Double]] { defaults.dictionary(forKey: waitingKey) as? [String: [Double]] ?? [:] }

    private static func setLooks(_ looks: [Double]?, for key: String, in defaults: UserDefaults) {
        var waiting = waiting(in: defaults)
        waiting[key] = looks
        defaults.set(waiting, forKey: waitingKey)
    }

    /// Writes the video's recipe into the idea, keeping its ID, favorite and tags. Returns whether one was found.
    @discardableResult
    static func findRecipe(for idea: Recipe, in library: RecipeLibrary, quietly: Bool = false) async -> Bool {
        guard let address = idea.sourceURL, let url = URL(string: address),
              let result = try? await RecipeImporter.importResult(from: url),
              !result.recipe.ingredients.isEmpty || !result.recipe.steps.isEmpty,
              let current = library.recipe(id: idea.id), current.isIdea else {
            if !quietly { ToastCenter.shared.show("Couldn't find a recipe in that video yet", symbol: "exclamationmark.circle.fill") }
            return false
        }
        var recipe = result.recipe
        recipe.id = current.id
        recipe.createdAt = current.createdAt
        recipe.sourceURL = current.sourceURL
        recipe.sourceName = current.sourceName ?? recipe.sourceName
        recipe.isFavorite = current.isFavorite
        recipe.rating = current.rating
        recipe.wantToCook = current.wantToCook
        recipe.queuedAt = current.queuedAt
        recipe.tags = Array(Set(current.tags + recipe.tags)).sorted()
        await library.save(recipe, image: result.imageData.map(ImageChange.set) ?? .unchanged)
        ToastCenter.shared.show("Found the recipe for “\(recipe.title)”", symbol: "sparkles") { await library.save(current) }
        return true
    }
}

extension Feed {
    var isYouTube: Bool { url.contains("youtube.com/feeds/") }
    var symbol: String {
        if isYouTube { return "play.rectangle" }
        if url.contains("reddit.com") { return "bubble.left.and.bubble.right" }
        return "dot.radiowaves.up.forward"
    }
}

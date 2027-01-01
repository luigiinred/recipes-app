import Foundation
import RecipeKit

/// Who made a recipe that isn't yours, and where to find them.
struct FoundCredit: Hashable {
    enum Kind: Hashable { case site, channel, cookbook, web }

    var name: String
    var kind: Kind
    var link: URL?

    static func host(of url: URL?) -> String {
        guard let host = url?.host()?.lowercased() else { return "" }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// The credit on a recipe that's saved: the maker's name it was saved with, or the site's address.
    init?(saved recipe: Recipe) {
        let url = recipe.sourceURL.flatMap(URL.init(string:)).flatMap { ["http", "https"].contains($0.scheme?.lowercased()) ? $0 : nil }
        guard let name = [recipe.sourceName, url.map { Self.host(of: $0) }].compactMap({ $0 }).first(where: { !$0.isEmpty }) else { return nil }
        self.init(name: name, kind: recipe.video != nil ? .channel : .site, link: url)
    }

    init(name: String, kind: Kind, link: URL? = nil) {
        self.name = name
        self.kind = kind
        self.link = link
    }
}

/// A recipe you don't have yet, wherever it was found.
struct FoundRecipe: Identifiable, Hashable {
    enum Origin: Hashable {
        case post(FeedEntry)
        case web(URL)
        case cookbook(source: UUID, recipe: UUID)
    }

    var title: String
    var imageURL: URL?
    var credit: FoundCredit
    var published: Date?
    var minutes: Int?
    /// A video's running time, such as "12:04".
    var duration: String?
    var origin: Origin
    /// The recipe's own web address, when it has one.
    var address: URL?

    var id: String {
        switch origin {
        case .post(let entry): entry.id
        case .web(let url): url.absoluteString
        case .cookbook(let source, let recipe): "\(source)/\(recipe)"
        }
    }

    /// What marks two findings as the same recipe.
    var keys: [String] {
        var keys = [address.flatMap { RecipeAddress.key($0) }].compactMap { $0 }
        if case .cookbook(_, let recipe) = origin { keys.append("cookbook:" + recipe.uuidString.lowercased()) }
        return keys
    }

    var entry: FeedEntry? {
        switch origin {
        case .post(let entry): entry
        case .web(let url): FeedEntry(title: title, link: url, published: published, imageURL: imageURL)
        case .cookbook: nil
        }
    }

    var isVideo: Bool { address.map(VideoRecipeFinder.isVideo) ?? false }

    var zoomID: UUID {
        if case .cookbook(_, let recipe) = origin { return recipe }
        return FeedEntry.zoomID(for: address ?? URL(string: "https://example.com")!)
    }

    init(entry: FeedEntry, feed: Feed?) {
        self.init(entry: entry, source: feed?.title, kind: feed?.isYouTube == true ? .channel : .site)
    }

    init(entry: FeedEntry, source: String? = nil, kind: FoundCredit.Kind = .site) {
        let name = source.flatMap { $0.isEmpty ? nil : $0 } ?? FoundCredit.host(of: entry.link)
        title = entry.title
        imageURL = entry.imageURL
        credit = FoundCredit(name: name, kind: VideoRecipeFinder.isVideo(entry.link) ? .channel : kind, link: entry.link)
        published = entry.published
        origin = .post(entry)
        address = entry.link
    }

    init(result: RecipeSearchResult) {
        let kind: FoundCredit.Kind = switch result.kind {
        case .video: .channel
        case .site: .site
        case .web: .web
        }
        title = result.title
        imageURL = result.imageURL
        credit = FoundCredit(name: result.source.isEmpty ? FoundCredit.host(of: result.link) : result.source, kind: kind, link: result.link)
        duration = result.duration
        origin = .web(result.link)
        address = result.link
    }

    init(link: URL, title: String? = nil) {
        let host = FoundCredit.host(of: link)
        self.title = title.flatMap { $0.isEmpty ? nil : $0 } ?? host
        credit = FoundCredit(name: host, kind: .web, link: link)
        origin = .web(link)
        address = link
        imageURL = YouTubeImporter.videoID(from: link).flatMap { URL(string: "https://i.ytimg.com/vi/\($0)/hqdefault.jpg") }
    }

    /// A link that's only known by its site so far.
    var isTitled: Bool { title != credit.name }

    init(recipe: Recipe, in source: DiscoverSource) {
        let link = recipe.sourceURL.flatMap(URL.init(string:)).flatMap { ["http", "https"].contains($0.scheme?.lowercased()) ? $0 : nil }
        title = recipe.title
        credit = FoundCredit(name: source.name, kind: .cookbook, link: link)
        minutes = recipe.totalMinutes
        origin = .cookbook(source: source.id, recipe: recipe.id)
        address = link
    }
}

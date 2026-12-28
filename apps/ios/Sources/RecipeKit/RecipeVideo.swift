import Foundation

/// A video the app can play on a recipe's page.
public enum RecipeVideo: Hashable, Sendable {
    case youTube(String)
    case facebook(String)

    public init?(url: URL) {
        if let id = YouTubeImporter.videoID(from: url) {
            self = .youTube(id)
        } else if let id = FacebookImporter.videoID(from: url) {
            self = .facebook(id)
        } else {
            return nil
        }
    }

    public var siteName: String {
        switch self {
        case .youTube: "YouTube"
        case .facebook: "Facebook"
        }
    }

    /// The video's own page. Facebook links can't start partway through.
    public func link(at seconds: Int) -> String {
        switch self {
        case .youTube(let id): "https://youtu.be/\(id)?t=\(seconds)"
        case .facebook(let id): FacebookImporter.reelURL(id)
        }
    }

    /// Width over height.
    public func aspectRatio() async -> Double {
        switch self {
        case .youTube(let id): await YouTubeImporter.aspectRatio(id: id) ?? 16 / 9
        case .facebook(let id): await FacebookImporter.aspectRatio(id: id) ?? 9 / 16
        }
    }

    public func captions() async -> [CaptionSegment] {
        switch self {
        case .youTube(let id): await YouTubeImporter.fetchCaptions(id: id)
        case .facebook(let id): await FacebookImporter.fetchVideo(id: id)?.captions ?? []
        }
    }

    /// Step start times for a recipe imported from a video; nil when there is no video or no captions.
    public static func timestamps(for recipe: Recipe) async -> [Int?]? {
        guard let captions = await recipe.video?.captions(), !captions.isEmpty else { return nil }
        return StepTimestamper.align(steps: recipe.steps, captions: captions)
    }
}

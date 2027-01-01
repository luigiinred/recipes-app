import Foundation

public extension URL {
    /// Feeds, pages and links from elsewhere can name any address; only these are fetched or opened.
    var isWeb: Bool { ["http", "https"].contains(scheme?.lowercased()) && host()?.isEmpty == false }
}

/// Tells whether two web addresses lead to the same recipe.
public enum RecipeAddress {
    private static let tracking: Set<String> = ["fbclid", "gclid", "igshid", "igsh", "mc_cid", "mc_eid", "msclkid", "si", "feature"]

    /// The same for every way of writing one address, or nil when it isn't on the web.
    public static func key(_ address: String?) -> String? {
        guard let text = address?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        guard let url = URL(string: text.contains("://") ? text : "https://" + text) else { return nil }
        return key(url)
    }

    public static func key(_ url: URL) -> String? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: true), ["http", "https"].contains(parts.scheme?.lowercased()),
              var host = parts.host?.lowercased(), !host.isEmpty else { return nil }
        if let id = YouTubeImporter.videoID(from: url) { return "youtube.com/" + id }
        for prefix in ["www.", "m."] where host.hasPrefix(prefix) && host.dropFirst(prefix.count).contains(".") {
            host.removeFirst(prefix.count)
            break
        }
        var path = parts.path
        while path.hasSuffix("/") { path.removeLast() }
        let query = (parts.queryItems ?? [])
            .filter { !tracking.contains($0.name.lowercased()) && !$0.name.lowercased().hasPrefix("utm_") }
            .map { "\($0.name)=\($0.value ?? "")" }
            .sorted().joined(separator: "&")
        let port = parts.port.map { ":\($0)" } ?? ""
        return host + port + path + (query.isEmpty ? "" : "?" + query)
    }

    /// The address someone typed or pasted, when that's all the text is.
    public static func pasted(_ text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(where: \.isWhitespace) else { return nil }
        let isComplete = text.lowercased().hasPrefix("http://") || text.lowercased().hasPrefix("https://")
        guard isComplete || text.contains("/"), let url = URL(string: isComplete ? text : "https://" + text),
              let host = url.host(), host.contains("."), !host.hasPrefix("."), !host.hasSuffix(".") else { return nil }
        return url
    }

    /// An address without the sign-in details or query it may carry.
    public static func bare(_ url: URL) -> URL {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: true) else { return url }
        (parts.user, parts.password, parts.query, parts.fragment) = (nil, nil, nil, nil)
        return parts.url ?? url
    }
}

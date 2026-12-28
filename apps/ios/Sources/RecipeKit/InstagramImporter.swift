import Foundation

enum InstagramImporter {
    static let site = "Instagram"

    static func handles(_ url: URL) -> Bool { SocialPage.handles(url, ["instagram.com", "instagr.am"]) }

    static func shortcode(in url: URL) -> String? {
        let parts = url.pathComponents
        guard let kind = parts.firstIndex(where: { ["p", "reel", "reels", "tv"].contains($0) }), kind + 1 < parts.count else { return nil }
        return parts[kind + 1]
    }

    static func fetchPost(from url: URL) async throws -> SocialPost {
        let page = try await SocialPage.fetch(url, site: site)
        if let post = post(fromHTML: page.html) { return post }
        // Instagram sometimes leaves the caption off the page, but not off the version other sites embed.
        guard let code = shortcode(in: page.url) ?? shortcode(in: url),
              let embed = URL(string: "https://www.instagram.com/p/\(code)/embed/captioned/"),
              let text = caption(inEmbed: try await SocialPage.fetch(embed, site: site).html) else {
            throw SocialPage.unreadable(site)
        }
        return SocialPost(
            site: site, url: "https://www.instagram.com/p/\(code)/", author: "", text: text,
            imageURL: SocialPage.meta("og:image", in: page.html)
        )
    }

    /// The page title is `Name on Instagram: "the whole caption"`.
    static func post(fromHTML html: String) -> SocialPost? {
        guard let title = SocialPage.meta("og:title", in: html), let mark = title.range(of: #" on Instagram: ""#) else { return nil }
        var text = String(title[mark.upperBound...])
        if text.hasSuffix("\"") { text.removeLast() }
        guard !text.isEmpty else { return nil }
        return SocialPost(
            site: site, url: SocialPage.meta("og:url", in: html) ?? "", author: String(title[..<mark.lowerBound]), text: text,
            imageURL: SocialPage.meta("og:image", in: html)
        )
    }

    static func caption(inEmbed html: String) -> String? {
        guard let start = html.range(of: #"class="Caption""#) else { return nil }
        let block = html[start.upperBound...]
        guard let name = block.range(of: "</a>"), let end = block.range(of: "<div", range: name.upperBound..<block.endIndex) else { return nil }
        let text = block[name.upperBound..<end.lowerBound].replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: .regularExpression)
        let cleaned = RecipeImporter.clean(text)
        return cleaned.isEmpty ? nil : cleaned
    }
}

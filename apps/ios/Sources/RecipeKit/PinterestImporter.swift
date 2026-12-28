import Foundation

/// Most pins point at a recipe on another site, which is the one worth importing.
enum PinterestImporter {
    static let site = "Pinterest"

    static func handles(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == "pin.it" || host.range(of: #"(^|\.)pinterest\.(com|[a-z]{2}|com?\.[a-z]{2})$"#, options: .regularExpression) != nil
    }

    static func importResult(from url: URL, progress: ImportProgress?) async throws -> ImportResult {
        progress?(.plan(["Opening the pin"]))
        progress?(.began(0))
        let page = try await SocialPage.fetch(url, site: site)
        progress?(.finished(0))
        let pin = post(fromHTML: page.html)
        if let source = source(inHTML: page.html) {
            do {
                return try await RecipeImporter.importResult(from: source, progress: progress)
            } catch where pin == nil || error is CancellationError {
                throw error
            } catch {}
        }
        guard let pin else { throw SocialPage.unreadable(site) }
        return try await SocialPostImporter.importResult(progress: progress) { pin }
    }

    static func source(inHTML html: String) -> URL? {
        guard let url = SocialPage.meta("pinterestapp:source", in: html).flatMap(URL.init(string:)),
              ["http", "https"].contains(url.scheme?.lowercased()), !handles(url) else { return nil }
        return url
    }

    static func post(fromHTML html: String) -> SocialPost? {
        guard let data = SocialPage.firstMatch(#"<script[^>]*application/ld\+json[^>]*>([\s\S]*?)</script>"#, in: html),
              let pin = try? JSONDecoder().decode(Pin.self, from: Data(data.utf8)), let title = pin.headline, !title.isEmpty else { return nil }
        return SocialPost(
            site: site, url: SocialPage.meta("og:url", in: html) ?? "", author: pin.author?.name ?? "",
            text: description(inHTML: html) ?? pin.articleBody ?? "", videoTitle: title, imageURL: SocialPage.meta("og:image", in: html)
        )
    }

    /// The structured data cuts the description short, so the page's own copy is read first.
    private static func description(inHTML html: String) -> String? {
        for key in ["closeupUnifiedDescription", "closeup_unified_description"] {
            if let value = SocialPage.firstMatch(#""\#(key)":("(?:[^"\\]|\\.)*")"#, in: html),
               let text = try? JSONDecoder().decode(String.self, from: Data(value.utf8)), !text.isEmpty { return text }
        }
        return nil
    }

    private struct Pin: Decodable {
        struct Person: Decodable { let name: String? }
        let headline: String?
        let articleBody: String?
        let author: Person?
    }
}

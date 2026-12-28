import Foundation

enum TikTokImporter {
    static let site = "TikTok"

    static func handles(_ url: URL) -> Bool { SocialPage.handles(url, ["tiktok.com"]) }

    static func fetchPost(from url: URL) async throws -> SocialPost {
        let page = try await SocialPage.fetch(url, site: site)
        guard let found = post(fromHTML: page.html) else { throw SocialPage.unreadable(site) }
        var post = found.post
        if let link = found.captionsURL, let file = try? await SocialPage.fetch(link, site: site) {
            post.captions = SocialPage.captions(file.html)
        }
        return post
    }

    static func post(fromHTML html: String) -> (post: SocialPost, captionsURL: URL?)? {
        guard let data = SocialPage.firstMatch(#"<script id="__UNIVERSAL_DATA_FOR_REHYDRATION__"[^>]*>([\s\S]*?)</script>"#, in: html),
              let page = try? JSONDecoder().decode(Page.self, from: Data(data.utf8)), let item = page.scope.detail?.itemInfo?.itemStruct else { return nil }
        let tracks = item.video?.subtitleInfos ?? []
        let track = tracks.first { $0.LanguageCodeName?.hasPrefix("en") == true } ?? tracks.first
        let author = item.author
        let post = SocialPost(
            site: site, url: "https://www.tiktok.com/@\(author?.uniqueId ?? "")/video/\(item.id)", author: author?.nickname ?? "",
            text: lines(from: item.desc ?? ""), imageURL: item.video?.originCover ?? item.video?.cover
        )
        return (post, track?.Url.flatMap(URL.init(string:)))
    }

    /// TikTok runs a caption together, so headings, bullets and numbered steps get their lines back.
    static func lines(from caption: String) -> String {
        func replace(_ pattern: String, _ template: String, in text: String) -> String {
            text.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
        }
        var text = replace(#"(\s*#[\p{L}\p{N}_]+)+\s*$"#, "", in: caption)
        guard !text.contains("\n") else { return text }
        let headings = "ingredients|method|instructions|directions|steps|preparation"
        text = replace(#"(?:^|\s+)((?i:\#(headings))\s*:|\#(headings.uppercased())\b:?)\s*"#, "\n$1\n", in: text)
        text = replace(#"\s+[-•➡]\x{FE0F}?\s*(?=[\p{L}\p{N}½¼¾⅓⅔⅛])"#, "\n- ", in: text)
        text = replace(#"\s*(\d)\x{FE0F}?\x{20E3}\s*"#, "\n$1. ", in: text)
        text = replace(#"\s+(\d{1,2}[.)])\s+(?=\p{Lu})"#, "\n$1 ", in: text)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private struct Page: Decodable {
        let scope: Scope
        enum CodingKeys: String, CodingKey { case scope = "__DEFAULT_SCOPE__" }
    }

    private struct Scope: Decodable {
        let detail: Detail?
        enum CodingKeys: String, CodingKey { case detail = "webapp.video-detail" }
    }

    private struct Detail: Decodable { let itemInfo: ItemInfo? }
    private struct ItemInfo: Decodable { let itemStruct: Item? }
    private struct Item: Decodable {
        let id: String
        let desc: String?
        let author: Author?
        let video: Video?
    }

    private struct Author: Decodable {
        let uniqueId: String?
        let nickname: String?
    }

    private struct Video: Decodable {
        let cover: String?
        let originCover: String?
        let subtitleInfos: [Track]?
    }

    private struct Track: Decodable {
        let LanguageCodeName: String?
        let Url: String?
    }
}

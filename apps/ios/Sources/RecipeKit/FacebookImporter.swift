import Foundation

public enum FacebookImporter {
    public static func handles(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return ["facebook.com", "fb.watch"].contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// The id of the video a link names outright; share links need resolving first.
    static func videoID(from url: URL) -> String? {
        guard handles(url) else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        func valid(_ id: String?) -> String? {
            guard let id, id.range(of: #"^\d{5,}$"#, options: .regularExpression) != nil else { return nil }
            return id
        }
        if parts.first == "watch" { return valid(SocialPage.queryValue("v", in: url)) }
        if parts.first == "reel", parts.count > 1 { return valid(parts[1]) }
        if parts.contains("videos") { return valid(parts.last) }
        return nil
    }

    // MARK: - Fetching

    // Facebook serves phones a small page with the post's text, and desktops the full player with its captions.
    private static let phone = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1"
    public static let desktop = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Safari/605.1.15"

    static func fetchPost(from url: URL) async throws -> SocialPost {
        async let phonePage = fetch(url, userAgent: phone)
        let id = await resolveVideoID(url)
        var video: (html: String, title: String?, captions: [CaptionSegment])?
        if let id { video = await fetchVideo(id: id) }
        var details = post(fromHTML: try await phonePage.html)
        if details == nil { details = (video?.html).flatMap(post(fromHTML:)) }
        guard var post = details else {
            throw RecipeError.invalid("Couldn't read that Facebook post. It may be private, in a group, or only shown to people who are logged in.")
        }
        if let id { post.url = reelURL(id) } else if post.url.isEmpty { post.url = url.absoluteString }
        post.videoTitle = video?.title
        post.captions = video?.captions ?? []
        return post
    }

    static func fetchVideo(id: String) async -> (html: String, title: String?, captions: [CaptionSegment])? {
        guard let reel = URL(string: reelURL(id)), let page = try? await fetch(reel, userAgent: desktop) else { return nil }
        var captions: [CaptionSegment] = []
        if let link = captionsURL(in: page.html, videoID: id), let file = try? await fetch(link, userAgent: desktop) {
            captions = SocialPage.captions(file.html)
        }
        return (page.html, videoTitle(in: page.html), captions)
    }

    /// The page Facebook offers for playing a video inside other sites and apps.
    public static func embedURL(id: String) -> URL {
        URL(string: "https://www.facebook.com/plugins/video.php?href=https%3A%2F%2Fwww.facebook.com%2Freel%2F\(id)%2F&show_text=false")!
    }

    static func aspectRatio(id: String) async -> Double? {
        guard let page = try? await fetch(embedURL(id: id), userAgent: desktop) else { return nil }
        return aspectRatio(inEmbed: page.html)
    }

    static func aspectRatio(inEmbed html: String) -> Double? {
        guard let ratio = SocialPage.firstMatch(#""aspect_ratio":([0-9.]+)"#, in: html).flatMap(Double.init), ratio > 0 else { return nil }
        return min(max(ratio, 0.5), 2.4)
    }

    static func reelURL(_ id: String) -> String { "https://www.facebook.com/reel/\(id)/" }

    private static func resolveVideoID(_ url: URL) async -> String? {
        if let id = videoID(from: url) { return id }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard let page = try? await fetch(url, userAgent: desktop) else { return nil }
        if let id = videoID(from: page.url) { return id }
        guard let target = redirectTarget(in: page.html) else { return nil }
        if let id = videoID(from: target) { return id }
        // Only for shared reels and videos is the story id also the video's id.
        guard parts.count > 1, parts[0] == "share", ["r", "v"].contains(parts[1]),
              let story = SocialPage.queryValue("story_fbid", in: target),
              story.range(of: #"^\d{5,}$"#, options: .regularExpression) != nil else { return nil }
        return story
    }

    private static func fetch(_ url: URL, userAgent: String) async throws -> (html: String, url: URL) {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,*/*;q=0.8", forHTTPHeaderField: "Accept")
        // Facebook answers 400 without these.
        for (field, value) in ["Mode": "navigate", "Dest": "document", "Site": "none"] {
            request.setValue(value, forHTTPHeaderField: "Sec-Fetch-\(field)")
        }
        request.httpShouldHandleCookies = false
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw RecipeError.invalid("Facebook returned HTTP \(http.statusCode).")
        }
        return (String(decoding: data, as: UTF8.self), response.url ?? url)
    }

    // MARK: - Reading pages

    static func post(fromHTML html: String) -> SocialPost? {
        guard let text = SocialPage.meta("og:description", in: html),
              SocialPage.meta("og:title", in: html)?.hasPrefix("Log in") != true else { return nil }
        // On video pages og:title is the whole caption, ending in the author.
        let author = (SocialPage.meta("og:title", in: html) ?? "")
            .components(separatedBy: " | ").filter { $0 != "Facebook" }.last ?? ""
        return SocialPost(
            site: "Facebook", url: SocialPage.meta("og:url", in: html) ?? "", author: author, text: text, imageURL: SocialPage.meta("og:image", in: html)
        )
    }

    static func redirectTarget(in html: String) -> URL? {
        SocialPage.firstMatch(#"http-equiv="refresh"\s+content="\d+;\s*url=([^"]+)""#, in: html).flatMap { URL(string: RecipeImporter.clean($0)) }
    }

    static func videoTitle(in html: String) -> String? {
        guard let object = SocialPage.firstMatch(#""seo_llm_content":(\{[^}]*\})"#, in: html),
              let json = try? JSONSerialization.jsonObject(with: Data(object.utf8)) as? [String: Any] else { return nil }
        return json["title"] as? String
    }

    /// The English captions, or else the first ones offered. Pages also carry other videos' captions, so the id after the list must match.
    static func captionsURL(in html: String, videoID: String) -> URL? {
        guard let regex = try? NSRegularExpression(pattern: #""video_available_captions_locales":(\[[^\]]*\])"#) else { return nil }
        for match in regex.matches(in: html, range: NSRange(html.startIndex..., in: html)) {
            guard let range = Range(match.range(at: 1), in: html),
                  SocialPage.firstMatch(#""id":"(\d+)""#, in: html[range.upperBound...].prefix(60_000)) == videoID,
                  let tracks = try? JSONSerialization.jsonObject(with: Data(html[range].utf8)) as? [[String: Any]] else { continue }
            let track = tracks.first { ($0["locale"] as? String)?.hasPrefix("en") == true } ?? tracks.first
            if let link = track?["captions_url"] as? String { return URL(string: link) }
        }
        return nil
    }
}

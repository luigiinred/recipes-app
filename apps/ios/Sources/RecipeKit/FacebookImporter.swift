import Foundation

public struct FacebookPost: Sendable {
    public var url: String
    public var author: String
    public var text: String
    /// Facebook's own name for the dish in a video, usually more use than a teaser caption.
    public var videoTitle: String?
    public var captions: [CaptionSegment]
    public var imageURL: String?

    public init(url: String, author: String, text: String, videoTitle: String? = nil, captions: [CaptionSegment] = [], imageURL: String? = nil) {
        self.url = url
        self.author = author
        self.text = text
        self.videoTitle = videoTitle
        self.captions = captions
        self.imageURL = imageURL
    }

    public var transcript: String? {
        captions.isEmpty ? nil : captions.map(\.text).joined(separator: " ")
    }
}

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
        if parts.first == "watch" { return valid(queryValue("v", in: url)) }
        if parts.first == "reel", parts.count > 1 { return valid(parts[1]) }
        if parts.contains("videos") { return valid(parts.last) }
        return nil
    }

    public static func importResult(from url: URL, progress: ImportProgress? = nil) async throws -> ImportResult {
        progress?(.plan(["Finding the post and captions", "Reading the recipe", "Writing it up with the on-device model", "Downloading the photo"]))
        TranscriptRecipeExtractor.prewarm()
        progress?(.began(0))
        let post = try await fetchPost(from: url)
        progress?(.finished(0))
        progress?(.began(3))
        async let photo = RecipeImageProcessing.download(post.imageURL)

        progress?(.began(1))
        var (recipe, complete) = build(from: post, extracted: nil)
        progress?(.finished(1))
        let written = YouTubeImporter.cleanDescription(post.text)
        let source = [written, post.transcript ?? ""].filter { !$0.isEmpty }.joined(separator: "\n\n")
        var aiNote: String?
        if complete || source.isEmpty {
            progress?(.skipped(2))
        } else {
            progress?(.began(2))
            switch await TranscriptRecipeExtractor.run(title: recipe.title, transcript: source) {
            case .extracted(let extracted):
                if isGrounded(extracted, in: source) { (recipe, complete) = build(from: post, extracted: extracted) }
            case .unavailable(let status): aiNote = status.explanation
            case .failed(let reason): aiNote = "Apple Intelligence couldn't write the recipe: \(reason)"
            }
            progress?(.finished(2))
        }
        let image = await photo
        progress?(.finished(3))
        var message: String?
        if !complete {
            message = post.transcript == nil
                ? "This post's text doesn't include a full recipe, and it has no captions to read. Add the ingredients and steps below."
                : "This post's text doesn't include a full recipe. Check the ingredients and steps below against the video."
            if let aiNote { message = (message ?? "") + " " + aiNote }
        }
        return ImportResult(
            recipe: recipe, imageData: image, isComplete: complete, sourceText: complete ? nil : source,
            sourceTitle: post.transcript == nil ? "Post" : "Post and captions", message: message
        )
    }

    /// Given only a teaser, the model makes up a recipe, so most ingredients must be named in the source.
    static func isGrounded(_ extracted: TranscriptRecipeExtractor.Extracted, in source: String) -> Bool {
        func words(_ text: String) -> [String] {
            text.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count > 2 }
        }
        let sourceWords = Set(words(source))
        let named = extracted.ingredients.filter { ingredient in
            words(Ingredient(parsing: ingredient).item).contains { word in
                sourceWords.contains(word) || sourceWords.contains(word + "s") || (word.hasSuffix("s") && sourceWords.contains(String(word.dropLast())))
            }
        }
        return named.count >= 2 && named.count * 2 > extracted.ingredients.count
    }

    static func build(from post: FacebookPost, extracted: TranscriptRecipeExtractor.Extracted?) -> (Recipe, Bool) {
        let cleaned = YouTubeImporter.cleanDescription(post.text)
        var recipe = RecipeTextParser.parse("Title\n" + cleaned, requiresHeadings: true)
        recipe.title = title(for: post, text: cleaned)
        recipe.sourceURL = post.url
        recipe.imageURL = post.imageURL
        if let extracted {
            if recipe.ingredients.count < 2 { recipe.ingredients = extracted.ingredients }
            if recipe.steps.isEmpty { recipe.steps = extracted.steps }
            if recipe.servings == nil { recipe.servings = extracted.servings }
            if !extracted.summary.isEmpty { recipe.summary = extracted.summary }
        }
        recipe.tags = ["Facebook"]
        if recipe.summary.count > 300 { recipe.summary = String(recipe.summary.prefix(297)) + "…" }
        if recipe.summary.isEmpty, !post.author.isEmpty { recipe.summary = "From \(post.author) on Facebook." }
        recipe.stepTimestamps = StepTimestamper.align(steps: recipe.steps, captions: post.captions)
        let complete = recipe.ingredients.count >= 2 && !recipe.steps.isEmpty
        if !complete { recipe.notes = String(cleaned.prefix(2000)) }
        return (recipe, complete)
    }

    private static func title(for post: FacebookPost, text: String) -> String {
        if let title = post.videoTitle, !title.isEmpty { return RecipeStandards.importedTitle(title) }
        guard let line = text.split(whereSeparator: \.isNewline).first.map(String.init) else {
            return post.author.isEmpty ? "Facebook Recipe" : "Recipe from \(post.author)"
        }
        let title = RecipeStandards.importedTitle(line)
        return title.count > 80 ? String(title.prefix(79)) + "…" : title
    }

    // MARK: - Fetching

    // Facebook serves phones a small page with the post's text, and desktops the full player with its captions.
    private static let phone = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1"
    public static let desktop = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Safari/605.1.15"

    static func fetchPost(from url: URL) async throws -> FacebookPost {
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
            captions = parseSRT(file.html)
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
        guard let ratio = firstMatch(#""aspect_ratio":([0-9.]+)"#, in: html).flatMap(Double.init), ratio > 0 else { return nil }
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
              let story = queryValue("story_fbid", in: target),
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

    static func post(fromHTML html: String) -> FacebookPost? {
        guard let text = meta("og:description", in: html),
              meta("og:title", in: html)?.hasPrefix("Log in") != true else { return nil }
        // On video pages og:title is the whole caption, ending in the author.
        let author = (meta("og:title", in: html) ?? "")
            .components(separatedBy: " | ").filter { $0 != "Facebook" }.last ?? ""
        return FacebookPost(
            url: meta("og:url", in: html) ?? "", author: author, text: text, imageURL: meta("og:image", in: html)
        )
    }

    static func redirectTarget(in html: String) -> URL? {
        firstMatch(#"http-equiv="refresh"\s+content="\d+;\s*url=([^"]+)""#, in: html).flatMap { URL(string: RecipeImporter.clean($0)) }
    }

    static func videoTitle(in html: String) -> String? {
        guard let object = firstMatch(#""seo_llm_content":(\{[^}]*\})"#, in: html),
              let json = try? JSONSerialization.jsonObject(with: Data(object.utf8)) as? [String: Any] else { return nil }
        return json["title"] as? String
    }

    /// The English captions, or else the first ones offered. Pages also carry other videos' captions, so the id after the list must match.
    static func captionsURL(in html: String, videoID: String) -> URL? {
        guard let regex = try? NSRegularExpression(pattern: #""video_available_captions_locales":(\[[^\]]*\])"#) else { return nil }
        for match in regex.matches(in: html, range: NSRange(html.startIndex..., in: html)) {
            guard let range = Range(match.range(at: 1), in: html),
                  firstMatch(#""id":"(\d+)""#, in: html[range.upperBound...].prefix(60_000)) == videoID,
                  let tracks = try? JSONSerialization.jsonObject(with: Data(html[range].utf8)) as? [[String: Any]] else { continue }
            let track = tracks.first { ($0["locale"] as? String)?.hasPrefix("en") == true } ?? tracks.first
            if let link = track?["captions_url"] as? String { return URL(string: link) }
        }
        return nil
    }

    static func parseSRT(_ text: String) -> [CaptionSegment] {
        func seconds(_ stamp: String) -> Double? {
            let parts = stamp.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".").split(separator: ":").map { Double($0) }
            guard parts.count == 3, let hours = parts[0], let minutes = parts[1], let seconds = parts[2] else { return nil }
            return hours * 3600 + minutes * 60 + seconds
        }
        return text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n").compactMap { block in
            let lines = block.split(separator: "\n").map(String.init)
            guard let timing = lines.firstIndex(where: { $0.contains("-->") }) else { return nil }
            let times = lines[timing].components(separatedBy: "-->")
            let words = RecipeImporter.clean(lines[(timing + 1)...].joined(separator: " "))
            guard times.count == 2, let start = seconds(times[0]), let end = seconds(times[1]), !words.isEmpty else { return nil }
            return CaptionSegment(start: start, duration: end - start, text: words)
        }
    }

    private static func meta(_ name: String, in html: String) -> String? {
        let value = firstMatch(#"<meta\s+(?:property|name)="\#(NSRegularExpression.escapedPattern(for: name))"\s+content="([^"]*)""#, in: html)
            .map(RecipeImporter.clean)
        return value?.isEmpty == false ? value : nil
    }

    private static func firstMatch(_ pattern: String, in text: some StringProtocol) -> String? {
        let text = String(text)
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    private static func queryValue(_ name: String, in url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
    }
}

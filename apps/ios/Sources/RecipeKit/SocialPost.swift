import Foundation

public struct SocialPost: Sendable {
    /// The site's name, as people write it.
    public var site: String
    public var url: String
    public var author: String
    public var text: String
    /// The site's own name for the dish in a video, usually more use than a teaser caption.
    public var videoTitle: String?
    public var captions: [CaptionSegment]
    public var imageURL: String?

    public init(site: String, url: String, author: String, text: String, videoTitle: String? = nil, captions: [CaptionSegment] = [], imageURL: String? = nil) {
        self.site = site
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

/// Turns a public post into a recipe: its written text first, then its captions with the on-device model.
enum SocialPostImporter {
    static func importResult(
        progress: ImportProgress?, fetch: () async throws -> SocialPost
    ) async throws -> ImportResult {
        progress?(.plan(["Finding the post and captions", "Reading the recipe", SlowImportStep.writing, "Downloading the photo"]))
        TranscriptRecipeExtractor.prewarm()
        progress?(.began(0))
        let post = try await fetch()
        try Task.checkCancellation()
        progress?(.finished(0))
        progress?(.began(3))
        async let photo = RecipeImageProcessing.download(post.imageURL)

        progress?(.began(1))
        var (recipe, complete) = build(from: post, extracted: nil)
        progress?(.titled(recipe.title))
        progress?(.finished(1))
        let written = YouTubeImporter.cleanDescription(post.text)
        let source = [written, post.transcript ?? ""].filter { !$0.isEmpty }.joined(separator: "\n\n")
        var aiNote: String?
        if complete || source.isEmpty {
            progress?(.skipped(2))
        } else {
            progress?(.source(written.split(whereSeparator: \.isNewline).map(String.init) + post.captions.map(\.text)))
            progress?(.began(2))
            switch await TranscriptRecipeExtractor.run(title: recipe.title, transcript: source, progress: progress) {
            case .extracted(let extracted):
                if let extracted = grounded(extracted, in: source) { (recipe, complete) = build(from: post, extracted: extracted) }
            case .unavailable(let status): aiNote = status.explanation
            case .failed(let reason): aiNote = "Apple Intelligence couldn't write the recipe: \(reason)"
            }
            progress?(.finished(2))
        }
        if complete { progress?(.read(recipe)) }
        let image = await photo
        try Task.checkCancellation()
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
        let sourceWords = words(source)
        let named = extracted.ingredients.filter { isNamed($0, in: sourceWords) }
        return named.count >= 2 && named.count * 2 > extracted.ingredients.count
    }

    static func words(_ text: String) -> Set<String> {
        Set(text.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count > 2 })
    }

    static func isNamed(_ ingredient: String, in sourceWords: Set<String>) -> Bool {
        words(Ingredient(parsing: ingredient).item).contains { word in
            sourceWords.contains(word) || sourceWords.contains(word + "s") || (word.hasSuffix("s") && sourceWords.contains(String(word.dropLast())))
        }
    }

    /// Nil when the recipe is made up; otherwise the recipe without the amounts its source never gives.
    static func grounded(_ extracted: TranscriptRecipeExtractor.Extracted, in source: String) -> TranscriptRecipeExtractor.Extracted? {
        guard isGrounded(extracted, in: source) else { return nil }
        var result = extracted
        let amounts = SourceAmounts(source)
        result.ingredients = extracted.ingredients.map(amounts.supported)
        return result
    }

    static func build(from post: SocialPost, extracted: TranscriptRecipeExtractor.Extracted?) -> (Recipe, Bool) {
        let cleaned = YouTubeImporter.cleanDescription(post.text)
        let lines = withStepHeading(cleaned.split(whereSeparator: \.isNewline).map(String.init))
        let titleLine = post.videoTitle?.isEmpty == false ? nil : lines.first { !isTeaser($0) }.flatMap { isHeading($0, ingredientHeading) ? nil : $0 }
        let body = lines.filter { !isTeaser($0) && $0 != titleLine }.joined(separator: "\n")
        var recipe = RecipeTextParser.parse("Title\n" + body, requiresHeadings: true)
        recipe.title = title(for: post, line: titleLine)
        recipe.sourceURL = post.url
        recipe.sourceName = post.author.isEmpty ? nil : post.author
        recipe.imageURL = post.imageURL
        if let extracted {
            if recipe.ingredients.count < 2 { recipe.ingredients = extracted.ingredients }
            if recipe.steps.isEmpty { recipe.steps = extracted.steps }
            if recipe.servings == nil { recipe.servings = extracted.servings }
            if !extracted.summary.isEmpty { recipe.summary = extracted.summary }
        }
        recipe.tags = [post.site]
        if recipe.summary.count > 300 { recipe.summary = String(recipe.summary.prefix(297)) + "…" }
        if recipe.summary.isEmpty, !post.author.isEmpty { recipe.summary = "From \(post.author) on \(post.site)." }
        recipe.stepTimestamps = StepTimestamper.align(steps: recipe.steps, captions: post.captions)
        let complete = recipe.ingredients.count >= 2 && !recipe.steps.isEmpty
        if !complete { recipe.notes = String(cleaned.prefix(2000)) }
        return (recipe, complete)
    }

    private static func title(for post: SocialPost, line: String?) -> String {
        if let title = post.videoTitle, !title.isEmpty { return RecipeStandards.importedTitle(title) }
        let plain = (line ?? "").unicodeScalars.filter { !($0.properties.isEmoji && $0.value > 0x2000) && ![0xFE0F, 0x200D].contains($0.value) }
        let title = RecipeStandards.importedTitle(String(String.UnicodeScalarView(plain)))
        guard title.contains(where: \.isLetter) else {
            return post.author.isEmpty ? "\(post.site) Recipe" : "Recipe from \(post.author)"
        }
        return title.count > 80 ? String(title.prefix(79)) + "…" : title
    }

    /// Posts often go straight from the ingredients to "1️⃣ Boil the pasta", with no heading in between.
    static func withStepHeading(_ lines: [String]) -> [String] {
        var lines = lines.map {
            $0.replacingOccurrences(of: #"^(\d)\x{FE0F}?\x{20E3}\s*"#, with: "$1. ", options: .regularExpression)
        }
        guard let start = lines.firstIndex(where: { isHeading($0, ingredientHeading) }),
              !lines.contains(where: { isHeading($0, "method|directions|instructions|steps|preparation|procedure|how to make") }),
              let step = lines[start...].firstIndex(where: { $0.range(of: #"^1[.)]\s+\p{Lu}"#, options: .regularExpression) != nil }) else { return lines }
        lines.insert("Method", at: step)
        return lines
    }

    private static let ingredientHeading = "ingredients?"

    private static func isHeading(_ line: String, _ words: String) -> Bool {
        line.range(of: "^\\W*(\(words))\\b", options: [.regularExpression, .caseInsensitive]) != nil && line.count < 40
    }

    /// "Full recipe in caption" and "Save this for later", which often come before the dish's name.
    private static func isTeaser(_ line: String) -> Bool {
        line.range(of: #"\brecipe (is )?(in|below)\b|^(full )?recipe\W*$|^save (this|for later)"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
}

/// Reading the public page a site serves to someone who isn't logged in.
enum SocialPage {
    static let desktop = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Safari/605.1.15"

    static func handles(_ url: URL, _ domains: [String]) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return domains.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// Follows share links, so the URL that comes back is the post's own.
    static func fetch(_ url: URL, site: String) async throws -> (html: String, url: URL) {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(desktop, forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,*/*;q=0.8", forHTTPHeaderField: "Accept")
        for (field, value) in ["Mode": "navigate", "Dest": "document", "Site": "none"] {
            request.setValue(value, forHTTPHeaderField: "Sec-Fetch-\(field)")
        }
        request.httpShouldHandleCookies = false
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw RecipeError.invalid("\(site) returned HTTP \(http.statusCode).")
        }
        return (String(decoding: data, as: UTF8.self), response.url ?? url)
    }

    static func unreadable(_ site: String) -> RecipeError {
        .invalid("Couldn't read that \(site) post. It may be private, deleted, or only shown to people who are logged in.")
    }

    /// Reads SRT and WebVTT, which differ only in the decimal mark.
    static func captions(_ text: String) -> [CaptionSegment] {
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

    static func meta(_ name: String, in html: String) -> String? {
        let name = NSRegularExpression.escapedPattern(for: name)
        let value = (firstMatch(#"<meta\s+(?:property|name)="\#(name)"\s+content="([^"]*)""#, in: html)
            ?? firstMatch(#"<meta\s+content="([^"]*)"[^>]*\s(?:property|name)="\#(name)""#, in: html)).map(RecipeImporter.clean)
        return value?.isEmpty == false ? value : nil
    }

    static func firstMatch(_ pattern: String, in text: some StringProtocol) -> String? {
        let text = String(text)
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    static func queryValue(_ name: String, in url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
    }
}

/// The numbers and units a text mentions, in digits or in words.
struct SourceAmounts {
    private let numbers: Set<String>
    private let units: Set<IngredientUnit>

    static let spoken: [String: String] = [
        "a": "1", "an": "1", "one": "1", "two": "2", "couple": "2", "pair": "2", "three": "3", "four": "4",
        "five": "5", "six": "6", "seven": "7", "eight": "8", "nine": "9", "ten": "10", "eleven": "11",
        "twelve": "12", "dozen": "12", "fifteen": "15", "twenty": "20", "thirty": "30", "forty": "40",
        "fifty": "50", "hundred": "100", "half": "1/2", "third": "1/3", "thirds": "2/3",
        "quarter": "1/4", "quarters": "3/4",
    ]

    init(_ source: String) {
        let words = source.lowercased().split { !$0.isLetter }.map(String.init)
        numbers = Set(Self.numbers(in: source)).union(words.compactMap { Self.spoken[$0] })
        units = Set(words.compactMap { IngredientUnit(alias: $0) })
    }

    /// The ingredient, without an amount the source never gives.
    func supported(_ text: String) -> String {
        let ingredient = Ingredient(parsing: text)
        return ingredient.item.isEmpty || support(ingredient) ? text : ingredient.item
    }

    func support(_ ingredient: Ingredient) -> Bool {
        if let unit = ingredient.unit, !units.contains(unit) { return false }
        return Self.numbers(in: ingredient.quantity).allSatisfy(numbers.contains)
    }

    private static func numbers(in text: String) -> [String] {
        let fractions = ["½": " 1/2", "⅓": " 1/3", "⅔": " 2/3", "¼": " 1/4", "¾": " 3/4", "⅛": " 1/8"]
        let plain = fractions.reduce(text) { $0.replacingOccurrences(of: $1.key, with: $1.value) }
        return plain.matches(of: #/\d+(?:[./]\d+)?/#).flatMap { match -> [String] in
            switch String(match.output) {
            case let number where number.hasSuffix(".5"): [String(number.dropLast(2)), "1/2"].filter { $0 != "0" }
            case let number: [number]
            }
        }
    }
}

import Foundation

public struct ImportResult: Sendable {
    public var recipe: Recipe
    public var imageData: Data?
    /// Photo for each step, parallel to `recipe.steps`; empty when the source has none.
    public var stepImageData: [Data?]
    public var isComplete: Bool
    /// Raw text (description or captions) to show when the recipe needs review.
    public var sourceText: String?
    public var sourceTitle: String
    public var message: String?

    public init(recipe: Recipe, imageData: Data? = nil, stepImageData: [Data?] = [], isComplete: Bool = true, sourceText: String? = nil, sourceTitle: String = "Scanned text", message: String? = nil) {
        self.recipe = recipe
        self.imageData = imageData
        self.stepImageData = stepImageData
        self.isComplete = isComplete
        self.sourceText = sourceText
        self.sourceTitle = sourceTitle
        self.message = message
    }
}

public enum RecipeImporter {
    public static let noRecipeMessage = "No recipe found on that page."

    public static func importResult(from url: URL, progress: ImportProgress? = nil) async throws -> ImportResult {
        if YouTubeImporter.videoID(from: url) != nil { return try await YouTubeImporter.importResult(from: url, progress: progress) }
        if FacebookImporter.handles(url) { return try await SocialPostImporter.importResult(progress: progress) { try await FacebookImporter.fetchPost(from: url) } }
        if InstagramImporter.handles(url) { return try await SocialPostImporter.importResult(progress: progress) { try await InstagramImporter.fetchPost(from: url) } }
        if TikTokImporter.handles(url) { return try await SocialPostImporter.importResult(progress: progress) { try await TikTokImporter.fetchPost(from: url) } }
        if PinterestImporter.handles(url) { return try await PinterestImporter.importResult(from: url, progress: progress) }
        progress?(.plan(["Fetching the page", "Reading the recipe", "Downloading photos"]))
        progress?(.began(0))
        let html = try await fetchHTML(from: url)
        try Task.checkCancellation()
        progress?(.finished(0))
        progress?(.began(1))
        let parsed = try recipe(fromHTML: html, sourceURL: url)
        var recipe = parsed.standardized()
        recipe.steps = await StepSplitter.split(recipe.steps)
        try Task.checkCancellation()
        let stepsKept = recipe.steps.count == parsed.steps.count
        progress?(.titled(recipe.title))
        progress?(.finished(1))
        progress?(.read(recipe))
        progress?(.began(2))
        let coverLink = recipe.imageURL
        async let cover = RecipeImageProcessing.download(coverLink, relativeTo: url)
        async let stepPhotos = downloadStepImages(stepImageURLs(fromHTML: html), relativeTo: url)
        let photos = await stepPhotos
        let result = ImportResult(recipe: recipe, imageData: await cover, stepImageData: stepsKept ? photos : [])
        try Task.checkCancellation()
        progress?(.finished(2))
        return result
    }

    public static func recipe(from url: URL) async throws -> Recipe {
        try await importResult(from: url).recipe
    }

    static func webRecipe(from url: URL) async throws -> Recipe {
        try recipe(fromHTML: try await fetchHTML(from: url), sourceURL: url)
    }

    static func fetchHTML(from url: URL) async throws -> String {
        guard url.isWeb else { throw URLError(.unsupportedURL) }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw RecipeError.invalid("The page returned HTTP \(http.statusCode).")
        }
        let html = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        return html
    }

    /// The photo link for each instruction step, parallel to the recipe's steps.
    static func stepImageURLs(fromHTML html: String) -> [String?] {
        guard let object = recipeObject(inHTML: html) else { return [] }
        let links = instructionSteps(object["recipeInstructions"]).map(\.image)
        return links.contains { $0 != nil } ? links : []
    }

    private static func downloadStepImages(_ links: [String?], relativeTo base: URL) async -> [Data?] {
        guard links.contains(where: { $0 != nil }) else { return [] }
        return await withTaskGroup(of: (Int, Data?).self) { group in
            for (index, link) in links.enumerated().prefix(40) {
                group.addTask { (index, await RecipeImageProcessing.download(link, relativeTo: base)) }
            }
            var result = [Data?](repeating: nil, count: links.count)
            for await (index, data) in group { result[index] = data }
            return result
        }
    }

    public static func recipe(fromHTML html: String, sourceURL: URL?) throws -> Recipe {
        guard let object = recipeObject(inHTML: html), var recipe = makeRecipe(from: object, sourceURL: sourceURL) else {
            throw RecipeError.invalid(noRecipeMessage)
        }
        if recipe.imageURL == nil { recipe.imageURL = openGraphImage(in: html, base: sourceURL) }
        return recipe
    }

    static func openGraphImage(in html: String, base: URL?) -> String? {
        let metaTag = try! NSRegularExpression(pattern: #"<meta\b[^>]*>"#, options: .caseInsensitive)
        for match in metaTag.matches(in: html, range: NSRange(html.startIndex..., in: html)) {
            guard let range = Range(match.range, in: html) else { continue }
            let tag = String(html[range])
            guard tag.range(of: #"(property|name)\s*=\s*["']og:image(:secure_url)?["']"#, options: [.regularExpression, .caseInsensitive]) != nil,
                  let contentRange = tag.range(of: #"content\s*=\s*["']([^"']+)["']"#, options: [.regularExpression, .caseInsensitive]),
                  let valueRange = tag[contentRange].range(of: #"(?<=["'])[^"']+"#, options: .regularExpression) else { continue }
            return clean(String(tag[contentRange][valueRange]))
        }
        return nil
    }

    private static func imageString(_ value: Any?) -> String? {
        if let string = value as? String { return string }
        if let array = value as? [Any] { return array.lazy.compactMap { imageString($0) }.first }
        if let object = value as? [String: Any] { return imageString(object["url"] ?? object["contentUrl"]) }
        return nil
    }

    static func jsonLDBlocks(in html: String) -> [String] {
        let pattern = #"<script[^>]*type\s*=\s*["']?application/ld\+json["']?[^>]*>(.*?)</script>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else {
            return []
        }
        let range = NSRange(html.startIndex..., in: html)
        return regex.matches(in: html, range: range).compactMap { match in
            Range(match.range(at: 1), in: html).map { stripJSONLDWrappers(String(html[$0])) }
        }
    }

    /// Some sites (e.g. eatwell101) wrap their JSON-LD in "// <![CDATA[" ... "// ]]>"
    /// JavaScript comments, which makes it invalid JSON. Strip those markers.
    private static func stripJSONLDWrappers(_ block: String) -> String {
        var t = block
        for marker in ["// <![CDATA[", "//<![CDATA[", "// ]]>", "//]]>", "<![CDATA[", "]]>"] {
            t = t.replacingOccurrences(of: marker, with: "")
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The page's recipe. Some pages list an empty one before the real one.
    private static func recipeObject(inHTML html: String) -> [String: Any]? {
        let named = jsonLDBlocks(in: html).flatMap { block in json(block).map { recipes(in: $0) } ?? [] }.filter { text($0["name"])?.isEmpty == false }
        return named.first { !strings($0["recipeIngredient"] ?? $0["ingredients"]).isEmpty || !instructions($0["recipeInstructions"]).isEmpty } ?? named.first
    }

    /// Sites often leave raw line breaks inside strings, which JSON doesn't allow.
    private static func json(_ block: String) -> Any? {
        let plain = String(String.UnicodeScalarView(block.unicodeScalars.map { $0.value < 0x20 ? " " : $0 }))
        return [block, plain].lazy.compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) }.first
    }

    private static func recipes(in json: Any) -> [[String: Any]] {
        if let array = json as? [Any] { return array.flatMap { recipes(in: $0) } }
        guard let object = json as? [String: Any] else { return [] }
        if isRecipe(object["@type"]) { return [object] }
        return ["@graph", "mainEntity", "mainEntityOfPage"].compactMap { object[$0] }.flatMap { recipes(in: $0) }
    }

    private static func isRecipe(_ type: Any?) -> Bool {
        ((type as? [Any]) ?? [type as Any]).contains { ($0 as? String)?.split(separator: "/").last == "Recipe" }
    }

    private static func makeRecipe(from object: [String: Any], sourceURL: URL?) -> Recipe? {
        guard let rawTitle = text(object["name"]), !rawTitle.isEmpty else { return nil }
        let title = RecipeStandards.importedTitle(rawTitle)
        let ingredients = strings(object["recipeIngredient"] ?? object["ingredients"])
        return Recipe(
            title: title,
            summary: text(object["description"]) ?? "",
            servings: firstInt(in: strings(object["recipeYield"]).first),
            prepMinutes: minutes(from: object["prepTime"]),
            cookMinutes: minutes(from: object["cookTime"]),
            ingredients: ingredients,
            steps: instructions(object["recipeInstructions"]),
            sourceURL: sourceURL?.absoluteString,
            imageURL: imageString(object["image"])
        )
    }

    private static func instructions(_ value: Any?) -> [String] {
        instructionSteps(value).map(\.text)
    }

    private static func instructionSteps(_ value: Any?) -> [(text: String, image: String?)] {
        if let string = value as? String {
            return string.split(whereSeparator: \.isNewline).map { clean(String($0)) }.filter { !$0.isEmpty }.map { ($0, nil) }
        }
        if let array = value as? [Any] { return array.flatMap { instructionSteps($0) } }
        if let object = value as? [String: Any] {
            if let nested = object["itemListElement"] { return instructionSteps(nested) }
            if let step = text(object["text"]) ?? text(object["name"]) { return [(step, imageString(object["image"]))] }
            // Numeric-key dict {"0": "step", "1": "step"} (some sites serialize arrays this way).
            let sorted = object.sorted { (Int($0.key) ?? .max) < (Int($1.key) ?? .max) }
            return sorted.flatMap { instructionSteps($0.value) }
        }
        return []
    }

    private static func strings(_ value: Any?) -> [String] {
        if let string = value as? String { return [clean(string)].filter { !$0.isEmpty } }
        if let number = value as? NSNumber { return [number.stringValue] }
        if let array = value as? [Any] { return array.flatMap { strings($0) } }
        if let object = value as? [String: Any] {
            let sorted = object.sorted { (Int($0.key) ?? .max) < (Int($1.key) ?? .max) }
            return sorted.flatMap { strings($0.value) }
        }
        return []
    }

    private static func text(_ value: Any?) -> String? {
        strings(value).first
    }

    private static func firstInt(in string: String?) -> Int? {
        guard let string, let range = string.range(of: #"\d+"#, options: .regularExpression) else { return nil }
        return Int(string[range])
    }

    static func minutes(from value: Any?) -> Int? {
        guard let duration = value as? String,
              let regex = try? NSRegularExpression(pattern: #"^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?)?$"#) else { return nil }
        let range = NSRange(duration.startIndex..., in: duration)
        guard let match = regex.firstMatch(in: duration, range: range) else { return nil }
        func part(_ index: Int) -> Int {
            Range(match.range(at: index), in: duration).flatMap { Int(duration[$0]) } ?? 0
        }
        let total = part(1) * 1440 + part(2) * 60 + part(3)
        return total > 0 ? total : nil
    }

    static func clean(_ string: String) -> String {
        var result = string.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let named = ["&amp;": "&", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&lt;": "<", "&gt;": ">", "&nbsp;": " "]
        for (entity, replacement) in named { result = result.replacingOccurrences(of: entity, with: replacement) }
        while let range = result.range(of: #"&#(x?)([0-9a-fA-F]+);"#, options: .regularExpression) {
            let body = result[range].dropFirst(2).dropLast()
            let value = body.hasPrefix("x") ? UInt32(body.dropFirst(), radix: 16) : UInt32(body)
            let replacement = value.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? ""
            result.replaceSubrange(range, with: replacement)
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

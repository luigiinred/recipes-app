import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

public enum TranscriptRecipeExtractor {
    public struct Extracted: Sendable {
        public var ingredients: [String]
        public var steps: [String]
        public var servings: Int?
        public var summary: String
    }

    /// The model sometimes writes the unit into the quantity too ("1 can" and "cans"); the cook's own word wins.
    static func ingredientText(quantity: String, unit: String, item: String) -> String {
        if quantity.caseInsensitiveCompare(item) == .orderedSame { return item }
        let declared = unit == "none" ? nil : IngredientUnit(alias: unit)
        let words = quantity.split(separator: " ").map(String.init)
        let amount = words.prefix { $0 == "to" || $0 == "-" || $0.first?.isNumber == true && !$0.contains(where: \.isLetter) }
        let rest = words.dropFirst(amount.count)
        guard !amount.isEmpty, !rest.isEmpty else { return Ingredient(quantity: quantity, unit: declared, item: item).text }
        let number = amount.joined(separator: " ")
        if let written = rest.lazy.compactMap({ IngredientUnit(alias: $0) }).first {
            return Ingredient(quantity: number, unit: written, item: item).text
        }
        return Ingredient(quantity: number, item: (rest + [item]).joined(separator: " ")).text
    }

    public static var isAvailable: Bool { AppleIntelligence.status.isAvailable }

    /// Loads the on-device model ahead of time so the first request doesn't wait for it.
    public static func prewarm() {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, iOS 26.0, *), isAvailable {
            LanguageModelSession(instructions: Material.captions.instructions).prewarm()
        }
        #endif
    }

    /// What the text came from.
    public enum Material: Sendable {
        case captions, webPage

        fileprivate var instructions: String {
            switch self {
            case .captions: AIAction.videoCaptions.instructions()
            case .webPage: AIAction.webPage.instructions()
            }
        }

        fileprivate var labels: (title: String, body: String) {
            switch self {
            case .captions: ("Video title", "Captions")
            case .webPage: ("Page title", "Page text")
            }
        }
    }

    public enum Outcome: Sendable {
        case extracted(Extracted)
        case unavailable(AppleIntelligence.Status)
        /// The model was ready but couldn't produce a recipe; the text says why.
        case failed(String)
    }

    /// Uses the on-device language model; nil when it isn't available or can't read the text.
    public static func extract(title: String, transcript: String) async -> Extracted? {
        if case .extracted(let extracted) = await run(title: title, transcript: transcript) { return extracted }
        return nil
    }

    /// Like `extract`, but says why when there is no recipe. A long transcript that overflows the model's window is retried shorter.
    public static func run(title: String, transcript: String, material: Material = .captions, progress: ImportProgress? = nil) async -> Outcome {
        let status = AppleIntelligence.status
        guard status.isAvailable else { return .unavailable(status) }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, iOS 26.0, *) {
            var failure = "The text couldn't be read."
            var told = (ingredients: 0, steps: 0)
            let source = SocialPostImporter.words(transcript), amounts = SourceAmounts(transcript)
            for limit in [7000, 3500] {
                let session = LanguageModelSession(instructions: material.instructions)
                do {
                    let stream = session.streamResponse(
                        to: "\(material.labels.title): \(title)\n\n\(material.labels.body):\n\(String(transcript.prefix(limit)))",
                        generating: GeneratedRecipe.self
                    )
                    for try await partial in stream {
                        // The last one may still be half written.
                        let ready = (partial.content.ingredients ?? []).dropLast(partial.content.steps == nil ? 1 : 0)
                        for ingredient in ready.dropFirst(told.ingredients) {
                            told.ingredients += 1
                            guard let item = ingredient.item, SocialPostImporter.isNamed(item, in: source) else { continue }
                            progress?(.found(amounts.supported(ingredientText(quantity: ingredient.quantity ?? "", unit: ingredient.unit ?? "none", item: item))))
                        }
                        let written = (partial.content.steps ?? []).dropLast(partial.content.summary == nil ? 1 : 0)
                        for step in written.dropFirst(told.steps) {
                            told.steps += 1
                            let step = RecipeStandards.standardStep(step)
                            if !step.isEmpty { progress?(.wrote(step)) }
                        }
                    }
                    let content = try await stream.collect().content
                    return .extracted(Extracted(
                        ingredients: content.ingredients.map(\.standardText).filter { !$0.isEmpty },
                        steps: content.steps.map(RecipeStandards.standardStep).filter { !$0.isEmpty },
                        servings: content.servings,
                        summary: content.summary
                    ))
                } catch let error as LanguageModelSession.GenerationError {
                    switch error {
                    case .exceededContextWindowSize:
                        failure = "The text is too long for the on-device model."
                        continue
                    case .guardrailViolation:
                        return .failed("Apple Intelligence declined to read this text.")
                    case .unsupportedLanguageOrLocale:
                        return .failed("Apple Intelligence doesn't support this language.")
                    case .assetsUnavailable:
                        return .unavailable(.modelNotReady)
                    default:
                        return .failed(error.localizedDescription)
                    }
                } catch {
                    return .failed(error.localizedDescription)
                }
            }
            return .failed(failure)
        }
        #endif
        return .unavailable(.osTooOld)
    }
}

#if canImport(FoundationModels)
@available(macOS 26.0, iOS 26.0, *)
@Generable
struct GeneratedIngredient {
    @Guide(description: "Amount in digits or a fraction such as 2, 1/2 or 1 1/2. Empty when the cook gives none.")
    var quantity: String
    @Guide(description: "The unit, or none for whole items such as eggs.", .anyOf(IngredientUnit.generationChoices))
    var unit: String
    @Guide(description: "The ingredient alone, such as 'flour' or 'garlic, minced'. No quantity, no equipment.")
    var item: String

    var standardText: String {
        TranscriptRecipeExtractor.ingredientText(quantity: quantity, unit: unit, item: item)
    }
}

@available(macOS 26.0, iOS 26.0, *)
@Generable
struct GeneratedRecipe {
    @Guide(description: "Every ingredient the cook uses, in the order they are used.")
    var ingredients: [GeneratedIngredient]
    @Guide(description: "The cooking steps in order, each a short imperative sentence or two, with no numbering.")
    var steps: [String]
    @Guide(description: "Number of servings, only if the cook says it.")
    var servings: Int?
    @Guide(description: "One sentence describing the dish.")
    var summary: String
}
#endif

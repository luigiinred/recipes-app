import Foundation

/// A source's own words in order, and where among them each line of its recipe came from.
public struct SourceWords: Sendable, Equatable {
    public let words: [String]
    /// The words that start a caption or a paragraph.
    public let starts: Set<Int>
    private let stems: [String]
    private var used: [Range<Int>] = []
    private var last = 0

    public init(_ lines: [String]) {
        var words: [String] = [], starts: Set<Int> = []
        for line in lines {
            let spoken = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard !spoken.isEmpty else { continue }
            starts.insert(words.count)
            words += spoken
        }
        self.words = words
        self.starts = starts
        stems = words.map(Self.stem)
    }

    /// The words an ingredient was named with, and its amount when that comes right before. Each word is given once.
    public mutating func place(ofIngredient text: String) -> Range<Int>? {
        let name = Ingredient(parsing: text).item.prefix { $0 != "," && $0 != "(" }
        let wanted = name.split(whereSeparator: { $0.isWhitespace || $0 == "-" }).map(Self.stem).filter { $0.count > 1 }
        guard let noun = wanted.last, var place = best(Set(wanted), span: 4, atLeast: 1) else { return nil }
        let found = Set(stems[place])
        guard found.contains(noun) || found.intersection(wanted).count * 2 > wanted.count else { return nil }
        while place.lowerBound > 0, place.count < 9, isAmount(place.lowerBound - 1), isFree(place.lowerBound - 1..<place.lowerBound) {
            place = place.lowerBound - 1..<place.upperBound
        }
        return take(place)
    }

    public mutating func place(ofStep text: String) -> Range<Int>? {
        let wanted = Set(text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(Self.stem).filter { $0.count > 2 && !Self.filler.contains($0) })
        return best(wanted, span: 8, atLeast: 2).flatMap { take($0) }
    }

    /// Steps are told from the top again.
    public mutating func rewind() { last = 0 }

    private mutating func take(_ place: Range<Int>) -> Range<Int> {
        used.append(place)
        last = place.upperBound
        return place
    }

    private func isFree(_ place: Range<Int>) -> Bool { !used.contains { $0.overlaps(place) } }

    /// The stretch of at most `span` words that says the most of `wanted`. The next one along wins, since cooks go in order.
    private func best(_ wanted: Set<String>, span: Int, atLeast least: Int) -> Range<Int>? {
        var best: (place: Range<Int>, score: Int, isAhead: Bool)?
        for start in stems.indices where wanted.contains(stems[start]) {
            var said: Set<String> = [], end = start
            for index in start..<min(start + span, stems.count) where wanted.contains(stems[index]) && said.insert(stems[index]).inserted { end = index }
            let place = start..<end + 1, isAhead = start >= last
            guard said.count >= least, isFree(place) else { continue }
            if let best, (said.count, isAhead ? 1 : 0) <= (best.score, best.isAhead ? 1 : 0) { continue }
            best = (place, said.count, isAhead)
        }
        return best?.place
    }

    private static let filler: Set<String> = ["and", "the", "for", "into", "with", "then", "until", "from", "over"]
    private static let joining: Set<String> = ["a", "an", "of", "about", "and"]

    private func isAmount(_ index: Int) -> Bool {
        let word = words[index].lowercased().trimmingCharacters(in: .punctuationCharacters)
        return word.contains(where: \.isNumber) || SourceAmounts.spoken[word] != nil || IngredientUnit(alias: word) != nil || word == "of"
            || Self.joining.contains(word) && index > 0 && isAmount(index - 1)
    }

    private static func stem(_ word: some StringProtocol) -> String {
        let plain = word.lowercased().filter { $0.isLetter || $0.isNumber }
        if plain.hasSuffix("oes") { return String(plain.dropLast(2)) }
        return plain.count > 3 && plain.hasSuffix("s") && !plain.hasSuffix("ss") ? String(plain.dropLast()) : plain
    }
}

import Foundation
import BereanBible
import BereanCore
import BereanReference
import BereanText

/// Match the overrides the search actually executes, including the quotes
/// produced by iOS smart punctuation. A tab's saved mode stays unchanged.
struct ScriptureDisplayQuery {
    let text: String
    let mode: WordMode
    let quoted: Bool
    let strongsResidualWords: [String]?
    var isSingleWord: Bool { !text.isEmpty && text.allSatisfy { $0.isLetter || $0.isNumber } }

    init(_ source: String, mode: WordMode) {
        let query = JSText.trim(source)
        quoted = query.count > 2 && ((query.first == "\"" && query.last == "\"")
            || (query.first == "“" && query.last == "”"))
        text = quoted ? JSText.trim(String(query.dropFirst().dropLast())) : query
        self.mode = quoted ? .phrase : mode
        // ScriptureSearch.strongs checks a complete ID (including "H 430")
        // before checking individual words in a mixed search.
        if StrongsId.normalize(query) != nil {
            strongsResidualWords = []
        } else {
            let tokens = JSText.collapseWhitespace(query).split(separator: " ").map(String.init)
            let words = tokens.filter { StrongsId.normalize($0) == nil }
            strongsResidualWords = words.count == tokens.count ? nil : words
        }
    }
}

/// Built once for a result list, never once per verse. Return string indices in
/// the actual rendered snippet so replacements, punctuation and Unicode before
/// a match cannot shift the visible emphasis.
struct ScriptureMatchDisplay {
    private let words: Set<String>
    private let phrases: [NSRegularExpression]
    private let requiresPrefix: Bool
    var isPhrase: Bool { !phrases.isEmpty }

    init(query: ScriptureDisplayQuery, replacerEnabled: Bool, rules: [WordReplacerRule]) {
        if let residual = query.strongsResidualWords {
            words = Set(residual)
            phrases = []
            // The Strong's engine uses contains for the additional plain terms.
            requiresPrefix = false
            return
        }
        let variants = replacerEnabled ? WordReplacer.searchVariants(query.text, rules: rules) : [query.text]
        requiresPrefix = true
        if query.mode == .phrase {
            words = []
            phrases = Set(variants.map(ScriptureSearch.stripForPhrase)).compactMap { phrase in
                guard !phrase.isEmpty else { return nil }
                // stripForPhrase coalesces commas, semicolons and JS whitespace.
                // FTS also requires whole tokens for a quoted phrase.
                let pattern = phrase.split(separator: " ")
                    .map { NSRegularExpression.escapedPattern(for: String($0)) }
                    .joined(separator: #"[,;\s\uFEFF]+"#)
                return try? NSRegularExpression(pattern: #"(?<![\p{L}\p{M}\p{N}])"# + pattern + #"(?![\p{L}\p{M}\p{N}])"#,
                                                options: .caseInsensitive)
            }
        } else {
            phrases = []
            // Ordinary all/any searches use FTS prefixes including the engine's
            // digit ↔ number-word alternatives, not arbitrary interior matches.
            words = Set(variants.flatMap(BibleText.cleanWords).flatMap(BibleText.numberTokenAlternates))
        }
    }

    // Compact rows have a four-line budget. Never truncate the actual match
    // by re-tokenizing or slicing it with offsets from another string.
    static func compactStart(in text: String, matches: [Range<String.Index>]) -> String.Index? {
        guard let first = matches.lazy.map(\.lowerBound).min(),
              text.distance(from: text.startIndex, to: first) > 68 else { return nil }
        let prefix = text[..<first].split(whereSeparator: \.isWhitespace)
        return prefix.suffix(3).first?.startIndex ?? first
    }

    func ranges(in text: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        for pattern in phrases {
            let matches = pattern.matches(in: text, range: NSRange(text.startIndex..., in: text))
            ranges.append(contentsOf: matches.compactMap { Range($0.range, in: text) })
        }
        for word in words where !word.isEmpty {
            var start = text.startIndex
            let options: String.CompareOptions = requiresPrefix ? [.caseInsensitive, .diacriticInsensitive] : [.caseInsensitive]
            while start < text.endIndex, let match = text.range(of: word, options: options, range: start..<text.endIndex) {
                guard match.upperBound > start else { break }
                if !requiresPrefix || match.lowerBound == text.startIndex {
                    ranges.append(match)
                } else {
                    let previous = text[text.index(before: match.lowerBound)]
                    if !previous.isLetter && !previous.isNumber { ranges.append(match) }
                }
                start = match.upperBound
            }
        }
        return ranges
    }
}

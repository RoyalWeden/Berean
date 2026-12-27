import Foundation
import BereanBible
import BereanText

/// A cancellable preview request. Navigation, history and saved search state
/// belong to the caller after an explicit action, never to the preview.
struct ScriptureDiscovery: Equatable, Sendable {
    let query: String
    let keyword: String
    let edition: String?
    let texts: [String]
    let replacer: Bool
    let rules: [WordReplacerRule]

    init(query: String, qualified: (text: String, query: String)?, texts: [String],
         preferred: String? = nil, replacer: Bool, rules: [WordReplacerRule]) {
        self.query = query
        keyword = qualified?.query ?? query
        edition = qualified?.text
        self.replacer = replacer
        self.rules = replacer ? rules : []
        if let qualified {
            self.texts = [qualified.text]
        } else if let preferred, texts.contains(preferred) {
            self.texts = [preferred] + texts.filter { $0 != preferred }
        } else {
            self.texts = texts
        }
    }

    var parsed: ScriptureDisplayQuery { ScriptureDisplayQuery(keyword, mode: .all) }

    var offersLexicon: Bool {
        edition == nil && !parsed.quoted && !keyword.contains(where: \.isNumber)
            && keyword.contains(where: \.isLetter) && keyword.split(whereSeparator: \.isWhitespace).count <= 2
    }

    /// Never launch a full concordance scan merely because somebody is
    /// typing a Strong's number or a restored name into the global field.
    var offersSamples: Bool {
        guard parsed.text.count >= 3, parsed.text.contains(where: \.isLetter),
              parsed.strongsResidualWords == nil else { return false }
        return !replacer || WordReplacer.strongsSearch(parsed.text, rules: rules) == nil
    }

    struct Results: Sendable {
        let hits: [ScriptureHit]
        let hasMore: Bool
    }

    /// Explicitly opening Browse or searching in the passage picker supports
    /// the same Strong's syntax as Advanced Search. For ordinary words stop
    /// after the first full page, retaining the engine's order per edition.
    @concurrent func verses(limit: Int, bible: BibleService, lexicon: LexiconService) async throws -> Results {
        try Task.checkCancellation()
        let display = parsed
        guard limit > 0, !texts.isEmpty, display.text.utf16.count >= 2 else {
            return Results(hits: [], hasMore: false)
        }
        if display.strongsResidualWords != nil,
           let hits = await ScriptureSearch.strongs(keyword, lexicon: lexicon) {
            try Task.checkCancellation()
            var ordered: [ScriptureHit] = []
            for text in texts {
                for hit in hits where hit.textId == text {
                    if ordered.count == limit { return Results(hits: ordered, hasMore: true) }
                    ordered.append(hit)
                }
            }
            return Results(hits: ordered, hasMore: false)
        }

        // The restored-name bridge queries the lexicon across editions once.
        // Avoid doing that lookup separately for each targeted edition.
        let bridge = replacer && WordReplacer.strongsSearch(display.text, rules: rules) != nil
        let batches = bridge ? [texts] : texts.map { [$0] }
        var hits: [ScriptureHit] = []
        var truncated = false
        for batch in batches {
            try Task.checkCancellation()
            let found = await ScriptureSearch.run(display.text, in: batch, mode: display.mode,
                                                  replacer: replacer, rules: rules, bible: bible, lexicon: lexicon)
            try Task.checkCancellation()
            let remaining = limit - hits.count
            if !found.truncatedTexts.isEmpty { truncated = true }
            hits.append(contentsOf: found.hits.prefix(remaining))
            if found.hits.count > remaining || (truncated && hits.count == limit) {
                return Results(hits: hits, hasMore: true)
            }
        }
        return Results(hits: hits, hasMore: truncated)
    }

    /// Show one useful candidate per language. Prefer a complete word from
    /// the gloss over a substring anywhere in an extended definition.
    @concurrent func words(lexicon: LexiconService) async throws -> [LexiconEntry] {
        try Task.checkCancellation()
        guard offersLexicon, keyword.count >= 3 else { return [] }
        let entries = await lexicon.search(keyword, lang: "all")
        try Task.checkCancellation()
        let query = keyword.lowercased()
        func score(_ entry: LexiconEntry) -> Int? {
            if entry.lemma.lowercased() == query || entry.transliteration.lowercased() == query { return 0 }
            let gloss = entry.gloss.lowercased()
            if let match = gloss.range(of: query) {
                let first = match.lowerBound == gloss.startIndex || !gloss[gloss.index(before: match.lowerBound)].isLetter
                let last = match.upperBound == gloss.endIndex || !gloss[match.upperBound].isLetter
                if first && last { return 1 }
                if first { return 2 }
            }
            if entry.lemma.localizedCaseInsensitiveContains(keyword) ||
                entry.transliteration.localizedCaseInsensitiveContains(keyword) { return 3 }
            return nil
        }
        var options = entries.compactMap { entry in score(entry).map { ($0, entry) } }
        if options.isEmpty, keyword.allSatisfy(\.isLetter) {
            let folded = await lexicon.searchFoldedTransliteration(keyword, lang: "all", limit: 1)
            try Task.checkCancellation()
            return folded
        }
        options.sort { ($0.0, -$0.1.occurrences, $0.1.strongsNum) < ($1.0, -$1.1.occurrences, $1.1.strongsNum) }
        var seen = Set<Character>()
        return options.compactMap { _, entry in
            guard let language = entry.strongsNum.first, seen.insert(language).inserted else { return nil }
            return entry
        }
    }
}

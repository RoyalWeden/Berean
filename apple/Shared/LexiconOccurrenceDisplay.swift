import Foundation
import BereanBible
import BereanText

/// A lexicon passage comes from the Strong’s index. Its suggested word
/// positions may also contain gloss guesses, so derive wording from the
/// edition’s own visible tags instead. The reader’s replacements can move,
/// remove, or expand a marked token.
struct LexiconOccurrenceDisplay: Sendable {
    struct Span: Sendable, Equatable {
        let range: Range<Int>
        let wording: String
    }

    struct Heading: Equatable {
        let wording: String?
        let count: Int
    }

    // Keep a single string per passage. Holding every split token for an
    // article like G3588 retains more than 750,000 Substrings on iPhone.
    let text: String
    var words: [Substring] { text.split(separator: " ") }
    let spans: [Span]
    var renderings: Set<String> { Set(spans.map(\.wording)) }
    private let contextIndex: Int

    init(_ occurrence: LexiconOccurrence, entry: LexiconEntry, replacerEnabled: Bool, rules: [WordReplacerRule]) {
        self.init(text: occurrence.text, tagged: occurrence.textTagged, edition: occurrence.textId,
                  number: entry.strongsNum, translated: !entry.gloss.localizedCaseInsensitiveContains("unrepresented in English"),
                  replacerEnabled: replacerEnabled, rules: rules)
    }

    init(text: String, tagged: String?, edition: String, number: String, translated: Bool = true,
         replacerEnabled: Bool = false, rules: [WordReplacerRule] = []) {
        let replacing = replacerEnabled && !rules.isEmpty
        let tokens = VerseDisplay.renderTokens(text, tagged: tagged, textId: edition, replacerEnabled: replacing, rules: rules)
        let usesRenderedTokens = edition == "kjva" && replacing && !tokens.isEmpty
        let plain = !usesRenderedTokens && replacing ? WordReplacer.apply(text, rules: rules) : text
        let plainWords = usesRenderedTokens ? [] : plain.split(whereSeparator: \.isWhitespace)
        let replacedPlain = plain != text
        var displayed: [Substring] = []
        var confirmed: [Span] = []
        var anchor: Int?
        displayed.reserveCapacity(tokens.count)
        for token in tokens {
            let start = displayed.count
            let word = replacedPlain ? WordReplacer.apply(token.word, rules: rules) : token.word
            displayed.append(contentsOf: word.split(whereSeparator: \.isWhitespace))
            let keyed: Bool
            switch token.strongs {
            case .one(let id): keyed = id.uppercased() == number
            case .many(let ids): keyed = ids.contains { $0.uppercased() == number }
            case .none: keyed = false
            }
            guard keyed, start < displayed.count else { continue }
            if anchor == nil { anchor = start }
            let range = start..<displayed.count
            guard translated, let wording = Self.normalized(displayed[range]) else { continue }
            confirmed.append(.init(range: range, wording: wording))
        }
        // Brenton replacements run over whole verses. A phrase-wide rule can
        // join two tokens, so the positions of later words are no longer safe.
        if !usesRenderedTokens {
            if displayed.count != plainWords.count || (replacedPlain && displayed != plainWords) {
                confirmed.removeAll()
                anchor = nil
            } else {
                confirmed.removeAll { Self.normalized(plainWords[$0.range]) != $0.wording }
            }
        }
        let joined = (usesRenderedTokens ? displayed : plainWords).joined(separator: " ")
        // Usually the original verse already has the required spacing and
        // wording. Share its storage, preserving exact Unicode spelling.
        self.text = joined.utf8.elementsEqual(text.utf8) ? text : joined
        spans = confirmed
        contextIndex = anchor ?? 0
    }

    /// Keep apostrophes and hyphens inside the word. Surrounding quotation
    /// marks and punctuation belong to the verse, not the match.
    static func core(_ word: Substring) -> Substring {
        guard let first = word.firstIndex(where: { $0.isLetter || $0.isNumber }),
              let last = word.lastIndex(where: { $0.isLetter || $0.isNumber }) else { return word.prefix(0) }
        return word[first...last]
    }

    private static func normalized(_ words: ArraySlice<Substring>) -> String? {
        let value = words.map(core).filter { !$0.isEmpty }.joined(separator: " ")
        return value.isEmpty ? nil : value.lowercased().replacingOccurrences(of: "’", with: "'")
    }

    func matching(_ filter: Set<String>) -> [Span] {
        filter.isEmpty ? spans : spans.filter { filter.contains($0.wording) }
    }

    /// Approximate one line of context on each side at the current text size.
    /// Preserve every keyed span, including distant repeats in the same verse.
    func windows(for matches: [Span], context: Int, expanded: Bool, in displayed: [Substring]? = nil) -> [Range<Int>] {
        let words = displayed ?? self.words
        guard !words.isEmpty else { return [] }
        if expanded { return [words.indices] }
        var windows: [Range<Int>] = []
        let anchors = matches.isEmpty ? [contextIndex..<(contextIndex + 1)] : matches.map(\.range)
        for range in anchors {
            var start = range.lowerBound
            var end = range.upperBound
            var remaining = context
            while start > 0 && remaining > 0 {
                start -= 1
                remaining -= words[start].count + 1
            }
            remaining = context
            while end < words.count && remaining > 0 {
                remaining -= words[end].count + 1
                end += 1
            }
            if let previous = windows.last, start <= previous.upperBound + 2 {
                windows[windows.count - 1] = previous.lowerBound..<max(previous.upperBound, end)
            } else {
                windows.append(start..<end)
            }
        }
        return windows
    }

    /// Keep each passage's identity unique for Find, pagination and Back. If
    /// it has several forms, group by the first matching one in reading order.
    static func grouped<Row, ID: Hashable>(
        _ rows: [Row], selected: Set<String>, preview: (Row) -> Self, id: (Row) -> ID
    ) -> (rows: [Row], headings: [ID: Heading]) {
        // Thousands of verses are common for particles. Keep only offsets
        // while grouping so the full preview tuples aren't copied twice.
        let groups = Dictionary(grouping: rows.indices) { index in
            preview(rows[index]).spans.first { selected.isEmpty || selected.contains($0.wording) }?.wording
        }
        let ordered = groups.sorted { lhs, rhs in
            guard let a = lhs.key else { return false }
            guard let b = rhs.key else { return true }
            return (-lhs.value.count, a) < (-rhs.value.count, b)
        }
        var headings: [ID: Heading] = [:]
        var orderedRows: [Row] = []
        orderedRows.reserveCapacity(rows.count)
        for (wording, group) in ordered {
            guard let first = group.first else { continue }
            headings[id(rows[first])] = Heading(wording: wording, count: group.count)
            for index in group { orderedRows.append(rows[index]) }
        }
        return (orderedRows, headings)
    }
}

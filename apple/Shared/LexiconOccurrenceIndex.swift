import Foundation
import BereanBible
import BereanText

/// All positions are offsets into the immutable entry snapshot. Filtering
/// and grouping never duplicate full verses or their rendered words.
struct LexiconOccurrenceIndex: Sendable {
    typealias Preview = LexiconOccurrenceDisplay

    struct Filter: Hashable, Sendable {
        var edition: String?
        var book: String?
        var words: Set<String> = []
        var mostMatches = false
        var grouped = false
    }

    let previews: [Preview]
    let filter: Filter
    let rows: [Int]
    let headings: [Int: Preview.Heading]
    let editions: [String]
    let books: [String: Int]
    let forms: [String: Int]
    let orderedWords: [String]
    let scopedCount: Int

    static let empty = Self(previews: [], filter: Filter(), rows: [], headings: [:],
                            editions: [], books: [:], forms: [:], orderedWords: [], scopedCount: 0)

    /// Show the first page early in reading order. A restored filter, grouping,
    /// or deeper page needs its complete ordering before the first paint.
    static func canShowFirstPage(total: Int, filter: Filter, limit: Int) -> Bool {
        total > 500 && filter == Filter() && limit <= 40
    }

    @concurrent static func prepare(
        _ core: LexiconEntrySnapshot, filter: Filter, replacerEnabled: Bool, rules: [WordReplacerRule],
        firstPageOnly: Bool = false, preparedPrefix: [Preview] = []
    ) async throws -> Self {
        try Task.checkCancellation()
        let source = core.occurrences
        let end = firstPageOnly ? min(40, source.count) : source.count
        let start = preparedPrefix.count
        let translated = !core.entry.gloss.localizedCaseInsensitiveContains("unrepresented in English")
        @Sendable func assemble(_ range: Range<Int>) throws -> [Preview] {
            var output: [Preview] = []
            output.reserveCapacity(range.count)
            for index in range {
                try Task.checkCancellation()
                let row = source[index]
                output.append(Preview(text: row.text, tagged: row.textTagged, edition: row.textId,
                                      number: core.entry.strongsNum, translated: translated,
                                      replacerEnabled: replacerEnabled, rules: rules))
            }
            return output
        }

        var previews = preparedPrefix
        previews.reserveCapacity(end)
        if end - start > 500 {
            // Bound CPU use even on machines with many cores. Keep these
            // children structured so switching entries cancels both scans.
            let middle = start + (end - start) / 2
            async let second = assemble(middle..<end)
            previews.append(contentsOf: try assemble(start..<middle))
            previews.append(contentsOf: try await second)
        } else {
            previews.append(contentsOf: try assemble(start..<end))
        }
        try Task.checkCancellation()
        if firstPageOnly {
            return Self(previews: previews, filter: Filter(), rows: Array(previews.indices), headings: [:],
                        editions: [], books: [:], forms: [:], orderedWords: [], scopedCount: source.count)
        }
        return try arrange(source, previews: previews, filter: filter)
    }

    @concurrent func filtered(_ source: [LexiconOccurrence], by filter: Filter) async throws -> Self {
        try Self.arrange(source, previews: previews, filter: filter)
    }

    /// Match the visible text, reference and edition in the current reading
    /// order. Stream each passage so Find never builds a second text corpus.
    @concurrent func find(_ query: String, in source: [LexiconOccurrence], editions names: [String: String],
                          label: @Sendable (LexiconOccurrence) -> String) async throws -> (rows: [Int], count: Int) {
        guard !query.isEmpty else { return ([], 0) }
        var hits: [Int] = []
        var count = 0
        for index in rows {
            try Task.checkCancellation()
            let occurrence = source[index]
            let previous = count
            for text in [label(occurrence), names[occurrence.textId] ?? occurrence.textId, previews[index].text] {
                var start = text.startIndex
                while start < text.endIndex,
                      let match = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive],
                                             range: start..<text.endIndex), match.upperBound > start {
                    count += 1
                    start = match.upperBound
                }
            }
            if count != previous { hits.append(index) }
        }
        return (hits, count)
    }

    private static func arrange(_ source: [LexiconOccurrence], previews: [Preview], filter: Filter) throws -> Self {
        var editions = Set<String>()
        var books: [String: Int] = [:]
        var forms: [String: Int] = [:]
        var scopedCount = 0
        var rows: [Int] = []
        var counts = filter.mostMatches ? Array(repeating: 0, count: previews.count) : []
        rows.reserveCapacity(previews.count)
        for index in previews.indices {
            try Task.checkCancellation()
            let row = source[index]
            editions.insert(row.textId)
            guard filter.edition == nil || filter.edition == row.textId else { continue }
            books[row.bookId, default: 0] += 1
            guard filter.book == nil || filter.book == row.bookId else { continue }
            scopedCount += 1
            let preview = previews[index]
            let words = preview.renderings
            for word in words { forms[word, default: 0] += 1 }
            guard filter.words.isEmpty || !words.isDisjoint(with: filter.words) else { continue }
            if filter.mostMatches { counts[index] = preview.matching(filter.words).count }
            rows.append(index)
        }
        if filter.mostMatches { rows.sort { counts[$0] > counts[$1] } }
        try Task.checkCancellation()
        var headings: [Int: Preview.Heading] = [:]
        if filter.grouped {
            (rows, headings) = Preview.grouped(rows, selected: filter.words, preview: { previews[$0] }, id: { $0 })
        }
        let orderedWords = forms.sorted { (-$0.value, $0.key) < (-$1.value, $1.key) }.map(\.key)
        try Task.checkCancellation()
        return Self(previews: previews, filter: filter, rows: rows, headings: headings,
                    editions: editions.sorted(), books: books, forms: forms, orderedWords: orderedWords, scopedCount: scopedCount)
    }
}

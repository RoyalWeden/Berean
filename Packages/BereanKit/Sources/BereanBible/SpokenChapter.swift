import BereanText

/// Immutable input for one chapter of narration. Pass the same projected
/// rows as the reader, after title folding and annotation visibility. A
/// display label (especially in the Psalms) is not a storage identifier.
public struct SpokenChapter: Sendable {
    public struct Verse: Sendable {
        public let number: Int
        public let label: String
        public let speech: PreparedSpeech
    }

    public let textID: String
    public let bookID: String
    public let chapter: Int
    public let verses: [Verse]

    public init?(textID: String, readerRows: [ChapterVerseRow], rules: [WordReplacerRule] = []) {
        guard !textID.isEmpty, let first = readerRows.first, !first.bookId.isEmpty else { return nil }
        var numbers = Set<Int>()
        var spoken = [Verse]()
        for row in readerRows {
            guard row.bookId == first.bookId, row.chapter == first.chapter,
                  numbers.insert(row.verseNum).inserted else { return nil }
            let speech = SpokenText.prepare(row.text, tagged: row.textTagged, rules: rules)
            // No invented numbering or empty buffers for fully hidden rows.
            guard speech.spokenText.contains(where: { !$0.isWhitespace }) else { continue }
            spoken.append(Verse(number: row.verseNum, label: row.readerVerseLabel, speech: speech))
        }
        guard !spoken.isEmpty else { return nil }
        self.textID = textID
        bookID = first.bookId
        chapter = first.chapter
        verses = spoken
    }

    public enum SelectionEnd: Sendable {
        /// Desktop “from here” and either platform's single-verse start.
        case chapter
        /// Phone range playback includes intervening unselected verses.
        case lastSelected
    }

    /// Indices into this chapter, in reading order regardless of tap order.
    /// An obsolete selection must not start an unrelated passage.
    public func range(selected: Set<Int>, through end: SelectionEnd) -> Range<Int>? {
        if selected.isEmpty { return verses.indices }
        guard let first = verses.firstIndex(where: { selected.contains($0.number) }) else { return nil }
        if case .lastSelected = end, let last = verses.lastIndex(where: { selected.contains($0.number) }),
           first != last {
            return first..<(last + 1)
        }
        return first..<verses.endIndex
    }

    /// A saved queue entry can outlive an edition update. A missing final
    /// verse leaves the chapter open-ended, as in useTTSPlayback.
    public func range(from number: Int, to final: Int? = nil) -> Range<Int>? {
        guard let first = verses.firstIndex(where: { $0.number == number }) else { return nil }
        if let final, let last = verses.firstIndex(where: { $0.number == final }) {
            guard last >= first else { return nil }
            return first..<(last + 1)
        }
        return first..<verses.endIndex
    }

    /// Preserve absolute chapter indices for word follow even on a late start.
    public func chunks(in range: Range<Int>) -> [KokoroChunk] {
        guard !range.isEmpty, range.lowerBound >= 0, range.upperBound <= verses.count else { return [] }
        let queue = verses[..<range.upperBound].map(\.speech.words)
        return KokoroChunks.build(queue, startIndex: range.lowerBound)
    }
}

import BereanReference

/// A selection in stored row identities for one displayed chapter.
public struct ReaderEditionSelection: Equatable, Sendable {
    public let verses: Set<Int>
    public let active: Int?

    public init(verses: Set<Int>, active: Int?) {
        self.verses = verses
        self.active = active.flatMap { verses.contains($0) ? $0 : nil } ?? verses.min()
    }

    public func projection(book: String, chapter: Int, from: String, destinationChapter: Int,
                           to: String, installed: Set<Int>) -> (selection: Self, matchedSourceCount: Int) {
        var matched = 0
        var projected = Set<Int>()
        var focus: Int?
        for verse in verses {
            let rows = Self.counterparts(book: book, chapter: chapter, verse: verse, from: from,
                destinationChapter: destinationChapter, to: to).intersection(installed)
            guard !rows.isEmpty else { continue }
            matched += 1
            projected.formUnion(rows)
            if verse == active { focus = rows.min() }
        }
        return (Self(verses: projected, active: focus), matched)
    }

    public static func counterparts(book: String, chapter: Int, verse: Int, from: String,
                                    destinationChapter: Int, to: String) -> Set<Int> {
        guard verse > 0 else { return [] }
        let forward = ChapterMap.isKjv(from) && ChapterMap.isLxx(to)
        let reverse = ChapterMap.isLxx(from) && ChapterMap.isKjv(to)
        guard forward || reverse else { return [] }
        if reverse, book == "PSA", chapter == 115, verse == 4, destinationChapter == 116 {
            return [13, 14]
        }
        if let exact = PsalmSuperscription.verseCounterpart(book, chapter: chapter, verse: verse, from: from, to: to) {
            return exact.chapter == destinationChapter ? [exact.verse] : []
        }
        // Psalms with an exceptional boundary require an explicit verse mapping.
        // For ordinary chapters, rule out an asymmetric numbering fallback.
        guard book != "PSA",
              ChapterMap.mapChapter(book, chapter, from: from, to: to) == destinationChapter,
              ChapterMap.mapChapter(book, destinationChapter, from: to, to: from) == chapter else { return [] }
        return [verse]
    }
}

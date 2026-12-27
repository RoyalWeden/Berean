import BereanBible
import BereanReference

/// Compare's display policy. Reading addresses, attachment keys and stored
/// translation identities continue to come from the existing edition maps.
enum CompareEditionPolicy {
    /// Only pair known editions of the same work, and only at an installed
    /// chapter. KJV is supported for old links but is not a second translation
    /// of the same KJV text already bundled in KJVA.
    static func companion(book: String, chapter: Int, source: String, bible: BibleService) async -> String? {
        let candidate: String
        switch source.lowercased() {
        case "kjva", "kjv": candidate = "lxx"
        case "lxx": candidate = "kjva"
        case "hermas": candidate = "hermas_taylor"
        case "hermas_taylor": candidate = "hermas"
        default: return nil
        }
        guard compatibleSection(book, chapter: chapter, from: source, to: candidate) else { return nil }
        return await bible.comparisonEditions(forBook: book, chapter: chapter, from: source,
                                              candidates: [candidate]).first
    }

    /// Matching storage numbers can describe different Mandates. A saved pair
    /// is still readable side by side even if it cannot be linked.
    static func compatibleSection(_ book: String, chapter: Int, from: String, to: String) -> Bool {
        guard from != to, Reference.isHermasBook(book) else { return true }
        func label(_ text: String) -> String {
            Reference.bookChapterVerseLabel(book, chapter: chapter, hermas: HermasText(textId: text))
        }
        return label(from) == label(to)
    }

    /// A linked scroll may target an existing row only. A missing translation
    /// must never make the other pane jump to a neighbouring verse.
    static func exactVerse(_ number: Int, in rows: [ChapterVerseRow]) -> Int? {
        rows.first { $0.verseNum == number }?.verseNum
    }

    /// Additional chapters are read only for documented cross-chapter runs.
    /// The per-row map still decides which verses belong in the comparison.
    static func alignedChapters(_ book: String, chapter: Int, from: String, to: String) -> [PassageAliases.Chapter] {
        var chapters = PassageAliases.equivalentChapters(book, chapter: chapter, from: from, to: to)
        if ChapterMap.isLxx(from), ChapterMap.isKjv(to) {
            if book == "JON", chapter == 2 { chapters.insert(.init(bookId: book, chapter: 1), at: 0) }
            if book == "MAL", chapter == 3 { chapters.append(.init(bookId: book, chapter: 4)) }
        } else if ChapterMap.isKjv(from), ChapterMap.isLxx(to) {
            if book == "JON", chapter == 1 { chapters.append(.init(bookId: book, chapter: 2)) }
            if book == "JOL", chapter == 2 { chapters.append(.init(bookId: book, chapter: 3)) }
        }
        return chapters
    }

    /// Exact mappings cross chapter boundaries. Otherwise require the source
    /// and destination chapters to map to each other before linking equal numbers.
    static func linkedVerse(_ verse: Int, source: PassageAliases.Chapter, from: String,
                            destination: PassageAliases.Chapter, to: String) -> Int? {
        let projected = PassageAliases.map(source.bookId, chapter: source.chapter, from: from, to: to)
        guard projected.bookId == destination.bookId,
              compatibleSection(source.bookId, chapter: source.chapter, from: from, to: to) else { return nil }
        if let mapped = PsalmSuperscription.verseCounterpart(source.bookId, chapter: source.chapter,
                                                             verse: verse, from: from, to: to) {
            return mapped.chapter == destination.chapter ? mapped.verse : nil
        }
        guard projected == destination,
              PassageAliases.map(destination.bookId, chapter: destination.chapter, from: to, to: from) == source,
              PsalmSuperscription.verseCounterpart(destination.bookId, chapter: destination.chapter,
                                                   verse: verse, from: to, to: from) == nil else { return nil }
        return verse
    }

    /// Multiple source verses can belong to the same combined storage record.
    /// Keep a distinct display slot for the second verse instead of overwriting
    /// the first one. Never make a synthetic verse selectable or copyable.
    static func alignedKey(for row: ChapterVerseRow, from: String, to: String,
                           mapped: (chapter: Int, verse: Int)) -> Int {
        let range = PsalmSuperscription.readerVerseNumbers(mapped.verse, bookId: row.bookId,
                                                            chapter: mapped.chapter, textId: to)
        guard range.count > 1,
              let exact = ChapterMap.verseCounterpart(row.bookId, chapter: row.chapter, verse: row.verseNum,
                                                     from: from, to: to),
              exact.chapter == mapped.chapter, range.contains(exact.verse) else { return mapped.verse }
        return exact.verse
    }

    /// Only label a gap as combined when the map confirms that the adjacent
    /// record owns this verse. A nearby verse number alone is insufficient.
    static func includedInPrevious(_ previous: ChapterVerseRow, edition: String,
                                   opposite: ChapterVerseRow, from: String) -> Bool {
        guard previous.readerVerseNumbers.count > 1, previous.bookId == opposite.bookId,
              let mapped = PsalmSuperscription.verseCounterpart(opposite.bookId, chapter: opposite.chapter,
                  verse: opposite.verseNum, from: from, to: edition) else { return false }
        return mapped.chapter == previous.chapter && mapped.verse == previous.verseNum
    }
}

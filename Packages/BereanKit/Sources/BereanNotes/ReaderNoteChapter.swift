import BereanBible
import BereanReference

/// A read-only view of where an attachment or a citation belongs in this
/// reader. All numbers here are stored row identities, including the result.
/// Preserve the original note and the legacy lookup APIs for sync and export.
struct ReaderNoteChapter {
    let book: String
    let chapter: Int
    let text: String

    init(_ book: String, _ chapter: Int, _ text: String) {
        self.book = book
        self.chapter = chapter
        self.text = text
    }

    var counterpart: String? {
        switch text {
        case "kjva": "lxx"
        case "lxx": "kjva"
        default: nil
        }
    }

    /// Additional note candidates that a chapter-only query would miss.
    /// An adjacent chapter shares just part of the passage. Its whole-chapter
    /// attachments do not become whole-chapter attachments here.
    var boundaryChapter: Int? {
        switch (book, chapter, text) {
        case ("JON", 1, "kjva"): 2
        case ("JON", 2, "lxx"): 1
        case ("JOL", 2, "kjva"): 3
        case ("MAL", 3, "lxx"): 4
        default: nil
        }
    }

    var citationChapters: Set<PassageAliases.Chapter> {
        var sources = Set(PassageAliases.annotationChapters(book, chapter: chapter, from: text, to: text))
        if let counterpart {
            sources.formUnion(PassageAliases.annotationChapters(book, chapter: chapter, from: text, to: counterpart))
            if let boundaryChapter { sources.insert(.init(bookId: book, chapter: boundaryChapter)) }
        }
        return sources
    }

    /// Fold legacy references to title-only records into their visible verse.
    /// Do this before edition mapping, including split Psalms with exact runs.
    static func visibleRow(_ verse: Int, book: String, chapter: Int, text: String) -> Int {
        guard book == "PSA", text == "lxx", verse > 0 else { return verse }
        let label = PsalmSuperscription.readerVerseNum(verse, bookId: book, chapter: chapter, textId: text)
        return PsalmSuperscription.storedVerseNum(label, bookId: book, chapter: chapter, textId: text)
    }

    struct Span {
        let verse: Int?
        let endVerse: Int?

        init(_ first: Int?, _ last: Int? = nil) {
            verse = first
            endVerse = last == first ? nil : last
        }

        var range: ClosedRange<Int>? { verse.map { $0...max($0, endVerse ?? $0) } }
    }

    func attachments(reference: String?, textId: String) -> [Span] {
        (reference ?? "").split(separator: ",").flatMap { part -> [Span] in
            guard let ref = Reference.parseNoteAttachment(String(part)) else { return [] }
            return spans(book: ref.bookId, chapter: ref.chapter, text: textId, verse: ref.verse, end: ref.endVerse)
        }
    }

    func spans(book sourceBook: String, chapter sourceChapter: Int, text sourceText: String,
               verse: Int?, end: Int?) -> [Span] {
        let aliases = PassageAliases.isLetterOfJeremiah(book, chapter: chapter)
            && PassageAliases.isLetterOfJeremiah(sourceBook, chapter: sourceChapter)
            && (ChapterMap.isKjv(text) || ChapterMap.isLxx(text))
            && (ChapterMap.isKjv(sourceText) || ChapterMap.isLxx(sourceText))
        if aliases { return [Span(verse, end)] }
        guard sourceBook == book else { return [] }
        func visible(_ stored: Int) -> Int {
            Self.visibleRow(stored, book: sourceBook, chapter: sourceChapter, text: sourceText)
        }
        if sourceText == text {
            guard sourceChapter == chapter else { return [] }
            return [Span(verse.map(visible), end.map(visible))]
        }
        guard sourceText == counterpart else { return [] }
        let equivalent = ChapterMap.equivalentChapters(book, chapter, from: text, to: sourceText).contains(sourceChapter)
        guard let first = verse else { return equivalent ? [Span(nil)] : [] }
        guard equivalent || sourceChapter == boundaryChapter, (1...999).contains(first) else { return [] }

        // Map each source verse. A run can cross the boundary, arrive out of
        // order (Malachi), or share a destination row (Psalm 115). Never fill
        // the gap between two mapped endpoints. Bound imported ranges.
        var rows = Set<Int>()
        for stored in first...min(max(first, end ?? first), 999) {
            rows.formUnion(ReaderEditionSelection.counterparts(book: book, chapter: sourceChapter,
                verse: visible(stored), from: sourceText, destinationChapter: chapter, to: text))
        }
        return rows.sorted().map { Span($0) }
    }
}

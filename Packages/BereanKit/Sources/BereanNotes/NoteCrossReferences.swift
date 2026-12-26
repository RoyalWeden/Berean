import Foundation
import BereanBible
import BereanReference
import BereanSQLite

public struct NoteCrossReferences: Sendable {
    public struct Link: Sendable {
        public let bookId: String
        public let chapter: Int
        /// Stored row IDs in the destination edition, as used by the reader and its history.
        public let verse: Int?
        public let endVerse: Int?
        public let textId: String
        public let note: Note
        public let context: String
        public let sourceRange: NSRange

        fileprivate init(bookId: String, chapter: Int, verse: Int?, endVerse: Int?, textId: String,
                         note: Note, context: String, sourceRange: NSRange) {
            let address = PassageAliases.resolve(bookId, chapter: chapter, textId: textId)
            self.bookId = address.bookId
            self.chapter = address.chapter
            func visible(_ row: Int) -> Int {
                ReaderNoteChapter.visibleRow(row, book: bookId, chapter: chapter, text: textId)
            }
            let first = verse.map(visible), last = endVerse.map(visible)
            self.verse = first
            self.endVerse = last == first ? nil : last
            self.textId = textId
            self.note = note
            self.context = context
            self.sourceRange = sourceRange
        }

        fileprivate var key: String {
            Self.destinationKey(bookId, chapter, verse: verse, endVerse: endVerse, textId: textId)
        }

        fileprivate static func destinationKey(_ bookId: String, _ chapter: Int, verse: Int?, endVerse: Int?, textId: String) -> String {
            if isBibleLetter(bookId, chapter, textId: textId) {
                let canonical = PassageAliases.resolve(bookId, chapter: chapter, textId: "kjva")
                let last = endVerse == verse ? nil : endVerse
                return "kjva|\(canonical.bookId)|\(canonical.chapter)|\(verse ?? 0)|\(last ?? 0)"
            }
            return "\(textId)|\(bookId)|\(chapter)|\(verse ?? 0)|\(endVerse ?? 0)"
        }
    }

    /// Verse zero is the chapter itself.
    public let byVerse: [Int: [Link]]
    public let indirect: [Note]
    /// Ordinary notes mentioning each verse; zero is a whole-chapter mention.
    /// Preserve `indirect` for the legacy source while exposing exact indicator
    /// locations without repeating the search once per rendered verse.
    public let indirectByVerse: [Int: [Note]]
    /// First in-scope mention per ordinary note, in original UTF-16 coordinates.
    let indirectAnchors: [String: NSRange]
}

/// A reader chapter can stay warm for several visits. Store identities and
/// presentation fields only. The inspector can still request complete notes.
public struct ReaderNoteMarkers: Sendable, Equatable {
    public struct Destination: Sendable, Equatable {
        public let bookId: String
        public let chapter: Int
        public let verse: Int?
        public let endVerse: Int?
        public let textId: String
        public let noteID: String
        public let noteTitle: String

        init(_ link: NoteCrossReferences.Link) {
            bookId = link.bookId
            chapter = link.chapter
            verse = link.verse
            endVerse = link.endVerse
            textId = link.textId
            noteID = link.note.id
            noteTitle = link.note.title
        }
    }

    public struct Mention: Sendable, Equatable, Identifiable {
        public let id: String
        public let updatedAt: Int64
        public let sourceRange: NSRange
    }

    public struct References: Sendable, Equatable {
        public fileprivate(set) var links: [Int: [Destination]] = [:]
        public fileprivate(set) var mentions: [Int: [Mention]] = [:]
        public var rows: Set<Int> { Set(links.keys).union(mentions.keys) }
    }

    /// nil indicates an unavailable read. A successful empty read clears any
    /// previous markers. Attachment order is the same as coveringVerse.
    public let attachments: [Int: [String]]?
    public let chapterCitations: Set<String>?
    public let references: References?
    public static let unavailable = Self(attachments: nil, chapterCitations: nil, references: nil)
}

private func isBibleLetter(_ bookId: String, _ chapter: Int, textId: String) -> Bool {
    PassageAliases.isLetterOfJeremiah(bookId, chapter: chapter) && (ChapterMap.isKjv(textId) || ChapterMap.isLxx(textId))
}

private func citationText(_ ref: NoteVerseRef, hermas: HermasText) -> String {
    ref.lxx ? "lxx" : Reference.translation(forBook: ref.bookId, hermas: hermas) ?? "kjva"
}

extension NotesService {
    /// Verse notes that cite the whole chapter. Match the chapter number first so aliases
    /// and abbreviated book names are left to the reference parser.
    public func notesCitingChapter(_ bookId: String, _ chapter: Int, textId: String) throws -> [Note] {
        let hermas = HermasText(textId: textId)
        let target = ReaderNoteChapter(bookId, chapter, textId)
        var result: [Note] = []
        try visitCitationCandidates(target) { note in
            guard Self.hasVerseAttachment(note) else { return }
            let refs = NoteVerseRefs.extract(content: note.content, title: note.title, hermas: hermas)
            if Self.citesChapter(refs, target: target, hermas: hermas) { result.append(note) }
        }
        return result
    }

    private static func hasVerseAttachment(_ note: Note) -> Bool {
        note.verseRef?.split(separator: ",").contains {
            Reference.parseNoteAttachment(String($0))?.verse != nil
        } == true
    }

    private static func citesChapter(_ refs: [NoteVerseRef], target: ReaderNoteChapter, hermas: HermasText) -> Bool {
        refs.contains { ref in
            ref.isChapter && !target.spans(book: ref.bookId, chapter: ref.chapter, text: citationText(ref, hermas: hermas),
                                           verse: nil, end: nil).isEmpty
        }
    }

    /// Number-only FTS candidates can be the bulk of a library for chapter 1.
    /// Consume rows in order, without first materializing every matching body.
    private func visitCitationCandidates(_ target: ReaderNoteChapter, cancellable: Bool = false,
                                         stopWhen: () -> Bool = { false }, _ visit: (Note) -> Void) throws {
        let match = target.citationChapters.map { address in
            let number = Int(Reference.displayChapter(address.bookId, Double(address.chapter)))
            return Self.ftsQuery(String(number), phrase: true)
        }.joined(separator: " OR ")
        try db.visitRows("""
            SELECT n.* FROM notes_fts
            JOIN notes n ON n.rowid = notes_fts.rowid
            WHERE notes_fts MATCH ? AND n.deleted_at IS NULL
            ORDER BY n.updated_at DESC, n.id
            """, [.text(match)]) { row in
            if cancellable && Task.isCancelled { return false }
            visit(Self.note(row))
            return !stopWhen()
        }
        if cancellable { try Task.checkCancellation() }
    }

    /// Notes shows one affordance when any personal reference exists. Reuse
    /// the exact same eligibility and self-reference rules and stop at the
    /// first match. A fast direct match avoids the library-wide FTS read.
    func hasStudyConnections(in source: StudyNotePassage) throws -> Bool {
        let target = ReaderNoteChapter(source.book, source.chapter, source.text)
        let attached = try readerAttachments(target)
        var found = false
        _ = try collectReferences(target, attached: attached, selected: source.selected, includeChapters: false,
            stopWhen: { found }, link: { _, _ in found = true }, mention: { _, _ in found = true })
        try Task.checkCancellation()
        return found
    }

    /// Read-only counterpart of the legacy My Notes cross-reference source.
    public func crossReferences(bookId: String, chapter: Int, textId: String, selected: Set<Int> = []) throws -> NoteCrossReferences {
        let target = ReaderNoteChapter(bookId, chapter, textId)
        let attached = try readerAttachments(target)
        var links: [Int: [NoteCrossReferences.Link]] = [:]
        var indirect: [Note] = []
        var indirectByVerse: [Int: [Note]] = [:]
        var anchors: [String: NSRange] = [:]
        _ = try collectReferences(target, attached: attached, selected: selected, includeChapters: false,
            link: { item, verse in links[verse, default: []].append(item) },
            mention: { note, matches in
                indirect.append(note)
                anchors[note.id] = matches.values.map(\.sourceRange).min { $0.location < $1.location }
                for verse in matches.keys { indirectByVerse[verse, default: []].append(note) }
            })
        return .init(byVerse: links, indirect: indirect, indirectByVerse: indirectByVerse, indirectAnchors: anchors)
    }

    /// One attachment read and one citation pass for the chapter. The displayed
    /// rows bound attachment counts only. A whole-chapter mention must stay at
    /// row zero rather than appearing as a link on every displayed verse.
    public func readerNoteMarkers(_ book: String, _ chapter: Int, textId: String,
                                  verses: Set<Int>) -> ReaderNoteMarkers {
        let target = ReaderNoteChapter(book, chapter, textId)
        guard let attached = try? readerAttachments(target) else {
            let ids = try? notesCitingChapter(book, chapter, textId: textId).map(\.id)
            return .init(attachments: verses.isEmpty ? [:] : nil, chapterCitations: ids.map { Set($0) }, references: nil)
        }
        var attachments: [Int: [String]] = [:]
        for match in attached.sorted(by: { $0.note.createdAt < $1.note.createdAt }) {
            let ranges = match.spans.compactMap(\.range)
            for verse in verses where ranges.contains(where: { $0.contains(verse) }) {
                attachments[verse, default: []].append(match.note.id)
            }
        }

        var references = ReaderNoteMarkers.References()
        let cited = try? collectReferences(target, attached: attached, selected: [], includeChapters: true,
            link: { item, verse in references.links[verse, default: []].append(.init(item)) },
            mention: { note, matches in
                for (verse, link) in matches {
                    references.mentions[verse, default: []].append(.init(id: note.id, updatedAt: note.updatedAt,
                                                                       sourceRange: link.sourceRange))
                }
            })
        return .init(attachments: attachments, chapterCitations: cited, references: cited == nil ? nil : references)
    }

    /// The same parser, alias rules, ordering and destination deduplication
    /// drive both the complete inspector and the lightweight reader markers.
    private func collectReferences(_ target: ReaderNoteChapter,
                                   attached: [(note: Note, spans: [ReaderNoteChapter.Span])],
                                   selected: Set<Int>, includeChapters: Bool,
                                   stopWhen: () -> Bool = { false },
                                   link emit: (NoteCrossReferences.Link, Int) -> Void,
                                   mention: (Note, [Int: NoteCrossReferences.Link]) -> Void) throws -> Set<String> {
        let (bookId, chapter, textId) = (target.book, target.chapter, target.text)
        let attachedIDs = Set(attached.map(\.note.id))
        let hermas = HermasText(textId: textId)
        var seen: [Int: Set<String>] = [:]
        var attachedChapterHits: Set<String> = []
        var chapterHits: Set<String> = []

        func numbers(_ first: Int?, _ last: Int?) -> [Int] {
            guard let first else { return selected.isEmpty ? [0] : [] }
            let range = first...max(first, last ?? first)
            if !selected.isEmpty { return selected.filter(range.contains).sorted() }
            // Note citation grammar accepts up to three digits. Bound imported attachment ranges too.
            guard first <= 999 else { return [first] }
            return Array(first...min(range.upperBound, 999))
        }

        func add(_ link: NoteCrossReferences.Link, at verse: Int) {
            if (link.endVerse == nil || link.endVerse == link.verse),
               NoteCrossReferences.Link.destinationKey(link.bookId, link.chapter, verse: link.verse, endVerse: nil, textId: link.textId)
                == NoteCrossReferences.Link.destinationKey(bookId, chapter, verse: verse == 0 ? nil : verse, endVerse: nil, textId: textId) {
                return
            }
            guard seen[verse, default: []].insert(link.key).inserted else { return }
            emit(link, verse)
        }

        func citations(_ note: Note, _ refs: [NoteVerseRef]) -> [NoteCrossReferences.Link] {
            refs.map { ref in
                let edition = citationText(ref, hermas: hermas)
                // Citations are typed using printed numbers. Attachments, on the
                // other hand, already use the edition's stored verse numbers.
                func stored(_ number: Int) -> Int {
                    PsalmSuperscription.storedVerseNum(number, bookId: ref.bookId, chapter: ref.chapter, textId: edition)
                }
                return .init(bookId: ref.bookId, chapter: ref.chapter, verse: ref.isChapter ? nil : stored(ref.verse),
                             endVerse: ref.endVerse.map(stored), textId: edition, note: note, context: ref.context,
                             sourceRange: ref.sourceRange)
            }
        }

        for (note, spans) in attached.sorted(by: { Self.refLess($0.note, $1.note) }) {
            try Task.checkCancellation()
            let rows = spans.flatMap { numbers($0.verse, $0.endVerse) }
            if !includeChapters && rows.isEmpty { continue }
            let refs = NoteVerseRefs.extract(content: note.content, title: note.title, hermas: hermas)
            if includeChapters, Self.hasVerseAttachment(note), Self.citesChapter(refs, target: target, hermas: hermas) {
                attachedChapterHits.insert(note.id)
            }
            let outgoing = citations(note, refs)
            for verse in rows {
                for link in outgoing {
                    add(link, at: verse)
                    if stopWhen() { return chapterHits }
                }
            }
        }

        // Keep chapter citations independent from the deduplicated links at
        // verse zero, and only count titles/bodies returned by the FTS query.
        try visitCitationCandidates(target, cancellable: true, stopWhen: stopWhen) { note in
            if attachedIDs.contains(note.id) {
                if attachedChapterHits.contains(note.id) { chapterHits.insert(note.id) }
                return
            }
            let refs = NoteVerseRefs.extract(content: note.content, title: note.title, hermas: hermas)
            if includeChapters, Self.hasVerseAttachment(note), Self.citesChapter(refs, target: target, hermas: hermas) {
                chapterHits.insert(note.id)
            }
            let outgoing = citations(note, refs)
            var matching: [Int: NoteCrossReferences.Link] = [:]
            for link in outgoing {
                let spans = target.spans(book: link.bookId, chapter: link.chapter, text: link.textId,
                                         verse: link.verse, end: link.endVerse)
                for span in spans {
                    let rows = span.verse == nil && !selected.isEmpty ? Array(selected) : numbers(span.verse, span.endVerse)
                    for verse in rows where matching[verse] == nil { matching[verse] = link }
                }
            }
            guard !matching.isEmpty else { return }
            guard let attachment = note.verseRef else {
                mention(note, matching)
                return
            }
            let sources = attachment.split(separator: ",").compactMap { Reference.parseNoteAttachment(String($0)) }
            for (verse, match) in matching.sorted(by: { $0.key < $1.key }) {
                for source in sources {
                    add(.init(bookId: source.bookId, chapter: source.chapter, verse: source.verse, endVerse: source.endVerse,
                              textId: note.textId, note: note, context: match.context, sourceRange: match.sourceRange), at: verse)
                }
                for link in outgoing { add(link, at: verse) }
            }
        }

        return chapterHits
    }
}

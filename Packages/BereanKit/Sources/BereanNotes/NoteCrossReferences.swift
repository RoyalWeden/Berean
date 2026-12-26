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

        fileprivate init(bookId: String, chapter: Int, verse: Int?, endVerse: Int?, textId: String,
                         note: Note, context: String) {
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
        return try citationCandidates(target).filter { note in
            guard let attachment = note.verseRef,
                  attachment.split(separator: ",").contains(where: { Reference.parseNoteAttachment(String($0))?.verse != nil })
            else { return false }
            return NoteVerseRefs.extract(content: note.content, title: note.title, hermas: hermas)
                .contains { ref in
                    ref.isChapter && !target.spans(book: ref.bookId, chapter: ref.chapter, text: citationText(ref, hermas: hermas),
                                                    verse: nil, end: nil).isEmpty
                }
        }
    }

    private func citationCandidates(_ target: ReaderNoteChapter) throws -> [Note] {
        let match = target.citationChapters.map { address in
            let number = Int(Reference.displayChapter(address.bookId, Double(address.chapter)))
            return Self.ftsQuery(String(number), phrase: true)
        }.joined(separator: " OR ")
        return try db.query("""
            SELECT n.* FROM notes_fts
            JOIN notes n ON n.rowid = notes_fts.rowid
            WHERE notes_fts MATCH ? AND n.deleted_at IS NULL
            ORDER BY n.updated_at DESC, n.id
            """, [.text(match)]).map(Self.note)
    }

    /// Read-only counterpart of the legacy My Notes cross-reference source.
    public func crossReferences(bookId: String, chapter: Int, textId: String, selected: Set<Int> = []) throws -> NoteCrossReferences {
        let target = ReaderNoteChapter(bookId, chapter, textId)
        let attached = try readerAttachments(target).sorted { Self.refLess($0.note, $1.note) }
        let attachedIDs = Set(attached.map(\.note.id))
        let hermas = HermasText(textId: textId)
        // Canonical-name search misses ordinary notes using aliases (Jn, Exod,
        // etc.) and a UI search limit silently drops older citations. The chapter
        // number is only an indexed candidate filter; the real parser below owns
        // the book, verse/range and edition semantics for every note type.
        let candidates = try citationCandidates(target)
        var links: [Int: [NoteCrossReferences.Link]] = [:]
        var seen: [Int: Set<String>] = [:]
        var indirect: [Note] = []
        var indirectByVerse: [Int: [Note]] = [:]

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
            links[verse, default: []].append(link)
        }

        func citations(_ note: Note) -> [NoteCrossReferences.Link] {
            NoteVerseRefs.extract(content: note.content, title: note.title, hermas: hermas).map { ref in
                let edition = citationText(ref, hermas: hermas)
                // Citations are typed using printed numbers. Attachments, on the
                // other hand, already use the edition's stored verse numbers.
                func stored(_ number: Int) -> Int {
                    PsalmSuperscription.storedVerseNum(number, bookId: ref.bookId, chapter: ref.chapter, textId: edition)
                }
                return .init(bookId: ref.bookId, chapter: ref.chapter, verse: ref.isChapter ? nil : stored(ref.verse),
                             endVerse: ref.endVerse.map(stored), textId: edition, note: note, context: ref.context)
            }
        }

        for (note, spans) in attached {
            let outgoing = citations(note)
            for span in spans {
                for verse in numbers(span.verse, span.endVerse) {
                    for link in outgoing { add(link, at: verse) }
                }
            }
        }

        for note in candidates where !attachedIDs.contains(note.id) {
            let outgoing = citations(note)
            var matching = Set<Int>()
            var contexts: [Int: String] = [:]
            for link in outgoing {
                let spans = target.spans(book: link.bookId, chapter: link.chapter, text: link.textId,
                                         verse: link.verse, end: link.endVerse)
                for span in spans {
                    let rows = span.verse == nil && !selected.isEmpty ? Array(selected) : numbers(span.verse, span.endVerse)
                    for verse in rows where matching.insert(verse).inserted { contexts[verse] = link.context }
                }
            }
            guard !matching.isEmpty else { continue }
            guard let attachment = note.verseRef else {
                indirect.append(note)
                for verse in matching.sorted() { indirectByVerse[verse, default: []].append(note) }
                continue
            }
            let sources = attachment.split(separator: ",").compactMap { Reference.parseNoteAttachment(String($0)) }
            for verse in matching.sorted() {
                for source in sources {
                    add(.init(bookId: source.bookId, chapter: source.chapter, verse: source.verse, endVerse: source.endVerse,
                              textId: note.textId, note: note, context: contexts[verse] ?? ""), at: verse)
                }
                for link in outgoing { add(link, at: verse) }
            }
        }

        return .init(byVerse: links, indirect: indirect, indirectByVerse: indirectByVerse)
    }
}

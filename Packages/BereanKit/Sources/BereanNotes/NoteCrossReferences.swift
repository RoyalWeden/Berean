import BereanReference
import BereanSQLite

public struct NoteCrossReferences: Sendable {
    public struct Link: Sendable {
        public let bookId: String
        public let chapter: Int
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
            self.verse = verse
            self.endVerse = endVerse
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

private func matchesCitationChapter(_ bookId: String, _ chapter: Int, textId: String,
                                    citedBook: String, citedChapter: Int, citedText: String) -> Bool {
    if isBibleLetter(bookId, chapter, textId: textId) || isBibleLetter(citedBook, citedChapter, textId: citedText) {
        return isBibleLetter(bookId, chapter, textId: textId) && isBibleLetter(citedBook, citedChapter, textId: citedText)
    }
    return bookId == citedBook && chapter == citedChapter
}

private func citationText(_ ref: NoteVerseRef, hermas: HermasText) -> String {
    ref.lxx ? "lxx" : Reference.translation(forBook: ref.bookId, hermas: hermas) ?? "kjva"
}

extension NotesService {
    /// Verse notes that cite the whole chapter. Match the chapter number first so aliases
    /// and abbreviated book names are left to the reference parser.
    public func notesCitingChapter(_ bookId: String, _ chapter: Int, textId: String) throws -> [Note] {
        let hermas = HermasText(textId: textId)
        return try citationCandidates(bookId, chapter, textId: textId).filter { note in
            guard let attachment = note.verseRef,
                  attachment.split(separator: ",").contains(where: { Reference.parseNoteAttachment(String($0))?.verse != nil })
            else { return false }
            return NoteVerseRefs.extract(content: note.content, title: note.title, hermas: hermas)
                .contains { ref in
                    ref.isChapter && matchesCitationChapter(bookId, chapter, textId: textId, citedBook: ref.bookId,
                                                           citedChapter: ref.chapter, citedText: citationText(ref, hermas: hermas))
                }
        }
    }

    private func citationCandidates(_ bookId: String, _ chapter: Int, textId: String) throws -> [Note] {
        let addresses = PassageAliases.annotationChapters(bookId, chapter: chapter, from: textId, to: textId)
        let match = addresses.map { address in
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
        let attached = try attachedNotes(bookId, chapter, textId: textId)
        let attachedIDs = Set(attached.map(\.id))
        let hermas = HermasText(textId: textId)
        // Canonical-name search misses ordinary notes using aliases (Jn, Exod,
        // etc.) and a UI search limit silently drops older citations. The chapter
        // number is only an indexed candidate filter; the real parser below owns
        // the book, verse/range and edition semantics for every note type.
        let candidates = try citationCandidates(bookId, chapter, textId: textId)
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
                .init(bookId: ref.bookId, chapter: ref.chapter, verse: ref.isChapter ? nil : ref.verse,
                      endVerse: ref.endVerse, textId: citationText(ref, hermas: hermas),
                      note: note, context: ref.context)
            }
        }

        for note in attached {
            let outgoing = citations(note)
            for attachment in Self.attachments(note, bookId: bookId, chapter: chapter, textId: textId) {
                for verse in numbers(attachment.verse, attachment.endVerse) {
                    for link in outgoing { add(link, at: verse) }
                }
            }
        }

        for note in candidates where !attachedIDs.contains(note.id) {
            let outgoing = citations(note)
            let mentions = outgoing.filter { link in
                matchesCitationChapter(bookId, chapter, textId: textId, citedBook: link.bookId, citedChapter: link.chapter, citedText: link.textId)
            }
            guard !mentions.isEmpty else { continue }
            let matching = Set(mentions.flatMap { mention in
                if mention.verse == nil && !selected.isEmpty { return Array(selected) }
                return numbers(mention.verse, mention.endVerse)
            })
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
                              textId: note.textId, note: note, context: mentions[0].context), at: verse)
                }
                for link in outgoing { add(link, at: verse) }
            }
        }

        return .init(byVerse: links, indirect: indirect, indirectByVerse: indirectByVerse)
    }
}

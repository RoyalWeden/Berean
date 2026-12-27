import Testing
import BereanBible
import BereanNotes
import BereanSQLite
import BereanStore

@Suite("Reader notes and citations across editions")
struct ReaderNoteProjectionTests {
    private let db: SQLiteConnection
    private let notes: NotesService

    init() throws {
        db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        notes = NotesService(db: db, now: { 1 })
    }

    private func add(_ id: String, _ ref: String?, _ edition: String = "kjva", _ body: String = "Isaiah 40:31.") throws {
        _ = try notes.create(.init(id: id, type: ref == nil ? "note" : "verse",
                                   content: body, verseRef: ref, textId: edition))
    }

    private func verifyMarkers(_ book: String, _ chapter: Int, _ text: String, _ verses: Set<Int>) throws {
        let result = notes.readerNoteMarkers(book, chapter, textId: text, verses: verses)
        let counts = try notes.coveringVerseCounts(book, chapter, verses: verses, textId: text)
        #expect(result.attachments?.mapValues(\.count) == counts)
        for verse in verses {
            let full = try notes.coveringVerse(book, chapter, verse, textId: text)
            #expect((result.attachments?[verse] ?? []) == full.map(\.id))
        }
        let chapters = try notes.notesCitingChapter(book, chapter, textId: text)
        #expect(result.chapterCitations == Set(chapters.map(\.id)))
        let graph = try notes.crossReferences(bookId: book, chapter: chapter, textId: text)
        let markers = try #require(result.references)
        #expect(markers.mentions.mapValues { $0.map(\.id) } == graph.indirectByVerse.mapValues { $0.map(\.id) })
        #expect(markers.rows == Set(graph.byVerse.keys).union(graph.indirectByVerse.keys))
        #expect(Set(markers.links.keys) == Set(graph.byVerse.keys))
        for (row, links) in graph.byVerse {
            let projected = try #require(markers.links[row])
            #expect(projected.count == links.count)
            for (link, marker) in zip(links, projected) {
                #expect(link.bookId == marker.bookId && link.chapter == marker.chapter && link.textId == marker.textId)
                #expect(link.verse == marker.verse && link.endVerse == marker.endVerse)
                #expect(link.note.id == marker.noteID && link.note.title == marker.noteTitle)
            }
        }
    }

    @Test func compactReaderMarkersPreserveLinksMentionsAndChapterOnlyCitations() throws {
        try add("attached", "GEN.1.2-4,GEN.1.3", "kjva", "Genesis 1. John 3:16. Revelation 1:2.")
        try add("overlap", "GEN.1.2", "kjva", "John 3:16. Genesis 1.")
        try add("incoming", "PSA.3.3", "kjva", "**Genesis 1:2-4**. John 3:16.")
        try add("onlyChapter", nil, "kjva", "Genesis 1.")
        try add("late", nil, "kjva", String(repeating: "body ", count: 700) + " 🍇 Genesis 1:3.")
        let result = notes.readerNoteMarkers("GEN", 1, textId: "kjva", verses: [2, 3])
        #expect(result.chapterCitations == ["attached", "overlap"])
        #expect(result.references?.mentions[0]?.map(\.id) == ["onlyChapter"])
        #expect(result.references?.mentions[3]?.map(\.id) == ["late"])
        #expect(result.references?.mentions[2] == nil)
        #expect(result.references?.links[2]?.filter { $0.bookId == "JHN" }.count == 1)
        #expect(result.attachments?[4] == nil)
        #expect(result.references?.links[4]?.contains { $0.bookId == "PSA" } == true)
        #expect(!String(reflecting: result).contains("body body"))
        try verifyMarkers("GEN", 1, "kjva", [1, 2, 3, 4, 5])
        try notes.delete("late")
        try verifyMarkers("GEN", 1, "kjva", [3])
        #expect(notes.readerNoteMarkers("GEN", 1, textId: "kjva", verses: [3]).references?.mentions[3] == nil)
    }

    @Test func markersDistinguishUnavailableFromAnEmptyRead() throws {
        let empty = notes.readerNoteMarkers("GEN", 1, textId: "kjva", verses: [1])
        #expect(empty.attachments == [:] && empty.chapterCitations == [] && empty.references?.rows == [])
        try add("verse", "GEN.1.1")
        try db.exec("DROP TABLE notes_fts")
        let partial = notes.readerNoteMarkers("GEN", 1, textId: "kjva", verses: [1])
        #expect(partial.attachments == [1: ["verse"]])
        #expect(partial.chapterCitations == nil && partial.references == nil)
    }

    @Test func separatedAttachmentsFollowBodyVersesWithoutChangingOriginalReferences() throws {
        let raw = "PSA.3.3, PSA.3.5"
        try add("two", raw)
        try add("different", raw, "enoch")
        try add("trashed", raw)
        try notes.delete("trashed")
        for (edition, rows) in [("kjva", [3, 5]), ("lxx", [4, 6])] {
            let counts = try notes.coveringVerseCounts("PSA", 3, verses: Set(1...9), textId: edition)
            #expect(counts == [rows[0]: 1, rows[1]: 1])
            #expect(try notes.coveringVerses("PSA", 3, Set(rows), textId: edition).map(\.id) == ["two"])
            for row in 1...9 {
                let hits = try notes.coveringVerse("PSA", 3, row, textId: edition)
                #expect(hits.map(\.id) == (rows.contains(row) ? ["two"] : []))
            }
            let refs = try notes.crossReferences(bookId: "PSA", chapter: 3, textId: edition)
            #expect(refs.byVerse.keys.sorted() == rows)
            #expect(refs.byVerse[rows[0]]?.first?.bookId == "ISA")
        }
        #expect(try notes.one("two")?.verseRef == raw)
        #expect(try notes.one("two")?.textId == "kjva")
    }

    @Test func titleRowsRangesAndMissingEditionUseReaderCoordinates() throws {
        try add("legacy", "PSA.3.1")
        try db.exec("UPDATE notes SET text_id = NULL WHERE id = 'legacy'")
        try add("title", "PSA.3.1-2", "lxx")
        try add("range", "PSA.3.4-6, PSA.3.5", "lxx")
        try add("chapter", "PSA.3")
        #expect(try notes.coveringVerseCounts("PSA", 3, verses: Set(1...9), textId: "lxx") == [2: 2, 4: 1, 5: 1, 6: 1])
        #expect(try notes.coveringVerseCounts("PSA", 3, verses: Set(1...8), textId: "kjva") == [1: 2, 3: 1, 4: 1, 5: 1])
        #expect(try notes.attachedNotes("PSA", 3, textId: "lxx").count == 4)
        #expect(try notes.one("title")?.verseRef == "PSA.3.1-2")
        #expect(try notes.byVerse("PSA.3.1", textId: "lxx").map(\.id) == ["legacy"])
    }

    @Test func splitPsalmsAndCombinedRowsStayWithTheirOwnPortionOfTheChapter() throws {
        try add("ten", "PSA.10.1-2")
        try add("nine", "PSA.9.2", "lxx")
        try add("both", "PSA.116.9-10")
        try add("double", "PSA.115.4", "lxx")
        try add("toDouble", "PSA.116.13-14")
        #expect(try notes.coveringVerseCounts("PSA", 9, verses: Set(1...40), textId: "lxx") == [2: 1, 22: 1, 23: 1])
        #expect(try notes.attachedNotes("PSA", 10, textId: "kjva").map(\.id) == ["ten"])
        #expect(try notes.coveringVerseCounts("PSA", 114, verses: Set(1...9), textId: "lxx") == [9: 1])
        #expect(try notes.coveringVerseCounts("PSA", 115, verses: Set(1...10), textId: "lxx") == [1: 1, 4: 2])
        #expect(try notes.coveringVerseCounts("PSA", 116, verses: Set(1...19), textId: "kjva") == [9: 1, 10: 1, 13: 2, 14: 2])
    }

    @Test func chapterBoundaryCandidatesFollowExactVerseRuns() throws {
        for (book, sourceChapter, sourceVerse, destinationChapter, destinationVerse) in [
            ("JON", 1, 17, 2, 1), ("JOL", 2, 28, 3, 1), ("MAL", 4, 4, 3, 24)
        ] {
            try add(book, "\(book).\(sourceChapter).\(sourceVerse)")
            try add("reverse-" + book, "\(book).\(destinationChapter).\(destinationVerse)", "lxx")
            for (text, chapter, verse) in [("kjva", sourceChapter, sourceVerse), ("lxx", destinationChapter, destinationVerse)] {
                let ids = try notes.coveringVerse(book, chapter, verse, textId: text).map(\.id)
                #expect(Set(ids) == [book, "reverse-" + book])
                #expect(try notes.coveringVerse(book, chapter, verse + 1, textId: text).isEmpty)
            }
        }
    }

    @Test func freeTextCitationsUsePrintedNumbersAndLinksContainStoredRowsExactlyOnce() throws {
        try add("ordinary", nil, "kjva", "Psalm 3:3-4 LXX. Psalm 3:3.")
        try add("quoted", "JHN.3.16", "kjva", "Psalm 3:3 LXX.")
        try add("attached", "PSA.3.4", "lxx", "John 3:16.")
        for (text, row) in [("lxx", 4), ("kjva", 3)] {
            try verifyMarkers("PSA", 3, text, [row - 1, row, row + 1])
            let all = try notes.crossReferences(bookId: "PSA", chapter: 3, textId: text)
            #expect(all.indirectByVerse.keys.sorted() == [row, row + 1])
            #expect(all.indirectByVerse[row]?.map(\.id) == ["ordinary"])
            #expect(all.byVerse[row]?.filter { $0.bookId == "JHN" }.count == 1)
            let scoped = try notes.crossReferences(bookId: "PSA", chapter: 3, textId: text, selected: [row - 1])
            #expect(scoped.byVerse.isEmpty && scoped.indirect.isEmpty)
        }
        let result = try notes.crossReferences(bookId: "JHN", chapter: 3, textId: "kjva", selected: [16])
        let links = (result.byVerse[16] ?? []).filter { $0.bookId == "PSA" }
        #expect(links.count == 1)
        #expect(links.first?.verse == 4 && links.first?.textId == "lxx")
    }

    @Test func citationCandidatesIncludeMappedChapterNumbersAndExcludeCoincidentalMatches() throws {
        try add("ten", nil, "kjva", "Psalm 10:1.")
        try add("nine", nil, "kjva", "Psalm 9:21 LXX.")
        try add("chapter", "JHN.3.16", "kjva", "Psalm 10.")
        try add("unrelated", nil, "kjva", "Psalm 10:1 LXX.")
        let lxx = try notes.crossReferences(bookId: "PSA", chapter: 9, textId: "lxx", selected: [22])
        #expect(Set(lxx.indirect.map(\.id)) == ["ten", "nine"])
        let kjva = try notes.crossReferences(bookId: "PSA", chapter: 10, textId: "kjva", selected: [1])
        #expect(Set(kjva.indirect.map(\.id)) == ["ten", "nine"])
        #expect(try notes.notesCitingChapter("PSA", 9, textId: "lxx").map(\.id) == ["chapter"])
        #expect(try notes.crossReferences(bookId: "PSA", chapter: 10, textId: "enoch").indirect.isEmpty)
    }
}

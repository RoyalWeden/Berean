import Testing
import BereanNotes
import BereanSQLite
import BereanStore

@Suite("Note citations to the Letter of Jeremiah")
struct NoteCrossReferenceAliasTests {
    private let notes: NotesService

    init() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        notes = NotesService(db: db, now: { 1 })
    }

    @Test func findsBothNamesInEitherEdition() throws {
        _ = try notes.create(.init(id: "range", content: "Baruch 6:2–3. Letter of Jeremiah 1:2–3 LXX."))
        _ = try notes.create(.init(id: "last", content: "Letter of Jeremiah 1:73."))
        _ = try notes.create(.init(id: "earlier", content: "Baruch 5:6."))
        _ = try notes.create(.init(id: "unrelated", content: "Jeremiah 1:6."))
        _ = try notes.create(.init(id: "deleted", content: "Baruch 6:73."))
        try notes.delete("deleted")

        for (book, chapter, edition) in [("BAR", 6, "kjva"), ("LJE", 1, "lxx")] {
            let results = try notes.crossReferences(bookId: book, chapter: chapter, textId: edition)
            #expect(Set(results.indirect.map(\.id)) == ["range", "last"])
            #expect(results.indirectByVerse[2]?.map(\.id) == ["range"])
            #expect(results.indirectByVerse[3]?.map(\.id) == ["range"])
            #expect(results.indirectByVerse[73]?.map(\.id) == ["last"])
        }
        #expect(try notes.crossReferences(bookId: "BAR", chapter: 6, textId: "enoch").indirect.isEmpty)
    }

    @Test func distinguishesWholeChapterCitationsFromVerseAndOtherChapterCitations() throws {
        for (id, content) in [("chapter-bar", "Baruch 6."), ("chapter-letter", "Letter of Jeremiah 1 LXX."),
                              ("verse", "Letter of Jeremiah 1:6."), ("other", "Baruch 5.")] {
            _ = try notes.create(.init(id: id, type: "verse", content: content, verseRef: "ROM.8.28", textId: "kjva"))
        }

        #expect(try notes.notesCitingChapter("BAR", 6, textId: "kjva").map(\.id) == ["chapter-bar", "chapter-letter"])
        #expect(try notes.notesCitingChapter("LJE", 1, textId: "lxx").map(\.id) == ["chapter-bar", "chapter-letter"])
        #expect(try notes.notesCitingChapter("BAR", 5, textId: "kjva").map(\.id) == ["other"])
    }

    @Test func deduplicatesLetterRangesAndSuppressesAliasSelfLinks() throws {
        _ = try notes.create(.init(id: "attached", type: "verse", content: """
            Letter of Jeremiah 1:2 LXX.
            Baruch 6:2.
            Baruch 6:72–73 LXX.
            Letter of Jeremiah 1:72–73.
            Isaiah 6:4.
            Isaiah 6:4 LXX.
            """, verseRef: "BAR.6.2", textId: "kjva"))

        for (book, chapter, edition) in [("BAR", 6, "kjva"), ("LJE", 1, "lxx")] {
            let results = try notes.crossReferences(bookId: book, chapter: chapter, textId: edition, selected: [2])
            let links = results.byVerse[2] ?? []
            let letter = try #require(links.first { $0.bookId == "LJE" || $0.bookId == "BAR" })
            #expect(links.count == 3)
            #expect(letter.bookId == "LJE" && letter.chapter == 1 && letter.textId == "lxx")
            #expect(letter.verse == 72 && letter.endVerse == 73 && letter.note.id == "attached")
            #expect(Set(links.filter { $0.bookId == "ISA" }.map(\.textId)) == ["kjva", "lxx"])
        }
    }

    @Test func normalizesReverseLinksWithoutChangingStoredAttachments() throws {
        let attachment = "BAR.6.72-73, LJE.1.72-73"
        _ = try notes.create(.init(id: "bible", type: "verse", content: "John 3:16.", verseRef: attachment, textId: "lxx"))
        _ = try notes.create(.init(id: "non-bible", type: "verse", content: "John 3:16.", verseRef: "BAR.6.72-73", textId: "enoch"))

        let links = try notes.crossReferences(bookId: "JHN", chapter: 3, textId: "kjva", selected: [16]).byVerse[16] ?? []
        #expect(links.count == 2)
        #expect(links.contains { $0.note.id == "bible" && $0.bookId == "LJE" && $0.chapter == 1 && $0.textId == "lxx" })
        #expect(links.contains { $0.note.id == "non-bible" && $0.bookId == "BAR" && $0.chapter == 6 && $0.textId == "enoch" })
        #expect(try notes.one("bible")?.verseRef == attachment)
    }
}

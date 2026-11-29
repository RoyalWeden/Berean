import Testing
import BereanBible
import BereanNotes
import BereanSQLite
import BereanStore

@Suite("Reader aliases preserve corpus and annotation identities")
struct ReaderPassageAliasTests {
    @Test(.enabled(if: bibleDataPresent && dataFile("lxx_brenton") != nil))
    func bothNamesReadAllSeventyThreeVerses() async throws {
        let bible = BibleService(resolvePath: { dataFile($0 == "lxx" ? "lxx_brenton" : $0) })
        for edition in ["kjva", "lxx"] {
            let baruch = await bible.queryReaderChapter("BAR", 6, textId: edition)
            let letter = await bible.queryReaderChapter("LJE", 1, textId: edition)
            #expect(baruch == letter)
            #expect(baruch.map(\.verseNum) == Array(1...73))
            for verse in [1, 2, 73] {
                let a = await bible.queryReaderVerse("BAR", 6, verse, textId: edition)
                let b = await bible.queryReaderVerse("LJE", 1, verse, textId: edition)
                #expect(a == b)
                #expect(a != nil)
            }
            let values = await bible.queryReaderVerses([("BAR", 6, 73), ("LJE", 1, 73), ("LJE", 1, 73)], textId: edition)
            #expect(values.map(\.key) == ["BAR.6.73", "LJE.1.73"])
            #expect(values.first?.value == values.last?.value)
        }
        #expect(await bible.comparisonEditions(forBook: "BAR", chapter: 6, from: "kjva", candidates: ["kjva", "lxx"]).contains("lxx"))
    }

    @Test func notesMergeAttachmentsWithoutDuplicatingOrRewritingThem() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let notes = NotesService(db: db, now: { 1 })
        _ = try notes.create(.init(id: "bar", type: "verse", verseRef: "BAR.6.2-4", textId: "kjva"))
        _ = try notes.create(.init(id: "letter", type: "verse", verseRef: "LJE.1.3", textId: "lxx"))
        _ = try notes.create(.init(id: "both", type: "verse", verseRef: "BAR.6.3,LJE.1.3", textId: "kjva"))
        _ = try notes.create(.init(id: "other", type: "verse", verseRef: "BAR.5.3", textId: "kjva"))
        for (book, chapter, edition) in [("BAR", 6, "kjva"), ("LJE", 1, "lxx")] {
            #expect(Set(try notes.coveringVerse(book, chapter, 3, textId: edition).map(\.id)) == ["bar", "letter", "both"])
            #expect(try notes.coveringVerseCounts(book, chapter, verses: [2, 3, 4], textId: edition) == [2: 1, 3: 3, 4: 1])
        }
        #expect(try notes.one("letter")?.verseRef == "LJE.1.3")
    }

    @Test func sameEditionHighlightsKeepOldIdsAndNeverCrossTranslations() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let highlights = HighlightsService(db: db, now: { 1 })
        let oldID = "hl-kjva-LJE-1-3-v"
        _ = try highlights.toggle(bookId: "LJE", chapter: 1, verse: 3, color: "yellow")
        #expect(try highlights.readerChapter("BAR", 6)[3]?.first?.id == oldID)
        #expect(try highlights.readerToggle(bookId: "BAR", chapter: 6, verse: 3, color: "blue") == .updated(oldID, "blue"))
        #expect(try highlights.readerChapter("LJE", 1, textId: "lxx").isEmpty)
        try highlights.readerRemove(bookId: "BAR", chapter: 6, verse: 3)
        #expect(try highlights.readerChapter("LJE", 1).isEmpty)
        try highlights.readerSetVerseColor(bookId: "LJE", chapter: 1, verse: 3, color: "yellow")
        #expect(try highlights.readerChapter("LJE", 1)[3]?.first?.id == "hl-kjva-BAR-6-3-v")
    }

    @Test func tagsMergeAliasMembersByTagIdentity() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let tags = VerseTagsService(db: db)
        _ = try tags.addMembers(newTagNames: ["Study"], ranges: [
            .init(bookId: "BAR", chapter: 6, spans: [(3, 3)]),
            .init(bookId: "LJE", chapter: 1, spans: [(3, 3)])], label: "Both names")
        #expect(try tags.forReaderChapter("BAR", 6).verseTags[3]?.count == 1)
        #expect(try tags.forReaderChapter("LJE", 1).verseTags[3]?.count == 1)
    }
}

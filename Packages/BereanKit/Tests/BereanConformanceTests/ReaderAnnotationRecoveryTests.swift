import Testing
import BereanNotes
import BereanSQLite
import BereanStore

@Suite struct ReaderAnnotationRecoveryTests {
    @Test func partialReadMissingServiceRetryAndDeparture() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let store = HighlightsService(db: db)
        try store.setVerseColor(bookId: "BAR", chapter: 6, verse: 2, color: "yellow")
        var marks = ChapterAnnotationSnapshot<String, [Int: [Highlight]]>()
        marks.refresh(["kjva", "lxx"]) { try store.readerChapter("LJE", 1, textId: $0) }
        #expect(marks["kjva"]?[2]?.first?.color == "yellow")
        #expect(marks["lxx"]?.isEmpty == true)
        try db.exec("ALTER TABLE highlights RENAME TO unavailable_marks")
        marks.refresh(["kjva", "lxx", "other"]) { edition in
            if edition == "other" { return nil }
            if edition == "lxx" { return [4: []] }
            return try store.readerChapter("BAR", 6, textId: edition)
        }
        #expect(marks.unavailable == ["kjva", "other"])
        #expect(marks["kjva"]?[2]?.first?.color == "yellow")
        #expect(marks["lxx"]?[4] != nil)
        #expect(marks["other"] == nil)
        try db.exec("ALTER TABLE unavailable_marks RENAME TO highlights")
        try store.readerRemove(bookId: "LJE", chapter: 1, verse: 2)
        marks.refresh(["kjva"]) { try store.readerChapter("BAR", 6, textId: $0) }
        #expect(marks.unavailable.isEmpty)
        #expect(marks["kjva"]?.isEmpty == true)
        #expect(marks["lxx"] == nil)
        marks.refresh([]) { _ in Issue.record("Read after departure"); return nil }
        #expect(marks["kjva"] == nil)
    }

    @Test func secondWriteRollsBackWithoutPublishingChanges() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let events = EventStrings()
        let store = HighlightsService(db: db, onChange: { _, id, op, scope in
            events.items.append("\(op):\(id ?? scope ?? "")")
        })
        let rows = [("GEN", 1, 1), ("GEN", 1, 3)]
        try store.setVerseColor(bookId: "GEN", chapter: 1, verse: 1, color: "blue")
        events.items.removeAll()
        try db.exec("CREATE TRIGGER fail_insert BEFORE INSERT ON highlights WHEN NEW.verse_num = 3 BEGIN SELECT RAISE(ABORT, 'blocked'); END")
        #expect(throws: (any Error).self) {
            try store.editReaderHighlights(rows, textId: "kjva", edit: .color("yellow"))
        }
        #expect(try store.chapter("GEN", 1)[1]?.first?.color == "blue")
        #expect(events.items.isEmpty)
        try db.exec("DROP TRIGGER fail_insert")
        try store.editReaderHighlights(rows, textId: "kjva", edit: .color("yellow"))
        #expect(events.items == ["upsert:hl-kjva-GEN-1-1-v", "upsert:hl-kjva-GEN-1-3-v"])
        events.items.removeAll()
        try db.exec("CREATE TRIGGER fail_delete BEFORE DELETE ON highlights WHEN OLD.verse_num = 3 BEGIN SELECT RAISE(ABORT, 'blocked'); END")
        #expect(throws: (any Error).self) {
            try store.editReaderHighlights(rows, textId: "kjva", edit: .remove)
        }
        #expect(try store.chapter("GEN", 1).count == 2)
        #expect(events.items.isEmpty)
        try db.exec("DROP TRIGGER fail_delete")
        try store.editReaderHighlights(rows, textId: "kjva", edit: .remove)
        #expect(events.items == ["bulk:kjva:GEN:1:1", "bulk:kjva:GEN:1:3"])
        #expect(try store.chapter("GEN", 1).isEmpty)
    }
}

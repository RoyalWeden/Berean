import Testing
import BereanNotes
import BereanSQLite
import BereanStore

struct NoteShelfPreviewTests {
    let db: SQLiteConnection
    let notes: NotesService

    init() throws {
        db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        notes = NotesService(db: db, now: { 123 })
    }

    @Test func boundedProjectionDoesNotChangeFullNote() throws {
        let body = "# Study\n[שלום](https://example.org) **κόσμος** 👩🏽‍💻\n" + String(repeating: "שָׁלוֹם🌿", count: 30_000)
        _ = try notes.create(.init(id: "large", title: "Study", content: body, verseRef: "GEN.1.1", tags: ["one", "δύο", "三", "four"]))
        let preview = try #require(try notes.tabShelfPreview("large"))
        #expect(preview.source.unicodeScalars.count <= 4096)
        #expect(preview.source.hasPrefix("# Study\n[שלום](https://example.org) **κόσμος** 👩🏽‍💻"))
        #expect(preview.tags == ["one", "δύο", "三"])
        #expect(preview.verseRef == "GEN.1.1")
        let full = try #require(try notes.one("large"))
        #expect(preview == NoteShelfPreview(full))
        #expect(try notes.one("large")?.content == body)
    }

    @Test func idiomSelectionAndDeletedSuppression() throws {
        _ = try notes.create(.init(id: "idiom", type: "idiom", title: "Term", content: "body", idiomMeaning: "**Meaning** שלום"))
        let idiom = try #require(try notes.tabShelfPreview("idiom"))
        #expect(idiom.isIdiom && idiom.usesIdiomMeaning)
        #expect(idiom.source == "**Meaning** שלום")
        try db.run("UPDATE notes SET idiom_meaning = ? WHERE id = ?", [.text("\u{2003}\n\t"), .text("idiom")])
        let empty = try #require(try notes.tabShelfPreview("idiom"))
        #expect(!empty.usesIdiomMeaning && empty.source == "body")
        try db.run("UPDATE notes SET deleted_at = 10 WHERE id = ?", [.text("idiom")])
        #expect(try notes.tabShelfPreview("idiom") == nil)
        #expect(try notes.tabShelfPreview("missing") == nil)
        let deleted = try #require(try notes.one("idiom"))
        #expect(NoteShelfPreview(deleted) == nil)
    }

    @Test func malformedAndMixedTagsAndLongMeaning() throws {
        _ = try notes.create(.init(id: "tags", type: "idiom", title: "Term", content: "body"))
        let meaning = String(repeating: "Ἐν ἀρχῇ 🌿 ", count: 10_000)
        try db.run("UPDATE notes SET tags = ?, idiom_meaning = ? WHERE id = ?", [.text("[1,\"א\",null,\"β\",\"三\",\"four\"]"), .text(meaning), .text("tags")])
        let preview = try #require(try notes.tabShelfPreview("tags"))
        #expect(preview.source.unicodeScalars.count == 4096)
        #expect(preview.tags == ["א", "β", "三"])
        try db.run("UPDATE notes SET tags = ? WHERE id = ?", [.text("malformed"), .text("tags")])
        #expect(try notes.tabShelfPreview("tags")?.tags == [])
    }
}

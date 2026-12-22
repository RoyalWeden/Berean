import Testing
import BereanCore
import BereanNotes
import BereanSQLite
import BereanStore

@Suite("Saved note browse and duplication parity")
struct NoteBrowseAndDuplicateTests {
    let db: SQLiteConnection
    let notes: NotesService

    init() throws {
        db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        notes = NotesService(db: db, now: { 77 }, uuid: { "copy-id" })
    }

    @Test func meaningDrivesIdiomPreviewWithoutRewritingRichSource() throws {
        let source = "  **Mercy** and *kindness*.\n\n| Word | Meaning |\n| --- | --- |\n| חֶסֶד | Love |\n"
        let note = try notes.create(.init(id: "idiom", type: "idiom", title: "Phrase",
                                         content: "Body context", idiomTerm: "חֶסֶד", idiomMeaning: source)).note
        #expect(NoteBrowsePreview.source(for: note) == source)
        #expect(try notes.one(note.id) == note)
        for meaning in [nil, "", " \t\n"] as [String?] {
            var missing = note
            missing.idiomMeaning = meaning
            #expect(NoteBrowsePreview.source(for: missing) == "Body context")
        }
        for type in ["general", "verse", "daily", "journal"] {
            var other = note
            other.type = type
            #expect(NoteBrowsePreview.source(for: other) == "Body context")
        }
    }

    @Test func duplicatePreservesAllDocumentMetadataAndLeavesSourceAndHistoryAlone() throws {
        let folder = try notes.createFolder("Study")
        _ = try notes.create(.init(id: "source", type: "idiom", title: "Mercy", content: "# Detail\n\nJohn 3:16",
                                  verseRef: "JHN.3.16", color: "orange", icon: "leaf", status: .some("studying"),
                                  tags: ["Greek", "Love"], textId: "lxx", folderId: folder,
                                  idiomTerm: "ἔλεος", idiomMeaning: "**Kindness**", idiomAliases: ["mercy", "kindness"], idiomAutoVariants: true))
        try db.run("UPDATE notes SET created_at = 1, updated_at = 2, imported_at = 12, pinned = 1, ai_excluded = 1, idiom_data = ? WHERE id = 'source'",
                   [.text("{\"future\":{\"raw\":[1,true,\"α\"]}}")])
        _ = try notes.createVersion(noteId: "source", title: "Earlier", content: "Earlier source", kind: "manual")
        let before = try #require(try notes.one("source"))
        let history = try db.query("SELECT * FROM note_versions WHERE note_id = 'source'")
        let copy = try #require(try notes.duplicate("source"))
        var expected = before
        expected.id = "copy-id"
        expected.title = "Mercy copy"
        expected.createdAt = 77
        expected.updatedAt = 77
        #expect(copy == expected)
        #expect(try notes.one("source") == before)
        #expect(try db.query("SELECT * FROM note_versions WHERE note_id = 'source'").count == history.count)
        #expect(try db.query("SELECT * FROM note_versions WHERE note_id = 'copy-id'").isEmpty)
        #expect(try db.query("SELECT idiom_data FROM notes WHERE id = 'copy-id'").first?["idiom_data"]?.string
                == "{\"future\":{\"raw\":[1,true,\"α\"]}}")
    }

    @Test func staleAndFailedDuplicatesCannotResurrectOrPartiallyCopy() throws {
        _ = try notes.create(.init(id: "source", title: "Original", content: "Keep me"))
        try db.exec("CREATE TRIGGER reject_note_copy BEFORE INSERT ON notes WHEN NEW.id = 'copy-id' BEGIN SELECT RAISE(ABORT, 'QA copy failure'); END")
        #expect(throws: SQLiteError.self) { try notes.duplicate("source") }
        #expect(try notes.one("copy-id") == nil)
        #expect(try notes.one("source")?.content == "Keep me")
        try db.exec("DROP TRIGGER reject_note_copy")
        try notes.delete("source")
        let trashed = try notes.one("source")
        #expect(try notes.duplicate("source") == nil)
        #expect(try notes.one("source") == trashed)
        #expect(try notes.duplicate("missing") == nil)
        #expect(try notes.one("copy-id") == nil)
    }

    @Test func unnamedCopyUsesReadableTitleAndCopiesLatestSavedEdition() throws {
        _ = try notes.create(.init(id: "source", type: "verse", title: "", content: "Before", textId: "hermas_taylor"))
        _ = try notes.update("source", .init(content: "After"))
        let copy = try #require(try notes.duplicate("source"))
        #expect(copy.title == "Untitled copy")
        #expect(copy.content == "After")
        #expect(copy.type == "verse")
        #expect(copy.textId == "hermas_taylor")
    }
}

extension NoteBrowseAndDuplicateTests {
    @Test func stickyIsOneOrdinaryNoteAndUnpinPreservesItsContent() throws {
        let folder = try notes.createFolder("Reading")
        let draft = NotesService.Draft(id: "sticky", type: "general", title: "Remember",
                                       content: "First\n**Second**", folderId: folder)
        let saved = try notes.create(draft, pinned: true)
        #expect(saved.note.pinned)
        #expect(!saved.existed)
        #expect(try notes.create(draft).existed)
        #expect(try notes.one("sticky") == saved.note)
        try notes.setPinned("sticky", false)
        var expected = saved.note
        expected.pinned = false
        #expect(try notes.one("sticky") == expected)
        #expect(try notes.all().count == 1)
        #expect(try notes.create(.init(id: "ordinary", content: "Other")).note.pinned == false)
    }
}

extension NoteBrowseAndDuplicateTests {
    @Test func stickyQuickOpen() throws {
        #expect(StickyQuery.filter(" STICKY Notes  mercy ") == "mercy")
        #expect(StickyQuery.filter("stickies") == "")
        #expect(StickyQuery.filter("stick with") == nil)
        #expect(StickyQuery.filter("new sticky") == nil)
        #expect(StickyQuery.filter("sticky") == "")
        let folder = try notes.createFolder("Study")
        for id in ["a", "b", "c", "d"] {
            _ = try notes.create(.init(id: id, type: "general", title: "Prayer", content: id == "d" ? "100% Mercy" : "Mercy", folderId: folder), pinned: id != "b")
        }
        try notes.delete("c")
        #expect(try notes.stickyNotes(matching: "").map(\.id) == ["a", "d"])
        #expect(try notes.stickyNotes(matching: "prayer %", limit: 1).map(\.id) == ["d"])
        #expect(try notes.stickyNotes(matching: "mercy", limit: 1).map(\.id) == ["a"])
        try notes.setPinned("a", false)
        #expect(try notes.stickyNotes(matching: "").map(\.id) == ["d"])
        #expect(try notes.stickyNotes(matching: "", limit: 0).isEmpty)
    }
}

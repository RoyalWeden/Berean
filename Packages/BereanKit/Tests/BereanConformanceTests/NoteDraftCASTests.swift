import Testing
import BereanNotes
import BereanSQLite
import BereanStore
import BereanWorkspace

struct NoteDraftCASTests {
    private let db: SQLiteConnection
    private let notes: NotesService
    private let changes: EventLog

    init() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let changes = EventLog()
        self.db = db
        self.changes = changes
        notes = NotesService(db: db, now: { 42 }, onChange: {
            changes.items.append(DataChange(entity: $0, id: $1, op: $2))
        })
    }

    @Test func savedBaselineAllowsTitleOnlyUpdateAndClearingBody() throws {
        let original = try notes.create(.init(id: "note", title: "Original", content: "Body")).note
        changes.items.removeAll()
        #expect(try notes.update(original.id, .init(title: "New title"), ifUnchangedDraft: .init(note: original)))
        let renamed = try #require(try notes.one(original.id))
        #expect(renamed.title == "New title")
        #expect(renamed.content == "Body")
        #expect(try notes.update(original.id, .init(content: ""), ifUnchangedDraft: .init(note: renamed)))
        #expect(try notes.one(original.id)?.title == "New title")
        #expect(try notes.one(original.id)?.content == "")
        let upsert = DataChange(entity: "note", id: original.id, op: "upsert")
        #expect(changes.items == [upsert, upsert])
    }

    @Test(arguments: ["title", "content", "updated_at"])
    func staleDraftCannotOverwriteCurrentNote(changedField: String) throws {
        let original = try notes.create(.init(id: "note", title: "Original", content: "Body")).note
        let baseline = NoteDraftBaseline(note: original)
        switch changedField {
        case "title":
            try notes.update(original.id, .init(title: "Newer title"))
        case "content":
            try notes.update(original.id, .init(content: "Newer body"))
        default:
            try db.run("UPDATE notes SET updated_at = 43 WHERE id = ?", [.text(original.id)])
        }
        let current = try #require(try notes.one(original.id))
        if changedField != "updated_at" {
            #expect(current.updatedAt == original.updatedAt)
        }
        changes.items.removeAll()
        let draft = NotesService.Update(title: "Draft title", content: "Draft body")
        #expect(try !notes.update(original.id, draft, ifUnchangedDraft: baseline))
        #expect(try !notes.update(original.id, draft, ifUnchangedDraft: baseline))
        #expect(try notes.one(original.id) == current)
        #expect(changes.items.isEmpty)
    }

    @Test func trashedMissingAndMismatchedNotesRejectDraftWrites() throws {
        let original = try notes.create(.init(id: "note", title: "Original", content: "Body")).note
        let baseline = NoteDraftBaseline(note: original)
        let other = try notes.create(.init(id: "other", title: original.title, content: original.content)).note
        try notes.delete(original.id)
        let trashed = try #require(try notes.one(original.id))
        changes.items.removeAll()
        let draft = NotesService.Update(title: "Draft title", content: "Draft body")
        #expect(try !notes.update(original.id, draft, ifUnchangedDraft: baseline))
        #expect(try notes.one(original.id) == trashed)
        #expect(try !notes.update(other.id, draft, ifUnchangedDraft: baseline))
        #expect(try notes.one(other.id) == other)
        #expect(changes.items.isEmpty)

        #expect(try notes.purgeTrashItem(original.id))
        changes.items.removeAll()
        #expect(try !notes.update(original.id, draft, ifUnchangedDraft: baseline))
        #expect(try notes.one(original.id) == nil)
        #expect(changes.items.isEmpty)
    }
}

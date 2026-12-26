import Foundation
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

    @Test(arguments: [true, false])
    func stickyDeletionPreservesTheOtherEditorsCheckpoint(unrelatedEdit: Bool) throws {
        let original = try notes.create(.init(id: "overlap", title: "Reading", content: "Original"), pinned: true).note
        let draft = NoteDraftRecord(baseline: .init(note: original), title: original.title,
                                    content: "In progress", updatedAt: 43)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try NoteDraftRecoveryStore(directory: directory)
        try notes.delete(original.id)
        try store.write(draft)
        #expect(try !notes.update(original.id, draft.update, ifUnchangedDraft: draft.baseline))
        #expect(try notes.one(original.id)?.content == original.content)
        let recovered = try #require(try NoteDraftRecoveryStore(directory: directory).scan().records.first)
        #expect(recovered == draft)
        #expect(try notes.restore(original.id))
        if unrelatedEdit {
            // This service deliberately has a fixed clock. Timestamps alone
            // cannot tell two windows' work apart.
            _ = try notes.update(original.id, .init(content: "Edited elsewhere"))
        }
        let applied = try notes.update(original.id, recovered.update, ifUnchangedDraft: recovered.baseline)
        #expect(applied == !unrelatedEdit)
        let final = try #require(try notes.one(original.id))
        #expect(final.pinned && final.deletedAt == nil)
        #expect(final.content == (unrelatedEdit ? "Edited elsewhere" : "In progress"))
    }

    enum DraftField: CaseIterable {
        case savedTitle, savedBody, proposedTitle, proposedBody
    }

    @Test(arguments: DraftField.allCases)
    func draftWritesRejectEmbeddedNullsInAnyTitleOrBody(field: DraftField) throws {
        let original = try notes.create(.init(id: "note", title: "Original", content: "Body")).note
        let baseline = NoteDraftBaseline(
            noteID: original.id, updatedAt: original.updatedAt,
            title: field == .savedTitle ? original.title + "\0suffix" : original.title,
            content: field == .savedBody ? original.content + "\0suffix" : original.content
        )
        let draft = NotesService.Update(
            title: field == .proposedTitle ? "Draft title\0suffix" : "Draft title",
            content: field == .proposedBody ? "Draft body\0suffix" : "Draft body"
        )
        changes.items.removeAll()

        #expect(try !notes.update(original.id, draft, ifUnchangedDraft: baseline))
        #expect(try notes.one(original.id) == original)
        #expect(changes.items.isEmpty)
    }

    @Test(arguments: [true, false])
    func draftBaselineUsesExactUnicodeBytes(changingTitle: Bool) throws {
        let composed = "\u{00E9}"
        let decomposed = "e\u{0301}"
        #expect(composed == decomposed)
        #expect(!composed.utf8.elementsEqual(decomposed.utf8))
        let original = try notes.create(.init(id: "note", title: composed, content: composed)).note
        let baseline = NoteDraftBaseline(
            noteID: original.id, updatedAt: original.updatedAt,
            title: changingTitle ? decomposed : composed,
            content: changingTitle ? composed : decomposed
        )
        changes.items.removeAll()

        #expect(try !notes.update(original.id, .init(title: "Draft", content: "Draft body"), ifUnchangedDraft: baseline))
        #expect(try notes.one(original.id) == original)
        #expect(changes.items.isEmpty)
    }
}

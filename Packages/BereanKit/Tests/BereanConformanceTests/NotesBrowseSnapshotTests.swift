import Testing
import BereanNotes
import BereanSQLite
import BereanStore

struct NotesBrowseSnapshotTests {
    let db: SQLiteConnection
    let service: NotesService

    init() throws {
        db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        service = NotesService(db: db, now: { 1 })
    }

    @Test func keepsListOrderingAndLimitsOnlyActiveNotes() throws {
        let parent = try service.createFolder("Zebra")
        let child = try service.createFolder("apple", parentId: parent)
        for id in ["older", "newer", "deleted-first", "deleted-last"] {
            _ = try service.create(.init(id: id, title: id))
        }
        try service.setFolder("newer", child)
        try db.run("UPDATE notes SET updated_at = 7 WHERE id = 'newer'")
        try db.run("UPDATE notes SET deleted_at = 2 WHERE id = 'deleted-first'")
        try db.run("UPDATE notes SET deleted_at = 3 WHERE id = 'deleted-last'")

        let snapshot = try service.browseSnapshot()
        #expect(snapshot.notes.map(\.id) == ["newer", "older"])
        #expect(snapshot.notes.first?.folderId == child)
        #expect(snapshot.folders.map(\.id) == [child, parent])
        #expect(snapshot.folders.first?.parentId == parent)
        #expect(snapshot.trash.map(\.id) == ["deleted-last", "deleted-first"])

        let limited = try service.browseSnapshot(limit: 1)
        #expect(limited.notes.map(\.id) == ["newer"])
        #expect(limited.folders == snapshot.folders)
        #expect(limited.trash == snapshot.trash)
        for limit in [0, -1] {
            let noActiveNotes = try service.browseSnapshot(limit: limit)
            #expect(noActiveNotes.notes.isEmpty)
            #expect(noActiveNotes.folders == snapshot.folders)
            #expect(noActiveNotes.trash == snapshot.trash)
        }
    }

    @Test func missingFoldersFailsTheWholeReadAndReleasesTheSavepoint() throws {
        _ = try service.create(.init(id: "active", title: "Active note"))
        let folder = try service.createFolder("Library")
        try db.exec("ALTER TABLE note_folders RENAME TO hidden_folders")

        #expect(try service.all().map(\.id) == ["active"])
        #expect(throws: SQLiteError.self) {
            try service.browseSnapshot()
        }

        try db.exec("BEGIN IMMEDIATE")
        try db.exec("ALTER TABLE hidden_folders RENAME TO note_folders")
        try db.exec("COMMIT")
        let retried = try service.browseSnapshot()
        #expect(retried.notes.map(\.id) == ["active"])
        #expect(retried.folders.map(\.id) == [folder])
    }

    @Test func successfulReadLeavesTheOuterTransactionOpen() throws {
        try db.exec("BEGIN IMMEDIATE")
        _ = try service.create(.init(id: "pending", title: "Uncommitted note"))
        #expect(try service.browseSnapshot().notes.map(\.id) == ["pending"])

        try db.exec("ROLLBACK")
        #expect(try service.browseSnapshot().notes.isEmpty)
    }

    @Test func failedReadPreservesOuterTransactionWrites() throws {
        try db.exec("BEGIN IMMEDIATE")
        _ = try service.create(.init(id: "pending", title: "Uncommitted note"))
        try db.exec("ALTER TABLE note_folders RENAME TO hidden_folders")
        #expect(throws: SQLiteError.self) {
            try service.browseSnapshot()
        }
        #expect(try service.all().map(\.id) == ["pending"])

        try db.exec("ALTER TABLE hidden_folders RENAME TO note_folders")
        try db.exec("COMMIT")
        #expect(try service.browseSnapshot().notes.map(\.id) == ["pending"])
    }
}

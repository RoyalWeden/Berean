import Testing
import BereanNotes
import BereanSQLite
import BereanStore
import BereanWorkspace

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

    @Test func folderRecoveryUsesCurrentFolderMembershipAndPreservesBuiltInScopes() throws {
        let beforeCreate = try service.browseSnapshot()
        let folder = try service.createFolder("Just created")
        let afterCreate = try service.browseSnapshot()
        #expect(beforeCreate.requiresFolderRecovery(at: folder))
        #expect(!afterCreate.requiresFolderRecovery(at: folder))

        // Simulate another writer removing the folder without calling the service.
        try db.run("DELETE FROM note_folders WHERE id = ?", [.text(folder)])
        let afterDelete = try service.browseSnapshot()
        #expect(!afterCreate.requiresFolderRecovery(at: folder))
        #expect(afterDelete.requiresFolderRecovery(at: folder))
        for scope in [nil, "all", "trash", "sys:daily", "sys:verse", "sys:legacy"] as [String?] {
            #expect(!afterDelete.requiresFolderRecovery(at: scope))
        }
    }

    @Test(arguments: [true, false])
    func folderDeleteAbortRollsBackWritesAndPublishesNoChange(keepingNotes: Bool) throws {
        let log = EventLog()
        let writer = NotesService(db: db, now: { 7 }, onChange: {
            log.items.append(DataChange(entity: $0, id: $1, op: $2))
        })
        let parent = try service.createFolder("Parent")
        let child = try service.createFolder("Child", parentId: parent)
        for (noteID, folder) in [("parent-note", parent), ("child-note", child)] {
            _ = try service.create(.init(id: noteID, title: noteID))
            try service.setFolder(noteID, folder)
        }

        // Abort after keep-notes moved both children and notes, or after deep
        // delete processed the ancestor and trashed the child's notes.
        let blockedName = keepingNotes ? "Parent" : "Child"
        try db.exec("""
            CREATE TRIGGER reject_folder_delete BEFORE DELETE ON note_folders
            WHEN OLD.name = '\(blockedName)'
            BEGIN SELECT RAISE(ABORT, 'folder delete blocked'); END;
            """)
        #expect(throws: SQLiteError.self) {
            if keepingNotes {
                try writer.deleteFolder(parent)
            } else {
                try writer.deleteFolderDeep(parent)
            }
        }
        #expect(log.items.isEmpty)
        let rolledBack = try service.browseSnapshot()
        #expect(!rolledBack.requiresFolderRecovery(at: parent))
        #expect(!rolledBack.requiresFolderRecovery(at: child))
        #expect(rolledBack.folders.first(where: { $0.id == child })?.parentId == parent)
        #expect(rolledBack.notes.first(where: { $0.id == "parent-note" })?.folderId == parent)
        #expect(rolledBack.notes.first(where: { $0.id == "child-note" })?.folderId == child)
        #expect(rolledBack.trash.isEmpty)

        try db.exec("DROP TRIGGER reject_folder_delete")
        if keepingNotes {
            try writer.deleteFolder(parent)
        } else {
            try writer.deleteFolderDeep(parent)
        }
        let committed = try service.browseSnapshot()
        #expect(committed.requiresFolderRecovery(at: parent))
        #expect(committed.requiresFolderRecovery(at: child) == !keepingNotes)
        if keepingNotes {
            #expect(committed.folders.first(where: { $0.id == child })?.parentId == nil)
            #expect(committed.notes.contains { $0.id == "parent-note" && $0.folderId == nil })
            #expect(committed.notes.contains { $0.id == "child-note" && $0.folderId == child })
            #expect(committed.trash.isEmpty)
        } else {
            #expect(committed.notes.isEmpty)
            #expect(Set(committed.trash.map(\.id)) == Set(["parent-note", "child-note"]))
        }
        #expect(log.items.map(\.entity) == (keepingNotes ? ["note_folder"] : ["note_folder", "note"]))
    }
}

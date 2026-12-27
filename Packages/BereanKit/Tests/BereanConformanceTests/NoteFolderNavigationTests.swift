import Testing
import BereanSQLite
import BereanStore
import BereanNotes

struct NoteFolderNavigationTests {
    private func fixture() throws -> (SQLiteConnection, NotesService) {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        return (db, NotesService(db: db))
    }

    @Test func collapseIsLocalToBrowsing() throws {
        let (_, notes) = try fixture()
        let a = try notes.createFolder("A")
        let b = try notes.createFolder("B", parentId: a)
        let c = try notes.createFolder("C", parentId: b)
        let d = try notes.createFolder("D")
        let folders = try notes.folders()
        #expect(NoteFolder.rows(folders, expanded: []).map { $0.0.id } == [a, d])
        #expect(NoteFolder.rows(folders, expanded: [a]).map { $0.0.id } == [a, b, d])
        #expect(NoteFolder.rows(folders).map { $0.0.id } == [a, b, c, d])
        #expect(NoteFolder.rows(folders).map { $0.1 } == [0, 1, 2, 0])
        #expect(NoteFolder.rows(folders, excluding: b).map { $0.0.id } == [a, d])
        #expect(NoteFolder.rows(folders, under: a, expanded: [b]).map { $0.1 } == [0, 1])
    }

    @Test func malformedHierarchyRefusesWrites() throws {
        let (db, notes) = try fixture()
        let a = try notes.createFolder("A")
        let b = try notes.createFolder("B", parentId: a)
        let c = try notes.createFolder("C")
        let n = try notes.create(.init(title: "Safe", content: "text", folderId: b)).note.id
        try db.run("UPDATE note_folders SET parent_id = ? WHERE id = ?", [.text(b), .text(a)])
        let before = try notes.folders()
        #expect(NoteFolder.rows(before, under: a).map { $0.0.id } == [b])
        #expect(try !notes.setFolderParent(c, a))
        #expect(try !notes.setFolderParent(c, "gone"))
        #expect(try !notes.setFolderParent("gone", nil))
        #expect(throws: (any Error).self) { try notes.deleteFolderDeep(a) }
        #expect(try notes.folders() == before)
        #expect(try notes.one(n)?.folderId == b)
        #expect(try notes.trash().isEmpty)
    }

    @Test func failedMoveRollsBackAndCanRetry() throws {
        let (db, notes) = try fixture()
        let a = try notes.createFolder("A")
        let first = try notes.create(.init(title: "First", content: "one")).note.id
        let second = try notes.create(.init(title: "Second", content: "two")).note.id
        try db.exec("CREATE TRIGGER fail_second BEFORE UPDATE OF folder_id ON notes WHEN OLD.title='Second' BEGIN SELECT RAISE(ABORT,'test'); END;")
        #expect(throws: SQLiteError.self) { try notes.moveNotes([first, second], to: a) }
        #expect(try notes.one(first)?.folderId == nil)
        try db.exec("DROP TRIGGER fail_second")
        #expect(throws: (any Error).self) { try notes.moveNotes([first], to: "missing") }
        try notes.moveNotes([first, second, first], to: a)
        #expect(try notes.one(first)?.folderId == a)
        #expect(try notes.one(second)?.folderId == a)
        try notes.delete(second)
        #expect(throws: (any Error).self) { try notes.moveNotes([first, second], to: nil) }
        #expect(try notes.one(first)?.folderId == a)
        try notes.moveNotes([first], to: nil)
        #expect(try notes.one(first)?.folderId == nil)
    }
}

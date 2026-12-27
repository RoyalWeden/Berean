import Testing
import BereanCore
import BereanSQLite
import BereanStore
import BereanWorkspace

struct WorkspaceManagementTests {
    @Test func listingRetainsSnapshotContentForInactiveManagement() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let service = WorkspacesService(db: db, uuid: { "saved" })
        let source = Session(id: "inactive", name: "Inactive", icon: "Star", tabs: [
            .notes: [Tab(id: "note", spaceId: .notes, type: "note", title: "My note")]
        ], activeTabId: [.notes: "note"])
        let snapshot = WorkspaceSnapshot.stateJSON(for: source, displayOrder: ["note"], preferredSpace: .notes)
        _ = try service.save(name: "Inactive", layoutJSON: "legacy layout", stateJSON: snapshot)
        let listed = try #require(try service.list().first)
        #expect(listed.stateJSON == snapshot)
        #expect(listed.layoutJSON == "legacy layout")
        let parsed = WorkspaceSnapshot.parse(listed.stateJSON)
        #expect(parsed.icon == "Star")
        #expect(parsed.preferredSpace == .notes)
        #expect(parsed.tabs(in: .notes).first?["id"]?.stringValue?.string == "note")
    }

    @Test func iconTargetsOnlyCapturedSnapshotAndPreservesUnknownFields() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let first = WorkspacesService(db: db, uuid: { "first" })
        let second = WorkspacesService(db: db, uuid: { "second" })
        let raw = #"{"v":2,"icon":"Star","tabs":{"notes":[]},"future":{"nested":[1,"keep"]},"nativePreferredSpace":"notes"}"#
        _ = try first.save(name: "Same name", layoutJSON: "first layout", stateJSON: raw)
        _ = try second.save(name: "Same name", layoutJSON: "second layout", stateJSON: raw)
        let untouched = try second.load("second")
        try first.setIcon("first", to: "Leaf")
        let edited = try #require(try first.load("first"))
        var expected = try #require(try JSON.parse(raw).objectValue)
        expected["icon"] = .string("Leaf")
        #expect(try JSON.parse(edited.stateJSON!) == .object(expected))
        #expect(edited.name == "Same name")
        #expect(edited.layoutJSON == "first layout")
        #expect(try second.load("second") == untouched)
        try first.setIcon("first", to: nil)
        expected["icon"] = nil
        #expect(try JSON.parse(first.load("first")!.stateJSON!) == .object(expected))
        try first.setIcon("missing", to: "Moon")
        #expect(try first.list().count == 2)
        #expect(try second.load("second") == untouched)
    }

    @Test func malformedSnapshotIsNotReplacedByIconChange() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let service = WorkspacesService(db: db, uuid: { "bad" })
        _ = try service.save(name: "Bad", layoutJSON: "keep", stateJSON: "not JSON")
        #expect(throws: (any Error).self) { try service.setIcon("bad", to: "Star") }
        #expect(try service.load("bad")?.stateJSON == "not JSON")
    }
}

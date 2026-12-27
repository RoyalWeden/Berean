import Testing
import BereanSQLite
import BereanStore
import BereanNotes

@Suite("Idiom meaning search") struct IdiomSearchTests {
    private func setup() throws -> (SQLiteConnection, NotesService) {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        return (db, NotesService(db: db, now: { 10 }))
    }

    @Test func meaningTermAliasesAndBodyShareExistingWordModesWithoutSourceChanges() throws {
        let (db, notes) = try setup()
        let note = try notes.create(.init(id: "meaning", type: "idiom", title: "Open hand", content: "A willing gift.",
                                         idiomTerm: "generosity", idiomMeaning: "**Kindness** with *care* and ==patience==.",
                                         idiomAliases: ["liberal spirit", "giving freely"])).note
        _ = try notes.create(.init(id: "ordinary", title: "Care", content: "Different body"))
        let original = try notes.all()
        #expect(try notes.search("kindness").isEmpty)
        #expect(try notes.matchingNoteIDs("kindness").isEmpty)
        let schema = try db.query("SELECT name,sql FROM sqlite_master ORDER BY name").map(\.values)
        for query in ["kind", "generos", "liberal", "freely", "hand patience", "gift kindness"] {
            #expect(try notes.matchingNoteIDs(query, includeIdiomFields: true).contains(note.id), Comment(rawValue: query))
            #expect(try notes.search(query, includeIdiomFields: true).contains { $0.id == note.id }, Comment(rawValue: query))
        }
        #expect(try notes.matchingNoteIDs("with care", mode: .phrase, includeIdiomFields: true) == [note.id])
        #expect(try notes.matchingNoteIDs("gift kindness", mode: .phrase, includeIdiomFields: true).isEmpty)
        #expect(try notes.matchingNoteIDs("missing care", mode: .all, includeIdiomFields: true).isEmpty)
        #expect(try notes.matchingNoteIDs("missing patience", mode: .any, includeIdiomFields: true) == [note.id])
        #expect(try notes.search("care", includeIdiomFields: true).map(\.id) == ["meaning", "ordinary"])
        #expect(try notes.search("care", limit: 1, includeIdiomFields: true).map(\.id) == ["meaning"])
        #expect(try notes.search("care", limit: 0, includeIdiomFields: true).isEmpty)
        #expect(try notes.matchingNoteIDs(" !? ", includeIdiomFields: true).isEmpty)
        #expect(try notes.all() == original)
        #expect(try db.query("SELECT name,sql FROM sqlite_master ORDER BY name").map(\.values) == schema)
        // The shared legacy index and its triggers are untouched.
        #expect(try db.query("SELECT rowid FROM notes_fts WHERE notes_fts MATCH 'kindness'").isEmpty)
    }

    @Test func externalEditsTrashRestoreAndTypeChangesInvalidateSupplement() throws {
        let (db, notes) = try setup()
        _ = try notes.create(.init(id: "entry", type: "idiom", title: "A term", idiomMeaning: "mercy", idiomAliases: ["favour"]))
        #expect(try notes.matchingNoteIDs("mercy", includeIdiomFields: true) == ["entry"])
        // Simulates a sync/import update bypassing this service and its onChange callback.
        try db.run("UPDATE notes SET idiom_meaning='justice', idiom_aliases='[\"equity\"]' WHERE id='entry'")
        #expect(try notes.matchingNoteIDs("mercy", includeIdiomFields: true).isEmpty)
        #expect(try notes.search("favour", includeIdiomFields: true).isEmpty)
        #expect(try notes.matchingNoteIDs("justice equity", includeIdiomFields: true) == ["entry"])
        try notes.delete("entry")
        #expect(try notes.matchingNoteIDs("justice", includeIdiomFields: true).isEmpty)
        _ = try notes.restore("entry")
        #expect(try notes.search("justice", includeIdiomFields: true).map(\.id) == ["entry"])
        try db.run("UPDATE notes SET type='general' WHERE id='entry'")
        #expect(try notes.matchingNoteIDs("justice", includeIdiomFields: true).isEmpty)
        try db.run("UPDATE notes SET type='idiom', idiom_meaning=NULL, idiom_aliases=NULL WHERE id='entry'")
        #expect(try notes.matchingNoteIDs("equity", includeIdiomFields: true).isEmpty)
    }

    @Test func supplementIsNotCappedByNotesBrowserOrQuickResultLimit() throws {
        let (_, notes) = try setup()
        for i in 0..<205 {
            _ = try notes.create(.init(id: "entry-\(i)", type: "idiom", title: "Term \(i)", idiomMeaning: "quiet kindness"))
        }
        #expect(try notes.matchingNoteIDs("kind", includeIdiomFields: true).count == 205)
        #expect(try notes.search("kind", limit: 20, includeIdiomFields: true).count == 20)
        #expect(try Set(notes.search("kind", limit: 250, includeIdiomFields: true).map(\.id)).count == 205)
    }
}

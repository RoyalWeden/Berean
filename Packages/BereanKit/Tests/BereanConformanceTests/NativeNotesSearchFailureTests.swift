import Testing
import BereanSQLite
import BereanStore
import BereanNotes

@Suite("Native Notes search failure reporting") struct NativeNotesSearchFailureTests {
    @Test(arguments: [NotesWordMode.all, .any, .phrase])
    func nativeLookupRefusesPartialResultsAndCanRetryAfterIndexRepair(mode: NotesWordMode) throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let notes = NotesService(db: db, now: { 10 })
        _ = try notes.create(.init(id: "ordinary", title: "Mercy", content: "Mercy gives hope"))
        _ = try notes.create(.init(id: "idiom", type: "idiom", title: "Expression", idiomMeaning: "Mercy gives hope"))
        let originals = try notes.all()
        #expect(try Set(notes.searchNative("mercy", mode: mode).map(\.id)) == ["ordinary", "idiom"])
        let schema = try #require(try db.query("SELECT sql FROM sqlite_master WHERE name='notes_fts'").first?["sql"]?.string)
        // In-memory fault only: the supplementary idiom table would still return a partial hit.
        try db.exec("DROP TABLE notes_fts")
        #expect(throws: (any Error).self) { try notes.searchNative("mercy", mode: mode) }
        #expect(try notes.search("mercy", mode: mode).isEmpty) // Original best-effort contract.
        #expect(try notes.all() == originals)
        try db.exec(schema)
        try db.exec("INSERT INTO notes_fts(notes_fts) VALUES('rebuild')")
        #expect(try Set(notes.searchNative("mercy", mode: mode).map(\.id)) == ["ordinary", "idiom"])
        #expect(try notes.all() == originals)
    }

    @Test func nativeLookupKeepsUnicodeGrammarLimitsAndEmptyQuerySemantics() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let notes = NotesService(db: db, now: { 10 })
        _ = try notes.create(.init(id: "entry", type: "idiom", title: "Expression", idiomMeaning: "λόγος"))
        #expect(try notes.searchNative("λόγος").map(\.id) == ["entry"])
        #expect(try notes.search("λόγος").isEmpty)
        #expect(try notes.searchNative("\"*?!").isEmpty)
        #expect(try notes.searchNative("λόγος", limit: 0).isEmpty)
    }
}

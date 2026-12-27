import Foundation
import Testing
import BereanSQLite
import BereanStore
import BereanNotes

@Suite("Idiom phrase and external edit search") struct IdiomPhraseSearchTests {
    private func setup() throws -> (SQLiteConnection, NotesService) {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        return (db, NotesService(db: db, now: { 10 }))
    }

    @Test func phrasesStayInsideEachAlternateFormWhileWordModesStillCombineFields() throws {
        let (db, notes) = try setup()
        let combined = try notes.create(.init(id: "combined", type: "idiom", title: "Expression", content: "willing gift",
                                             idiomMeaning: "quiet mercy", idiomAliases: ["open hand", "generous heart"])).note
        _ = try notes.create(.init(id: "split", type: "idiom", title: "Separate forms", idiomAliases: ["open", "hand"]))
        let originals = try notes.all()
        let schema = try db.query("SELECT name,sql FROM sqlite_master ORDER BY name").map(\.values)
        func ids(_ query: String, _ mode: NotesWordMode) throws -> Set<String> {
            let ids = try notes.matchingNoteIDs(query, mode: mode, includeIdiomFields: true, useUnicodeWords: true)
            #expect(try Set(notes.search(query, mode: mode, includeIdiomFields: true, useUnicodeWords: true).map(\.id)) == ids)
            return ids
        }
        #expect(try ids("open hand", .phrase) == [combined.id])
        #expect(try ids("hand generous", .phrase).isEmpty)
        #expect(try ids("quiet mercy", .phrase) == [combined.id])
        #expect(try ids("mercy willing", .phrase).isEmpty)
        #expect(try ids("open hand", .all) == ["combined", "split"])
        #expect(try ids("hand generous", .all) == [combined.id])
        #expect(try ids("gift generous mercy", .all) == [combined.id])
        #expect(try ids("missing hand", .any) == ["combined", "split"])
        #expect(try notes.search("open hand", mode: .phrase).isEmpty)
        #expect(try notes.all() == originals)
        #expect(try db.query("SELECT name,sql FROM sqlite_master ORDER BY name").map(\.values) == schema)
    }

    @Test func externalAliasChangesAndRollbackRebuildTheCorrectPhraseBoundaries() throws {
        let (db, notes) = try setup()
        // One multiline form and two separate forms have identical newline-joined text.
        // Their phrase ownership must still differ, including after transaction rollback.
        _ = try notes.create(.init(id: "entry", type: "idiom", title: "Expression", idiomAliases: ["open\nhand"]))
        func hits() throws -> Set<String> {
            try notes.matchingNoteIDs("open hand", mode: .phrase, includeIdiomFields: true)
        }
        #expect(try hits() == ["entry"])
        try db.exec("BEGIN")
        try db.run("UPDATE notes SET idiom_aliases='[\"open\",\"hand\"]' WHERE id='entry'")
        #expect(try hits().isEmpty)
        try db.exec("ROLLBACK")
        #expect(try hits() == ["entry"])
        try db.run("UPDATE notes SET idiom_aliases='[\"open\",\"hand\"]' WHERE id='entry'")
        #expect(try hits().isEmpty)
        #expect(try notes.matchingNoteIDs("open hand", includeIdiomFields: true) == ["entry"])
    }

    @Test func canonicallyEquivalentExternalTextStillRefreshesItsSQLiteTokens() throws {
        let (db, notes) = try setup()
        let composed = "\u{03ac}"
        let decomposed = "\u{03b1}\u{0301}"
        #expect(composed == decomposed)
        #expect(!composed.utf8.elementsEqual(decomposed.utf8))
        _ = try notes.create(.init(id: "entry", type: "idiom", title: "Expression", idiomMeaning: composed))
        func ids(_ query: String) throws -> Set<String> {
            try notes.matchingNoteIDs(query, mode: .phrase, includeIdiomFields: true, useUnicodeWords: true)
        }
        #expect(try ids(composed) == ["entry"])
        try db.run("UPDATE notes SET idiom_meaning=? WHERE id='entry'", [.text(decomposed)])
        #expect(try ids(decomposed) == ["entry"])
        #expect(try ids(composed).isEmpty)
        try db.run("UPDATE notes SET idiom_meaning=? WHERE id='entry'", [.text(composed)])
        #expect(try ids(composed) == ["entry"])
        #expect(try ids(decomposed).isEmpty)
    }
}

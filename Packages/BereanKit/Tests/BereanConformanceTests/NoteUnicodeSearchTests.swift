import Testing
import BereanSQLite
import BereanStore
import BereanNotes

@Suite("Native Unicode Notes search") struct NoteUnicodeSearchTests {
    @Test func ordinaryAndIdiomFieldsUseSameUnicodeModesWithoutMutations() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let notes = NotesService(db: db, now: { 10 })
        _ = try notes.create(.init(id: "greek", title: "λόγος", content: "ἀγάπη θεοῦ peace"))
        _ = try notes.create(.init(id: "hebrew", title: "שָׁלוֹם", content: "חֶסֶד אֱמֶת peace"))
        _ = try notes.create(.init(id: "idiom", type: "idiom", title: "Giving", idiomTerm: "καρδία",
                                  idiomMeaning: "ἀγάπη θεοῦ", idiomAliases: ["שָׁלוֹם"]))
        let original = try notes.all()
        let schema = try db.query("SELECT name,sql FROM sqlite_master ORDER BY name").map(\.values)
        func ids(_ query: String, _ mode: NotesWordMode = .all) throws -> Set<String> {
            let ids = try notes.matchingNoteIDs(query, mode: mode, includeIdiomFields: true, useUnicodeWords: true)
            #expect(try Set(notes.search(query, mode: mode, includeIdiomFields: true, useUnicodeWords: true).map(\.id)) == ids)
            return ids
        }
        #expect(try notes.search("λόγος").isEmpty) // Legacy grammar intentionally unchanged.
        #expect(try ids("λόγ") == ["greek"])
        #expect(try ids("ΛΌΓΟΣ") == ["greek"])
        #expect(try ids("ἀγάπη θεοῦ", .phrase) == ["greek", "idiom"])
        #expect(try ids("θεοῦ ἀγάπη", .phrase).isEmpty)
        #expect(try ids("ἀγάπη peace") == ["greek"])
        #expect(try ids("missing שָׁלוֹם", .any) == ["hebrew", "idiom"])
        #expect(try ids("שָׁלוֹם") == ["hebrew", "idiom"])
        #expect(try ids("חֶסֶד אֱמֶת", .phrase) == ["hebrew"])
        #expect(try ids("καρδ") == ["idiom"])
        #expect(try ids("\"λόγος\" OR title:missing * NOT").isEmpty)
        #expect(try ids("\"*{}():!  ְ ́").isEmpty)
        #expect(try notes.all() == original)
        #expect(try db.query("SELECT name,sql FROM sqlite_master ORDER BY name").map(\.values) == schema)
    }

    @Test func wordsKeepAttachedMarksAndIgnoreStandaloneMarksOrSyntax() {
        #expect(NotesService.unicodeWords("  λόγος,שָׁלוֹם 中文 １２３ can't ") == ["λόγος", "שָׁלוֹם", "中文", "１２３", "can't"])
        #expect(NotesService.unicodeWords("́ ְ \" * ()").isEmpty)
        #expect(NotesService.ftsQuery("λόγος שלום", phrase: false, useUnicodeWords: true) == "\"λόγος\"* AND \"שלום\"*")
        #expect(NotesService.ftsQuery("λόγος שלום", phrase: true, useUnicodeWords: true) == "\"λόγος שלום\"")
        #expect(NotesService.cleanWords("λόγος שלום") == [])
    }
}

import Foundation
import Testing
import BereanNotes
import BereanSQLite
import BereanStore
import BereanWorkspace

@Suite("Idiom draft ownership") struct NoteIdiomDraftTests {
    private func setup() throws -> (SQLiteConnection, NotesService, EventLog, Note) {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let events = EventLog()
        let notes = NotesService(db: db, now: { 42 }, onChange: {
            events.items.append(DataChange(entity: $0, id: $1, op: $2))
        })
        let note = try notes.create(.init(id: "idiom", type: "idiom", title: "Open hand", content: "Body",
                                          idiomTerm: "open hand", idiomMeaning: "**Generosity**",
                                          idiomAliases: ["giving hand"], idiomAutoVariants: true)).note
        events.items.removeAll()
        return (db, notes, events, note)
    }

    @Test func guardedMetadataAndBodySaveTogetherAndRecoveryAcknowledgesEveryField() throws {
        let (_, notes, events, note) = try setup()
        let fields = NoteIdiomFields(term: "giving heart", meaning: "# Mercy\n\nשָׁלוֹם and *λόγος*",
                                     aliases: ["liberal heart", "willing giver"], automaticVariants: false)
        let record = NoteDraftRecord(baseline: .init(note: note), title: "Giving heart", content: "New body",
                                     idiomFields: fields, updatedAt: 43)
        #expect(record.recoveryCopyText == "Giving heart\n\nMatching term: giving heart\n\nMeaning\n# Mercy\n\nשָׁלוֹם and *λόγος*\n\nAlso matches: liberal heart, willing giver\n\nExact forms only\n\nNew body")
        #expect(!record.isReverted)
        #expect(!record.matchesSaved(note))
        #expect(try notes.update(note.id, record.update, ifUnchangedDraft: record.baseline))
        let saved = try #require(try notes.one(note.id))
        #expect(record.matchesSaved(saved))
        #expect(saved.content == "New body")
        #expect(NoteIdiomFields(note: saved) == fields)
        #expect(events.items.count == 1)
        let clean = NoteDraftRecord(baseline: .init(note: saved), title: saved.title, content: saved.content,
                                    idiomFields: .init(note: saved), updatedAt: 44)
        #expect(clean.isReverted)
    }

    @Test(arguments: ["meaning", "term", "aliases", "auto", "type"])
    func sameTimestampCompetingMetadataNeverGetsOverwritten(field: String) throws {
        let (db, notes, events, note) = try setup()
        switch field {
        case "meaning": try db.run("UPDATE notes SET idiom_meaning='Changed elsewhere' WHERE id='idiom'")
        case "term": try db.run("UPDATE notes SET idiom_term='changed' WHERE id='idiom'")
        case "aliases": try db.run("UPDATE notes SET idiom_aliases='[\"changed\"]' WHERE id='idiom'")
        case "auto": try db.run("UPDATE notes SET idiom_auto_variants=0 WHERE id='idiom'")
        default: try db.run("UPDATE notes SET type='general' WHERE id='idiom'")
        }
        let competing = try #require(try notes.one(note.id))
        #expect(competing.updatedAt == note.updatedAt)
        var fields = NoteIdiomFields(note: note); fields.meaning = "My unsaved meaning"
        let record = NoteDraftRecord(baseline: .init(note: note), title: note.title, content: "My body",
                                     idiomFields: fields, updatedAt: 43)
        #expect(try !notes.update(note.id, record.update, ifUnchangedDraft: record.baseline))
        #expect(try !notes.update(note.id, record.update, ifUnchangedDraft: record.baseline))
        #expect(try notes.one(note.id) == competing)
        #expect(events.items.isEmpty)
    }

    @Test func importedAliasWhitespaceDoesNotConflictAndFailureCanRetry() throws {
        let (db, notes, events, note) = try setup()
        try db.run("UPDATE notes SET idiom_aliases='[  \"giving hand\"  ]' WHERE id='idiom'")
        var fields = NoteIdiomFields(note: note); fields.meaning = "Revised meaning"
        let record = NoteDraftRecord(baseline: .init(note: note), title: note.title, content: note.content,
                                     idiomFields: fields, updatedAt: 43)
        try db.exec("CREATE TRIGGER fail_idiom BEFORE UPDATE ON notes BEGIN SELECT RAISE(ABORT,'QA failed save'); END")
        #expect(throws: (any Error).self) { try notes.update(note.id, record.update, ifUnchangedDraft: record.baseline) }
        #expect(try notes.one(note.id)?.idiomMeaning == note.idiomMeaning)
        #expect(events.items.isEmpty)
        try db.exec("DROP TRIGGER fail_idiom")
        #expect(try notes.update(note.id, record.update, ifUnchangedDraft: record.baseline))
        #expect(try notes.one(note.id).map(record.matchesSaved) == true)
        #expect(events.items.count == 1)
    }

    @Test func embeddedNullAndCanonicalUnicodeMetadataAreNotSilentlyTruncatedOrRebased() throws {
        let (db, notes, events, note) = try setup()
        for fields in [
            NoteIdiomFields(term: "bad\0term", meaning: "ok", aliases: [], automaticVariants: false),
            NoteIdiomFields(term: "ok", meaning: "bad\0meaning", aliases: [], automaticVariants: false),
            NoteIdiomFields(term: "ok", meaning: "ok", aliases: ["bad\0alias"], automaticVariants: false)
        ] {
            let record = NoteDraftRecord(baseline: .init(note: note), title: note.title, content: note.content,
                                         idiomFields: fields, updatedAt: 43)
            #expect(try !notes.update(note.id, record.update, ifUnchangedDraft: record.baseline))
            #expect(try notes.one(note.id) == note)
        }
        try db.run("UPDATE notes SET idiom_meaning=? WHERE id='idiom'", [.text("caf\u{e9}")])
        let baseline = NoteDraftBaseline(note: try #require(try notes.one(note.id)))
        try db.run("UPDATE notes SET idiom_meaning=? WHERE id='idiom'", [.text("cafe\u{301}")])
        #expect(try !notes.update(note.id, .init(content: "New body"), ifUnchangedDraft: baseline))
        #expect(try notes.one(note.id)?.content == note.content)
        #expect(events.items.isEmpty)
    }

    @Test func emptyMeaningAliasesAndVariantsCanClearButBlankTermCannotSave() throws {
        let (_, notes, events, note) = try setup()
        let fields = NoteIdiomFields(term: note.idiomTerm, meaning: "", aliases: [], automaticVariants: false)
        let invalid = NoteDraftRecord(baseline: .init(note: note), title: "  ", content: note.content,
                                      idiomFields: fields, updatedAt: 43)
        #expect(try !notes.update(note.id, invalid.update, ifUnchangedDraft: invalid.baseline))
        #expect(events.items.isEmpty)
        let cleared = NoteDraftRecord(baseline: .init(note: note), title: note.title, content: note.content,
                                      idiomFields: fields, updatedAt: 43)
        #expect(try notes.update(note.id, cleared.update, ifUnchangedDraft: cleared.baseline))
        let saved = try #require(try notes.one(note.id))
        #expect(saved.idiomMeaning == nil && saved.idiomAliases == nil && !saved.idiomAutoVariants)
        #expect(cleared.matchesSaved(saved))
        #expect(events.items.count == 1)
    }

    @Test func v2MetadataSurvivesRestartAndOldV1RemainsReadable() throws {
        let (_, _, _, note) = try setup()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("berean-idiom-recovery-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try NoteDraftRecoveryStore(directory: directory)
        var fields = NoteIdiomFields(note: note); fields.meaning = "# Mercy\n\n**Kindness**"
        let record = NoteDraftRecord(baseline: .init(note: note), title: note.title, content: note.content,
                                     idiomFields: fields, updatedAt: 43)
        #expect(record.formatVersion == 2)
        try store.write(record)
        let old = NoteDraftRecord(baseline: .init(noteID: "ordinary", updatedAt: 1, title: "Old", content: "Body"),
                                  title: "Draft", content: "Body", updatedAt: 2)
        #expect(old.formatVersion == 1)
        #expect(old.recoveryCopyText == "Draft\n\nBody")
        // Actual old-format JSON omits the new keys entirely.
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        json.removeValue(forKey: "idiomFields")
        var baseline = try #require(json["baseline"] as? [String: Any]); baseline.removeValue(forKey: "idiomFields"); json["baseline"] = baseline
        let path = directory.appendingPathComponent(old.id.uuidString.lowercased() + ".json")
        try JSONSerialization.data(withJSONObject: json).write(to: path)
        let reopened = try NoteDraftRecoveryStore(directory: directory)
        let scan = try reopened.scan()
        #expect(scan.issues.isEmpty)
        #expect(scan.records == [record, old])
        #expect(scan.records.first?.idiomFields?.meaning == fields.meaning)
        #expect(scan.records.first?.baseline.idiomFields == NoteIdiomFields(note: note))
    }
}

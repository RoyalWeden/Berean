import Testing
import BereanNotes
import BereanSQLite
import BereanStore

@Suite("Reader-facing saved note document parts")
struct NotePresentationDocumentTests {
    let notes: NotesService
    init() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        notes = NotesService(db: db)
    }

    @Test func idiomMeaningAndBodyKeepTheirExactSourceAndReferenceRanges() throws {
        let meaning = "  **חֶסֶד** — kindness.\r\n"
        let body = "John 3:16 For God so loved the world, that he gave his only begotten Son.\n\n# Context\nKeep this."
        let note = try notes.create(.init(id: "idiom", type: "idiom", title: "Mercy", content: body, idiomMeaning: meaning)).note
        let document = NotePresentationDocument(note: note)
        #expect(document.preface == meaning)
        #expect(document.body.utf8.elementsEqual(body.utf8))
        #expect(document.sections == [meaning, body])
        let candidates = NoteScriptureBlock.candidates(in: body)
        #expect(!candidates.isEmpty)
        #expect(candidates.allSatisfy { $0.isCurrent(in: document.body) })
        #expect(try notes.one(note.id) == note)
    }

    @Test func blankOrAlreadyIncludedMeaningsDoNotDuplicateAndOtherTypesKeepBody() throws {
        let note = try notes.create(.init(id: "base", type: "idiom", content: "**Kindness**")).note
        for meaning in [nil, "", " \t\r\n", "  **Kindness**\n"] as [String?] {
            var version = note
            version.idiomMeaning = meaning
            let document = NotePresentationDocument(note: version)
            #expect(document.preface == nil)
            #expect(document.sections == [note.content])
        }
        for type in ["general", "daily", "verse", "journal", "esword", "biblegateway"] {
            var version = note
            version.type = type
            version.idiomMeaning = "Different legacy metadata"
            #expect(NotePresentationDocument(note: version).sections == [note.content])
        }
        var meaningOnly = note
        meaningOnly.content = ""
        meaningOnly.idiomMeaning = "**Kindness**"
        #expect(NotePresentationDocument(note: meaningOnly).sections == ["**Kindness**"])
    }

    @Test func sharingDraftBodyDoesNotReplaceSavedSourceOrMergeIndependentSyntax() throws {
        let note = try notes.create(.init(id: "draft", type: "idiom", content: "Saved body",
                                         idiomMeaning: "```\nLiteral meaning with an unfinished fence")).note
        let draft = "# Unsaved heading\n\nA different **draft**."
        let document = NotePresentationDocument(note: note, body: draft)
        #expect(document.body == draft)
        #expect(document.preface == note.idiomMeaning)
        #expect(document.sections.count == 2)
        #expect(try notes.one(note.id)?.content == "Saved body")
        #expect(try notes.one(note.id) == note)
    }
}

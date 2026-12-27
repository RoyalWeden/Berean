import Foundation
import Testing
import BereanReference
import BereanSQLite
import BereanStore
@testable import BereanNotes

@Suite("Rich excerpts for personal references")
struct StudyCitationExcerptTests {
    private func excerpt(_ source: String, at target: String) throws -> StudyCitationExcerpt {
        let location = try #require(NoteVerseRefs.extract(content: source, title: "").first { $0.bookId == target })
        return try #require(StudyCitationExcerpt.Document(source).excerpt(at: location.sourceRange))
    }

    @Test func stylesAtEitherEndAndWikiAliasesRemainIntact() throws {
        let text = "**" + String(repeating: "quiet 🍇 ", count: 50)
            + "remember faith** in [[John 3:16|the promise]] with ==hope== and *love*."
            + String(repeating: " family 👨‍👩‍👧‍👧", count: 80)
        let preview = try excerpt(text, at: "JHN")
        #expect(preview.text.contains("remember faith in the promise with hope and love."))
        #expect(!preview.text.contains("John 3:16|") && !preview.text.contains("�"))
        #expect(preview.text.first == "…" && preview.text.last == "…")
        #expect(preview.text.count <= 200)
        #expect(preview.parts.contains { $0.marks.contains(.bold) && $0.text.contains("faith") })
        #expect(preview.parts.contains { $0.marks.contains(.link) && $0.text == "the promise" })
        #expect(preview.parts.contains { $0.marks.contains(.italic) && $0.text == "love" })
        #expect(preview.parts.contains { $0.marks.contains(.highlight(nil)) && $0.text == "hope" })
    }

    @Test func referenceDefinitionsAndTableMarkupStayOutOfExcerpts() throws {
        let body = """
        # More context
        Read [this **promise**][p] with *John 3:16* and [mercy](https://example.com/mercy).

        | Theme | Passage |
        | --- | --- |
        | Truth | **Romans 8:28** and [hope][p] |

        [p]: https://example.com/study
        """
        let john = try excerpt(body, at: "JHN")
        #expect(john.text == "Read this promise with John 3:16 and mercy.")
        #expect(john.parts.contains { $0.text == "John 3:16" && $0.marks.contains(.passage) && $0.marks.contains(.italic) })
        let romans = try excerpt(body, at: "ROM")
        #expect(romans.text == "Romans 8:28 and hope")
        #expect(romans.parts.first?.marks.contains(.bold) == true)
    }

    @Test func neighboringReferencesShareOneExcerptWithoutLosingOrderOrSource() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let notes = NotesService(db: db)
        let text = "See **Genesis 1:1**, where *creation* begins, and [[Psalm 33:6|the heavens]] and ==the breath== of his mouth."
        _ = try notes.create(.init(id: "creation", content: text + "\nA new thought in Romans 8:28.", verseRef: "JHN.1.3"))
        let graph = try notes.crossReferences(bookId: "JHN", chapter: 1, textId: "kjva", selected: [3])
        let rows = try #require(StudyNoteConnections(graph).byVerse[3])
        let groups = StudyNoteConnections.Group.grouping(rows)
        #expect(groups.map { $0.destinations.map(\.bookId) } == [["GEN", "PSA"], ["ROM"]])
        #expect(groups.first?.source.excerpt?.text == "See Genesis 1:1, where creation begins, and the heavens and the breath of his mouth.")
        #expect(groups.last?.source.excerpt?.text == "A new thought in Romans 8:28.")
        #expect(StudyNoteConnections.Group.grouping(Array(rows.prefix(1))).first?.destinations.count == 1)
    }

    @Test func existenceMatchesTheFullScopedGraphAndSkipsTheIndexForADirectHit() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let notes = NotesService(db: db)
        _ = try notes.create(.init(id: "self", content: "Genesis 1:1.", verseRef: "GEN.1.1"))
        _ = try notes.create(.init(id: "other", content: "John 3:16.", verseRef: "GEN.1.2-3"))
        _ = try notes.create(.init(id: "ordinary", content: "Genesis 1:6."))
        _ = try notes.create(.init(id: "reverse", content: "Genesis 1:7.", verseRef: "ROM.8.28"))
        for selected: Set<Int> in [[], [1], [2], [3], [1, 2], [4], [6], [7], [8, 9]] {
            let source = StudyNotePassage(book: "GEN", chapter: 1, text: "kjva", selected: selected)
            let graph = try notes.crossReferences(bookId: "GEN", chapter: 1, textId: "kjva", selected: selected)
            let hasResults = !graph.indirect.isEmpty || !graph.byVerse.isEmpty
            #expect(try notes.hasStudyConnections(in: source) == hasResults)
        }
        // Only this disposable in-memory fixture loses its index.
        try db.exec("DROP TABLE notes_fts")
        #expect(try notes.hasStudyConnections(in: .init(book: "GEN", chapter: 1, text: "kjva", selected: [2])))
        #expect(throws: SQLiteError.self) {
            try notes.hasStudyConnections(in: .init(book: "GEN", chapter: 1, text: "kjva", selected: [1]))
        }
    }

    @Test func invalidAnchorAndHiddenSourceAreNeverRendered() {
        let hidden = "<!-- berean:thread John 3:16 -->"
        let document = StudyCitationExcerpt.Document(hidden)
        #expect(document.excerpt(at: (hidden as NSString).range(of: "John 3:16")) == nil)
        #expect(document.excerpt(at: NSRange(location: NSNotFound, length: 5)) == nil)
        #expect(document.excerpt(at: NSRange(location: 0, length: Int.max)) == nil)
    }

    @Test func scopedDirectReverseAndOrdinaryMentionsUseTheMatchingSourceLine() async throws {
        let location = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: location, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: location) }
        let path = location.appendingPathComponent("test.db").path
        let db = try SQLiteConnection(readWritePath: path, create: true)
        try Migrator.migrate(db)
        let service = NotesService(db: db, now: { 51 })
        let reader = StudyNoteReader(databasePath: path)
        _ = try service.create(.init(id: "forward", title: "Creation",
                                     content: "Compare [[John 1:1|the Word]] in **John**.", verseRef: "GEN.1.1"))
        _ = try service.create(.init(id: "reverse", title: "Beginnings",
                                     content: "The same *beginning* in Genesis 1:1.", verseRef: "ROM.8.28"))
        let many = "First line Genesis 1:2.\n" + String(repeating: "🌿 More thoughts. ", count: 450)
            + "\nLast line **Genesis 1:1** with <u>light</u>."
        _ = try service.create(.init(id: "ordinary", title: "Reading", content: many))
        let source = StudyNotePassage(book: "GEN", chapter: 1, text: "kjva", selected: [1])
        let rows = try await reader.connections(in: source)
        let links = try #require(rows.byVerse[1])
        let forward = try #require(links.first { $0.destination.bookId == "JHN" })
        #expect(forward.destination.noteID == "forward" && forward.destination.verse == 1)
        #expect(forward.excerpt?.text == "Compare the Word in John.")
        let reverse = try #require(links.first { $0.destination.bookId == "ROM" })
        #expect(reverse.destination.noteID == "reverse" && reverse.destination.verse == 28)
        #expect(reverse.excerpt?.text == "The same beginning in Genesis 1:1.")
        let mention = try #require(rows.mentions.first)
        #expect(mention.id == "ordinary" && mention.excerpt?.text == "Last line Genesis 1:1 with light.")
        let markers = try await reader.markers(book: "GEN", chapter: 1, text: "kjva", verses: [1, 2])
        let one = try #require(markers.references?.mentions[1]?.first)
        let two = try #require(markers.references?.mentions[2]?.first)
        #expect(try await reader.preview(one)?.excerpt == mention.excerpt)
        #expect(try await reader.preview(two)?.excerpt?.text == "First line Genesis 1:2.")
        let updated = NotesService(db: db, now: { 52 })
        _ = try updated.update("ordinary", .init(content: "Revision Genesis 1:1."))
        #expect(try await reader.preview(one) == nil)
        let revised = try await reader.connections(in: source)
        #expect(revised.mentions.first?.excerpt?.text == "Revision Genesis 1:1.")
        try updated.delete("ordinary")
        #expect(try await reader.connections(in: source).mentions.isEmpty)
    }
}

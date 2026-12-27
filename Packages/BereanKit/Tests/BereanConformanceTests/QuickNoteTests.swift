import Foundation
import Testing
import BereanNotes
import BereanSQLite
import BereanStore

@Suite("Quick note results") struct QuickNoteTests {
    let db: SQLiteConnection
    let service: NotesService

    init() throws {
        db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        service = NotesService(db: db, now: { 42 })
    }

    @Test func browserSearchKeepsEveryIDAndReadsCommittedRevisions() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("library.sqlite").path
        let writer = try SQLiteConnection(readWritePath: path, create: true)
        try Migrator.migrate(writer)
        let library = NotesService(db: writer, now: { 42 })
        try writer.exec("""
            WITH RECURSIVE numbers(i) AS (VALUES(1) UNION ALL SELECT i + 1 FROM numbers WHERE i < 1200)
            INSERT INTO notes(id, title, content, created_at, updated_at)
            SELECT 'n' || i, 'Study ' || i, CASE WHEN i % 2 = 0 THEN 'living water'
                ELSE 'living and flowing water' END, 10, 10 FROM numbers;
            INSERT INTO notes(id, title, content, created_at, updated_at)
            VALUES ('blank', '', 'hope', 11, 11);
            """)
        _ = try library.create(.init(id: "idiom", type: "idiom", title: "Expression",
                                     idiomTerm: "λόγος", idiomMeaning: "שָׁלוֹם"))
        let reader = StudyNoteReader(databasePath: path)
        let cases: [(String, NotesWordMode, Int)] = [
            ("living water", .phrase, 600), ("living water", .all, 1200),
            ("water living λόγος", .any, 1201), ("שָׁלוֹם", .all, 1),
            ("untitled", .all, 1), ("  ", .all, 0)
        ]
        for (term, mode, count) in cases {
            let ids = try await reader.matchingNoteIDs(term, mode: mode)
            #expect(ids.count == count, "\(term) \(mode)")
            #expect(try ids == library.matchingNoteIDs(term, mode: mode, includeIdiomFields: true,
                                                      useUnicodeWords: true))
        }
        try writer.exec("UPDATE notes SET deleted_at = 12 WHERE id = 'n1'")
        let next = try await reader.matchingNoteIDs("water")
        #expect(next.count == 1199 && !next.contains("n1"))
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await reader.matchingNoteIDs("water")
        }
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        let retried = try await reader.matchingNoteIDs("water")
        #expect(retried == next)
        try writer.exec("DROP TABLE notes_fts")
        await #expect(throws: SQLiteError.self) { try await reader.matchingNoteIDs("water") }
    }

    @Test func sameSearchOrderAndIdentityAtAllThreeDetailLevels() throws {
        _ = try service.create(.init(id: "a", title: "Light", content: "Hope, שָׁלוֹם"))
        _ = try service.create(.init(id: "c", title: "Hope", content: "Light and life"))
        _ = try service.create(.init(id: "z", title: "", content: "The light"))
        _ = try service.create(.init(id: "idiom", type: "idiom", title: "Idiom", content: "Life",
                                     idiomTerm: "καρδία", idiomMeaning: "Light of life", idiomAliases: ["שָׁלוֹם"]))
        try db.exec("UPDATE notes SET title = '' WHERE id = 'z'; UPDATE notes SET updated_at = 90 WHERE id = 'c'")
        let original = try service.all()
        for query in ["li", "light", "life light", "untitled", "שָׁלוֹם", "καρδ", "%", "absent"] {
            for count in [0, 1, 2, 6] {
                let full = try service.searchNative(query, limit: count)
                for detail in [QuickNoteDetail.title, .excerpt, .browse] {
                    let hits = try service.quickNotes(query, limit: count, detail: detail)
                    #expect(hits.map(\.id) == full.map(\.id))
                    #expect(hits.map(\.displayTitle) == full.map(\.displayTitle))
                    #expect(hits.map(\.updatedAt) == full.map(\.updatedAt))
                    #expect(hits.allSatisfy { ($0.preview == nil) == (detail == .title) })
                }
            }
        }
        let alias = try #require(service.quickNotes("שָׁלוֹם").first { $0.id == "idiom" })
        #expect(alias.preview?.candidates.contains("שָׁלוֹם") == true)
        let hit = try #require(service.quickNotes("καρδ", detail: .browse).first)
        #expect(hit.preview?.sections == ["Light of life", "Life"])
        #expect(try service.all() == original)
    }

    @Test func stickyResultsStayLiteralAndSkipRemovedNotes() throws {
        for id in ["one", "two", "removed"] {
            _ = try service.create(.init(id: id, title: id, content: "50% gain_now"))
            try service.setPinned(id, true)
        }
        _ = try service.create(.init(id: "unfiled", title: "50% gain_now"))
        try db.exec("UPDATE notes SET deleted_at = 90 WHERE id = 'removed'")
        for query in ["", "%", "_", "50% NOW", "unfiled", "removed"] {
            let hits = try service.quickNotes(query, sticky: true)
            let expected = try service.stickyNotes(matching: query)
            #expect(hits.map(\.id) == expected.map(\.id))
            #expect(hits.allSatisfy { $0.pinned && $0.id != "removed" })
        }
        #expect(try service.quickNotes("", sticky: true).count == 2)
    }

    @Test func boundedRichWindowsPreserveTheWholeDocumentForOpening() throws {
        let body = String(repeating: "Light above. 🌄\n", count: 6_000)
            + "Read **Λόγος** and [grace][g].\n\n[g]: berean://verse/JHN.1.1"
        _ = try service.create(.init(id: "long", title: "Meditation", content: body))
        let row = try #require(service.quickNotes("λόγος").first?.preview)
        #expect(row.sections.isEmpty)
        #expect(row.lead.unicodeScalars.count <= 4_096)
        #expect(row.candidates.first?.contains("**Λόγος**") == true)
        #expect(row.candidates.first?.contains("[grace][g]") == false)
        let browse = try #require(service.quickNotes("λόγος", detail: .browse).first?.preview)
        #expect(browse.sections.reduce(0) { $0 + $1.unicodeScalars.count } <= 40_000)
        #expect(try service.one("long")?.content == body)
    }

    @Test func anchoredWindowsRespectFoldingOrderAndWholeCharacters() {
        let preamble = String(repeating: "Before this.\n", count: 600)
        let body = preamble + "Earliest LIGHT.\nLater Word.\n"
        #expect(NotePreviewWindow.source(body, terms: ["word", "light"], limit: 256) == "Earliest LIGHT.\n")
        // A UTF-16 range can appear valid even when the term covers part
        // of a single emoji, a Hebrew vowel point, or a CRLF pair.
        for (line, needle) in [("שָׁל֑וֹם", "\u{05B9}"), ("תְהִלִים", "\u{05B4}"), ("👍🏼", "👍"),
                               ("👩🏽‍💻", "💻"), ("🇮🇱", "🇮"), ("A\r\nB", "\r"), ("Λόγος", "λογ"),
                               ("שָׁל֑וֹם", "שלום"), ("e\u{301}crire", "écrire")] {
            let text = preamble + line
            let result = NotePreviewWindow.source(text, terms: [needle], limit: 256)
            let matches = line.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            #expect(result.contains(line) == matches)
        }
    }

    @Test func titleOnlyRetainsDailyTitlesAndReadFailuresRemainFailures() throws {
        _ = try service.create(.init(id: "sat", type: "daily", title: "Daily — 2026-12-26", content: "Early morning"))
        let note = try #require(service.quickNotes("morning", detail: .title).first)
        #expect(note.rowTitle.hasPrefix("Sabbath"))
        #expect(note.displayTitle == "Daily — 2026-12-26")
        #expect(note.preview == nil)
        try db.exec("DROP TABLE notes_fts")
        for detail in [QuickNoteDetail.title, .excerpt, .browse] {
            #expect(throws: SQLiteError.self) { try service.quickNotes("morning", detail: detail) }
        }
    }
}

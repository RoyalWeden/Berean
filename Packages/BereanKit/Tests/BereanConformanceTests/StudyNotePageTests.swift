import Foundation
import Testing
import BereanNotes
import BereanSQLite
import BereanStore

@Suite("Study inspector note pages") struct StudyNotePageTests {
    let db: SQLiteConnection
    let notes: NotesService

    init() throws {
        db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        notes = NotesService(db: db, now: { 10 })
    }

    @Test func searchesAndOrdersTheWholeLibraryBeforePaging() throws {
        try db.exec("""
            WITH RECURSIVE numbers(i) AS (VALUES(1) UNION ALL SELECT i + 1 FROM numbers WHERE i < 1005)
            INSERT INTO notes(id, title, content, verse_ref, created_at, updated_at)
            SELECT 'n' || i, 'Shared', CASE WHEN i = 1005 THEN 'λόγος' ELSE '' END,
                   CASE WHEN i = 1005 THEN 'GEN.1.1' END, i, 1006 - i FROM numbers;
            INSERT INTO notes(id, title, content, verse_ref, created_at, updated_at, deleted_at)
            VALUES('trash', 'Shared', 'λόγος', 'GEN.1', 2000, 2000, 2001);
            """)

        let greek = try notes.studyNotePage(query: "  ΛΌΓΟΣ  ")
        #expect(greek.totalCount == 1)
        #expect(greek.rows.map(\.id) == ["n1005"])
        #expect(try notes.studyNotePage(limit: 1).rows.first?.id == "n1005")
        #expect(try notes.studyNotePage(sort: .created, limit: 1).rows.first?.id == "n1005")
        let last = try notes.studyNotePage(query: "shared", sort: .modified, limit: 3, offset: 1003)
        #expect(last.totalCount == 1005)
        #expect(last.rows.map(\.id) == ["n1004", "n1005"])
        let beyond = try notes.studyNotePage(query: "shared", offset: 1005)
        #expect(beyond.rows.isEmpty && beyond.totalCount == 1005)
        #expect(try notes.studyNotePage(query: "*!?").rows.isEmpty)
        #expect(try notes.studyNotePage(query: " \n ", limit: 0).totalCount == 1005)
        #expect(try notes.studyNotePage(limit: -1).rows.isEmpty)
    }

    @Test func returnByIdentitySurvivesSortingEditsAndTrash() throws {
        try db.exec("""
            WITH RECURSIVE numbers(i) AS (VALUES(1) UNION ALL SELECT i + 1 FROM numbers WHERE i < 101)
            INSERT INTO notes(id, title, content, verse_ref, created_at, updated_at)
            SELECT printf('n%03d',i), 'Journal', 'record', 'PSA.1.' || i, i, 102 - i FROM numbers;
            """)
        for sort in StudyNoteSort.allCases {
            for query in ["", "rec"] {
                let selected = try notes.studyNotePage(query: query, sort: sort, limit: 12, returningTo: "n044")
                #expect(selected.rows.count == 12)
                #expect(selected.rows.contains { $0.id == "n044" })
                #expect(selected.offset == (sort == .created ? 48 : 36))
                let previous = try notes.studyNotePage(query: query, sort: sort, limit: 12, offset: selected.offset - 12)
                let next = try notes.studyNotePage(query: query, sort: sort, limit: 12, offset: selected.offset + 12)
                #expect(Set((previous.rows + selected.rows + next.rows).map(\.id)).count == 36)
            }
        }
        try db.exec("UPDATE notes SET updated_at = 1000 WHERE id = 'n044'")
        #expect(try notes.studyNotePage(sort: .modified, limit: 12, returningTo: "n044").offset == 0)
        try notes.delete("n044")
        for sort in StudyNoteSort.allCases {
            let remaining = try notes.studyNotePage(query: "rec", sort: sort, limit: 12, offset: 100, returningTo: "n044")
            #expect(remaining.offset == 0 && remaining.rows.count == 12)
            #expect(!remaining.rows.contains { $0.id == "n044" })
        }
    }

    @Test func verseOrderUsesFirstAttachmentAndStablePageBoundaries() throws {
        try db.exec("""
            INSERT INTO notes(id, verse_ref, created_at, updated_at) VALUES
              ('later', 'EXO.1.1,GEN.1', 1, 1), ('chapter', 'GEN.1', 1, 1),
              ('range', 'GEN.1.2-4,GEN.1.8', 1, 1), ('ten', 'GEN.1.10', 1, 1),
              ('newer', 'GEN.1.2', 1, 2), ('bad', 'invalid', 1, 1), ('free', NULL, 1, 1);
            """)
        let first = try notes.studyNotePage(limit: 3, offset: -1)
        let rest = try notes.studyNotePage(offset: 3)
        #expect(first.rows.map(\.id) == ["chapter", "newer", "range"])
        #expect(rest.rows.map(\.id) == ["ten", "later", "bad", "free"])
        #expect(try notes.studyNotePage(sort: .modified, limit: 2).rows.map(\.id) == ["newer", "bad"])
        #expect(try notes.studyNotePage(sort: .created, limit: 2).rows.map(\.id) == ["bad", "chapter"])
    }

    @Test func includesSeparateIdiomFieldsAndMatchesNotesHomePreview() throws {
        let idiom = try notes.create(.init(id: "idiom", type: "idiom", title: "Giving", content: "Body",
                                           idiomTerm: "καρδία", idiomMeaning: "ἀγάπη θεοῦ",
                                           idiomAliases: ["שָׁלוֹם"])).note
        _ = try notes.create(.init(id: "blank", type: "idiom", content: "Fallback", idiomMeaning: "  \n"))
        for query in ["καρδ", "שָׁלוֹם", "ἀγάπη", "body θεοῦ"] {
            let page = try notes.studyNotePage(query: query)
            #expect(page.rows == [StudyNoteRow(idiom)])
            #expect(page.rows.first?.previewSource == "ἀγάπη θεοῦ")
        }
        let blank = try #require(try notes.studyNotePage(query: "untitled").rows.first)
        #expect(blank.displayTitle == "Untitled")
        #expect(blank.previewSource == "Fallback")
    }

    @Test func previewsStayBoundedWithoutChangingEditorSource() throws {
        let body = "Before ![scan](data:image/png;base64," + String(repeating: "A", count: 100_000) + ") after"
        let saved = try notes.create(.init(id: "image", title: "Image", content: body, verseRef: "PSA.2.1",
                                           color: "green", textId: "lxx"), pinned: true).note
        let row = try #require(try notes.studyNotePage(query: "after").rows.first)
        #expect(row == StudyNoteRow(saved))
        #expect(row.previewSource == "Before ")
        #expect(try notes.one(row.id) == saved)

        let emoji = String(repeating: "🍇", count: 2048)
        _ = try notes.create(.init(id: "fruit", title: "Fruit", content: emoji + "extra"))
        #expect(try notes.studyNotePage(query: "fruit").rows.first?.previewSource == emoji)
        _ = try notes.create(.init(id: "link", title: "Link", content: "Read [site](https://example.org/" + emoji + ")"))
        #expect(try notes.studyNotePage(query: "link").rows.first?.previewSource == "Read ")
    }

    @Test func aHitBelowTheOpeningParagraphGetsOneSmallRichWindow() throws {
        let filler = String(repeating: "An earlier reflection.\n", count: 4_000)
        let text = filler + "\nRead **Ωλόγος** and *light* in John 1:1.\n\n" + filler
        let saved = try notes.create(.init(id: "deep", title: "Study", content: text, verseRef: "JHN.1.3")).note
        let scope = StudyNotePassage(book: "JHN", chapter: 1, text: "kjva", selected: [3])
        let leading = StudyNoteRow(saved)
        for page in [try notes.studyNotePage(query: "ωλόγος"),
                     try notes.studyNotePage(passage: scope, query: " ΩΛΌΓΟΣ ")] {
            let row = try #require(page.rows.first)
            #expect(row.previewSource == leading.previewSource)
            let hit = try #require(row.matchedSource)
            #expect(hit.contains("**Ωλόγος** and *light*"))
            #expect(hit.unicodeScalars.count <= 2_048)
            #expect(!hit.contains("earlier reflection"))
        }
        for page in [try notes.studyNotePage(), try notes.studyNotePage(query: "study"),
                     try notes.studyNotePage(passage: scope, query: "earlier")] {
            #expect(page.rows == [leading])
        }
        #expect(try notes.one("deep")?.content == text)
    }

    @Test func aLongSingleParagraphKeepsTheHitAndCompleteCharacters() throws {
        let padding = String(repeating: "אָב 🍇 ", count: 2_000)
        let body = padding + "before **wind** after " + padding
        let selected = NotePreviewWindow.source(body, terms: ["WIND"], limit: 512)
        #expect(selected.contains("before **wind** after"))
        #expect(selected.unicodeScalars.count <= 512)
        #expect(!selected.contains("\u{FFFD}"))
        let symbol = "🙏🏽"
        let source = padding + "\n" + symbol + " **Remember**\n"
        _ = try notes.create(.init(id: "symbol", title: "Prayer", content: source, verseRef: "JHN.1.3"))
        let scope = StudyNotePassage(book: "JHN", chapter: 1, text: "kjva", selected: [3])
        let page = try notes.studyNotePage(passage: scope, query: symbol)
        #expect(page.rows.first?.matchedSource?.contains(symbol) == true)
        #expect(NotePreviewWindow.terms(symbol) == [symbol])
        #expect(NotePreviewWindow.terms("  ") == [])
        #expect(NotePreviewWindow.terms("let there be", phrase: true) == ["let there be"])
        #expect(NotePreviewWindow.terms(String(repeating: " t", count: 300)).count <= 16)
    }

    @Test func lateReferencesResolveButAttachmentDataNeverBecomesAProseFragment() {
        let filler = String(repeating: "x", count: 80_000)
        let linked = "See [the **Word**][label] today."
        let definition = "\n\n[label]: berean://verse/JHN.1.1"
        let earlier = NotePreviewWindow.source(linked + "\n\n" + filler + definition, terms: [], limit: 512)
        let later = NotePreviewWindow.source(filler + "\n\n" + linked + definition, terms: ["Word"], limit: 512)
        for value in [earlier, later] {
            #expect(value.contains("**Word**"))
            #expect(!value.contains("[label]"))
            #expect(value.unicodeScalars.count <= 512)
        }
        let image = "Before ![photo](data:image/png;base64," + filler + "c21hbGw=) after"
        #expect(NotePreviewWindow.source(image, terms: ["c21hbGw"], limit: 512) == "Before ")
        let longLink = "Read [more](https://example.org/" + filler + "destination)"
        #expect(NotePreviewWindow.source(longLink, terms: ["destination"], limit: 512) == "Read ")
        #expect(NotePreviewWindow.leading(String(repeating: "q", count: 31) + "👩🏽‍💻", limit: 32) == String(repeating: "q", count: 31))
        #expect(NotePreviewWindow.source("Hello", terms: ["hello"], limit: 0).isEmpty)
    }

    @Test func onlyRequestedBodiesAreEvaluated() throws {
        _ = try notes.create(.init(id: "a", content: "Visible"))
        _ = try notes.create(.init(id: "b", content: "Offscreen"))
        // SQLite raises integer overflow if the second note's body is read.
        try db.exec("""
            CREATE TEMP VIEW notes AS
            SELECT id, title, type, text_id, verse_ref, color, pinned, updated_at, created_at, deleted_at,
                   idiom_meaning, CASE WHEN id = 'b' THEN abs(-9223372036854775808) ELSE content END AS content
            FROM main.notes
            """)
        for sort in StudyNoteSort.allCases {
            let page = try notes.studyNotePage(sort: sort, limit: 1)
            #expect(page.totalCount == 2)
            #expect(page.rows.first?.previewSource == "Visible")
            #expect(throws: SQLiteError.self) { try notes.studyNotePage(sort: sort, limit: 1, offset: 1) }
        }
    }

    @Test func passageIndexSkipsOffPageAndUnrelatedBodies() throws {
        try db.exec("""
            INSERT INTO notes(id, title, content, verse_ref, created_at, updated_at) VALUES
                ('a', 'First', 'Visible', 'GEN.1.3', 4, 4),
                ('b', 'Second', 'Offscreen', 'GEN.1.5', 3, 3),
                ('c', 'Other', 'Other verse', 'GEN.1.7', 2, 2);
            CREATE TEMP VIEW notes AS
            SELECT id, title, type, text_id, verse_ref, color, pinned, updated_at, created_at, deleted_at,
                   idiom_meaning, CASE WHEN id <> 'a' THEN abs(-9223372036854775808) ELSE content END AS content
            FROM main.notes
            """)
        let chapter = StudyNotePassage(book: "GEN", chapter: 1, text: "kjva")
        let range = StudyNotePassage(book: "GEN", chapter: 1, text: "kjva", selected: [3, 5])
        for sort in StudyNoteSort.allCases {
            for source in [range, chapter] {
                let first = try notes.studyNotePage(passage: source, sort: sort, limit: 1)
                #expect(first.totalCount == (source == chapter ? 3 : 2))
                #expect(first.rows.map(\.previewSource) == ["Visible"])
                #expect(try notes.studyNotePage(passage: source, sort: sort, limit: 0).rows.isEmpty)
                #expect(throws: SQLiteError.self) {
                    try notes.studyNotePage(passage: source, sort: sort, limit: 1, returningTo: "b")
                }
            }
        }
        let onlyFirst = StudyNotePassage(book: "GEN", chapter: 1, text: "kjva", selected: [3])
        let found = try notes.studyNotePage(passage: onlyFirst, query: "isi")
        #expect(found.rows.map(\.id) == ["a"])
        #expect(try notes.coveringVerseCounts("GEN", 1, verses: [3, 5, 7], textId: "kjva") == [3: 1, 5: 1, 7: 1])
    }

    @Test func scopedSearchReadsPastThePreviewAndReturnsByIdentity() throws {
        try db.exec("""
            WITH RECURSIVE numbers(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM numbers WHERE i<541)
            INSERT INTO notes(id, title, content, verse_ref, created_at, updated_at)
            SELECT 'n' || i, 'Notebook', CASE WHEN i=15 THEN printf('%4096s', 'a') || 'Ωλόγος!' ELSE 'Body' END,
                   CASE WHEN i % 2 = 1 THEN 'JHN.3.16-18' ELSE 'GEN.1.1,JHN.3.17,JHN.3.17' END, i, i
            FROM numbers;
            INSERT INTO notes(id, title, content, verse_ref, created_at, updated_at, deleted_at)
            VALUES ('trash', 'Notebook', 'Ωλόγος!', 'JHN.3.17', 600, 600, 600);
            """)
        let source = StudyNotePassage(book: "JHN", chapter: 3, text: "kjva", selected: [17, 18])
        let exact = try notes.studyNotePage(passage: source, query: " ΩΛΌΓΟΣ! ")
        #expect(exact.totalCount == 1)
        #expect(exact.rows.first?.id == "n15")
        #expect(exact.rows.first?.previewSource.count == 2048)
        #expect(exact.rows.first?.matchedSource?.contains("Ωλόγος!") == true)
        for sort in [StudyNoteSort.created, .modified] {
            let page = try notes.studyNotePage(passage: source, query: "teboo", sort: sort, limit: 32, returningTo: "n15")
            #expect(page.totalCount == 541)
            #expect(page.offset == 512 && page.rows.first?.id == "n29" && page.rows.last?.id == "n1")
            #expect(try notes.studyNotePage(passage: source, sort: sort, limit: 32, offset: 512) == page)
            #expect(try notes.studyNotePage(passage: source, sort: sort, limit: 32, offset: 500, returningTo: "trash").offset == 0)
        }
    }

    @Test func keysMatchFullAttachmentsAcrossAliasesAndEditions() throws {
        try db.exec("""
            INSERT INTO notes(id, text_id, verse_ref, created_at, updated_at) VALUES
              ('bar', 'kjva', 'BAR.6.1', 2, 2), ('letter', 'lxx', 'LJE.1.1-2', 3, 3),
              ('combo', 'kjva', 'BAR.6.2,LJE.1.1', 1, 1), ('near', 'kjva', 'BAR.5.1', 8, 8),
              ('title', 'lxx', 'PSA.3.1', 4, 4), ('line', 'kjva', 'PSA.3.1', 5, 5),
              ('elsewhere', 'other', 'GEN.1.1', 6, 6), ('kjva', 'kjva', 'GEN.1.1', 7, 7)
            """)
        // The LXX superscription and first body line share displayed verse 1.
        // The reader keeps the body row's stored identity (2) for selection.
        let cases = [
            ("BAR", 6, "kjva", 1, ["letter", "bar", "combo"]),
            ("LJE", 1, "lxx", 1, ["letter", "bar", "combo"]),
            ("PSA", 3, "lxx", 2, ["line", "title"]),
            ("GEN", 1, "other", 1, ["elsewhere"])
        ]
        for (book, chapter, text, verse, expected) in cases {
            let target = StudyNotePassage(book: book, chapter: chapter, text: text, selected: [verse])
            let complete = try notes.coveringVerse(book, chapter, verse, textId: text)
            let page = try notes.studyNotePage(passage: target, sort: .created)
            #expect(page.rows.map(\.id) == expected)
            #expect(page.rows == complete.sorted { $0.createdAt > $1.createdAt }.map(StudyNoteRow.init))
        }
    }

    @Test func failedSearchPropagatesAndPreservesTheOuterTransaction() throws {
        _ = try notes.create(.init(id: "one", title: "Mercy"))
        try db.exec("BEGIN; DROP TABLE notes_fts")
        #expect(throws: SQLiteError.self) { try notes.studyNotePage(query: "mercy") }
        #expect(try notes.studyNotePage().totalCount == 1)
        try db.exec("ROLLBACK")
        #expect(try notes.studyNotePage(query: "mercy").rows.map(\.id) == ["one"])
    }

    @Test func readOnlyInspectorFollowsCommittedEditsAndScopes() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("test.db").path
        let writer = try SQLiteConnection(readWritePath: path, create: true)
        try Migrator.migrate(writer)
        let editor = NotesService(db: writer)
        let reader = StudyNoteReader(databasePath: path)
        let source = StudyNotePassage(book: "GEN", chapter: 1, text: "kjva", selected: [1, 3])
        let chapter = StudyNotePassage(book: "GEN", chapter: 1, text: "kjva")
        let long = String(repeating: "body ", count: 820) + "water🍇 John 3:16"
        _ = try editor.create(.init(id: "hit", title: "Creation", content: long, verseRef: "GEN.1.3-5"))
        _ = try editor.create(.init(id: "second", title: "Omitted", verseRef: "GEN.1.2"))
        _ = try editor.create(.init(id: "other", title: "Other", verseRef: "GEN.2.1"))
        _ = try editor.create(.init(id: "chapter", title: "Overview", verseRef: "GEN.1"))
        _ = try editor.create(.init(id: "multi", title: "Two places", verseRef: "GEN.1.1,GEN.1.3"))
        let hover = try await reader.preview("hit")
        #expect(hover?.source == String(long.prefix(4096)))
        let scoped = try await reader.page(passage: source, query: "", sort: .verse)
        #expect(scoped.rows.map(\.id) == ["multi", "hit"])
        let literal = try await reader.page(passage: source, query: "TER🍇", sort: .created)
        #expect(literal.rows.map(\.id) == ["hit"])
        #expect(literal.rows.first?.previewSource.count == 2048)
        let original = try await reader.markers(book: "GEN", chapter: 1, text: "kjva", verses: [3, 5])
        #expect(original.attachments?[3]?.count == 2)
        #expect(original.references?.links[5]?.first?.bookId == "JHN")
        let rangeEnd = StudyNotePassage(book: "GEN", chapter: 1, text: "kjva", selected: [5])
        #expect(try await reader.hasConnections(in: rangeEnd))
        let chapterPage = try await reader.page(passage: chapter, query: "", sort: .verse, limit: 2, offset: 1)
        #expect(chapterPage.rows.map(\.id) == ["multi", "second"])
        #expect(chapterPage.totalCount == 4)
        let last = try await reader.page(passage: chapter, query: "", sort: .verse, limit: 2, returningTo: "hit")
        #expect(last.offset == 2 && last.rows.last?.id == "hit")
        let before = try await reader.page(passage: nil, query: "water", sort: .modified)
        #expect(before.rows.map(\.id) == ["hit"])
        try writer.exec("BEGIN")
        _ = try editor.update("hit", .init(content: "Changed later"))
        let during = try await reader.page(passage: nil, query: "water", sort: .modified)
        #expect(during == before)
        let pending = try await reader.markers(book: "GEN", chapter: 1, text: "kjva", verses: [3, 5])
        #expect(pending == original)
        try writer.exec("COMMIT")
        let committed = try await reader.markers(book: "GEN", chapter: 1, text: "kjva", verses: [3, 5])
        #expect(committed.attachments == original.attachments)
        #expect(committed.references?.rows == [])
        #expect(try await reader.page(passage: nil, query: "changed", sort: .modified).totalCount == 1)
        #expect(try await reader.hasConnections(in: rangeEnd) == false)
        #expect(try await reader.preview("hit")?.source == "Changed later")
        try editor.delete("hit")
        #expect(try await reader.preview("hit") == nil)
        #expect(try await reader.page(passage: nil, query: "changed", sort: .modified).totalCount == 0)
        #expect(try await reader.page(passage: source, query: "", sort: .modified).rows.map(\.id) == ["multi"])
    }

    @Test func missingLibraryThrowsWithoutCreatingAFile() async throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
        let reader = StudyNoteReader(databasePath: path)
        await #expect(throws: SQLiteError.self) { try await reader.page(passage: nil, query: "", sort: .verse) }
        #expect(!FileManager.default.fileExists(atPath: path))
    }
}

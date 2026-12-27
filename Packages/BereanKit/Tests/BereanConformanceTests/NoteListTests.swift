import Foundation
import Testing
import BereanNotes
import BereanSQLite
import BereanStore

@Suite("Lightweight Notes browser")
struct NoteListTests {
    @Test func listingKeepsMetadataAndTrimsOnlyTheDisplayCopy() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let service = NotesService(db: db, now: { 42 })
        let folder = try service.createFolder("My studies")
        let image = "![photo](data:image/png;base64," + String(repeating: "a", count: 90_000) + ")"
        let padding = String(repeating: "\u{2003}", count: 2000)
        let entries: [(String, String)] = [
            ("image", image), ("spaces", padding), ("late", padding + "The end"),
            ("accent", String(repeating: "a", count: 1023) + "e\u{301}tail"),
            ("short", "First **word**"), ("trash", image)
        ]
        for (i, pair) in entries.enumerated() {
            _ = try service.create(.init(id: pair.0, title: "Title \(i)", content: pair.1, icon: "📖",
                                         status: "draft", folderId: folder), pinned: i == 4)
        }
        _ = try service.create(.init(id: "idiom", type: "idiom", title: "Saying", content: "Explanation",
                                     idiomMeaning: "Meaning", idiomAliases: ["Alternative"]))
        _ = try service.create(.init(id: "fallback", type: "idiom", title: "Fallback",
                                     content: "Read the explanation", idiomMeaning: "\n\u{2003}"))
        _ = try service.create(.init(id: "mixed", title: "Daily — 2026-12-29", tags: ["esword", "biblegateway"]))
        try db.exec("""
            UPDATE notes SET updated_at = 50 + rowid, imported_at = 2 WHERE deleted_at IS NULL;
            UPDATE notes SET deleted_at = 92 WHERE id = 'trash';
            """)
        let expected = try service.browseSnapshot()
        let list = try service.noteList()
        #expect(list.notes.map(\.id) == expected.notes.map(\.id))
        #expect(list.folders == expected.folders)
        #expect(list.trash.map(\.id) == ["trash"])
        #expect(list.trash.first?.lead == "")
        #expect(!list.requiresFolderRecovery(at: folder))
        #expect(list.requiresFolderRecovery(at: "missing"))
        #expect(!list.requiresFolderRecovery(at: "sys:daily"))
        let zero = try service.noteList(limit: -1)
        #expect(zero.notes.isEmpty && zero.trash.count == 1)
        #expect(try service.noteList(limit: 2).notes.map(\.id) == Array(expected.notes.prefix(2)).map(\.id))
        for (row, original) in zip(list.notes, expected.notes) {
            #expect(row.title == original.title && row.folderId == original.folderId)
            #expect(row.type == original.type && row.systemFolder == NotesService.systemFolder(original))
            #expect(row.status == original.status && row.icon == original.icon && row.pinned == original.pinned)
            #expect(row.updatedAt == original.updatedAt && row.importedAt == original.importedAt)
            let full = NoteBrowsePreview.source(for: original)
            #expect(row.lead == NotePreviewWindow.leading(full, limit: 1024))
            #expect(row.lead.unicodeScalars.count <= 1024)
            #expect(row.hasWriting == full.contains { !$0.isWhitespace })
            #expect(try service.document(row.key) == original)
        }
        let items = Dictionary(uniqueKeysWithValues: list.notes.map { ($0.id, $0) })
        let clippedImage = try #require(items["image"])
        #expect(clippedImage.hasWriting && clippedImage.clipped && clippedImage.lead.isEmpty)
        #expect(items["late"]?.hasWriting == true && items["spaces"]?.hasWriting == false)
        #expect(items["mixed"]?.isBibleGateway == true && items["mixed"]?.isESword == true)
        #expect(items["idiom"]?.lead == "Meaning")
        #expect(items["fallback"]?.lead == "Read the explanation")
        let short = try #require(items["short"])
        let complete = try service.document(short.key)
        for terms in [["word"], ["missing"], ["first", "word"]] {
            #expect(QuickNotePreview(singleSource: short.lead, terms: terms) == QuickNotePreview(complete, terms: terms))
        }
        #expect(try service.all() == expected.notes)
        #expect(try service.trash() == expected.trash)
    }

    @Test func actorFetchesDistantMatchesAndCompleteSharesInVisibleOrder() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("list.sqlite").path
        let db = try SQLiteConnection(readWritePath: path, create: true)
        try Migrator.migrate(db)
        let service = NotesService(db: db, now: { 42 })
        let chapter = String(repeating: "An earlier line.\n", count: 4000) + "Something about **λόγος** at the end"
        _ = try service.create(.init(id: "long", title: "Long", content: chapter))
        _ = try service.create(.init(id: "idiom", type: "idiom", title: "Saying", content: "Explanation",
                                     idiomMeaning: "Meaning", idiomAliases: ["Alternative"]))
        let reader = StudyNoteReader(databasePath: path)
        let list = try await reader.noteList()
        let long = try #require(list.notes.first { $0.id == "long" })
        let idiom = try #require(list.notes.first { $0.id == "idiom" })
        #expect(!long.lead.contains("λόγος"))
        let deep = try await reader.searchPreview(long.key, terms: ["λόγος"])
        #expect(deep.candidates.contains { $0.contains("**λόγος**") })
        let names = try await reader.searchPreview(idiom.key, terms: ["alternative"])
        #expect(names.candidates.contains("Alternative"))
        let peek = try await reader.previewSource(long.key)
        #expect(1024 < peek.utf8.count && peek.utf8.count <= 40_000)
        let keys = [idiom.key, long.key]
        let shared = try await reader.shareText(keys) { NotePresentationDocument(note: $0).sections.joined(separator: "\n") }
        #expect(shared == "Meaning\nExplanation\n\n" + chapter)
        try db.exec("UPDATE notes SET updated_at = updated_at + 1, content = 'Another edit' WHERE id = 'long'")
        await #expect(throws: NoteListError.changed) { try await reader.shareText(keys) { $0.content } }
        await #expect(throws: NoteListError.changed) { try await reader.searchPreview(long.key, terms: ["edit"]) }
        try db.exec("UPDATE notes SET deleted_at = 12 WHERE id = 'idiom'")
        #expect(throws: NoteListError.changed) { try service.document(idiom.key) }
        await #expect(throws: NoteListError.changed) { try await reader.shareText([idiom.key]) { $0.content } }
        let next = try await reader.noteList()
        #expect(next.notes.first?.lead == "Another edit" && next.trash.first?.lead == "")
    }
}

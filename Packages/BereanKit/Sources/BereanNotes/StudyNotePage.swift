import Foundation
import BereanReference
import BereanSQLite

public enum StudyNoteSort: String, CaseIterable, Sendable {
    case verse, modified, created

    fileprivate static func verseKey(_ reference: String?) -> (Int, Int, Int) {
        guard let first = reference?.split(separator: ",").first,
              let parsed = Reference.parseNoteAttachment(String(first)) else {
            return (Int.max, Int.max, Int.max)
        }
        return (Reference.bookOrder(parsed.bookId), parsed.chapter, parsed.verse ?? 0)
    }
}

public struct StudyNotePage: Equatable, Sendable {
    public let rows: [StudyNoteRow]
    public let totalCount: Int
    public let offset: Int

    // A return target is a note ID, never a stale numeric index. Align
    // windows on page boundaries so earlier/later reads do not overlap.
    fileprivate static func start(_ index: Int?, limit: Int, fallback: Int) -> Int {
        guard let index, limit > 0 else { return max(0, fallback) }
        return index - index % limit
    }
}

/// A list item only. Open the editor by ID to read the complete saved document.
public struct StudyNoteRow: Identifiable, Equatable, Sendable {
    public let id, title, textId, color: String
    public let verseRef: String?
    public let pinned: Bool
    public let updatedAt: Int64
    public let previewSource: String
    /// Only supplied for a hit beyond the leading preview of a visible row.
    public fileprivate(set) var matchedSource: String?
    public var displayTitle: String { title.isEmpty ? "Untitled" : title }

    public init(_ note: Note) {
        id = note.id
        title = note.title
        textId = note.textId
        color = note.color
        verseRef = note.verseRef
        pinned = note.pinned
        updatedAt = note.updatedAt
        previewSource = Self.preview(NoteBrowsePreview.source(for: note))
    }

    fileprivate init(_ row: SQLiteRow) throws {
        id = try studyNoteID(row)
        title = row["title"]?.string ?? ""
        textId = row["text_id"]?.string ?? "kjva"
        color = row["color"]?.string ?? "blue"
        verseRef = row["verse_ref"]?.string
        pinned = NotesService.i64(row["pinned"]) == 1
        updatedAt = NotesService.i64(row["updated_at"]) ?? 0
        if let meaning = row["meaning"]?.string, !meaning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            previewSource = Self.preview(meaning)
        } else {
            previewSource = Self.preview(row["body"]?.string ?? "")
        }
    }

    // SQLite substr counts Unicode scalars. Read one extra to recognize a cut
    // through a grapheme, Markdown destination or inline base64 image.
    fileprivate static let previewLimit = 2048

    private static func preview(_ source: String) -> String {
        NotePreviewWindow.leading(source, limit: previewLimit)
    }
}

private enum StudyNoteReadError: Error { case missingID }

func studyNoteID(_ row: SQLiteRow) throws -> String {
    guard let id = row["id"]?.string else { throw StudyNoteReadError.missingID }
    return id
}

extension NotesService {
    /// Match and order every active note before paging, then read bounded
    /// previews for just this page. Count and rows share one database snapshot.
    public func studyNotePage(query: String = "", sort: StudyNoteSort = .verse,
                              limit: Int = 50, offset: Int = 0, returningTo: String? = nil) throws -> StudyNotePage {
        try tx {
            let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
            let source: String
            let params: [SQLiteValue]
            let total: Int
            if query.isEmpty {
                source = "FROM notes n WHERE n.deleted_at IS NULL"
                params = []
                total = try db.query("SELECT COUNT(*) AS total \(source)").first?["total"]?.int ?? 0
            } else {
                let ids = try matchingNoteIDs(query, includeIdiomFields: true, useUnicodeWords: true)
                // One bound array avoids SQLite's variable limit. CROSS JOIN
                // lets the matching IDs drive indexed lookups, even for rare hits.
                source = "FROM json_each(?) m CROSS JOIN notes n ON n.id = m.value WHERE n.deleted_at IS NULL"
                params = [.text(Self.jsonArray(Array(ids)))]
                total = ids.count
            }

            var offset = returningTo == nil ? max(offset, 0) : 0
            guard limit > 0, offset < total else { return StudyNotePage(rows: [], totalCount: total, offset: offset) }
            let ids: [String]
            if sort == .verse {
                // Stable sort keeps the newest edit first for equal references.
                let keys = try db.query("SELECT n.id, n.verse_ref \(source) ORDER BY n.updated_at DESC, n.id", params)
                let ordered = try keys.map { row in
                    (try studyNoteID(row), StudyNoteSort.verseKey(row["verse_ref"]?.string))
                }.sorted { $0.1 < $1.1 }
                if let returningTo {
                    offset = StudyNotePage.start(ordered.firstIndex { $0.0 == returningTo }, limit: limit, fallback: 0)
                }
                ids = ordered.dropFirst(offset).prefix(limit).map(\.0)
            } else {
                let date = sort == .modified ? "n.updated_at" : "n.created_at"
                if let returningTo {
                    let index = try db.query("""
                        SELECT position FROM (
                            SELECT n.id, row_number() OVER (ORDER BY \(date) DESC, n.id) - 1 AS position \(source)
                        ) WHERE id = ?
                        """, params + [.text(returningTo)]).first?["position"]?.int
                    offset = StudyNotePage.start(index, limit: limit, fallback: 0)
                }
                ids = try db.query("SELECT n.id \(source) ORDER BY \(date) DESC, n.id LIMIT ? OFFSET ?",
                                   params + [.integer(Int64(limit)), .integer(Int64(offset))]).map(studyNoteID)
            }

            return try studyPage(ids: ids, total: total, offset: offset, terms: NotePreviewWindow.terms(query))
        }
    }

    /// Match the original inspector's literal substrings, including symbols,
    /// accents, and text beyond the preview. A large attachment never forces
    /// the other matching documents to remain in memory during the scan.
    private func matchingPassageIDs(_ keys: [StudyNoteKey], term: String) throws -> Set<String> {
        var matches: Set<String> = []
        try db.visitRows("""
            SELECT n.id, n.title, n.content,
                   CASE WHEN n.type = 'idiom' THEN n.idiom_meaning END AS meaning
            FROM json_each(?) item CROSS JOIN notes n ON n.id = item.value
            WHERE n.deleted_at IS NULL
            """, [.text(Self.jsonArray(keys.map(\.id)))]) { row in
                guard !Task.isCancelled, let id = row["id"]?.string else { return false }
                let title = row["title"]?.string ?? ""
                if (title.isEmpty ? "Untitled" : title).localizedCaseInsensitiveContains(term) ||
                    row["content"]?.string?.localizedCaseInsensitiveContains(term) == true ||
                    row["meaning"]?.string?.localizedCaseInsensitiveContains(term) == true {
                    matches.insert(id)
                }
                return true
            }
        try Task.checkCancellation()
        return matches
    }

    /// Resolve aliases, disjoint references and ordering from metadata first.
    /// As with All Notes, read the page and its total in one database snapshot.
    public func studyNotePage(passage: StudyNotePassage, query: String = "", sort: StudyNoteSort = .verse,
                              limit: Int = 50, offset: Int = 0, returningTo: String? = nil) throws -> StudyNotePage {
        try tx {
            try Task.checkCancellation()
            var keys = try passageNoteKeys(passage)
            try Task.checkCancellation()
            let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if !term.isEmpty, !keys.isEmpty {
                let matches = try matchingPassageIDs(keys, term: term)
                keys.removeAll { !matches.contains($0.id) }
            }
            switch sort {
            case .modified: keys.sort { $0.updatedAt > $1.updatedAt }
            case .created: keys.sort { $0.createdAt > $1.createdAt }
            case .verse:
                keys = keys.map { ($0, StudyNoteSort.verseKey($0.verseRef)) }
                    .sorted { $0.1 < $1.1 }.map(\.0)
            }
            try Task.checkCancellation()
            let index = returningTo.flatMap { target in keys.firstIndex { $0.id == target } }
            let start = StudyNotePage.start(index, limit: limit, fallback: returningTo == nil ? offset : 0)
            let ids = keys.dropFirst(start).prefix(max(0, limit)).map(\.id)
            return try studyPage(ids: ids, total: keys.count, offset: start, terms: term.isEmpty ? [] : [term])
        }
    }

    private func studyPage(ids: [String], total: Int, offset: Int, terms: [String]) throws -> StudyNotePage {
        guard !ids.isEmpty else { return StudyNotePage(rows: [], totalCount: total, offset: offset) }
        let length = StudyNoteRow.previewLimit + 1
        var deep: [String: Int] = [:]
        var rows = try db.query("""
            SELECT n.id, n.title, n.text_id, n.verse_ref, n.color, n.pinned, n.updated_at,
                   substr(n.content, 1, \(length)) AS body,
                   CASE WHEN n.type = 'idiom' THEN substr(n.idiom_meaning, 1, \(length)) END AS meaning
            FROM json_each(?) page CROSS JOIN notes n ON n.id = page.value
            WHERE n.deleted_at IS NULL ORDER BY page.key
            """, [.text(Self.jsonArray(ids))]).enumerated().map { index, data in
                let row = try StudyNoteRow(data)
                if !terms.isEmpty,
                   ((data["body"]?.string?.unicodeScalars.count ?? 0) >= length ||
                    (data["meaning"]?.string?.unicodeScalars.count ?? 0) >= length),
                   !NotePreviewWindow.containsHit(row.displayTitle, terms: terms),
                   !NotePreviewWindow.containsHit(row.previewSource, terms: terms) {
                    deep[row.id] = index
                }
                return row
            }
        // Read only the visible rows whose lead cannot explain the match.
        // No ORDER BY on full documents. Step one row at a time and discard
        // its original body immediately, in the same read transaction.
        if !deep.isEmpty {
            try Task.checkCancellation()
            try db.visitRows("""
                SELECT n.id, n.content, CASE WHEN n.type = 'idiom' THEN n.idiom_meaning END AS meaning
                FROM json_each(?) page CROSS JOIN notes n ON n.id = page.value
                WHERE n.deleted_at IS NULL
                """, [.text(Self.jsonArray(Array(deep.keys)))]) { data in
                    guard !Task.isCancelled, let id = data["id"]?.string, let index = deep[id] else { return false }
                    for column in ["meaning", "content"] {
                        guard let source = data[column]?.string else { continue }
                        let hit = NotePreviewWindow.source(source, terms: terms, limit: StudyNoteRow.previewLimit)
                        if hit != rows[index].previewSource, NotePreviewWindow.containsHit(hit, terms: terms) {
                            rows[index].matchedSource = hit
                            break
                        }
                    }
                    return true
                }
            try Task.checkCancellation()
        }
        return StudyNotePage(rows: rows, totalCount: total, offset: offset)
    }
}

/// Empty selection covers the entire chapter, including its chapter-level
/// notes. Keep the actual edition and disjoint selection when an inspector is held.
public struct StudyNotePassage: Hashable, Sendable {
    let book: String
    let chapter: Int
    let text: String
    let selected: Set<Int>

    public init(book: String, chapter: Int, text: String, selected: Set<Int> = []) {
        self.book = book
        self.chapter = chapter
        self.text = text
        self.selected = selected
    }
}

/// Inspector queries and citation parsing run off the UI actor. Open the
/// read-only connection on first use, never borrowing the editor's connection.
public actor StudyNoteReader {
    private let path: String
    private var connection: NotesService?

    public init(databasePath: String) { path = databasePath }

    private func notes() throws -> NotesService {
        try Task.checkCancellation()
        if let connection { return connection }
        let service = NotesService(db: try SQLiteConnection(readOnlyPath: path))
        connection = service
        return service
    }

    /// Load only the bounded source of a visible hover card. Deleted notes
    /// and bodies outside the preview never travel back to the UI actor.
    public func preview(_ id: String) throws -> NoteShelfPreview? {
        try notes().tabShelfPreview(id)
    }

    public func preview(_ mention: ReaderNoteMarkers.Mention) throws -> StudyNoteConnections.Source? {
        guard let note = try notes().one(mention.id), note.deletedAt == nil, note.updatedAt == mention.updatedAt else { return nil }
        try Task.checkCancellation()
        let excerpt = StudyCitationExcerpt.Document(note.content).excerpt(at: mention.sourceRange)
        return .init(note, excerpt: excerpt)
    }

    public func connections(in source: StudyNotePassage) throws -> StudyNoteConnections {
        let data = try notes().crossReferences(bookId: source.book, chapter: source.chapter,
                                               textId: source.text, selected: source.selected)
        try Task.checkCancellation()
        return try StudyNoteConnections(data)
    }

    public func markers(book: String, chapter: Int, text: String, verses: Set<Int>) throws -> ReaderNoteMarkers {
        let service = try notes()
        let result = service.readerNoteMarkers(book, chapter, textId: text, verses: verses)
        try Task.checkCancellation()
        return result
    }

    public func page(passage: StudyNotePassage?, query: String, sort: StudyNoteSort,
                     limit: Int = 50, offset: Int = 0, returningTo: String? = nil) throws -> StudyNotePage {
        let service = try notes()
        guard let source = passage else {
            return try service.studyNotePage(query: query, sort: sort, limit: limit, offset: offset, returningTo: returningTo)
        }

        return try service.studyNotePage(passage: source, query: query, sort: sort, limit: limit,
                                         offset: offset, returningTo: returningTo)
    }

    public func noteList() throws -> NoteListSnapshot {
        try notes().noteList()
    }

    public func searchPreview(_ key: NoteListKey, terms: [String]) throws -> QuickNotePreview {
        let document = try notes().document(key)
        try Task.checkCancellation()
        return QuickNotePreview(document, terms: terms)
    }

    public func previewSource(_ key: NoteListKey) throws -> String {
        let document = try notes().document(key)
        try Task.checkCancellation()
        return NotePreviewWindow.source(NoteBrowsePreview.source(for: document), terms: [], limit: 40_000)
    }

    public func shareText(_ keys: [NoteListKey], format: @Sendable (Note) -> String) throws -> String {
        try notes().shareText(keys, format: format)
    }

    /// The browser already has its own shelf. Resolve only IDs here, within
    /// one read snapshot across all words and supplementary idiom matches.
    public func matchingNoteIDs(_ query: String, mode: NotesWordMode = .all) throws -> Set<String> {
        let service = try notes()
        return try service.tx {
            try service.matchingNoteIDs(query, mode: mode, includeIdiomFields: true, useUnicodeWords: true)
        }
    }

    public func quickNotes(_ query: String, sticky: Bool = false, limit: Int = 6,
                           detail: QuickNoteDetail = .excerpt) throws -> [QuickNoteHit] {
        try notes().quickNotes(query, sticky: sticky, limit: limit, detail: detail)
    }

    public func hasConnections(in source: StudyNotePassage) throws -> Bool {
        try notes().hasStudyConnections(in: source)
    }
}

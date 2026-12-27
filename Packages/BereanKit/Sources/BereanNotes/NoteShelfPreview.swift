import Foundation
import BereanSQLite

/// Read-only tab-shelf data. This is deliberately a separate type from Note
/// and cannot be used as an editor baseline or passed to a note write API.
public struct NoteShelfPreview: Equatable, Sendable {
    public let id, title, source, textId: String
    public let verseRef: String?
    public let tags: [String]
    public let updatedAt: Int64
    public let isIdiom, usesIdiomMeaning: Bool

    // SQLite counts Unicode scalars, while the renderer limits graphemes.
    // Allow room for combining sequences before applying the display limit.
    static let scalarLimit = 4096

    public init?(_ note: Note) {
        guard note.deletedAt == nil else { return nil }
        id = note.id
        textId = note.textId
        title = String(note.title.unicodeScalars.prefix(Self.scalarLimit))
        verseRef = note.verseRef.map { String($0.unicodeScalars.prefix(1024)) }
        tags = note.tags.prefix(3).map { String($0.unicodeScalars.prefix(1024)) }
        updatedAt = note.updatedAt
        isIdiom = note.type == "idiom"
        usesIdiomMeaning = isIdiom && !(note.idiomMeaning ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        source = String((usesIdiomMeaning ? note.idiomMeaning ?? "" : note.content).unicodeScalars.prefix(Self.scalarLimit))
    }

    fileprivate init(row: SQLiteRow) {
        id = row["id"]?.string ?? ""
        textId = row["text_id"]?.string ?? "kjva"
        title = row["title"]?.string ?? ""
        source = row["source"]?.string ?? ""
        verseRef = row["verse_ref"]?.string
        tags = (0..<3).compactMap { row["tag\($0)"]?.string }
        updatedAt = NotesService.i64(row["updated_at"]) ?? 0
        isIdiom = row["type"]?.string == "idiom"
        usesIdiomMeaning = NotesService.i64(row["uses_meaning"]) == 1
    }
}

extension NotesService {
    static let previewWhitespace: String = {
        let whitespaceScalars: [Int] = [9, 10, 11, 12, 13, 32, 0x85, 0xa0, 0x1680]
            + Array(0x2000...0x200a) + [0x2028, 0x2029, 0x202f, 0x205f, 0x3000]
        return String(String.UnicodeScalarView(whitespaceScalars.compactMap { UnicodeScalar($0) }))
    }()

    /// Read only the fields required by a tab preview. Deleted notes never
    /// appear here. The full document remains available through one(_:).
    public func tabShelfPreview(_ id: String) throws -> NoteShelfPreview? {
        let limit = NoteShelfPreview.scalarLimit
        // Extract only three text tags, even for a large or malformed JSON field.
        let tagColumns = (0..<3).map { index in
            """
            (SELECT substr(value, 1, 1024) FROM json_each(
                CASE WHEN json_valid(n.tags) THEN
                    CASE WHEN json_type(n.tags) = 'array' THEN n.tags ELSE '[]' END
                ELSE '[]' END
            ) WHERE type = 'text' ORDER BY key LIMIT 1 OFFSET \(index)) AS tag\(index)
            """
        }.joined(separator: ", ")
        let sql = """
            SELECT n.id, n.text_id, substr(n.title, 1, \(limit)) AS title,
                   substr(n.verse_ref, 1, 1024) AS verse_ref, n.type, n.updated_at,
                   CASE WHEN n.type = 'idiom' AND length(trim(n.idiom_meaning, ?)) > 0 THEN 1 ELSE 0 END AS uses_meaning,
                   CASE WHEN n.type = 'idiom' AND length(trim(n.idiom_meaning, ?)) > 0
                        THEN substr(n.idiom_meaning, 1, \(limit))
                        ELSE substr(n.content, 1, \(limit)) END AS source,
                   \(tagColumns)
            FROM notes n WHERE n.id = ? AND n.deleted_at IS NULL
            """
        return try db.query(sql, [.text(Self.previewWhitespace), .text(Self.previewWhitespace), .text(id)]).first.map(NoteShelfPreview.init(row:))
    }
}

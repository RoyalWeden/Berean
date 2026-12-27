import Foundation
import BereanSQLite

/// Daily sorting works with both a complete editor document and a read-only row.
public protocol DatedNoteEntry: Identifiable where ID == String {
    var title: String { get }
    var updatedAt: Int64 { get }
}
extension Note: DatedNoteEntry {}

/// Identifies a particular list visit. Recheck it before printing, sharing or
/// looking up a distant match. A trashed or revised note must not leak out.
public struct NoteListKey: Hashable, Sendable {
    public let id: String
    public let updatedAt: Int64
}

public enum NoteListError: Error, Equatable, Sendable {
    case changed
}

/// Browsing never lends a clipped document to an editor or a sharing API.
public struct NoteListRow: DatedNoteEntry, Equatable, Sendable {
    public let key: NoteListKey
    public var id: String { key.id }
    public var updatedAt: Int64 { key.updatedAt }
    public let type, title, textId: String
    public let icon, status, verseRef, folderId, systemFolder: String?
    public let createdAt: Int64
    public let deletedAt, importedAt: Int64?
    public let pinned: Bool
    public let isBibleGateway, isESword: Bool
    public let lead: String
    public let hasWriting, clipped: Bool
    public var displayTitle: String { title.isEmpty ? "Untitled" : title }

    /// SQLite counts Unicode scalars. Include one extra to spot a clipped cluster.
    static let limit = 1024

    fileprivate init(_ row: SQLiteRow, source: String, hasWriting: Bool) {
        let metadata = NotesService.note(row)
        key = NoteListKey(id: metadata.id, updatedAt: metadata.updatedAt)
        type = metadata.type
        title = metadata.title
        textId = metadata.textId
        icon = metadata.icon
        status = metadata.status
        verseRef = metadata.verseRef
        folderId = metadata.folderId
        systemFolder = NotesService.systemFolder(metadata)
        createdAt = metadata.createdAt
        deletedAt = metadata.deletedAt
        importedAt = metadata.importedAt
        pinned = metadata.pinned
        isBibleGateway = metadata.tags.contains("biblegateway")
        isESword = metadata.tags.contains("esword")
        clipped = source.unicodeScalars.count > Self.limit
        self.hasWriting = hasWriting
        lead = NotePreviewWindow.leading(source, limit: Self.limit)
    }
}

public struct NoteListSnapshot: Sendable {
    public let notes: [NoteListRow]
    public let folders: [NoteFolder]
    public let trash: [NoteListRow]

    public func requiresFolderRecovery(at location: String?) -> Bool {
        NotesBrowseSnapshot.requiresFolderRecovery(at: location, in: folders)
    }
}

extension NotesService {
    /// The legacy full snapshot remains available to clients that need it.
    /// List readers stream only the metadata and a short leading excerpt.
    /// Trash never needs a body. Active and deleted rows share the same snapshot.
    public func noteList(limit: Int = 100_000) throws -> NoteListSnapshot {
        try tx {
            try Task.checkCancellation()
            let columns = """
                id, type, title, text_id, icon, status, verse_ref, tags,
                created_at, updated_at, imported_at, deleted_at, pinned, folder_id
                """
            let active = """
                SELECT \(columns),
                    CASE WHEN type = 'idiom' AND length(trim(idiom_meaning, ?)) > 0
                         THEN substr(idiom_meaning, 1, \(NoteListRow.limit + 1))
                         ELSE substr(content, 1, \(NoteListRow.limit + 1)) END AS lead
                FROM notes WHERE deleted_at IS NULL ORDER BY updated_at DESC LIMIT ?
                """
            var notes: [NoteListRow] = []
            var lookupError: Error?
            try db.visitRows(active, [.text(Self.previewWhitespace), .integer(Int64(max(0, limit)))]) { row in
                guard !Task.isCancelled else { return false }
                let lead = row["lead"]?.string ?? ""
                var hasWriting = lead.contains { !$0.isWhitespace }
                // A run of whitespace may be longer than the preview. A leading
                // image may disappear during clipping. Check before that happens.
                if !hasWriting && lead.unicodeScalars.count > NoteListRow.limit, let id = row["id"]?.string {
                    do {
                        guard let original = try self.one(id) else { throw NoteListError.changed }
                        hasWriting = NoteBrowsePreview.source(for: original).contains { !$0.isWhitespace }
                    } catch {
                        lookupError = error
                        return false
                    }
                }
                notes.append(NoteListRow(row, source: lead, hasWriting: hasWriting))
                return true
            }
            try Task.checkCancellation()
            if let lookupError { throw lookupError }
            let folders = try self.folders()
            var trash: [NoteListRow] = []
            try db.visitRows("SELECT \(columns) FROM notes WHERE deleted_at IS NOT NULL ORDER BY deleted_at DESC") { row in
                guard !Task.isCancelled else { return false }
                trash.append(NoteListRow(row, source: "", hasWriting: false))
                return true
            }
            try Task.checkCancellation()
            return NoteListSnapshot(notes: notes, folders: folders, trash: trash)
        }
    }

    public func document(_ key: NoteListKey) throws -> Note {
        guard let note = try one(key.id), note.deletedAt == nil, note.updatedAt == key.updatedAt else {
            throw NoteListError.changed
        }
        return note
    }

    /// Stop at the first missing or revised item without exporting a partial set.
    /// Caller supplies the same reader-facing format as a single note.
    public func shareText(_ keys: [NoteListKey], format: (Note) -> String) throws -> String {
        try tx {
            guard !keys.isEmpty else { throw NoteListError.changed }
            var result = ""
            for key in keys {
                try Task.checkCancellation()
                if !result.isEmpty { result += "\n\n" }
                result += try format(document(key))
            }
            return result
        }
    }
}

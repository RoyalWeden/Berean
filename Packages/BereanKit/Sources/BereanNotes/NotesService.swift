import Foundation
import BereanCore
import BereanSQLite
import BereanReference
import BereanBible

// The reader uses the same attachment rules for full notes and for the
// inspector's page index. The latter must never masquerade as an editable note.
private protocol AttachmentRecord: Sendable {
    var id: String { get }
    var verseRef: String? { get }
    var textId: String { get }
    static var attachmentColumns: String { get }
    static func readAttachment(_ row: SQLiteRow) throws -> Self
}

extension Note: AttachmentRecord {
    fileprivate static var attachmentColumns: String { "*" }
    fileprivate static func readAttachment(_ row: SQLiteRow) -> Note { NotesService.note(row) }
}

struct StudyNoteKey: AttachmentRecord {
    let id: String
    let verseRef: String?
    let textId: String
    let createdAt: Int64
    let updatedAt: Int64

    fileprivate static var attachmentColumns: String { "id, verse_ref, text_id, created_at, updated_at" }
    fileprivate static func readAttachment(_ row: SQLiteRow) throws -> Self {
        try Self(id: studyNoteID(row), verseRef: row["verse_ref"]?.string,
                 textId: row["text_id"]?.string ?? "kjva",
                 createdAt: NotesService.i64(row["created_at"]) ?? 0, updatedAt: NotesService.i64(row["updated_at"]) ?? 0)
    }
}

/// A note as the apps use it — port of `rowToNote` (src/platform/services/notesService.ts).
public struct Note: Equatable, Sendable, Identifiable {
    public var id, type, title, content: String
    public var verseRef: String?
    public var color: String
    public var icon, status: String?
    public var createdAt, updatedAt: Int64
    public var tags: [String]
    public var importedAt: Int64?
    public var folderId: String?
    public var textId: String
    public var idiomTerm, idiomMeaning: String?
    public var idiomAliases: [String]?
    public var idiomAutoVariants: Bool
    public var idiomData: JSValue?
    public var deletedAt: Int64?
    public var pinned, aiExcluded: Bool

    public var displayTitle: String { title.isEmpty ? "Untitled" : title }

    public init(id: String, type: String, title: String, content: String, verseRef: String?, color: String, icon: String?, status: String?,
                createdAt: Int64, updatedAt: Int64, tags: [String], importedAt: Int64?, folderId: String?, textId: String,
                idiomTerm: String?, idiomMeaning: String?, idiomAliases: [String]?, idiomAutoVariants: Bool, idiomData: JSValue?,
                deletedAt: Int64?, pinned: Bool, aiExcluded: Bool) {
        self.id = id; self.type = type; self.title = title; self.content = content; self.verseRef = verseRef; self.color = color
        self.icon = icon; self.status = status; self.createdAt = createdAt; self.updatedAt = updatedAt; self.tags = tags
        self.importedAt = importedAt; self.folderId = folderId; self.textId = textId; self.idiomTerm = idiomTerm
        self.idiomMeaning = idiomMeaning; self.idiomAliases = idiomAliases; self.idiomAutoVariants = idiomAutoVariants
        self.idiomData = idiomData; self.deletedAt = deletedAt; self.pinned = pinned; self.aiExcluded = aiExcluded
    }
}

public struct NoteFolder: Equatable, Sendable, Identifiable {
    public var id, name: String
    public var parentId: String?
    public var createdAt: Int64
    public var aiExcluded: Bool
}

public struct NotesBrowseSnapshot: Sendable {
    public let notes: [Note]
    public let folders: [NoteFolder]
    public let trash: [Note]
}

/// One saved snapshot of a note (`note_versions` row).
public struct NoteVersion: Equatable, Sendable, Identifiable {
    public var id, noteId, title, content, kind: String
    public var createdAt: Int64
}

public enum NoteVersionResult: Equatable, Sendable {
    case created(id: String), skipped
}

public enum NoteRestoreResult: Equatable, Sendable {
    case restored(content: String), versionNotFound, noteNotFound
}

/// A reviewed version write failed safely. The transaction leaves the note
/// and its saved history as they were when it acquired the database lock.
public enum NoteVersionWriteError: Error, Equatable, Sendable {
    case noteChanged, targetChanged, alreadyCurrent, copyNotRetained
}

public enum NotesWordMode: String, Sendable { case all, any, phrase }

/// Notes read path (lists, search, verse/chapter lookups with KJV⇄LXX cross-links, trash, daily dates).
/// Writes (create/update/versions) come with the editor milestone (M7).
public final class NotesService: @unchecked Sendable {
    let db: SQLiteConnection
    let now: @Sendable () -> Int64
    let uuid: @Sendable () -> String
    let onChange: @Sendable (_ entity: String, _ id: String, _ op: String) -> Void
    private let idiomSearch = IdiomSearchIndex()

    public init(db: SQLiteConnection, now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) },
                uuid: @escaping @Sendable () -> String = { UUID().uuidString.lowercased() },
                onChange: @escaping @Sendable (_ entity: String, _ id: String, _ op: String) -> Void = { _, _, _ in }) {
        self.db = db; self.now = now; self.uuid = uuid; self.onChange = onChange
    }

    static func i64(_ v: SQLiteValue?) -> Int64? { if case .integer(let i) = v { return i }; if case .real(let d) = v { return Int64(d) }; return nil }

    static func note(_ r: SQLiteRow) -> Note {
        func s(_ k: String) -> String? { r[k]?.string }
        func parse(_ t: String?) -> JSValue? { t.flatMap { try? JSON.parse($0) } }
        return Note(id: s("id")!, type: s("type") ?? "general", title: s("title") ?? "", content: s("content") ?? "", verseRef: s("verse_ref"),
                    color: s("color") ?? "blue", icon: s("icon"), status: s("status"), createdAt: i64(r["created_at"]) ?? 0, updatedAt: i64(r["updated_at"]) ?? 0,
                    tags: parse(s("tags"))?.arrayValue?.compactMap { $0.stringValue?.string } ?? [], importedAt: i64(r["imported_at"]), folderId: s("folder_id"),
                    textId: s("text_id") ?? "kjva", idiomTerm: s("idiom_term"), idiomMeaning: s("idiom_meaning"),
                    idiomAliases: s("idiom_aliases").flatMap { $0.isEmpty ? nil : parse($0)?.arrayValue?.compactMap { $0.stringValue?.string } },
                    idiomAutoVariants: i64(r["idiom_auto_variants"]) == 1, idiomData: s("idiom_data").flatMap { $0.isEmpty ? nil : parse($0) },
                    deletedAt: i64(r["deleted_at"]), pinned: i64(r["pinned"]) == 1, aiExcluded: i64(r["ai_excluded"]) == 1)
    }

    public func all(limit: Int = 200, offset: Int = 0) throws -> [Note] {
        try db.query("SELECT * FROM notes WHERE deleted_at IS NULL ORDER BY updated_at DESC LIMIT ? OFFSET ?", [.integer(Int64(limit)), .integer(Int64(offset))]).map(Self.note)
    }
    public func one(_ id: String) throws -> Note? { try db.query("SELECT * FROM notes WHERE id = ?", [.text(id)]).first.map(Self.note) }
    public func trash() throws -> [Note] { try db.query("SELECT * FROM notes WHERE deleted_at IS NOT NULL ORDER BY deleted_at DESC").map(Self.note) }
    public func folders() throws -> [NoteFolder] {
        try db.query("SELECT * FROM note_folders ORDER BY name COLLATE NOCASE").map { r in
            NoteFolder(id: r["id"]!.string!, name: r["name"]?.string ?? "", parentId: r["parent_id"]?.string, createdAt: Self.i64(r["created_at"]) ?? 0, aiExcluded: Self.i64(r["ai_excluded"]) == 1)
        }
    }

    /// Reads all three lists in one SQLite snapshot. The limit applies to active notes only.
    /// A nonpositive limit returns no active notes.
    public func browseSnapshot(limit: Int = 100_000) throws -> NotesBrowseSnapshot {
        try tx {
            try NotesBrowseSnapshot(notes: all(limit: max(0, limit)), folders: folders(), trash: trash())
        }
    }

    // MARK: search

    /// Legacy query grammar: ASCII letters, digits and apostrophes. Retained for shared conformance.
    public static func cleanWords(_ q: String) -> [String] {
        var out: [String] = [], cur = ""
        for ch in q.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars {
            if ch.isASCII && (ch.properties.isAlphabetic || ("0"..."9").contains(ch) || ch == "'") { cur.unicodeScalars.append(ch) }
            else if !cur.isEmpty { out.append(cur); cur = "" }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }

    /// Native query words retain letters/numbers from every script and attached combining marks.
    /// FTS still owns case/diacritic matching; punctuation never becomes an FTS operator.
    public static func unicodeWords(_ query: String) -> [String] {
        var words: [String] = [], current = ""
        func flush() {
            if !current.isEmpty { words.append(current); current = "" }
        }
        for scalar in query.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
                 .decimalNumber, .letterNumber, .otherNumber:
                current.unicodeScalars.append(scalar)
            case .nonspacingMark, .spacingMark, .enclosingMark:
                if !current.isEmpty { current.unicodeScalars.append(scalar) }
            default:
                if scalar == "'", !current.isEmpty { current.unicodeScalars.append(scalar) }
                else { flush() }
            }
        }
        flush()
        return words
    }

    /// `safeNotesFts`.
    public static func ftsQuery(_ q: String, phrase: Bool, useUnicodeWords: Bool = false) -> String {
        let words = useUnicodeWords ? unicodeWords(q) : cleanWords(q)
        if words.isEmpty { return "" }
        if phrase { return "\"\(words.joined(separator: " "))\"" }
        return words.map { w in
            let alts = BibleText.numberTokenAlternates(w)
            return alts.count > 1 ? "(\(alts.map { "\"\($0)\"*" }.joined(separator: " OR ")))" : "\"\(w)\"*"
        }.joined(separator: " AND ")
    }

    private func untitled<Row: SearchRecord>(_ limit: Int, as type: Row.Type) throws -> [Row] {
        try db.query("""
            SELECT \(Row.projection) FROM notes n
            WHERE (title = '' OR title IS NULL) AND deleted_at IS NULL ORDER BY updated_at DESC LIMIT ?
            """, [.integer(Int64(limit))]).map(Row.read)
    }

    private func idiomMatches(_ query: String, mode: NotesWordMode, useUnicodeWords: Bool) throws -> [Note] {
        let expressions = mode == .any
            ? (useUnicodeWords ? Self.unicodeWords(query) : Self.cleanWords(query)).map { Self.ftsQuery($0, phrase: false, useUnicodeWords: useUnicodeWords) }
            : [Self.ftsQuery(query, phrase: mode == .phrase, useUnicodeWords: useUnicodeWords)]
        let valid = expressions.filter { !$0.isEmpty }
        guard !valid.isEmpty else { return [] }
        let notes = try db.query("SELECT * FROM notes WHERE type = 'idiom' AND deleted_at IS NULL ORDER BY id").map(Self.note)
        let ids = try idiomSearch.matchingIDs(notes: notes, expressions: valid, phrase: mode == .phrase)
        return notes.filter { ids.contains($0.id) }
    }

    /// The default preserves the original shared title/body contract. Native browse surfaces
    /// explicitly opt into separately stored idiom fields and Unicode query words.
    /// Both options are independent; the legacy index and default grammar stay unchanged.
    public func search(_ query: String, limit: Int = 20, mode: NotesWordMode = .all, includeIdiomFields: Bool = false, useUnicodeWords: Bool = false) throws -> [Note] {
        try searchImpl(query, limit: limit, mode: mode, includeIdiomFields: includeIdiomFields,
                       useUnicodeWords: useUnicodeWords, requireCompleteReads: false)
    }

    private func searchImpl<Row: SearchRecord>(_ query: String, limit: Int, mode: NotesWordMode, includeIdiomFields: Bool,
                            useUnicodeWords: Bool, requireCompleteReads: Bool) throws -> [Row] {
        guard limit > 0 else { return [] }
        let words = useUnicodeWords ? Self.unicodeWords(query) : Self.cleanWords(query)
        let includeUntitled = words.contains { $0.lowercased() == "untitled" }
        var rows: [Row] = []
        var seen = Set<String>()
        if mode == .any {
            for term in words {
                let fts = Self.ftsQuery(term, phrase: false, useUnicodeWords: useUnicodeWords)
                if fts.isEmpty { continue }
                let r: [Row] = try searchRows(fts, limit: max(limit * 3, 100), requireCompleteReads: requireCompleteReads)
                for n in r where seen.insert(n.id).inserted { rows.append(n) }
            }
        } else {
            let fts = Self.ftsQuery(query, phrase: mode == .phrase, useUnicodeWords: useUnicodeWords)
            if !fts.isEmpty { rows = try searchRows(fts, limit: limit, requireCompleteReads: requireCompleteReads) }
            seen = Set(rows.map(\.id))
        }
        if includeUntitled { for n in try untitled(limit, as: Row.self) where seen.insert(n.id).inserted { rows.append(n) } }
        let additions = includeIdiomFields ? try idiomMatches(query, mode: mode, useUnicodeWords: useUnicodeWords).filter { seen.insert($0.id).inserted } : []
        if !additions.isEmpty {
            rows += additions.map(Row.project)
            rows.sort { $0.updatedAt == $1.updatedAt ? $0.id < $1.id : $0.updatedAt > $1.updatedAt }
        }
        return Array(rows.prefix(limit))
    }

    private func searchRows<Row: SearchRecord>(_ expression: String, limit: Int, requireCompleteReads: Bool) throws -> [Row] {
        let sql = """
            SELECT \(Row.projection) FROM notes_fts f JOIN notes n ON n.rowid = f.rowid
            WHERE notes_fts MATCH ? AND n.deleted_at IS NULL
            ORDER BY n.updated_at DESC, n.id LIMIT ?
            """
        let parameters: [SQLiteValue] = [.text(expression), .integer(Int64(limit))]
        if requireCompleteReads { return try db.query(sql, parameters).map(Row.read) }
        return (try? db.query(sql, parameters).map(Row.read)) ?? []
    }

    /// Native quick lookup includes idiom fields/Unicode and refuses misleading partial results.
    /// The shared legacy search keeps its original best-effort read contract.
    public func searchNative(_ query: String, limit: Int = 20, mode: NotesWordMode = .all) throws -> [Note] {
        try searchImpl(query, limit: limit, mode: mode, includeIdiomFields: true,
                       useUnicodeWords: true, requireCompleteReads: true)
    }

    /// Match Notes home filters against the full result set without loading note content a second time.
    public func matchingNoteIDs(_ query: String, mode: NotesWordMode = .all, includeIdiomFields: Bool = false, useUnicodeWords: Bool = false) throws -> Set<String> {
        let words = useUnicodeWords ? Self.unicodeWords(query) : Self.cleanWords(query)
        guard !words.isEmpty else { return [] }
        // Like `search`, issue one query per prefix in Any Word mode.
        let expressions = mode == .any
            ? words.map { Self.ftsQuery($0, phrase: false, useUnicodeWords: useUnicodeWords) }
            : [Self.ftsQuery(query, phrase: mode == .phrase, useUnicodeWords: useUnicodeWords)]
        let sql = """
            SELECT n.id FROM notes_fts
            JOIN notes n ON n.rowid = notes_fts.rowid
            WHERE notes_fts MATCH ? AND n.deleted_at IS NULL
            """
        var ids = Set<String>()
        func collect(_ statement: String, _ parameters: [SQLiteValue] = []) throws {
            try Task.checkCancellation()
            try db.visitRows(statement, parameters) { row in
                guard !Task.isCancelled else { return false }
                if let id = row["id"]?.string { ids.insert(id) }
                return true
            }
            try Task.checkCancellation()
        }
        for expression in expressions { try collect(sql, [.text(expression)]) }
        if includeIdiomFields {
            ids.formUnion(try idiomMatches(query, mode: mode, useUnicodeWords: useUnicodeWords).lazy.map(\.id))
        }
        if words.contains(where: { $0.lowercased() == "untitled" }) {
            try collect("SELECT id FROM notes WHERE (title = '' OR title IS NULL) AND deleted_at IS NULL")
        }
        try Task.checkCancellation()
        return ids
    }

    // MARK: verse / chapter (KJV and LXX cross-linked)

    static func tidClause(_ t: String) -> String { t == "kjva" ? "(text_id = 'kjva' OR text_id IS NULL)" : "text_id = 'lxx'" }

    public func byVerse(_ verseRef: String, textId: String = "kjva") throws -> [Note] {
        let parts = verseRef.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        if textId != "kjva" && textId != "lxx" {
            return try db.query("SELECT * FROM notes WHERE verse_ref = ? AND text_id = ? AND deleted_at IS NULL ORDER BY created_at ASC", [.text(verseRef), .text(textId)]).map(Self.note)
        }
        let other = textId == "kjva" ? "lxx" : "kjva"
        let own = try db.query("SELECT * FROM notes WHERE verse_ref = ? AND \(Self.tidClause(textId)) AND deleted_at IS NULL ORDER BY created_at ASC", [.text(verseRef)]).map(Self.note)
        var others: [Note] = []
        if parts.count > 2, let ch = Int(parts[1]), !parts[0].isEmpty, !parts[2].isEmpty {
            var seen = Set<String>()
            for c in ChapterMap.equivalentChapters(parts[0], ch, from: textId, to: other) {
                for n in try db.query("SELECT * FROM notes WHERE verse_ref = ? AND \(Self.tidClause(other)) AND deleted_at IS NULL ORDER BY created_at ASC", [.text("\(parts[0]).\(c).\(parts[2])")]).map(Self.note)
                where seen.insert(n.id).inserted { others.append(n) }
            }
        }
        return Self.stableSort(own + others) { $0.createdAt < $1.createdAt }
    }

    private func chapterNotes<Row: AttachmentRecord>(_ row: Row.Type, _ bookId: String, _ chapter: Int,
                                                       tid: String, param: String? = nil) throws -> [Row] {
        let ref = "\(bookId).\(chapter)", prefix = "\(ref)."
        var params: [SQLiteValue] = [.text(ref), .text(prefix + "%"), .text(prefix + "%.%")]
        if let param { params.append(.text(param)) }
        return try db.query("SELECT \(Row.attachmentColumns) FROM notes WHERE (verse_ref = ? OR (verse_ref LIKE ? AND verse_ref NOT LIKE ?)) AND deleted_at IS NULL AND \(tid)", params).map(Row.readAttachment)
    }

    static func stableSort<Row>(_ a: [Row], _ less: (Row, Row) -> Bool) -> [Row] {
        a.enumerated().sorted { less($0.element, $1.element) || (!less($1.element, $0.element) && $0.offset < $1.offset) }.map(\.element)
    }
    /// `localeCompare` on verse refs (uppercase ids, digits and dots: code-unit order with case-insensitive letters).
    private static func referenceLess<Row: AttachmentRecord>(_ a: Row, _ b: Row) -> Bool {
        (a.verseRef ?? "").uppercased().utf16.lexicographicallyPrecedes((b.verseRef ?? "").uppercased().utf16)
    }

    static func refLess(_ a: Note, _ b: Note) -> Bool { referenceLess(a, b) }

    public func byChapter(_ bookId: String, _ chapter: Int, textId: String = "kjva") throws -> [Note] {
        try chapterRows(Note.self, bookId, chapter, textId: textId)
    }

    private func chapterRows<Row: AttachmentRecord>(_ row: Row.Type, _ bookId: String, _ chapter: Int,
                                                    textId: String) throws -> [Row] {
        if textId != "kjva" && textId != "lxx" {
            let matches = try chapterNotes(row, bookId, chapter, tid: "text_id = ?", param: textId)
            return Self.stableSort(matches, Self.referenceLess)
        }
        let own = try chapterNotes(row, bookId, chapter, tid: Self.tidClause(textId))
        let other = textId == "kjva" ? "lxx" : "kjva"
        var seen = Set(own.map(\.id)), others: [Row] = []
        for c in ChapterMap.equivalentChapters(bookId, chapter, from: textId, to: other) {
            for n in try chapterNotes(row, bookId, c, tid: Self.tidClause(other)) where seen.insert(n.id).inserted { others.append(n) }
        }
        return Self.stableSort(own + others, Self.referenceLess)
    }

    /// Native inspector lookup for single, range and comma-separated attachments.
    func readerAttachments(_ target: ReaderNoteChapter) throws -> [(note: Note, spans: [ReaderNoteChapter.Span])] {
        try readerAttachments(target, as: Note.self)
    }

    func passageNoteKeys(_ source: StudyNotePassage) throws -> [StudyNoteKey] {
        let chapter = ReaderNoteChapter(source.book, source.chapter, source.text)
        let entries = try readerAttachments(chapter, as: StudyNoteKey.self)
        // Preserve the tie order used by attachedNotes and coveringVerses.
        if source.selected.isEmpty {
            return Self.stableSort(entries.map(\.note), Self.referenceLess)
        }
        return Self.stableSort(entries.filter { Self.covers($0.spans, verses: source.selected) }.map(\.note)) {
            $0.createdAt < $1.createdAt
        }
    }

    private static func covers(_ spans: [ReaderNoteChapter.Span], verses: Set<Int>) -> Bool {
        spans.contains { span in
            guard let range = span.range else { return false }
            return verses.contains(where: range.contains)
        }
    }

    private func readerAttachments<Row: AttachmentRecord>(_ target: ReaderNoteChapter, as row: Row.Type)
        throws -> [(note: Row, spans: [ReaderNoteChapter.Span])] {
        let (bookId, chapter, textId) = (target.book, target.chapter, target.text)
        var candidates = try chapterRows(row, bookId, chapter, textId: textId)
        if let boundary = target.boundaryChapter, let edition = target.counterpart {
            candidates += try chapterNotes(row, bookId, boundary, tid: Self.tidClause(edition))
        }
        if PassageAliases.isLetterOfJeremiah(bookId, chapter: chapter), ChapterMap.isKjv(textId) || ChapterMap.isLxx(textId) {
            // Read both historical spellings. Never rewrite attachment or sync identities.
            let aliases = try db.query("SELECT \(Row.attachmentColumns) FROM notes WHERE deleted_at IS NULL AND (verse_ref LIKE '%BAR.6%' OR verse_ref LIKE '%LJE.1%')").map(Row.readAttachment)
            var ids = Set(candidates.map(\.id))
            candidates += aliases.filter { ids.insert($0.id).inserted }
        }
        let multi = try db.query("SELECT \(Row.attachmentColumns) FROM notes WHERE deleted_at IS NULL AND instr(verse_ref, ',') > 0 AND verse_ref LIKE ?",
                                 [.text("%" + bookId + ".%")]).map(Row.readAttachment)
        var seen = Set(candidates.map(\.id))
        candidates += multi.filter { seen.insert($0.id).inserted }
        return candidates.compactMap { note in
            let spans = target.attachments(reference: note.verseRef, textId: note.textId)
            return spans.isEmpty ? nil : (note, spans)
        }
    }

    public func attachedNotes(_ bookId: String, _ chapter: Int, textId: String, verse: Int? = nil) throws -> [Note] {
        if let verse { return try coveringVerses(bookId, chapter, [verse], textId: textId) }
        let matches = try readerAttachments(.init(bookId, chapter, textId)).map(\.note)
        return Self.stableSort(matches, Self.refLess)
    }

    public func coveringVerse(_ bookId: String, _ chapter: Int, _ verse: Int, textId: String) throws -> [Note] {
        try coveringVerses(bookId, chapter, [verse], textId: textId)
    }

    public func coveringVerses(_ bookId: String, _ chapter: Int, _ verses: Set<Int>, textId: String) throws -> [Note] {
        guard !verses.isEmpty else { return [] }
        let matches = try readerAttachments(.init(bookId, chapter, textId))
            .filter { Self.covers($0.spans, verses: verses) }.map(\.note)
        return Self.stableSort(matches) { $0.createdAt < $1.createdAt }
    }

    /// Count each note once, even across overlapping attachments and merged verse rows.
    public func coveringVerseCounts(_ bookId: String, _ chapter: Int, verses: Set<Int>, textId: String) throws -> [Int: Int] {
        guard !verses.isEmpty else { return [:] }
        var counts: [Int: Int] = [:]
        for match in try readerAttachments(.init(bookId, chapter, textId), as: StudyNoteKey.self) {
            let ranges = match.spans.compactMap(\.range)
            for verse in verses where ranges.contains(where: { $0.contains(verse) }) {
                counts[verse, default: 0] += 1
            }
        }
        return counts
    }

    func verseRefs(_ bookId: String, _ chapter: Int, tid: String, param: String? = nil) throws -> [String] {
        let prefix = "\(bookId).\(chapter)."
        var params: [SQLiteValue] = [.text(prefix + "%"), .text(prefix + "%.%")]
        if let param { params.append(.text(param)) }
        return try db.query("SELECT verse_ref FROM notes WHERE verse_ref LIKE ? AND verse_ref NOT LIKE ? AND deleted_at IS NULL AND \(tid)", params).compactMap { $0.values[0].string }
    }

    /// `getChapterCounts` — verse number → note count (for the verse dots).
    public func chapterCounts(_ bookId: String, _ chapter: Int, textId: String = "kjva") throws -> [Int: Int] {
        var refs: [String]
        if textId != "kjva" && textId != "lxx" { refs = try verseRefs(bookId, chapter, tid: "text_id = ?", param: textId) } else {
            refs = try verseRefs(bookId, chapter, tid: Self.tidClause(textId))
            let other = textId == "kjva" ? "lxx" : "kjva"
            for c in ChapterMap.equivalentChapters(bookId, chapter, from: textId, to: other) { refs += try verseRefs(bookId, c, tid: Self.tidClause(other)) }
        }
        var counts: [Int: Int] = [:]
        for r in refs {
            let p = r.split(separator: ".", omittingEmptySubsequences: false)
            if p.count > 2, let v = JSText.parseInt(String(p[2])), v != 0, let iv = Int(exactly: v) { counts[iv, default: 0] += 1 }
        }
        return counts
    }

    // MARK: daily notes

    // A title names a civil day, not an instant. Parse and display with the
    // same fixed Gregorian calendar even if the device changes time zone or
    // uses a Hebrew, Buddhist or other calendar. Today still uses local sunrise.
    private static let titleCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private static func titleFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = titleCalendar
        formatter.timeZone = titleCalendar.timeZone
        formatter.isLenient = false
        formatter.dateFormat = format
        return formatter
    }

    private static let longDate = titleFormatter("MMMM d, yyyy")
    private static let weekdayDate = titleFormatter("EEEE, MMMM d, yyyy")

    private static func titleDate(_ key: String) -> Date? {
        guard key.utf8.count == 10 else { return nil }
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, let year = Int(parts[0]), (1...9999).contains(year),
              let month = Int(parts[1]), (1...12).contains(month),
              let day = Int(parts[2]), (1...31).contains(day),
              let date = titleCalendar.date(from: DateComponents(year: year, month: month, day: day)),
              DailyNoteDay.dateKey(date, calendar: titleCalendar) == key else { return nil }
        return date
    }

    /// Only real calendar days may start a new entry. Older, malformed titles
    /// retain their original storage identities without rolling onto another day.
    public static func isValidDailyDateKey(_ key: String) -> Bool { titleDate(key) != nil }

    /// `dailyNoteDisplayTitle` (dailyNoteUtils.ts) displays Saturday as "Sabbath".
    public static func dailyDisplayTitle(_ dateKey: String) -> String? {
        guard let date = titleDate(dateKey) else { return nil }
        return weekdayDate.string(from: date).replacingOccurrences(of: "Saturday", with: "Sabbath")
    }

    /// `dailyTitleDateKey` ("Daily — 2026-01-09" or the older "Daily — January 9, 2026").
    public static func dailyDateKey(_ title: String) -> String? {
        var s = title
        for p in ["Daily — ", "Journal — "] where s.hasPrefix(p) { s.removeFirst(p.count); break }
        // Keep the legacy ISO identity path, even for an old unrenderable date.
        if s.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil { return s }
        guard let date = longDate.date(from: s) else { return nil }
        return DailyNoteDay.dateKey(date, calendar: titleCalendar)
    }

    public func dailyDates() throws -> [(dateKey: String, noteId: String, length: Int)] {
        var best: [String: (String, Int)] = [:]
        for r in try db.query("SELECT id, title, type, length(content) AS len FROM notes WHERE deleted_at IS NULL AND (type IN ('daily', 'journal') OR title LIKE 'Daily — %' OR title LIKE 'Journal — %')") {
            guard let key = Self.dailyDateKey(r["title"]?.string ?? "") else { continue }
            let len = r["len"]?.int ?? 0
            if best[key] == nil || len > best[key]!.1 { best[key] = (r["id"]!.string!, len) }
        }
        return best.keys.sorted().map { ($0, best[$0]!.0, best[$0]!.1) }
    }

    /// A calendar cell can briefly outlive its index. Never show the content
    /// of a trashed, moved-to-another-day or repurposed note in that cell.
    public func dailyNote(id: String, on key: String) throws -> Note? {
        guard Self.isValidDailyDateKey(key), let value = try one(id), value.deletedAt == nil,
              value.type == "journal" || value.type == "daily"
                 || value.title.hasPrefix("Daily — ") || value.title.hasPrefix("Journal — "),
              Self.dailyDateKey(value.title) == key else { return nil }
        return value
    }

    // MARK: writes (create / update / trash / folders) — same rules and change events as notesService.ts

    public struct Draft: Sendable {
        public var id: String?
        public var type: String?, title: String?, content: String?, verseRef: String?, color: String?, icon: String?
        /// `.some(nil)` = explicitly no status; `nil` = apply the user's default status setting.
        public var status: String??
        public var tags: [String]?, textId: String?, folderId: String?, idiomTerm: String?, idiomMeaning: String?, idiomAliases: [String]?, idiomAutoVariants: Bool?
        public init(id: String? = nil, type: String? = nil, title: String? = nil, content: String? = nil, verseRef: String? = nil, color: String? = nil, icon: String? = nil,
                    status: String?? = nil, tags: [String]? = nil, textId: String? = nil, folderId: String? = nil, idiomTerm: String? = nil, idiomMeaning: String? = nil,
                    idiomAliases: [String]? = nil, idiomAutoVariants: Bool? = nil) {
            self.id = id; self.type = type; self.title = title; self.content = content; self.verseRef = verseRef; self.color = color; self.icon = icon; self.status = status
            self.tags = tags; self.textId = textId; self.folderId = folderId; self.idiomTerm = idiomTerm; self.idiomMeaning = idiomMeaning; self.idiomAliases = idiomAliases
            self.idiomAutoVariants = idiomAutoVariants
        }
    }

    static func t(_ s: String?) -> SQLiteValue { s.map { .text($0) } ?? .null }
    static func jsonArray(_ a: [String]) -> String { JSON.stringify(.array(a.map { .string(JSString($0)) })).string }

    /// `create` — returns the note and whether a note with the caller-chosen id already existed.
    public func create(_ d: Draft, pinned: Bool = false) throws -> (note: Note, existed: Bool) {
        let dateKey = d.type == "daily" ? d.title.flatMap(Self.dailyDateKey) : nil
        let dailyId = dateKey.map { "daily-\($0)" }
        if let id = d.id, try one(id) != nil { return (try one(id)!, true) }
        var id = d.id
        if id == nil {
            if let dailyId, try db.query("SELECT 1 FROM notes WHERE id = ?", [.text(dailyId)]).isEmpty { id = dailyId } else { id = uuid() }
        }
        let n = now()
        var status: String? = d.status ?? nil
        if d.status == nil {
            let raw = try db.query("SELECT value FROM settings WHERE key = ?", [.text("defaultNoteStatus")]).first?.values.first?.string
            let def = raw.flatMap { try? JSON.parse($0) }?.stringValue?.string ?? "none"
            status = !def.isEmpty && def != "none" ? def : nil
        }
        try db.run("""

              INSERT INTO notes (id, type, title, content, verse_ref, color, icon, status, created_at, updated_at, tags, text_id, folder_id, idiom_term, idiom_meaning, idiom_aliases, idiom_auto_variants, pinned)
              VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)

            """, [.text(id!), .text(d.type ?? "general"), Self.t(d.title), .text(d.content ?? ""), Self.t(d.verseRef), .text(d.color ?? "blue"), Self.t(d.icon), Self.t(status),
                  .integer(n), .integer(n), .text(Self.jsonArray(d.tags ?? [])), .text(d.textId ?? "kjva"), Self.t(d.folderId), Self.t(d.idiomTerm), Self.t(d.idiomMeaning),
                  d.idiomAliases.map { .text(Self.jsonArray($0)) } ?? .null, .integer(d.idiomAutoVariants == true ? 1 : 0), .integer(pinned ? 1 : 0)])
        onChange("note", id!, "upsert")
        return (try one(id!)!, false)
    }

    /// Copy the saved document, including edition and idiom metadata. One INSERT…SELECT
    /// reads the current source atomically; stale menus cannot resurrect a trashed note.
    /// The copy owns a fresh identity/timestamps and does not inherit version history.
    public func duplicate(_ sourceID: String) throws -> Note? {
        let id = uuid(), timestamp = now()
        let result = try db.run("""
            INSERT INTO notes (id, type, title, content, verse_ref, color, icon, status,
                created_at, updated_at, tags, imported_at, folder_id, text_id,
                idiom_term, idiom_meaning, idiom_aliases, idiom_auto_variants, idiom_data,
                pinned, ai_excluded)
            SELECT ?, type,
                CASE WHEN COALESCE(title, '') = '' THEN 'Untitled copy' ELSE title || ' copy' END,
                content, verse_ref, color, icon, status, ?, ?, tags, imported_at, folder_id, text_id,
                idiom_term, idiom_meaning, idiom_aliases, idiom_auto_variants, idiom_data,
                pinned, ai_excluded
            FROM notes WHERE id = ? AND deleted_at IS NULL
            """, [.text(id), .integer(timestamp), .integer(timestamp), .text(sourceID)])
        guard result.changes > 0 else { return nil }
        onChange("note", id, "upsert")
        return try one(id)
    }

    public struct Update: Sendable {
        public var title: String?, content: String?, color: String?, icon: String??, status: String??, tags: [String]?
        public var idiomTerm: String?, idiomMeaning: String?, idiomAliases: [String]?, idiomAutoVariants: Bool?, idiomData: JSValue??
        public init(title: String? = nil, content: String? = nil, color: String? = nil, icon: String?? = nil, status: String?? = nil, tags: [String]? = nil,
                    idiomTerm: String? = nil, idiomMeaning: String? = nil, idiomAliases: [String]? = nil, idiomAutoVariants: Bool? = nil, idiomData: JSValue?? = nil) {
            self.title = title; self.content = content; self.color = color; self.icon = icon; self.status = status; self.tags = tags; self.idiomTerm = idiomTerm
            self.idiomMeaning = idiomMeaning; self.idiomAliases = idiomAliases; self.idiomAutoVariants = idiomAutoVariants; self.idiomData = idiomData
        }
    }

    /// Empty strings clear icon/status/idiom fields, as in TypeScript. An editor can supply its
    /// baseline to avoid overwriting a newer saved draft or changing a note already in Trash.
    @discardableResult
    public func update(_ id: String, _ u: Update, ifUnchanged baseline: Note? = nil) throws -> Bool {
        if let baseline, baseline.id != id || baseline.deletedAt != nil { return false }
        return try updateDraftFields(id, u, baseline: baseline.map(NoteDraftBaseline.init(note:)))
    }

    /// Recovery keeps the original compare-and-save baseline across process restarts.
    /// Never substitute the current row for a draft's original baseline.
    @discardableResult
    public func update(_ id: String, _ u: Update, ifUnchangedDraft baseline: NoteDraftBaseline) throws -> Bool {
        guard baseline.noteID == id else { return false }
        return try updateDraftFields(id, u, baseline: baseline)
    }

    private func updateDraftFields(_ id: String, _ u: Update, baseline: NoteDraftBaseline?) throws -> Bool {
        let updated: Bool
        if let fields = baseline?.idiomFields {
            // The savepoint keeps the metadata read and guarded write in one SQLite snapshot.
            // Decode aliases semantically so valid imported JSON whitespace is not a conflict.
            updated = try tx {
                guard let live = try one(id), live.type == "idiom", live.deletedAt == nil,
                      NoteIdiomFields(note: live) == fields else { return false }
                return try writeDraftFields(id, u, baseline: baseline)
            }
        } else {
            updated = try writeDraftFields(id, u, baseline: baseline)
        }
        if updated { onChange("note", id, "upsert") }
        return updated
    }

    private func writeDraftFields(_ id: String, _ u: Update, baseline: NoteDraftBaseline?) throws -> Bool {
        // The legacy SQLite text bridge uses NUL-terminated strings. Refuse an
        // unrepresentable draft before writing rather than commit a truncation.
        if let baseline,
           ([baseline.title, baseline.content, u.title ?? "", u.content ?? "", u.idiomTerm ?? "", u.idiomMeaning ?? ""] + (u.idiomAliases ?? [])).contains(where: { $0.contains("\0") }) || baseline.idiomFields?.containsNull == true {
            return false
        }
        if baseline?.idiomFields != nil, let title = u.title,
           title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        var fields = ["updated_at = ?"], values: [SQLiteValue] = [.integer(now())]
        func nonEmpty(_ s: String?) -> SQLiteValue { (s?.isEmpty ?? true) ? .null : .text(s!) }
        if let v = u.title { fields.append("title = ?"); values.append(.text(v)) }
        if let v = u.content { fields.append("content = ?"); values.append(.text(v)) }
        if let v = u.color { fields.append("color = ?"); values.append(.text(v)) }
        if let v = u.icon { fields.append("icon = ?"); values.append(nonEmpty(v)) }
        if let v = u.status { fields.append("status = ?"); values.append(nonEmpty(v)) }
        if let v = u.tags { fields.append("tags = ?"); values.append(.text(Self.jsonArray(v))) }
        if let v = u.idiomTerm { fields.append("idiom_term = ?"); values.append(nonEmpty(v)) }
        if let v = u.idiomMeaning { fields.append("idiom_meaning = ?"); values.append(nonEmpty(v)) }
        if let v = u.idiomAliases { fields.append("idiom_aliases = ?"); values.append(v.isEmpty ? .null : .text(Self.jsonArray(v))) }
        if let v = u.idiomAutoVariants { fields.append("idiom_auto_variants = ?"); values.append(.integer(v ? 1 : 0)) }
        if let v = u.idiomData { fields.append("idiom_data = ?"); values.append(v.map { .text(JSON.stringify($0).string) } ?? .null) }
        values.append(.text(id))
        var condition = "id = ?"
        if let baseline {
            condition += " AND deleted_at IS NULL AND updated_at = ? AND COALESCE(title, '') = ? AND COALESCE(content, '') = ?"
            values += [.integer(baseline.updatedAt), .text(baseline.title), .text(baseline.content)]
        }
        let updated = try db.run("UPDATE notes SET \(fields.joined(separator: ", ")) WHERE \(condition)", values)
        return updated.changes > 0
    }

    /// Finalize a note only if its last confirmed persisted state still matches. The transaction
    /// keeps another writer from editing or changing the note's type between the decision and write.
    @discardableResult
    public func finalizeUnchanged(_ baseline: Note, format: NoteFinalize.NameFormat = .long) throws -> NoteFinalize.Action {
        guard baseline.deletedAt == nil else { return .none }
        let action = NoteFinalize.action(for: baseline, format: format)
        guard action != .none else { return .none }
        try db.exec("BEGIN IMMEDIATE")
        do {
            guard try one(baseline.id) == baseline else {
                try db.exec("ROLLBACK")
                return .none
            }
            switch action {
            case .trash:
                try db.run("UPDATE notes SET deleted_at = ? WHERE id = ?", [.integer(now()), .text(baseline.id)])
            case .name(let title):
                try db.run("UPDATE notes SET title = ?, updated_at = ? WHERE id = ?", [.text(title), .integer(now()), .text(baseline.id)])
            case .none: break
            }
            try db.exec("COMMIT")
        } catch {
            try? db.exec("ROLLBACK")
            throw error
        }
        onChange("note", baseline.id, action == .trash ? "delete" : "upsert")
        return action
    }

    public func setAiExcluded(_ noteId: String, _ excluded: Bool) throws {
        try db.run("UPDATE notes SET ai_excluded = ? WHERE id = ?", [.integer(excluded ? 1 : 0), .text(noteId)])
        onChange("note", noteId, "upsert")
    }

    public enum ImportOutcome: Equatable, Sendable { case created(String), updated(String) }

    /// Imports one Markdown file as the iPhone Notes "Import" does (NotesHomePage.importMarkdown): a file whose
    /// `berean_id` names an existing (not trashed) note updates it; anything else becomes a new note. The file
    /// name minus .md/.markdown/.txt is the fallback title. `ai_excluded: true` is applied, never cleared.
    @discardableResult
    public func importMarkdown(_ text: String, fileName: String) throws -> ImportOutcome {
        var base = fileName
        for ext in [".md", ".markdown", ".txt"] where base.lowercased().hasSuffix(ext) { base = String(base.dropLast(ext.count)); break }
        let p = NoteMarkdownFile.parse(text, fallbackTitle: base)
        if let id = p.bereanId, let existing = try one(id), existing.deletedAt == nil {
            _ = try update(existing.id, .init(title: p.title, content: p.content, color: p.color, icon: p.icon.map { .some($0) }, tags: p.tags))
            if p.aiExcluded == true { try setAiExcluded(existing.id, true) }
            return .updated(existing.id)
        }
        let note = try create(.init(type: p.type, title: p.title, content: p.content, verseRef: p.verseRef, color: p.color, icon: p.icon, tags: p.tags)).note
        if p.aiExcluded == true { try setAiExcluded(note.id, true) }
        return .created(note.id)
    }

    // MARK: version history (createVersion / getVersions / restoreVersion in notesService.ts)

    /// Snapshots a note unless the content equals its latest snapshot. `kind`: auto, manual (pre-restore is internal).
    @discardableResult
    public func createVersion(noteId: String, title: String, content: String, kind: String = "auto") throws -> NoteVersionResult {
        if let last = try db.query("SELECT content FROM note_versions WHERE note_id = ? ORDER BY created_at DESC LIMIT 1", [.text(noteId)]).first,
           last.values[0].string == content { return .skipped }
        let copy = try insertVersion(noteId: noteId, title: title, content: content, kind: kind)
        try pruneVersions(noteId)
        onChange("note_version", copy.id, "upsert")
        return .created(id: copy.id)
    }

    public func versions(of noteId: String) throws -> [NoteVersion] {
        try db.query("SELECT * FROM note_versions WHERE note_id = ? ORDER BY created_at DESC", [.text(noteId)]).map { r in
            NoteVersion(id: r["id"]?.string ?? "", noteId: r["note_id"]?.string ?? "", title: r["title"]?.string ?? "",
                        content: r["content"]?.string ?? "", kind: r["kind"]?.string ?? "", createdAt: Self.i64(r["created_at"]) ?? 0)
        }
    }

    /// Validate with SQLite's byte comparison under the write lock. Timestamps
    /// can tie and Swift String equality folds canonically equivalent spellings.
    private func requireReviewedNote(_ note: Note) throws {
        guard note.deletedAt == nil,
              ![note.id, note.type, note.title, note.content, note.textId].contains(where: { $0.contains("\0") }),
              try !db.query("""
                  SELECT 1 FROM notes WHERE id = ? AND deleted_at IS NULL AND updated_at = ?
                    AND type = ? AND COALESCE(text_id, 'kjva') = ? COLLATE BINARY
                    AND COALESCE(title, '') = ? COLLATE BINARY AND content = ? COLLATE BINARY
                  """, [.text(note.id), .integer(note.updatedAt), .text(note.type),
                        .text(note.textId), .text(note.title), .text(note.content)]).isEmpty
        else { throw NoteVersionWriteError.noteChanged }
    }

    private func hasExactVersion(_ version: NoteVersion) throws -> Bool {
        guard ![version.id, version.noteId, version.title, version.content, version.kind]
            .contains(where: { $0.contains("\0") }) else { return false }
        return try !db.query("""
            SELECT 1 FROM note_versions WHERE id = ? AND note_id = ? AND created_at = ?
              AND kind = ? COLLATE BINARY AND COALESCE(title, '') = ? COLLATE BINARY AND content = ? COLLATE BINARY
            """, [.text(version.id), .text(version.noteId), .integer(version.createdAt),
                  .text(version.kind), .text(version.title), .text(version.content)]).isEmpty
    }

    private func insertVersion(noteId: String, title: String?, content: String?, kind: String) throws -> NoteVersion {
        let id = uuid(), at = now()
        try db.run("INSERT INTO note_versions (id, note_id, title, content, kind, created_at) VALUES (?, ?, ?, ?, ?, ?)",
                   [.text(id), .text(noteId), Self.t(title), Self.t(content), .text(kind), .integer(at)])
        return NoteVersion(id: id, noteId: noteId, title: title ?? "", content: content ?? "", kind: kind, createdAt: at)
    }

    /// A manual history action reviews the saved body, unlike an autosave
    /// which may snapshot a caller-supplied draft. Publish only after commit.
    @discardableResult
    public func createVersion(ifUnchanged note: Note) throws -> NoteVersionResult {
        try db.exec("BEGIN IMMEDIATE")
        var committed = false
        defer { if !committed { try? db.exec("ROLLBACK") } }
        try requireReviewedNote(note)
        // Any exact copy at the newest timestamp qualifies, regardless of tie order.
        let match = try db.query("""
            SELECT 1 FROM note_versions WHERE note_id = ? AND created_at =
                (SELECT MAX(created_at) FROM note_versions WHERE note_id = ?)
              AND content = ? COLLATE BINARY LIMIT 1
            """, [.text(note.id), .text(note.id), .text(note.content)])
        guard match.isEmpty else { return .skipped }
        let copy = try insertVersion(noteId: note.id, title: note.title, content: note.content, kind: "manual")
        try pruneVersions(note.id)
        guard try hasExactVersion(copy) else { throw NoteVersionWriteError.copyNotRetained }
        try db.exec("COMMIT")
        committed = true
        onChange("note_version", copy.id, "upsert")
        return .created(id: copy.id)
    }

    /// Explicit restore and Undo use the exact target and baseline reviewed,
    /// not just a note ID and a version ID that may now refer to other data.
    @discardableResult
    public func restoreVersion(_ version: NoteVersion, ifUnchanged note: Note) throws -> NoteRestoreResult {
        try restoreVersion(noteId: note.id, versionId: version.id, reviewing: (note, version))
    }

    /// Restores a version's content, first snapshotting the current content as `pre-restore` so it can be undone.
    @discardableResult
    public func restoreVersion(noteId: String, versionId: String) throws -> NoteRestoreResult {
        try restoreVersion(noteId: noteId, versionId: versionId, reviewing: nil)
    }

    private func restoreVersion(noteId: String, versionId: String,
                                reviewing: (note: Note, version: NoteVersion)?) throws -> NoteRestoreResult {
        try db.exec("BEGIN IMMEDIATE")
        var committed = false
        defer { if !committed { try? db.exec("ROLLBACK") } }

        if let reviewing {
            try requireReviewedNote(reviewing.note)
            guard reviewing.version.noteId.utf8.elementsEqual(noteId.utf8),
                  try hasExactVersion(reviewing.version) else { throw NoteVersionWriteError.targetChanged }
            // The legacy no-change rule uses canonical String equality. Reject
            // that case explicitly so it can never bypass the safety copy.
            guard reviewing.note.content != reviewing.version.content else { throw NoteVersionWriteError.alreadyCurrent }
        }
        guard let ver = try db.query("SELECT note_id, content FROM note_versions WHERE id = ?", [.text(versionId)]).first else {
            return .versionNotFound
        }
        guard let cur = try db.query("SELECT title, content FROM notes WHERE id = ? AND deleted_at IS NULL", [.text(noteId)]).first else {
            return .noteNotFound
        }
        guard ver["note_id"]?.string == noteId else { return .versionNotFound }

        let content = ver["content"]?.string
        var safety: NoteVersion?
        if cur["content"]?.string != content {
            safety = try insertVersion(noteId: noteId, title: cur["title"]?.string,
                                       content: cur["content"]?.string, kind: "pre-restore")
        }
        let updatedAt = now()
        try db.run("UPDATE notes SET content = ?, updated_at = ? WHERE id = ?", [Self.t(content), .integer(updatedAt), .text(noteId)])
        try pruneVersions(noteId)
        if let reviewing {
            // Pruning, a tied timestamp, or an incorrect device clock must not
            // leave a successful restore without its original, recoverable body.
            guard let safety, try hasExactVersion(safety) else { throw NoteVersionWriteError.copyNotRetained }
            var restored = reviewing.note
            restored.content = reviewing.version.content
            restored.updatedAt = updatedAt
            try requireReviewedNote(restored)
        }
        try db.exec("COMMIT")
        committed = true
        if let safety { onChange("note_version", safety.id, "upsert") }
        onChange("note", noteId, "upsert")
        return .restored(content: content ?? "")
    }

    /// Keep everything from the last 7 days, then one (newest) per UTC day, always the newest and manual /
    /// pre-restore snapshots — capped at 50 in all.
    func pruneVersions(_ noteId: String) throws {
        let rows = try db.query("SELECT id, kind, created_at FROM note_versions WHERE note_id = ? ORDER BY created_at DESC", [.text(noteId)])
        guard rows.count > 50 else { return }
        let weekAgo = now() - 7 * 24 * 60 * 60 * 1000
        var keep = Set<String>(), seenDay = Set<String>()
        for (i, r) in rows.enumerated() {
            let id = r["id"]?.string ?? "", kind = r["kind"]?.string ?? "", at = Self.i64(r["created_at"]) ?? 0
            if i == 0 || kind == "manual" || kind == "pre-restore" || at >= weekAgo { keep.insert(id); continue }
            let day = String(JSDate.isoString(at).prefix(10))
            if seenDay.insert(day).inserted { keep.insert(id) }
        }
        let finalKeep = Set(rows.compactMap { $0["id"]?.string }.filter { keep.contains($0) }.prefix(50))
        let toDelete = rows.compactMap { $0["id"]?.string }.filter { !finalKeep.contains($0) }
        if !toDelete.isEmpty {
            try db.run("DELETE FROM note_versions WHERE id IN (\(Array(repeating: "?", count: toDelete.count).joined(separator: ", ")))", toDelete.map { .text($0) })
        }
    }

    /// Soft delete (Trash).
    public func delete(_ id: String) throws {
        try db.run("UPDATE notes SET deleted_at = ? WHERE id = ?", [.integer(now()), .text(id)])
        onChange("note", id, "delete")
    }

    /// Restore from Trash (into root if its folder no longer exists).
    @discardableResult
    public func restore(_ id: String) throws -> Bool {
        guard let row = try db.query("SELECT folder_id FROM notes WHERE id = ?", [.text(id)]).first else { return false }
        var folder = row.values[0].string
        if let f = folder, try db.query("SELECT 1 FROM note_folders WHERE id = ?", [.text(f)]).isEmpty { folder = nil }
        try db.run("UPDATE notes SET deleted_at = NULL, folder_id = ? WHERE id = ?", [Self.t(folder), .text(id)])
        onChange("note", id, "upsert")
        return true
    }

    // MARK: folders and trash — folderDelete / folderDeleteDeep / folderSetParent / purgeTrashItem / emptyTrash

    /// Deletes a folder: its subfolders move up to its parent and its notes move to the root.
    public func deleteFolder(_ id: String) throws {
        let parent = try db.query("SELECT parent_id FROM note_folders WHERE id = ?", [.text(id)]).first?["parent_id"]?.string
        try tx {
            try db.run("UPDATE note_folders SET parent_id = ? WHERE parent_id = ?", [Self.t(parent), .text(id)])
            try db.run("UPDATE notes SET folder_id = NULL WHERE folder_id = ?", [.text(id)])
            try db.run("DELETE FROM note_folders WHERE id = ?", [.text(id)])
        }
        onChange("note_folder", id, "delete")
    }

    /// Deletes a folder and everything in it: descendant folders are removed and their notes go to Trash.
    @discardableResult
    public func deleteFolderDeep(_ id: String) throws -> [String] {
        var trashed: [String] = []
        try tx {
            var children: [String?: [String]] = [:]
            for r in try db.query("SELECT id, parent_id FROM note_folders") { children[r["parent_id"]?.string, default: []].append(r["id"]?.string ?? "") }
            var stack = [id], toDelete: [String] = []
            var seen = Set<String>()
            while let cur = stack.popLast() {
                guard seen.insert(cur).inserted else { throw FolderChangeError.invalidHierarchy }
                toDelete.append(cur)
                stack += children[cur] ?? []
            }
            let n = now()
            for fid in toDelete {
                trashed += try db.query("SELECT id FROM notes WHERE folder_id = ? AND deleted_at IS NULL", [.text(fid)]).compactMap { $0["id"]?.string }
                try db.run("UPDATE notes SET deleted_at = ? WHERE folder_id = ?", [.integer(n), .text(fid)])
                try db.run("DELETE FROM note_folders WHERE id = ?", [.text(fid)])
            }
        }
        onChange("note_folder", id, "delete")
        if !trashed.isEmpty { onChange("note", "", "bulk") }
        return trashed
    }

    /// Nests a folder; refuses a move that would create a cycle.
    @discardableResult
    public func setFolderParent(_ id: String, _ parentId: String?) throws -> Bool {
        let moved = try tx {
            var seen: Set<String> = [id]
            var cur = parentId
            while let c = cur {
                guard seen.insert(c).inserted,
                      let row = try db.query("SELECT parent_id FROM note_folders WHERE id = ?", [.text(c)]).first else { return false }
                cur = row["parent_id"]?.string
            }
            return try db.run("UPDATE note_folders SET parent_id = ? WHERE id = ?", [Self.t(parentId), .text(id)]).changes == 1
        }
        guard moved else { return false }
        onChange("note_folder", id, "upsert")
        return true
    }

    /// Permanently deletes one trashed note (and its versions / collapse state).
    @discardableResult
    public func purgeTrashItem(_ id: String) throws -> Bool {
        guard let r = try db.query("SELECT deleted_at FROM notes WHERE id = ?", [.text(id)]).first, Self.i64(r["deleted_at"]) != nil else { return false }
        for t in ["note_versions", "note_heading_collapse", "note_thread_collapse"] { try db.run("DELETE FROM \(t) WHERE note_id = ?", [.text(id)]) }
        try db.run("DELETE FROM notes WHERE id = ?", [.text(id)])
        onChange("note", id, "delete")
        return true
    }

    @discardableResult
    public func emptyTrash() throws -> [String] {
        let ids = try db.query("SELECT id FROM notes WHERE deleted_at IS NOT NULL").compactMap { $0["id"]?.string }
        try tx {
            for id in ids {
                for t in ["note_versions", "note_heading_collapse", "note_thread_collapse"] { try db.run("DELETE FROM \(t) WHERE note_id = ?", [.text(id)]) }
                try db.run("DELETE FROM notes WHERE id = ?", [.text(id)])
            }
        }
        onChange("note", "", "bulk")
        return ids
    }

    func tx<T>(_ body: () throws -> T) throws -> T {
        let name = "ns_\(UInt32.random(in: 0...UInt32.max))"
        try db.exec("SAVEPOINT \(name)")
        do {
            let result = try body()
            try db.exec("RELEASE \(name)")
            return result
        } catch {
            try? db.exec("ROLLBACK TO \(name)")
            try? db.exec("RELEASE \(name)")
            throw error
        }
    }

    /// The system folder a note belongs to when not filed in a user folder (noteMovability.ts `systemFolderOf`).
    public static func systemFolder(_ n: Note) -> String? {
        if n.tags.contains("biblegateway") { return "biblegateway" }
        if n.tags.contains("esword") { return "esword" }
        if n.type == "daily" || n.type == "journal" || n.title.hasPrefix("Daily — ") || n.title.hasPrefix("Journal — ") { return "daily" }
        if n.verseRef != nil || n.type == "verse" { return "verse" }
        return nil
    }

    public func createFolder(_ name: String, parentId: String? = nil) throws -> String {
        let id = uuid()
        try db.run("INSERT INTO note_folders (id, name, parent_id, created_at) VALUES (?, ?, ?, ?)", [.text(id), .text(name.isEmpty ? "New Folder" : name), Self.t(parentId), .integer(now())])
        onChange("note_folder", id, "upsert")
        return id
    }
    public func renameFolder(_ id: String, to name: String) throws {
        try db.run("UPDATE note_folders SET name = ? WHERE id = ?", [.text(name), .text(id)]); onChange("note_folder", id, "upsert")
    }
    public func setFolder(_ noteId: String, _ folderId: String?) throws {
        try db.run("UPDATE notes SET folder_id = ? WHERE id = ?", [Self.t(folderId), .text(noteId)]); onChange("note", noteId, "upsert")
    }
    public func setPinned(_ noteId: String, _ pinned: Bool) throws {
        try db.run("UPDATE notes SET pinned = ? WHERE id = ?", [.integer(pinned ? 1 : 0), .text(noteId)]); onChange("note", noteId, "upsert")
    }
}

/// Quick-open scope shared by the Mac palette and iPhone Go.
public enum StickyQuery {
    public static func filter(_ input: String) -> String? {
        let words = input.split(whereSeparator: { $0.isWhitespace })
        guard let first = words.first, ["sti", "stic", "stick", "sticky", "stickies", "pinned"].contains(first.lowercased()),
              words.count == 1 || ["sticky", "stickies", "pinned"].contains(first.lowercased()) else { return nil }
        let skip = words.count > 1 && words[1].lowercased() == "notes" ? 2 : 1
        return words.dropFirst(skip).joined(separator: " ")
    }
}

extension NotesService {
    /// Filter before limiting so older pins can still be found in large libraries.
    public func stickyNotes(matching filter: String, limit: Int = 6) throws -> [Note] {
        try stickyRows(matching: filter, limit: limit)
    }

    private func stickyRows<Row: SearchRecord>(matching filter: String, limit: Int) throws -> [Row] {
        guard limit > 0 else { return [] }
        let order = " ORDER BY updated_at DESC, id ASC LIMIT ?"
        let scope = " FROM notes n WHERE pinned = 1 AND deleted_at IS NULL"
        if filter.isEmpty {
            return try db.query("SELECT " + Row.projection + scope + order, [.integer(Int64(limit))]).map(Row.read)
        }
        // Keep matching literal (even for % and _) and avoid loading nonmatching note bodies.
        let fields = "lower(coalesce(title,'') || ' ' || coalesce(content,''))"
        let words = filter.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard words.count <= 64 else { return [] }
        let matches = words.map { _ in " AND instr(\(fields),lower(?)) > 0" }.joined()
        return try db.query("SELECT " + Row.projection + scope + matches + order, words.map { .text($0) } + [.integer(Int64(limit))]).map(Row.read)
    }
}

/// All quick results follow the same ranking, untitled fallback and idiom
/// handling as full Notes search. SQL columns come only from these two types.
private protocol SearchRecord {
    var id: String { get }
    var updatedAt: Int64 { get }
    static var projection: String { get }
    static func read(_ row: SQLiteRow) -> Self
    static func project(_ note: Note) -> Self
}

extension Note: SearchRecord {
    fileprivate static var projection: String { "n.*" }
    fileprivate static func read(_ row: SQLiteRow) -> Note { NotesService.note(row) }
    fileprivate static func project(_ note: Note) -> Note { note }
}

extension QuickNoteHit: SearchRecord {
    fileprivate static var projection: String { "n.id,n.updated_at,n.title,n.type,n.tags,n.pinned,n.text_id" }
    fileprivate static func read(_ row: SQLiteRow) -> Self { Self(NotesService.note(row)) }
    fileprivate static func project(_ note: Note) -> Self { Self(note) }
}

extension NotesService {
    /// Return and a typed command only need IDs and titles. Enrich at most
    /// one visible page and discard each original document before the next.
    public func quickNotes(_ query: String, sticky: Bool = false, limit: Int = 6,
                           detail: QuickNoteDetail = .excerpt) throws -> [QuickNoteHit] {
        try Task.checkCancellation()
        guard limit > 0 else { return [] }
        let count = min(50, limit)
        return try tx {
            var hits: [QuickNoteHit] = sticky
                ? try stickyRows(matching: query, limit: count)
                : try searchImpl(query, limit: count, mode: .all, includeIdiomFields: true,
                                 useUnicodeWords: true, requireCompleteReads: true)
            try Task.checkCancellation()
            guard detail != .title, !hits.isEmpty else { return hits }
            let terms = NotePreviewWindow.terms(query)
            let ids = Self.jsonArray(hits.map(\.id))
            try db.visitRows("""
                SELECT n.id, n.type, n.content, n.idiom_term, n.idiom_aliases, n.idiom_meaning
                FROM json_each(?) item CROSS JOIN notes n ON n.id = item.value
                WHERE n.deleted_at IS NULL
                """, [.text(ids)]) { row in
                    guard !Task.isCancelled else { return false }
                    if let id = row["id"]?.string, let index = hits.firstIndex(where: { $0.id == id }) {
                        hits[index].preview = QuickNotePreview(Self.note(row), terms: terms, browse: detail == .browse)
                    }
                    return true
                }
            try Task.checkCancellation()
            return hits
        }
    }
}

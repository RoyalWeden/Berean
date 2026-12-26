import Foundation
import BereanCore
import BereanReference
import BereanSQLite
import BereanText

/// Strong's lexicon lookups — port of src/platform/services/lexiconService.ts (same SQL).
public struct LexiconEntry: Equatable, Sendable {
    public var strongsNum: String, lemma: String, transliteration: String, pronunciation: String
    public var gloss: String, definition: String, derivation: String, extendedDef: String, occurrences: Int
}
public struct LexiconRelated: Equatable, Sendable { public var strongsNum: String, lemma: String, transliteration: String, gloss: String }
public struct LexiconOccurrencePage: Equatable, Sendable {
    public struct Row: Equatable, Sendable { public var bookId: String, chapter: Int, verseNum: Int, text: String }
    public var rows: [Row]
    public var hasMore: Bool
}

/// One verse carrying a Strong's number, with the word positions to highlight (`LexiconOccurrence`).
public struct LexiconOccurrence: Equatable, Sendable {
    public var bookId: String, chapter: Int, verseNum: Int, text: String, textTagged: String?, textId: String
    public var matchWordIndices: [Int]
}

public struct LexiconEntrySnapshot: Equatable, Sendable {
    public let entry: LexiconEntry
    public let previous: String?
    public let next: String?
    public let related: [LexiconRelated]
    public let occurrences: [LexiconOccurrence]
    public let truncated: Bool
}

public enum LexiconSnapshotError: Error, Equatable, Sendable {
    case invalidStrongsID(String)
    case unavailableCorpus(String)
    case missingOccurrence(text: String, book: String, chapter: Int, verse: Int)
}

public actor LexiconService {
    private let lexiconPath: @Sendable (Character) -> String?   // "H" / "G"
    private let textPath: @Sendable (String) -> String?
    private var open: [String: SQLiteConnection] = [:]
    private var foldedIndex: [Character: [(id: String, folded: String)]] = [:]
    static let occurrenceTexts: [Character: [String]] = ["H": ["kjva"], "G": ["kjva", "lxx"]]
    static let pageMax = 50

    public init(lexiconPath: @escaping @Sendable (Character) -> String?, textPath: @escaping @Sendable (String) -> String?) {
        self.lexiconPath = lexiconPath; self.textPath = textPath
    }

    private func connection(_ path: String?) -> SQLiteConnection? {
        guard let path else { return nil }
        return try? openConnection(path)
    }

    private func openConnection(_ path: String) throws -> SQLiteConnection {
        if let c = open[path] { return c }
        let c = try SQLiteConnection(readOnlyPath: path)
        open[path] = c
        return c
    }
    private func lexicon(_ lang: Character) -> SQLiteConnection? { connection(lexiconPath(lang)) }

    static func mapEntry(_ r: SQLiteRow) -> LexiconEntry {
        func s(_ k: String) -> String { r[k]?.string ?? "" }
        return LexiconEntry(strongsNum: s("strongs_id"), lemma: s("word"), transliteration: s("transliteration"), pronunciation: s("pronunciation"),
                            gloss: s("short_def"), definition: s("full_def"), derivation: s("derivation"), extendedDef: s("bdb_def"),
                            occurrences: r["occurrence_count"]?.int ?? 0)
    }

    static func normalizedId(_ s: String) -> String { JSText.upper(JSText.trim(s)) }

    /// `getEntry`.
    public func entry(_ strongsNum: String) -> LexiconEntry? {
        let num = Self.normalizedId(strongsNum)
        guard let lang = num.first, lang == "H" || lang == "G", let db = lexicon(lang) else { return nil }
        return try? readEntry(num, in: db)
    }

    private func readEntry(_ id: String, in db: SQLiteConnection) throws -> LexiconEntry? {
        try db.query("SELECT * FROM entries WHERE strongs_id = ?", [.text(id)]).first.map(Self.mapEntry)
    }

    /// Find the nearest existing entries in the same lexicon, ordered by Strong's number.
    public func adjacentEntries(_ strongsNum: String) -> (previous: String?, next: String?) {
        let id = Self.normalizedId(strongsNum)
        guard let language = id.first, language == "H" || language == "G",
              let number = Int64(id.dropFirst().prefix(while: \.isNumber)),
              let db = lexicon(language) else { return (nil, nil) }
        return (try? neighbor(id, number: number, in: db, before: true),
                try? neighbor(id, number: number, in: db, before: false))
    }

    private func neighbor(_ id: String, number: Int64, in db: SQLiteConnection, before: Bool) throws -> String? {
        let comparison = before ? "<" : ">"
        let direction = before ? "DESC" : "ASC"
        let sql = """
            SELECT strongs_id FROM entries
            WHERE (CAST(SUBSTR(strongs_id, 2) AS INTEGER), strongs_id) \(comparison) (?, ?)
            ORDER BY CAST(SUBSTR(strongs_id, 2) AS INTEGER) \(direction), strongs_id \(direction)
            LIMIT 1
            """
        return try db.query(sql, [.integer(number), .text(id)]).first?["strongs_id"]?.string
    }

    /// `getRelated` — entries whose derivation cites this one (Hebrew: bare number as a whole token).
    public func related(_ strongsNum: String) -> [LexiconRelated] {
        let num = Self.normalizedId(strongsNum)
        guard let lang = num.first, lang == "H" || lang == "G", let db = lexicon(lang) else { return [] }
        return (try? readRelated(num, in: db)) ?? []
    }

    private func readRelated(_ num: String, in db: SQLiteConnection) throws -> [LexiconRelated] {
        let sql = "SELECT strongs_id, word, transliteration, short_def, derivation FROM entries WHERE derivation LIKE ? AND strongs_id != ? LIMIT ?"
        let rows: [SQLiteRow]
        if num.hasPrefix("H") {
            var bare = String(num.dropFirst())
            while bare.count > 1, bare.first == "0", let second = bare.dropFirst().first, second.isASCII, second.isNumber { bare.removeFirst() }
            guard !bare.isEmpty else { return [] }
            let candidates = try db.query(sql, [.text("%\(bare)%"), .text(num), .integer(400)])
            rows = Array(candidates.filter { r in
                guard let d = r["derivation"]?.string, !d.isEmpty else { return false }
                return Self.containsWholeNumber(d, bare)
            }.prefix(12))
        } else {
            rows = try db.query(sql, [.text("%\(num)%"), .text(num), .integer(12)])
        }
        return rows.map { r in
            LexiconRelated(strongsNum: r["strongs_id"]?.string ?? "", lemma: r["word"]?.string ?? "",
                           transliteration: r["transliteration"]?.string ?? "", gloss: r["short_def"]?.string ?? "")
        }
    }

    /// Load an entry and its complete requested corpus scope. A nil result means the entry is absent.
    /// A quick limit keeps the existing inspector sampling rules, including a per-edition limit.
    public func loadEntrySnapshot(_ strongsNum: String, quickLimit: Int? = nil) throws -> LexiconEntrySnapshot? {
        try snapshot(strongsNum, quickLimit: quickLimit, suggestPositions: true)
    }

    /// For clients that locate words directly in the rendered tags. The corpus and
    /// ordering are identical, but `matchWordIndices` is empty. This avoids a
    /// second, unrelated pass through every verse to guess positions from a gloss.
    public func loadTaggedEntrySnapshot(_ strongsNum: String, quickLimit: Int? = nil) throws -> LexiconEntrySnapshot? {
        try snapshot(strongsNum, quickLimit: quickLimit, suggestPositions: false)
    }

    private func snapshot(_ strongsNum: String, quickLimit: Int?, suggestPositions: Bool) throws -> LexiconEntrySnapshot? {
        try Task.checkCancellation()
        let id = Self.normalizedId(strongsNum)
        guard let lang = id.first, let editions = Self.occurrenceTexts[lang],
              let number = Int64(id.dropFirst().prefix(while: \.isNumber)) else {
            throw LexiconSnapshotError.invalidStrongsID(id)
        }
        guard let path = lexiconPath(lang) else { throw LexiconSnapshotError.unavailableCorpus(String(lang)) }
        let db = try openConnection(path)
        let entry = try readEntry(id, in: db)
        try Task.checkCancellation()
        guard let entry else { return nil }

        let previous = try neighbor(id, number: number, in: db, before: true)
        let next = try neighbor(id, number: number, in: db, before: false)
        let related = try readRelated(id, in: db)
        let gloss = suggestPositions ? VerseDisplay.glossWords(entry.gloss) : []
        let rows: [LexiconOccurrence]
        let truncated: Bool
        if let quickLimit {
            (rows, truncated) = try readOccurrenceBatch(id, editions: editions, scope: nil, quickLimit: quickLimit,
                                                       strict: true, suggestPositions: suggestPositions, gloss: { gloss })
        } else {
            rows = try readAllOccurrences(id, editions: editions, gloss: gloss, strict: true, suggestPositions: suggestPositions)
            truncated = false
        }
        try Task.checkCancellation()
        return LexiconEntrySnapshot(entry: entry, previous: previous, next: next, related: related,
                                    occurrences: rows, truncated: truncated)
    }

    /// `/(^|[^0-9])<bare>(?![0-9])/` with `bare` matched literally (TypeScript interpolates it unescaped;
    /// identical for the digit strings real ids produce).
    static func containsWholeNumber(_ hay: String, _ bare: String) -> Bool {
        let h = Array(hay.utf16), b = Array(bare.utf16)
        guard b.count <= h.count else { return false }
        func digit(_ c: UInt16) -> Bool { (0x30...0x39).contains(c) }
        for i in 0...(h.count - b.count) where Array(h[i..<(i + b.count)]) == b {
            if (i == 0 || !digit(h[i - 1])) && (i + b.count == h.count || !digit(h[i + b.count])) { return true }
        }
        return false
    }

    /// `search` — gloss/definition search over one or both lexicons (30 per lexicon).
    /// Transliteration spelling as people type it: no accents or breathing marks, ç → s, ᵉ → e, and the vowel letters
    /// Strong's writes after long vowels dropped ("shâlôwm" → "shalom", "cheçed" → "chesed", "bᵉrîyth" → "berith").
    public static func foldTransliteration(_ s: String) -> String {
        var t = s.lowercased().replacingOccurrences(of: "ç", with: "s").replacingOccurrences(of: "ᵉ", with: "e")
        t = t.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
        t = t.filter { $0.isLetter }
        for (a, b) in [("ow", "o"), ("iy", "i"), ("uw", "u")] { t = t.replacingOccurrences(of: a, with: b) }
        return t
    }

    /// Native addition (no TypeScript counterpart): entries whose folded transliteration contains the folded query,
    /// for searches the shared SQL `LIKE` misses because of diacritics. Exact Strong's / SQL matches stay in `search`.
    public func searchFoldedTransliteration(_ query: String, lang: String, limit: Int = 20) -> [LexiconEntry] {
        let q = Self.foldTransliteration(query)
        guard q.count >= 3 else { return [] }
        var out: [LexiconEntry] = []
        for l: Character in ["H", "G"] where lang == String(l) || lang == "all" {
            if foldedIndex[l] == nil {
                guard let db = lexicon(l), let rows = try? db.query("SELECT strongs_id, transliteration FROM entries", []) else { continue }
                foldedIndex[l] = rows.compactMap { r in
                    guard let id = r["strongs_id"]?.string, let tr = r["transliteration"]?.string else { return nil }
                    return (id, Self.foldTransliteration(tr))
                }
            }
            let hits = (foldedIndex[l] ?? []).filter { $0.folded.contains(q) }
                .sorted { ($0.folded == q ? 0 : $0.folded.hasPrefix(q) ? 1 : 2, $0.folded.count) < ($1.folded == q ? 0 : $1.folded.hasPrefix(q) ? 1 : 2, $1.folded.count) }
            out += hits.prefix(limit).compactMap { entry($0.id) }
        }
        return out
    }

    public func search(_ query: String, lang: String) -> [LexiconEntry] {
        let q = SQLiteValue.text("%\(JSText.trim(query))%")
        let sql = """

              SELECT * FROM entries
              WHERE strongs_id LIKE ? OR word LIKE ? OR transliteration LIKE ?
                 OR short_def LIKE ? OR full_def LIKE ? OR bdb_def LIKE ?
              ORDER BY
                CASE
                  WHEN short_def LIKE ? THEN 0
                  WHEN strongs_id LIKE ? OR word LIKE ? OR transliteration LIKE ? THEN 1
                  ELSE 2
                END,
                strongs_id
              LIMIT 30

            """
        var out: [LexiconEntry] = []
        for l: Character in ["H", "G"] where lang == String(l) || lang == "all" {
            guard let db = lexicon(l), let rows = try? db.query(sql, Array(repeating: q, count: 10)) else { break }
            out += rows.map(Self.mapEntry)
        }
        return out
    }

    /// `getOccurrencePage` — one page of verses tagged with the id in one text and book.
    public func occurrencePage(_ strongsNum: String, textId: String, bookId: String, offset: Int = 0, limit: Int = 20) -> LexiconOccurrencePage {
        let num = Self.normalizedId(strongsNum)
        let empty = LexiconOccurrencePage(rows: [], hasMore: false)
        guard let lang = num.first, Self.occurrenceTexts[lang]?.contains(textId) == true, let db = connection(textPath(textId)) else { return empty }
        let lim = min(max(limit, 1), Self.pageMax), off = max(offset, 0)
        let sql = """
            SELECT book_id, chapter, verse_num, text FROM verses
                     WHERE (text_tagged LIKE ? OR text_tagged LIKE ? OR text_tagged LIKE ? OR text_tagged LIKE ?) AND book_id = ?
                     ORDER BY chapter, verse_num LIMIT ? OFFSET ?
            """
        guard let rows = try? db.query(sql, [.text("%{\(num)}%"), .text("%{\(num)|%"), .text("%|\(num)}%"), .text("%|\(num)|%"),
                                             .text(JSText.upper(bookId)), .integer(Int64(lim + 1)), .integer(Int64(off))]) else { return empty }
        return LexiconOccurrencePage(rows: rows.prefix(lim).map { r in
            .init(bookId: r.values[0].string ?? "", chapter: r.values[1].int ?? 0, verseNum: r.values[2].int ?? 0, text: r.values[3].string ?? "")
        }, hasMore: rows.count > lim)
    }

    // MARK: getOccurrences

    static let tagRegex = JSRegex(#"([!*~]?)([^{}!*~]*)\{([^}]*)\}"#)
    static let functionWords: Set<String> = ["the", "a", "an", "his", "her", "its", "our", "your", "their", "my", "thy", "thine", "by", "in", "of", "on", "at",
        "to", "for", "or", "and", "but", "yet", "so", "if", "as", "he", "she", "it", "we", "us", "me", "him", "be", "is", "was", "are", "not", "no", "do",
        "did", "had", "who", "whom", "now", "with", "from", "unto", "upon", "into", "than", "then", "that", "this", "these", "those", "them", "they",
        "i", "you", "ye", "thou", "thee", "shall", "will", "hath", "have", "been", "were", "am", "up", "out", "over", "under", "again", "also", "even"]

    static func clean(_ w: String) -> String { String(JSText.lower(w).unicodeScalars.filter { ("a"..."z").contains($0) }.map(Character.init)) }

    /// `findMatchWordIndices` inside `getOccurrences`: tag positions re-anchored past function words the
    /// LXX tagging sometimes carries the number on, then expanded over adjacent untagged gloss words.
    static func occurrenceIndices(tagged: String?, plain: String, num: String, gloss: [String]) -> [Int] {
        let plainWords = JSText.collapseWhitespace(JSText.trim(plain)).split(separator: " ").map(String.init)
        if let tagged, !tagged.isEmpty {
            var wordTags: [String] = []
            for m in tagRegex.allMatches(tagged) where m[1] != "~" { wordTags.append(JSText.trim(m[3] ?? "")) }
            var matched: [Int] = []
            for (i, t) in wordTags.enumerated() where !t.isEmpty {
                if t.split(separator: "|", omittingEmptySubsequences: false).map({ JSText.upper(JSText.trim(String($0))) }).contains(num) { matched.append(i) }
            }
            if !matched.isEmpty {
                func word(_ i: Int) -> String { i < plainWords.count ? clean(plainWords[i]) : "" }
                let glossHasContent = gloss.contains { $0.utf16.count >= 5 }
                var reanchored: [Int] = []
                for idx in matched {
                    let mc = word(idx)
                    if gloss.contains(mc) { reanchored.append(idx); continue }
                    if !glossHasContent || !functionWords.contains(mc) { reanchored.append(idx); continue }
                    var found = false
                    for d in 1...4 {
                        let j = idx + d
                        if j >= plainWords.count { break }
                        let w = word(j)
                        if w.utf16.count >= 4 && gloss.contains(where: { $0 == w || $0 == w + "s" || $0 + "s" == w }) { reanchored.append(j); found = true; break }
                    }
                    if !found {
                        for d in 1...3 {
                            let j = idx + d
                            if j >= plainWords.count { break }
                            let w = word(j)
                            if w.utf16.count >= 5 && !functionWords.contains(w) { reanchored.append(j); found = true; break }
                        }
                    }
                    if !found { reanchored.append(idx) }
                }
                var expanded = Set(reanchored)
                if !gloss.isEmpty {
                    for idx in reanchored {
                        for dir in [-1, 1] {
                            var j = idx + dir
                            while j >= 0 && j < wordTags.count && wordTags[j].isEmpty {
                                let c = word(j)
                                if c.utf16.count >= 3 && gloss.contains(c) { expanded.insert(j); j += dir } else { break }
                            }
                        }
                    }
                }
                return expanded.sorted()
            }
        }
        guard !gloss.isEmpty, !plainWords.isEmpty else { return [] }
        return plainWords.enumerated().compactMap { idx, w in
            let c = clean(w)
            return c.utf16.count >= 4 && gloss.contains(where: { $0 == c || $0 == c + "s" || $0 + "s" == c }) ? idx : nil
        }
    }

    /// `getOccurrences` — verses whose own tagged text carries the number (KJVA for Hebrew; KJVA + LXX for Greek,
    /// up to 1000 / 500 per text, or `quickLimit`), optionally scoped to one book.
    public func occurrences(_ strongsNum: String, bookId: String? = nil, quickLimit: Int? = nil) -> [LexiconOccurrence] {
        occurrenceBatch(strongsNum, bookId: bookId, quickLimit: quickLimit).rows
    }

    /// Complete results in Scripture order within each edition. The inspector uses the capped batch.
    public func allOccurrences(_ strongsNum: String) -> [LexiconOccurrence] {
        let num = Self.normalizedId(strongsNum)
        guard let lang = num.first, let editions = Self.occurrenceTexts[lang],
              let lex = lexicon(lang) else { return [] }
        return (try? readAllOccurrences(num, editions: editions, gloss: occurrenceGloss(num, in: lex), strict: false)) ?? []
    }

    private func occurrenceGloss(_ num: String, in lex: SQLiteConnection) -> [String] {
        let shortDef = (try? lex.query("SELECT short_def FROM entries WHERE strongs_id = ?", [.text(num)]))?.first?.values.first?.string ?? ""
        return VerseDisplay.glossWords(shortDef)
    }

    private func occurrenceConnection(_ edition: String, strict: Bool) throws -> SQLiteConnection? {
        if strict {
            try Task.checkCancellation()
            guard let path = textPath(edition) else { throw LexiconSnapshotError.unavailableCorpus(edition) }
            return try openConnection(path)
        }
        return connection(textPath(edition))
    }

    private func occurrenceRows(_ db: SQLiteConnection, _ sql: String, _ params: [SQLiteValue], strict: Bool) throws -> [SQLiteRow] {
        if strict { return try db.query(sql, params) }
        return (try? db.query(sql, params)) ?? []
    }

    private func readAllOccurrences(_ num: String, editions: [String], gloss: [String], strict: Bool,
                                    suggestPositions: Bool = true) throws -> [LexiconOccurrence] {
        let params: [SQLiteValue] = [.text("%{\(num)}%"), .text("%{\(num)|%"), .text("%|\(num)}%"), .text("%|\(num)|%")]
        let sql = """
            SELECT book_id, chapter, verse_num, text, text_tagged FROM verses
            WHERE text_tagged LIKE ? OR text_tagged LIKE ? OR text_tagged LIKE ? OR text_tagged LIKE ?
            ORDER BY book_id, chapter, verse_num, rowid
            """
        var matches: [LexiconOccurrence] = []
        for edition in editions {
            try Task.checkCancellation()
            guard let db = try occurrenceConnection(edition, strict: strict) else { continue }
            let rows = try occurrenceRows(db, sql, params, strict: strict)
            var seen = Set<String>()
            var matchesByBook: [String: [LexiconOccurrence]] = [:]
            for row in rows {
                try Task.checkCancellation()
                let book = row.values[0].string ?? ""
                let chapter = row.values[1].int ?? 0
                let verse = row.values[2].int ?? 0
                guard seen.insert("\(book)|\(chapter)|\(verse)").inserted else { continue }
                let text = row.values[3].string ?? ""
                let tagged = row.values[4].string
                let positions = suggestPositions
                    ? Self.occurrenceIndices(tagged: tagged, plain: text, num: num, gloss: gloss) : []
                let occurrence = LexiconOccurrence(bookId: book, chapter: chapter, verseNum: verse,
                                                    text: text, textTagged: tagged, textId: edition,
                                                    matchWordIndices: positions)
                matchesByBook[book, default: []].append(occurrence)
            }
            let books = matchesByBook.keys.sorted { (Reference.bookOrder($0), $0) < (Reference.bookOrder($1), $1) }
            for book in books {
                matches.append(contentsOf: matchesByBook[book, default: []])
            }
        }
        return matches
    }

    /// Report whether any edition has additional matches beyond the returned sample.
    public func occurrenceBatch(_ strongsNum: String, bookId: String? = nil, quickLimit: Int? = nil) -> (rows: [LexiconOccurrence], truncated: Bool) {
        let num = Self.normalizedId(strongsNum)
        guard let lang = num.first, let editions = Self.occurrenceTexts[lang], let lex = lexicon(lang) else { return ([], false) }
        let scope = bookId.map { JSText.upper($0) }
        return (try? readOccurrenceBatch(num, editions: editions, scope: scope, quickLimit: quickLimit, strict: false,
                                         gloss: { occurrenceGloss(num, in: lex) })) ?? ([], false)
    }

    private func readOccurrenceBatch(_ num: String, editions: [String], scope: String?, quickLimit: Int?, strict: Bool,
                                     suggestPositions: Bool = true, gloss: () -> [String]) throws -> (rows: [LexiconOccurrence], truncated: Bool) {
        var truncated = false
        let limit = quickLimit ?? (editions.count > 1 ? 500 : 1000)
        var params: [SQLiteValue] = [.text("%{\(num)}%"), .text("%{\(num)|%"), .text("%|\(num)}%"), .text("%|\(num)|%")]
        if let scope { params.append(.text(scope)) }
        params.append(.integer(Int64(limit >= 0 && limit < Int.max ? limit + 1 : limit)))
        let sql = """
            SELECT book_id, chapter, verse_num as verse FROM verses
                       WHERE (text_tagged LIKE ? OR text_tagged LIKE ? OR text_tagged LIKE ? OR text_tagged LIKE ?)\(scope != nil ? " AND book_id = ?" : "")
                       ORDER BY book_id, chapter, verse_num LIMIT ?
            """
        var matches: [LexiconOccurrence] = []
        var glossWords: [String]?
        for edition in editions {
            guard let db = try occurrenceConnection(edition, strict: strict) else { continue }
            let rows = try occurrenceRows(db, sql, params, strict: strict)
            if limit >= 0 && rows.count > limit { truncated = true }
            let sample = rows.prefix(limit >= 0 ? limit : rows.count)
            guard !sample.isEmpty else { continue }
            let words = glossWords ?? gloss()
            glossWords = words
            for occurrence in sample {
                if strict { try Task.checkCancellation() }
                let book = occurrence.values[0].string ?? ""
                let chapter = occurrence.values[1].int ?? 0
                let verse = occurrence.values[2].int ?? 0
                let row = try occurrenceRows(db,
                    "SELECT text, text_tagged FROM verses WHERE book_id = ? AND chapter = ? AND verse_num = ? LIMIT 1",
                    [.text(book), .integer(Int64(chapter)), .integer(Int64(verse))], strict: strict).first
                if strict && row == nil {
                    throw LexiconSnapshotError.missingOccurrence(text: edition, book: book, chapter: chapter, verse: verse)
                }
                let text = row?.values[0].string ?? ""
                let tagged = row?.values[1].string
                let positions = suggestPositions
                    ? Self.occurrenceIndices(tagged: tagged, plain: text, num: num, gloss: words) : []
                matches.append(LexiconOccurrence(bookId: book, chapter: chapter, verseNum: verse, text: text, textTagged: tagged,
                                                 textId: edition, matchWordIndices: positions))
            }
        }
        return (matches, truncated)
    }
}

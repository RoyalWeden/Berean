import BereanReference
import BereanSQLite

/// Read-only, edition-independent membership for native tagged searches. Stored
/// members retain their original IDs, ranges and spelling; only lookup keys are
/// normalized for the identical Baruch6 / Letter of Jeremiah1 passage.
public struct VerseTagSearchIndex: Sendable {
    public struct Location: Hashable, Sendable {
        public let bookId: String
        public let chapter: Int
        public let verse: Int?

        public init(bookId: String, chapter: Int, verse: Int? = nil) {
            let alias = PassageAliases.isLetterOfJeremiah(bookId, chapter: chapter)
            self.bookId = alias ? "BAR" : bookId
            self.chapter = alias ? 6 : chapter
            self.verse = verse
        }

        fileprivate var wholeChapter: Self { Self(bookId: bookId, chapter: chapter) }
    }

    fileprivate var membership: [String: Set<Location>] = [:]

    public init(members: [TagMemberDetail] = []) {
        for member in members {
            for chapter in member.wholeChapters {
                membership[member.tagId, default: []].insert(Location(bookId: chapter.bookId, chapter: chapter.chapter))
            }
            for verse in member.verses {
                membership[member.tagId, default: []].insert(Location(bookId: verse.bookId, chapter: verse.chapter, verse: verse.verse))
            }
        }
    }

    /// A whole-chapter member matches every verse. Asking about a whole chapter
    /// never promotes a single tagged verse into a whole-chapter match.
    public func matches(bookId: String, chapter: Int, verse: Int?, tagIds: [String], requireAll: Bool) -> Bool {
        guard !tagIds.isEmpty else { return true }
        let location = Location(bookId: bookId, chapter: chapter, verse: verse)
        func contains(_ tag: String) -> Bool {
            guard let members = membership[tag] else { return false }
            return members.contains(location) || members.contains(location.wholeChapter)
        }
        return requireAll ? tagIds.allSatisfy(contains) : tagIds.contains(where: contains)
    }

    /// Canonical, unique destinations for tag-only results. When a matching
    /// whole chapter is shown, do not repeat individual verses from that chapter.
    public func locations(tagIds: [String], requireAll: Bool) -> [Location] {
        let candidates = tagIds.reduce(into: Set<Location>()) { $0.formUnion(membership[$1] ?? []) }
        let matches = candidates.filter {
            self.matches(bookId: $0.bookId, chapter: $0.chapter, verse: $0.verse, tagIds: tagIds, requireAll: requireAll)
        }
        return matches.filter { $0.verse == nil || !matches.contains($0.wholeChapter) }.sorted {
            (Reference.bookOrder($0.bookId), $0.bookId, $0.chapter, $0.verse ?? 0)
                < (Reference.bookOrder($1.bookId), $1.bookId, $1.chapter, $1.verse ?? 0)
        }
    }
}

extension VerseTagsService {
    /// Search only needs coordinates. Avoid loading labels, ranges and a separate
    /// list of verses for every member. Exclude orphan rows just like members().
    public func searchIndex(for ids: [String]) throws -> VerseTagSearchIndex {
        var index = VerseTagSearchIndex()
        guard !ids.isEmpty else { return index }
        let placeholders = Array(repeating: "?", count: ids.count).joined(separator: ",")
        let rows = try db.query("""
            SELECT DISTINCT v.tag_id, v.book_id, v.chapter, v.verse
            FROM verse_tag_verse v
            JOIN verse_tag_members m ON m.id = v.member_id AND m.tag_id = v.tag_id
            JOIN verse_tags t ON t.id = m.tag_id
            WHERE v.tag_id IN (\(placeholders))
            """, ids.map { .text($0) })
        for row in rows {
            guard let tag = row["tag_id"]?.string, let book = row["book_id"]?.string,
                  let chapter = Self.i(row["chapter"]), let verse = Self.i(row["verse"]), verse >= 0 else { continue }
            index.membership[tag, default: []].insert(.init(bookId: book, chapter: chapter, verse: verse == 0 ? nil : verse))
        }
        return index
    }
}

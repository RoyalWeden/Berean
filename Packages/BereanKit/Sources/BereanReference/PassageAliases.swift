/// Equivalent names whose stored book/chapter differs between Bible editions.
/// This projects read/navigation addresses; it never rewrites stored identities.
public enum PassageAliases {
    public struct Chapter: Equatable, Hashable, Sendable {
        public let bookId: String
        public let chapter: Int
        public init(bookId: String, chapter: Int) { self.bookId = bookId; self.chapter = chapter }
    }

    public static func isLetterOfJeremiah(_ bookId: String, chapter: Int) -> Bool {
        (bookId.uppercased() == "BAR" && chapter == 6) || (bookId.uppercased() == "LJE" && chapter == 1)
    }

    private static func isBible(_ textId: String) -> Bool { ChapterMap.isKjv(textId) || ChapterMap.isLxx(textId) }

    /// Address actually stored in the requested edition. Verses1…73 correspond one-to-one.
    public static func resolve(_ bookId: String, chapter: Int, textId: String) -> Chapter {
        guard isLetterOfJeremiah(bookId, chapter: chapter), isBible(textId) else { return Chapter(bookId: bookId, chapter: chapter) }
        return ChapterMap.isLxx(textId) ? Chapter(bookId: "LJE", chapter: 1) : Chapter(bookId: "BAR", chapter: 6)
    }

    /// Cross-edition navigation, including changes of book identity as well as chapter number.
    public static func map(_ bookId: String, chapter: Int, from: String, to: String) -> Chapter {
        if isBible(from), isBible(to), isLetterOfJeremiah(bookId, chapter: chapter) {
            return resolve(bookId, chapter: chapter, textId: to)
        }
        return Chapter(bookId: bookId, chapter: ChapterMap.mapChapter(bookId, chapter, from: from, to: to))
    }

    public static func equivalentChapters(_ bookId: String, chapter: Int, from: String, to: String) -> [Chapter] {
        if isBible(from), isBible(to), isLetterOfJeremiah(bookId, chapter: chapter) {
            return [resolve(bookId, chapter: chapter, textId: to)]
        }
        return ChapterMap.equivalentChapters(bookId, chapter, from: from, to: to).map { Chapter(bookId: bookId, chapter: $0) }
    }

    public static func canonicalChapters(_ bookId: String, chapter: Int, textId: String) -> [Chapter] {
        if isBible(textId), isLetterOfJeremiah(bookId, chapter: chapter) { return [Chapter(bookId: "BAR", chapter: 6)] }
        return ChapterMap.canonicalChapters(bookId, chapter, textId: textId).map { Chapter(bookId: bookId, chapter: $0) }
    }

    /// Existing notes/tags may use either spelling. Read both, deduplicate by identity,
    /// and retain the original records and sync keys when displaying them together.
    public static func annotationChapters(_ bookId: String, chapter: Int, from: String, to: String) -> [Chapter] {
        if isBible(from), isBible(to), isLetterOfJeremiah(bookId, chapter: chapter) {
            return [Chapter(bookId: "BAR", chapter: 6), Chapter(bookId: "LJE", chapter: 1)]
        }
        if from == to { return [Chapter(bookId: bookId, chapter: chapter)] }
        return equivalentChapters(bookId, chapter: chapter, from: from, to: to)
    }
}

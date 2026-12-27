import BereanReference

extension BibleService {
    /// Native read boundary: legacy spellings still resolve, without changing corpus rows.
    public func queryReaderChapter(_ bookId: String, _ chapter: Int, textId: String = "kjva") -> [ChapterVerseRow] {
        let address = PassageAliases.resolve(bookId, chapter: chapter, textId: textId)
        return queryChapter(address.bookId, address.chapter, textId: textId)
    }

    public func queryReaderVerse(_ bookId: String, _ chapter: Int, _ verse: Int, textId: String = "kjva") -> VerseRow? {
        let address = PassageAliases.resolve(bookId, chapter: chapter, textId: textId)
        return queryVerse(address.bookId, address.chapter, verse, textId: textId)
    }

    /// Preserve each caller's lookup key even when two names address one stored row.
    public func queryReaderVerses(_ refs: [(bookId: String, chapter: Int, verse: Int)], textId: String = "kjva") -> [(key: String, value: VerseText)] {
        let refs = Array(refs.prefix(500))
        let mapped = refs.map { ref -> (bookId: String, chapter: Int, verse: Int) in
            let address = PassageAliases.resolve(ref.bookId, chapter: ref.chapter, textId: textId)
            return (address.bookId, address.chapter, ref.verse)
        }
        if zip(refs, mapped).allSatisfy({ $0.bookId == $1.bookId && $0.chapter == $1.chapter }) {
            return queryVerses(refs, textId: textId)
        }
        let values = Dictionary(uniqueKeysWithValues: queryVerses(mapped, textId: textId).map { ($0.key, $0.value) })
        var seen = Set<String>()
        return zip(refs, mapped).compactMap { original, target in
            let key = "\(original.bookId).\(original.chapter).\(original.verse)"
            guard seen.insert(key).inserted, let value = values["\(target.bookId).\(target.chapter).\(target.verse)"] else { return nil }
            return (key, value)
        }
    }
}

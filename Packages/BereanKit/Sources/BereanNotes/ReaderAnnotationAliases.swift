import BereanReference

extension HighlightsService {
    /// Same-edition aliases only: character offsets must never cross translations.
    private func readerAddresses(_ bookId: String, _ chapter: Int, textId: String) -> [PassageAliases.Chapter] {
        let canonical = PassageAliases.resolve(bookId, chapter: chapter, textId: textId)
        let aliases = PassageAliases.annotationChapters(bookId, chapter: chapter, from: textId, to: textId)
        return [canonical] + aliases.filter { $0 != canonical }
    }

    public func readerChapter(_ bookId: String, _ chapter: Int, textId: String = "kjva") throws -> [Int: [Highlight]] {
        var result: [Int: [Highlight]] = [:]
        var seen = Set<String>()
        for address in readerAddresses(bookId, chapter, textId: textId) {
            for (verse, marks) in try self.chapter(address.bookId, address.chapter, textId: textId) {
                result[verse, default: []] += marks.filter { seen.insert($0.id).inserted }
            }
        }
        return result
    }

    private func existingReaderAddress(_ bookId: String, _ chapter: Int, verse: Int, textId: String,
                                       startWord: Int?, endWord: Int?, startChar: Int?, endChar: Int?) throws -> PassageAliases.Chapter {
        let addresses = readerAddresses(bookId, chapter, textId: textId)
        // Ordinary chapters keep the original indexed single-highlight lookup.
        guard addresses.count > 1 else { return addresses[0] }
        for address in addresses {
            let marks = try self.chapter(address.bookId, address.chapter, textId: textId)[verse] ?? []
            if marks.contains(where: { mark in
                if let startChar, let endChar { return mark.startChar == startChar && mark.endChar == endChar }
                if let startWord, let endWord { return mark.startChar == nil && mark.startWord == startWord && mark.endWord == endWord }
                return mark.startWord == nil && mark.startChar == nil
            }) { return address }
        }
        return addresses[0]
    }

    @discardableResult
    public func readerToggle(bookId: String, chapter: Int, verse: Int, color: String, textId: String = "kjva",
                             startWord: Int? = nil, endWord: Int? = nil, startChar: Int? = nil, endChar: Int? = nil) throws -> HighlightToggle {
        let address = try existingReaderAddress(bookId, chapter, verse: verse, textId: textId,
                                                startWord: startWord, endWord: endWord, startChar: startChar, endChar: endChar)
        return try toggle(bookId: address.bookId, chapter: address.chapter, verse: verse, color: color, textId: textId,
                          startWord: startWord, endWord: endWord, startChar: startChar, endChar: endChar)
    }

    public func readerSetVerseColor(bookId: String, chapter: Int, verse: Int, color: String, textId: String = "kjva") throws {
        let address = try existingReaderAddress(bookId, chapter, verse: verse, textId: textId,
                                                startWord: nil, endWord: nil, startChar: nil, endChar: nil)
        try setVerseColor(bookId: address.bookId, chapter: address.chapter, verse: verse, color: color, textId: textId)
    }

    public func readerRemove(bookId: String, chapter: Int, verse: Int, textId: String = "kjva") throws {
        try editReaderHighlights([(bookId, chapter, verse)], textId: textId, edit: .remove)
    }

    public enum ReaderEdit { case color(String), remove }

    /// One user action can cover multiple verses and both historical names of a chapter.
    /// Emit the same individual sync events as before, only after the entire edit succeeds.
    public func editReaderHighlights(_ rows: [(book: String, chapter: Int, verse: Int)],
                                     textId: String, edit: ReaderEdit) throws {
        guard !rows.isEmpty else { return }
        let name = "hl_\(UInt32.random(in: 0...UInt32.max))"
        var events: [(String, String?, String, String?)] = []
        try db.exec("SAVEPOINT \(name)")
        do {
            for (book, chapter, verse) in rows {
                switch edit {
                case .color(let color):
                    let address = try existingReaderAddress(book, chapter, verse: verse, textId: textId,
                                                            startWord: nil, endWord: nil, startChar: nil, endChar: nil)
                    _ = try changeColor(bookId: address.bookId, chapter: address.chapter, verse: verse,
                                        color: color, textId: textId, startWord: nil, endWord: nil,
                                        startChar: nil, endChar: nil, removeIfSameColor: false) {
                        events.append(($0, $1, $2, $3))
                    }
                case .remove:
                    for address in readerAddresses(book, chapter, textId: textId) {
                        try deleteMarks(bookId: address.bookId, chapter: address.chapter, verse: verse, textId: textId)
                        events.append(("highlight", nil, "bulk", "\(textId):\(address.bookId):\(address.chapter):\(verse)"))
                    }
                }
            }
            try db.exec("RELEASE \(name)")
        } catch {
            try? db.exec("ROLLBACK TO \(name)")
            try? db.exec("RELEASE \(name)")
            throw error
        }
        for (entity, id, op, scope) in events { onChange(entity, id, op, scope) }
    }
}

extension VerseTagsService {
    /// Tags are edition-independent, so both historical chapter names share their indicators.
    public func forReaderChapter(_ bookId: String, _ chapter: Int) throws -> (verseTags: [Int: [TagLite]], chapterTags: [TagLite]) {
        guard PassageAliases.isLetterOfJeremiah(bookId, chapter: chapter) else { return try forChapter(bookId, chapter) }
        var verses: [Int: [TagLite]] = [:], chapters: [TagLite] = []
        var chapterIDs = Set<String>(), verseIDs: [Int: Set<String>] = [:]
        for address in PassageAliases.annotationChapters(bookId, chapter: chapter, from: "kjva", to: "kjva") {
            let tags = try forChapter(address.bookId, address.chapter)
            chapters += tags.chapterTags.filter { chapterIDs.insert($0.id).inserted }
            for (verse, values) in tags.verseTags {
                verses[verse, default: []] += values.filter { verseIDs[verse, default: []].insert($0.id).inserted }
            }
        }
        return (verses.mapValues { $0.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } },
                chapters.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending })
    }
}

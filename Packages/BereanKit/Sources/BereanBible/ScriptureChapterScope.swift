import BereanCore
import BereanReference

/// A native search may target one actual chapter in one edition. This lives in
/// the existing local search-options bag; legacy queries and sync stay unchanged.
public struct ScriptureChapterScope: Hashable, Sendable {
    public static let stateKey = "nativeSearchChapter"

    public enum Saved: Equatable, Sendable {
        case absent
        case malformed
        case chapter(ScriptureChapterScope)

        public init(_ value: JSValue?) {
            guard let value, value != .null else { self = .absent; return }
            if let chapter = ScriptureChapterScope(value) { self = .chapter(chapter) }
            else { self = .malformed }
        }
    }

    public struct Filters: Hashable, Sendable {
        public let texts: [String]
        public let books: [String]
        public let testament: String
        public let focus: String?

        public init(texts: [String], books: [String], testament: String, focus: String?) {
            self.texts = texts
            self.books = books
            self.testament = testament
            self.focus = focus
        }

        public func candidateTexts(for chapter: ScriptureChapterScope?) -> [String] {
            texts.filter { text in
                (focus == nil || focus == text) && (chapter == nil || chapter?.textId == text)
            }
        }
    }

    public let textId: String
    public let bookId: String
    public let chapter: Int

    public init?(textId: String, bookId: String, chapter: Int) {
        guard !textId.isEmpty, !bookId.isEmpty, (0...999).contains(chapter) else { return nil }
        let address = PassageAliases.resolve(bookId, chapter: chapter, textId: textId)
        self.textId = textId
        self.bookId = address.bookId
        self.chapter = address.chapter
    }

    public init?(_ value: JSValue?) {
        guard let value = value?.objectValue,
              let text = value["textId"]?.stringValue?.string,
              let book = value["bookId"]?.stringValue?.string,
              let number = value["chapter"]?.numberValue,
              number.isFinite, number.rounded(.towardZero) == number,
              (0...999).contains(number) else { return nil }
        self.init(textId: text, bookId: book, chapter: Int(number))
    }

    public var value: JSValue {
        var fields = JSObject()
        fields["textId"] = .string(JSString(textId))
        fields["bookId"] = .string(JSString(bookId))
        fields["chapter"] = .number(Double(chapter))
        return .object(fields)
    }

    public func contains(textId: String, bookId: String, chapter: Int) -> Bool {
        let address = PassageAliases.resolve(bookId, chapter: chapter, textId: textId)
        return self.textId == textId && self.bookId == address.bookId && self.chapter == address.chapter
    }

    /// Confirm the saved address against installed rows, including explicit prologues.
    public func isAvailable(in filters: Filters, bible: BibleService) async -> Bool {
        guard filters.candidateTexts(for: self).contains(textId),
              filters.books.isEmpty || filters.books.contains(bookId), !Task.isCancelled else { return false }
        if filters.testament != "all" {
            let books = await bible.getBooks(textId)
            guard books.contains(where: { $0.id == bookId && $0.testament == filters.testament }),
                  !Task.isCancelled else { return false }
        }
        let chapters = await bible.chapterNumbers(bookId, textId: textId)
        return !Task.isCancelled && chapters.contains(chapter)
    }
}

import BereanCore
import BereanReference

/// A native search may target one actual chapter in one edition. This lives in
/// the existing local search-options bag; legacy queries and sync stay unchanged.
public struct ScriptureChapterScope: Hashable, Sendable {
    public static let stateKey = "nativeSearchChapter"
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
}

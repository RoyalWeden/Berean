import BereanCore
import Foundation

/// Device-local Compare intent, independent of the primary reader's selection.
/// Mapped chapter boundaries and Shift's original anchor are retained explicitly.
public struct CompareVerseSelectionBookmark: Equatable, Sendable {
    public static let field = "nativeCompareSelection"
    public let column: CompareBookmarkColumn
    public let pinned: Bool
    public let selectedChapter: Int
    public let focus: Int?
    public let anchor: Int?
    public let verses: Set<Int>

    public init?(column: CompareBookmarkColumn, pinned: Bool, selectedChapter: Int,
                 focus: Int?, anchor: Int? = nil, verses: Set<Int>) {
        guard (0...999_999).contains(selectedChapter), verses.count <= 999,
              verses.allSatisfy({ (0...999_999).contains($0) }) else { return nil }
        if verses.isEmpty {
            guard focus == nil, anchor == nil else { return nil }
        } else {
            guard let focus, verses.contains(focus), verses.contains(anchor ?? focus) else { return nil }
        }
        self.column = column
        self.pinned = pinned
        self.selectedChapter = selectedChapter
        self.focus = focus
        self.anchor = anchor ?? focus
        self.verses = verses
    }

    public var columnDestination: String {
        let location = column.destination
        return "\(location.textID):\(location.bookID):\(location.chapter)" + (pinned ? ":pinned" : "")
    }

    public var value: JSValue {
        let location = column.destination
        let extended = verses.isEmpty || selectedChapter != location.chapter || anchor != focus
        var metadata = JSObject()
        metadata["version"] = .number(extended ? 2 : 1)
        metadata["columnID"] = .string(JSString(column.id.uuidString))
        metadata["destination"] = .string(JSString(columnDestination))
        metadata["textId"] = .string(JSString(location.textID))
        metadata["bookId"] = .string(JSString(location.bookID))
        metadata["chapter"] = .number(Double(location.chapter))
        if extended { metadata["selectionChapter"] = .number(Double(selectedChapter)) }
        if anchor != focus, let anchor { metadata["anchorVerse"] = .number(Double(anchor)) }
        if verses.isEmpty { metadata["cleared"] = true }
        return [
            "passage": .string(JSString("\(location.textID)|\(location.bookID)|\(selectedChapter)")),
            "activeVerse": focus.map { .number(Double($0)) } ?? .null,
            "verses": .array(verses.sorted().map { .number(Double($0)) }),
            "compareColumn": .object(metadata),
        ]
    }

    public init?(value: JSValue) {
        guard let metadata = value["compareColumn"]?.objectValue,
              let version = metadata["version"]?.numberValue, version == 1 || version == 2,
              let idText = metadata["columnID"]?.stringValue?.string, let id = UUID(uuidString: idText),
              let text = metadata["textId"]?.stringValue?.string,
              let book = metadata["bookId"]?.stringValue?.string,
              let chapter = metadata["chapter"]?.numberValue.flatMap(Int.init(exactly:)),
              let destination = CompareBookmarkDestination(textID: text, bookID: book, chapter: chapter),
              let key = metadata["destination"]?.stringValue?.string,
              let stored = value["verses"]?.arrayValue, stored.count <= 999 else { return nil }
        let selectedChapter: Int
        let focus: Int?
        let anchor: Int?
        if version == 2 {
            guard let selected = metadata["selectionChapter"]?.numberValue.flatMap(Int.init(exactly:)) else { return nil }
            selectedChapter = selected
            if metadata["cleared"] == true {
                guard stored.isEmpty, value["activeVerse"] == .null, metadata["anchorVerse"] == nil else { return nil }
                focus = nil
                anchor = nil
            } else {
                guard metadata["cleared"] == nil,
                      let parsedFocus = value["activeVerse"]?.numberValue.flatMap(Int.init(exactly:)) else { return nil }
                focus = parsedFocus
                if let storedAnchor = metadata["anchorVerse"] {
                    guard let parsed = storedAnchor.numberValue.flatMap(Int.init(exactly:)) else { return nil }
                    anchor = parsed
                } else { anchor = parsedFocus }
                guard selectedChapter != chapter || anchor != focus else { return nil }
            }
        } else {
            guard metadata["selectionChapter"] == nil, metadata["anchorVerse"] == nil, metadata["cleared"] == nil,
                  let parsedFocus = value["activeVerse"]?.numberValue.flatMap(Int.init(exactly:)), !stored.isEmpty else { return nil }
            selectedChapter = chapter
            focus = parsedFocus
            anchor = parsedFocus
        }
        let numbers = stored.compactMap { $0.numberValue.flatMap(Int.init(exactly:)) }
        let verses = Set(numbers)
        guard numbers.count == stored.count, verses.count == stored.count,
              value["passage"]?.stringValue?.string == "\(text)|\(book)|\(selectedChapter)" else { return nil }
        let base = "\(text):\(book):\(chapter)"
        guard key == base || key == base + ":pinned" else { return nil }
        self.init(column: .init(id: id, destination: destination), pinned: key != base,
                  selectedChapter: selectedChapter, focus: focus, anchor: anchor, verses: verses)
    }
}

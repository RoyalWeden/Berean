import BereanCore
import Foundation

/// A device-local Compare selection. The column's starting location and the
/// selected chapter differ for aligned passages spanning versification boundaries.
public struct CompareVerseSelectionBookmark: Equatable, Sendable {
    public let column: CompareBookmarkColumn
    public let pinned: Bool
    public let selectedChapter: Int
    public let focus: Int
    public let verses: Set<Int>

    public init?(column: CompareBookmarkColumn, pinned: Bool, selectedChapter: Int,
                 focus: Int, verses: Set<Int>) {
        guard (0...999_999).contains(selectedChapter), !verses.isEmpty, verses.count <= 999,
              verses.contains(focus), verses.allSatisfy({ (0...999_999).contains($0) }) else { return nil }
        self.column = column
        self.pinned = pinned
        self.selectedChapter = selectedChapter
        self.focus = focus
        self.verses = verses
    }

    public var columnDestination: String {
        let location = column.destination
        return "\(location.textID):\(location.bookID):\(location.chapter)" + (pinned ? ":pinned" : "")
    }

    public var value: JSValue {
        let location = column.destination
        var metadata = JSObject()
        metadata["version"] = .number(selectedChapter == location.chapter ? 1 : 2)
        metadata["columnID"] = .string(JSString(column.id.uuidString))
        metadata["destination"] = .string(JSString(columnDestination))
        metadata["textId"] = .string(JSString(location.textID))
        metadata["bookId"] = .string(JSString(location.bookID))
        metadata["chapter"] = .number(Double(location.chapter))
        if selectedChapter != location.chapter { metadata["selectionChapter"] = .number(Double(selectedChapter)) }
        return [
            "passage": .string(JSString("\(location.textID)|\(location.bookID)|\(selectedChapter)")),
            "activeVerse": .number(Double(focus)),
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
              let focus = value["activeVerse"]?.numberValue.flatMap(Int.init(exactly:)),
              let stored = value["verses"]?.arrayValue, !stored.isEmpty, stored.count <= 999 else { return nil }
        let selectedChapter: Int
        if version == 2 {
            guard let selected = metadata["selectionChapter"]?.numberValue.flatMap(Int.init(exactly:)) else { return nil }
            selectedChapter = selected
        } else { selectedChapter = chapter }
        let numbers = stored.compactMap { $0.numberValue.flatMap(Int.init(exactly:)) }
        let verses = Set(numbers)
        guard numbers.count == stored.count, verses.count == stored.count,
              value["passage"]?.stringValue?.string == "\(text)|\(book)|\(selectedChapter)" else { return nil }
        let base = "\(text):\(book):\(chapter)"
        guard key == base || key == base + ":pinned" else { return nil }
        self.init(column: .init(id: id, destination: destination), pinned: key != base,
                  selectedChapter: selectedChapter, focus: focus, verses: verses)
    }
}

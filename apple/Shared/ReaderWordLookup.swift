import Foundation
import BereanReference

/// A word hit is evidence from the exact ReaderVerse being drawn. TextKit
/// offsets are UTF-16. With codes hidden both native readers join the words
/// with a single space, even when a replacement expands one word to several.
struct ReaderWordLookup: Hashable, Sendable {
    let verse: Int
    let range: NSRange
    let word: String
    let numbers: [String]

    static func hit(in verses: [ReaderVerse], verse: Int, bodyStart: Int, character: Int) -> Self? {
        guard bodyStart >= 0, character >= bodyStart, character != NSNotFound,
              let row = verses.first(where: { $0.verse == verse }) else { return nil }
        return Self(row, offset: character - bodyStart)
    }

    init?(_ row: ReaderVerse, offset: Int) {
        guard offset >= 0, offset != NSNotFound else { return nil }
        var start = 0
        for token in row.words {
            guard start <= offset else { return nil }
            let text = token.text
            let end = start + text.utf16.count
            guard offset < end else { start = end + 1; continue }
            guard !token.strongs.isEmpty,
                  let first = text.firstIndex(where: { $0.isLetter || $0.isNumber }),
                  let last = text.lastIndex(where: { $0.isLetter || $0.isNumber }) else { return nil }
            let core = first..<text.index(after: last)
            let local = NSRange(core, in: text)
            let position = offset - start
            guard NSLocationInRange(position, local) else { return nil }
            if let scalar = Unicode.Scalar((text as NSString).character(at: position)),
               CharacterSet.whitespacesAndNewlines.contains(scalar) { return nil }

            var ids: [String] = []
            for raw in token.strongs {
                guard let number = StrongsId.normalize(raw), !ids.contains(number) else { continue }
                ids.append(number)
            }
            guard !ids.isEmpty else { return nil }
            verse = row.verse
            range = NSRange(location: start + local.location, length: local.length)
            word = String(text[core])
            numbers = ids
            return
        }
        return nil
    }
}

/// A freshly enabled tool gets its own identity. Touch-downs and delayed
/// Mac single clicks cannot be delivered to a later activation.
struct ReaderWordAction {
    let id: UUID
    let perform: @MainActor (ReaderWordLookup?, _ nearBottom: Bool) -> Void
}

struct ReaderWordSession: Equatable {
    let id = UUID()
    let workspace: String
    let tab: String
    let passage: String
    var lookup: ReaderWordLookup?
    var nearBottom = false
    var untagged = false

    func isCurrent(workspace: String, tab: String?, passage: String, showingCodes: Bool, comparing: Bool,
                   selecting: Bool, finding: Bool) -> Bool {
        self.workspace == workspace && self.tab == tab && self.passage == passage
            && !showingCodes && !comparing && !selecting && !finding
    }
}

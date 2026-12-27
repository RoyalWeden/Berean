import CryptoKit
import Foundation

/// A transient location in the editor's actual TextKit storage. Never put the note
/// or its selection in tab history, defaults, or the synchronized workspace.
struct NoteEditorPosition: Equatable {
    let selection: NSRange
    let offsetY: CGFloat
    private let fingerprint: SHA256.Digest

    init?(text: String, selection: NSRange, offsetY: CGFloat) {
        guard offsetY.isFinite, Self.valid(selection, in: text) else { return nil }
        self.selection = selection
        self.offsetY = max(0, offsetY)
        fingerprint = Self.fingerprint(text)
    }

    func matches(_ text: String) -> Bool {
        Self.valid(selection, in: text) && fingerprint == Self.fingerprint(text)
    }

    /// Store distance from the top, independent of iOS safe-area insets.
    func offset(contentHeight: CGFloat, viewportHeight: CGFloat, top: CGFloat = 0, bottom: CGFloat = 0) -> CGFloat {
        min(offsetY, max(0, contentHeight + top + bottom - viewportHeight)) - top
    }

    /// Align a search destination above center with room to read what follows.
    /// Near either end, keep the usual scroll limits and safe area.
    static func searchOffset(midY: CGFloat, contentHeight: CGFloat, viewportHeight: CGFloat,
                             top: CGFloat = 0, bottom: CGFloat = 0) -> CGFloat {
        let visible = max(0, viewportHeight - top - bottom)
        return min(max(0, midY - visible * 0.35), max(0, contentHeight - visible)) - top
    }

    /// A clean editor can receive an equivalent spelling with different
    /// UTF-16 offsets from another window. Keep only grapheme boundaries.
    /// Ordinary document changes still invalidate the stored position.
    static func equivalentSelection(_ selection: NSRange, from old: String, to new: String) -> NSRange? {
        guard old == new, valid(selection, in: old), let range = Range(selection, in: old) else { return nil }
        let start = old.distance(from: old.startIndex, to: range.lowerBound)
        let length = old.distance(from: range.lowerBound, to: range.upperBound)
        guard let lower = new.index(new.startIndex, offsetBy: start, limitedBy: new.endIndex),
              let upper = new.index(lower, offsetBy: length, limitedBy: new.endIndex) else { return nil }
        return NSRange(lower..<upper, in: new)
    }

    private static func valid(_ selection: NSRange, in text: String) -> Bool {
        let units = text.utf16, count = units.count
        guard selection.location >= 0, selection.location <= count,
              selection.length >= 0, selection.length <= count - selection.location else { return false }
        // Range(_:in:) can accept the middle of a surrogate pair on Darwin.
        func boundary(_ index: Int) -> Bool {
            index == count || !(0xDC00...0xDFFF).contains(units[units.index(units.startIndex, offsetBy: index)])
        }
        return boundary(selection.location) && boundary(NSMaxRange(selection))
    }

    // Swift string equality normalizes canonically equivalent Unicode, which can
    // change TextKit offsets. Hash the bytes only on departure and return.
    private static func fingerprint(_ text: String) -> SHA256.Digest {
        var source = text
        var hash = SHA256()
        source.withUTF8 { hash.update(bufferPointer: UnsafeRawBufferPointer($0)) }
        return hash.finalize()
    }
}

@MainActor protocol NoteEditorPositionSource: AnyObject {
    func currentNotePosition() -> NoteEditorPosition?
}

/// Each AppModel owns its own bounded set of positions. Even where a note is
/// open in multiple panes, each tab may be reading a different paragraph.
@MainActor final class NoteEditorPositions {
    private struct Key: Hashable {
        let workspaceID: String
        let tabID: String
        let noteID: String
    }

    @MainActor final class Anchor {
        fileprivate weak var owner: (any NoteEditorPositionSource)?
        fileprivate var position: NoteEditorPosition?
        fileprivate var searchTerms = [String]()

        /// Work in the editor's actual UTF-16 storage after styling. Reject hidden
        /// Markdown syntax, attachment data and partial composed characters.
        func takeSearchMatch(in text: String, hidden: IndexSet) -> NSRange? {
            guard !searchTerms.isEmpty else { return nil }
            defer { searchTerms.removeAll() }
            let source = text as NSString
            var best: NSRange?
            for term in searchTerms {
                var start = 0
                while start < (best?.location ?? source.length) {
                    let found = source.range(of: term, options: [.caseInsensitive, .diacriticInsensitive],
                                             range: NSRange(location: start, length: source.length - start))
                    guard found.location != NSNotFound, found.length > 0,
                          found.location < (best?.location ?? source.length) else { break }
                    let composed = source.rangeOfComposedCharacterSequences(for: found)
                    let end = NSMaxRange(composed)
                    if hidden.intersects(integersIn: composed.location..<end) {
                        // An image can contain hundreds of thousands of matching bytes.
                        start = max(end, hidden.rangeView.first { $0.upperBound > composed.location }?.upperBound ?? end)
                    } else if found != composed, source.compare(term, options: [.caseInsensitive, .diacriticInsensitive],
                                                                range: composed) != .orderedSame {
                        // CF may exclude a trailing combining accent or return a single
                        // person inside a family emoji. Expand only equivalent sequences.
                        start = end
                    } else {
                        best = composed
                        break
                    }
                }
            }
            return best
        }

        func attach(_ editor: any NoteEditorPositionSource, text: String) -> NoteEditorPosition? {
            // SwiftUI can mount the returning view before dismantling the old one.
            if let owner { position = owner.currentNotePosition() }
            owner = editor
            guard position?.matches(text) == true else { position = nil; return nil }
            return position
        }

        func detach(_ editor: any NoteEditorPositionSource) {
            guard owner === editor else { return }
            position = editor.currentNotePosition()
            owner = nil
        }
    }

    private weak var searchDestination: Anchor?

    /// One explicit navigation may request a match on the newly mounted editor.
    /// Never reposition an already open editor or persist this intent in history.
    func requestSearch(workspaceID: String, tabID: String, noteID: String, terms: [String]) {
        cancelSearch()
        let words = terms.prefix(16).filter { !$0.isEmpty && $0.utf16.count <= 256 }
        guard !words.isEmpty, let target = anchor(workspaceID: workspaceID, tabID: tabID, noteID: noteID),
              target.owner == nil else { return }
        target.searchTerms = words
        searchDestination = target
    }

    func cancelSearch() {
        searchDestination?.searchTerms.removeAll()
        searchDestination = nil
    }

    private let capacity: Int
    private var anchors: [Key: Anchor] = [:]
    private var order: [Key] = []

    init(capacity: Int = 64) { self.capacity = max(1, capacity) }

    func anchor(workspaceID: String, tabID: String, noteID: String) -> Anchor? {
        guard !workspaceID.isEmpty, !tabID.isEmpty, !noteID.isEmpty else { return nil }
        let key = Key(workspaceID: workspaceID, tabID: tabID, noteID: noteID)
        let anchor = anchors[key] ?? Anchor()
        anchors[key] = anchor
        order.removeAll { $0 == key }
        order.append(key)
        // Never drop an older editor that is still mounted beside the
        // current one. A simultaneous mount may temporarily exceed capacity
        // by the number of live panes, none of which we retain strongly.
        while order.count > capacity,
              let index = order.firstIndex(where: { $0 != key && anchors[$0]?.owner == nil && anchors[$0] !== searchDestination }) {
            anchors.removeValue(forKey: order.remove(at: index))
        }
        return anchor
    }

    func pruneVacant() {
        order.removeAll { key in
            guard anchors[key]?.owner == nil, anchors[key]?.position == nil, anchors[key]?.searchTerms.isEmpty == true else { return false }
            anchors.removeValue(forKey: key)
            return true
        }
    }

    func clear() {
        cancelSearch()
        anchors.removeAll()
        order.removeAll()
    }

    /// Duplicate review must not discard a separate editing location. A mounted
    /// editor can still move or be composing, so never treat it as interchangeable.
    /// Inspection must not hash a live draft or promote a cache entry.
    func sameBookmark(workspaceID: String, noteID: String, firstTab: String, secondTab: String) -> Bool {
        let first = anchors[Key(workspaceID: workspaceID, tabID: firstTab, noteID: noteID)]
        let second = anchors[Key(workspaceID: workspaceID, tabID: secondTab, noteID: noteID)]
        return first?.owner == nil && second?.owner == nil
            && first?.searchTerms.isEmpty != false && second?.searchTerms.isEmpty != false
            && first?.position == second?.position
    }
}

import Foundation
import BereanBible
import BereanNotes
import BereanReference

/// Lookups in a writing pane are local to its note. They are never workspace
/// tabs, browser-history entries or alternate owners of the draft.
enum MacWritingSource: Hashable {
    case passage(ResolvedPassage)
    case word(String)

    func hash(into hasher: inout Hasher) {
        switch self {
        case .word(let number): hasher.combine(number)
        case .passage(let passage):
            hasher.combine(passage.textId)
            hasher.combine(passage.bookId)
            hasher.combine(passage.chapter)
            hasher.combine(passage.verse)
            hasher.combine(passage.endVerse)
            hasher.combine(passage.verseGroups)
        }
    }

    var title: String {
        switch self {
        case .word(let number): number
        case .passage(let passage): VerseClipboard.reference(passage.label, textId: passage.textId)
        }
    }

    /// Persist the same edition-aware Markdown links as a note made from
    /// Scripture. Visible Psalm numbering differs from the raw IDs in a URL.
    var linkedReference: String? {
        switch self {
        case .word(let number):
            guard let normalized = StrongsId.normalize(number) else { return nil }
            return "[\(normalized)](berean://lexicon/\(normalized))"
        case .passage(let passage):
            func link(_ part: ResolvedPassage) -> String? {
                guard let url = DeepLink.nativeDevPassageURL(bookId: part.bookId, chapter: part.chapter,
                                                            verse: part.verse, endVerse: part.endVerse, textId: part.textId),
                      var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
                components.scheme = "berean"
                guard let url = components.url else { return nil }
                return "[\(VerseClipboard.reference(part.label, textId: part.textId))](\(url.absoluteString))"
            }
            if passage.verseGroups.isEmpty { return link(passage) }
            let links = passage.verseGroups.compactMap { group in
                link(.init(textId: passage.textId, bookId: passage.bookId, chapter: passage.chapter,
                           verse: group.lowerBound, endVerse: group.upperBound))
            }
            return links.count == passage.verseGroups.count ? links.joined(separator: ", ") : nil
        }
    }
}

struct MacWritingFlow {
    private(set) var enabled = false
    private(set) var visible = false
    private(set) var held = false
    private(set) var source: MacWritingSource?
    private(set) var waiting: MacWritingSource?

    mutating func show() { enabled = true; visible = true }
    mutating func returnToDraft() { visible = false }
    mutating func close() { self = Self() }

    mutating func follow(_ destination: MacWritingSource) {
        guard enabled else { return }
        visible = true
        if held {
            waiting = destination == source ? nil : destination
        } else {
            source = destination
        }
    }

    mutating func toggleHold() {
        guard source != nil else { return }
        held.toggle()
        if !held, let waiting {
            source = waiting
            self.waiting = nil
        }
    }

    /// A deliberate lookup in the source field may replace a held passage.
    mutating func lookUp(_ destination: MacWritingSource) {
        guard enabled else { return }
        source = destination
        waiting = nil
        visible = true
    }

    static func paneWidth(in width: CGFloat) -> CGFloat? {
        guard width >= 800 else { return nil }
        return min(500, width * 0.42)
    }
}

struct MacWritingPassage {
    let context: [ChapterVerseRow]
    let selection: [ChapterVerseRow]

    init?(_ passage: ResolvedPassage, rows: [ChapterVerseRow]) {
        let book = passage.bookId, chapter = passage.chapter, text = passage.textId
        guard !rows.isEmpty, rows.allSatisfy({ $0.bookId == book && $0.chapter == chapter }) else { return nil }
        context = PsalmSuperscription.apply(rows, textId: text, bookId: book, chapter: chapter)
        guard let verse = passage.verse else { selection = context; return }
        guard (1...999).contains(verse), (verse...999).contains(passage.endVerse ?? verse) else { return nil }
        let groups = passage.verseGroups.isEmpty ? [verse...(passage.endVerse ?? verse)] : passage.verseGroups
        var displayed = Set<Int>()
        for group in groups {
            guard group.lowerBound > 0, group.upperBound <= 999 else { return nil }
            for raw in group {
                displayed.formUnion(PsalmSuperscription.readerVerseNumbers(raw, bookId: book, chapter: chapter, textId: text))
            }
        }
        guard let selected = PsalmSuperscription.readerSelection(displayed, rows: rows, textId: text,
                                                                 bookId: book, chapter: chapter) else { return nil }
        selection = selected
    }

    func quotation(reference: String, clipboard: VerseClipboard) -> String {
        let lines = clipboard.passage("", rows: selection).split(whereSeparator: \.isNewline)
        return ([reference] + lines.map { "> " + $0.trimmingCharacters(in: .whitespaces) }).joined(separator: "\n")
    }
}

struct MacWritingInsertion {
    let range: NSRange
    let replacement: String
    let caret: NSRange

    /// Do not overwrite a selected argument or splice links into another link,
    /// image, table, code span or hidden Markdown delimiter.
    init?(draft: String, position: NoteEditorPosition, insert value: String, block: Bool) {
        guard position.matches(draft), !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let location = NSMaxRange(position.selection)
        let point = NSRange(location: location, length: 0)
        let text = draft as NSString
        guard location == text.length || text.rangeOfComposedCharacterSequence(at: location).location == location,
              NoteInlineFormat.allowsParagraphStyle(in: text, selection: point) else { return nil }
        let spans = MarkdownLiveSpans.spans(draft)
        guard !spans.contains(where: { span in
            let range = span.range
            switch span.kind {
            case .hidden, .code, .codeBlock, .link, .wikilink, .image, .structure, .task:
                return NSLocationInRange(location, range)
            case .bold, .italic, .strike, .underline, .highlight:
                return block && NSLocationInRange(location, range)
            default: return false
            }
        }) else { return nil }
        var result = value
        if block {
            let newline = draft.contains("\r\n") ? "\r\n" : "\n"
            result = value.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: newline)
            let caret = String.Index(utf16Offset: location, in: draft)
            let before = draft[..<caret], after = draft[caret...]
            if location > 0, !before.hasSuffix(newline + newline) {
                result = (before.hasSuffix(newline) ? newline : newline + newline) + result
            }
            if !after.hasPrefix(newline + newline) {
                result += after.hasPrefix(newline) ? newline : newline + newline
            }
        } else {
            func needsSpace(at index: Int, except punctuation: String) -> Bool {
                guard let scalar = Unicode.Scalar(text.character(at: index)) else { return true }
                return !CharacterSet.whitespacesAndNewlines.contains(scalar) && !punctuation.unicodeScalars.contains(scalar)
            }
            if location > 0, needsSpace(at: location - 1, except: "([“‘") { result = " " + result }
            if location < text.length, needsSpace(at: location, except: "!.,:;?)]”’") { result += " " }
        }
        range = point
        replacement = result
        caret = NSRange(location: location + result.utf16.count, length: 0)
    }
}

import Foundation
import BereanBible
import BereanNotes
import BereanReference

let genesis = ResolvedPassage(textId: "kjva", bookId: "GEN", chapter: 1, verse: 1)
let john = ResolvedPassage(textId: "kjva", bookId: "JHN", chapter: 1, verse: 1, endVerse: 2)
var flow = MacWritingFlow()
flow.follow(.passage(genesis))
precondition(!flow.visible && flow.source == nil)
flow.show()
flow.follow(.passage(genesis))
flow.follow(.passage(john))
precondition(flow.source == .passage(john))
flow.toggleHold()
flow.follow(.word("G3056"))
precondition(flow.held && flow.source == .passage(john) && flow.waiting == .word("G3056"))
flow.returnToDraft()
precondition(flow.enabled && !flow.visible)
flow.follow(.word("H7225"))
precondition(flow.visible && flow.source == .passage(john) && flow.waiting == .word("H7225"))
flow.toggleHold()
precondition(flow.source == .word("H7225") && flow.waiting == nil)
flow.toggleHold()
flow.lookUp(.passage(genesis))
precondition(flow.held && flow.source == .passage(genesis))
flow.close()
precondition(!flow.enabled && flow.source == nil && flow.waiting == nil && !flow.held)
precondition(MacWritingFlow.paneWidth(in: 799) == nil)
precondition(MacWritingFlow.paneWidth(in: 800) == 336)
precondition(MacWritingFlow.paneWidth(in: 1500) == 500)

func row(_ number: Int, _ text: String, book: String = "JHN", chapter: Int = 1) -> ChapterVerseRow {
    ChapterVerseRow(bookId: book, chapter: chapter, verseNum: number, text: text, textTagged: nil, title: nil)
}
func links(_ source: String) -> [String] {
    MarkdownLiveSpans.spans(source).compactMap { span in
        if case .link(let url) = span.kind { return url }
        return nil
    }
}
let rows = [row(1, "The Word."), row(2, "The same."), row(3, "All things.")]
let chapter = MacWritingPassage(john, rows: rows)!
let reference = MacWritingSource.passage(john).linkedReference!
let quote = chapter.quotation(reference: reference, clipboard: VerseClipboard(textId: "kjva"))
precondition(quote == "[John 1:1-2](berean://verse/JHN/1/1-2?text=kjva)\n> 1 The Word.\n> 2 The same.", quote)
precondition(links(quote).compactMap { DeepLink.parse($0) } == [.verse(bookId: "JHN", chapter: 1, verse: 1, endVerse: 2, textId: "kjva")])
precondition(MacWritingPassage(john, rows: [rows[0]]) == nil)
precondition(MacWritingPassage(genesis, rows: rows) == nil)
var groups = john
groups.endVerse = nil
groups.verseGroups = [1...1, 3...3]
precondition(links(MacWritingSource.passage(groups).linkedReference!).count == 2)
precondition(MacWritingPassage(groups, rows: rows)?.selection.map(\.verseNum) == [1, 3])
let psalm = ResolvedPassage(textId: "lxx", bookId: "PSA", chapter: 3, verse: 2)
let psalmRows = [row(1, "A Psalm of David", book: "PSA", chapter: 3), row(2, "O Lord", book: "PSA", chapter: 3)]
let psalmLink = MacWritingSource.passage(psalm).linkedReference!
let psalmQuote = MacWritingPassage(psalm, rows: psalmRows)!.quotation(reference: psalmLink, clipboard: VerseClipboard(textId: "lxx"))
precondition(psalmLink.contains("3:1 LXX") && psalmLink.contains("/PSA/3/2?text=lxx"), psalmLink)
precondition(psalmQuote.hasSuffix("> A Psalm of David O Lord"), psalmQuote)
let word = MacWritingSource.word("G3056").linkedReference!
precondition(links(word).compactMap { DeepLink.parse($0) } == [.lexicon(strongsNum: "G3056")])

func position(_ draft: String, _ range: NSRange) -> NoteEditorPosition {
    NoteEditorPosition(text: draft, selection: range, offsetY: 0)!
}
let draft = "Beginning 😀 and end"
let point = position(draft, (draft as NSString).range(of: "😀"))
let edit = MacWritingInsertion(draft: draft, position: point, insert: word, block: false)!
let inserted = (draft as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
precondition(inserted == "Beginning 😀 \(word) and end")
precondition(edit.caret.location == "Beginning 😀 \(word)".utf16.count)
precondition(MacWritingInsertion(draft: draft + "!", position: point, insert: quote, block: true) == nil)
let block = MacWritingInsertion(draft: draft, position: point, insert: quote, block: true)!
precondition(block.replacement == "\n\n\(quote)\n\n")
let crlf = "Before\r\n\r\nAfter"
let start = position(crlf, NSRange(location: "Before\r\n\r\n".utf16.count, length: 0))
let separated = MacWritingInsertion(draft: crlf, position: start, insert: "First\nSecond", block: true)!
precondition(separated.replacement == "First\r\nSecond\r\n\r\n")
let combining = "a\u{301}men"
let split = position(combining, NSRange(location: 1, length: 0))
precondition(MacWritingInsertion(draft: combining, position: split, insert: word, block: false) == nil)
precondition(MacWritingSource.word("H0001").linkedReference == "[H1](berean://lexicon/H1)")
let empty = MacWritingInsertion(draft: "", position: position("", NSRange(location: 0, length: 0)),
                                insert: word, block: false)
precondition(empty?.replacement == word)
for protected in ["a [target](https://example.test)", "a [[target]]", "a \u{60}target\u{60}", "| H | I |\n|---|---|\n| target | B |"] {
    let point = position(protected, NSRange(location: (protected as NSString).range(of: "target").location + 2, length: 0))
    precondition(MacWritingInsertion(draft: protected, position: point, insert: quote, block: true) == nil)
}
print("Writing pane follows, holds, resumes, adapts, quotes complete passages, reopens edition-aware links and protects drafts")

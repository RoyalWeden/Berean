func parsed(_ source: String) -> AttributedString {
    notePreviewInline(source).reduce(into: AttributedString()) { $0 += $1.text }
}
func has(_ intent: InlinePresentationIntent, on word: String, in text: AttributedString) -> Bool {
    text.runs.contains { String(text[$0.range].characters) == word && $0.inlinePresentationIntent?.contains(intent) == true }
}
let basic = parsed("A [**kind** word](berean://lexicon/G26).")
precondition(String(basic.characters) == "A kind word.")
precondition(has(.stronglyEmphasized, on: "kind", in: basic))
precondition(basic.runs.contains { $0.link?.absoluteString == "berean://lexicon/G26" })
let nested = parsed("**Around [*kind* word](https://example.test) too**")
precondition(has(.emphasized, on: "kind", in: nested) && has(.stronglyEmphasized, on: "kind", in: nested))
let code = parsed("[code `value`](https://example.test)")
precondition(String(code.characters) == "code value" && has(.code, on: "value", in: code))
let repeated = parsed("😀 [**first**](berean://lexicon/H1), [*second*](berean://lexicon/H2).")
precondition(String(repeated.characters) == "😀 first, second.")
precondition(has(.stronglyEmphasized, on: "first", in: repeated) && has(.emphasized, on: "second", in: repeated))
precondition(Set(repeated.runs.compactMap { $0.link?.absoluteString }) == ["berean://lexicon/H1", "berean://lexicon/H2"])
private let marked = notePreviewInline("==[**kind** word](berean://lexicon/G26)==")
precondition(marked.contains { piece in piece.marks.contains { if case .highlight = $0 { true } else { false } } })
precondition(marked.contains { has(.stronglyEmphasized, on: "kind", in: $0.text) })
let imported = "[**Kind**][entry]\n\n[entry]: berean://lexicon/G26"
let resolved = MarkdownLiveSpans.resolvingReferenceLinksForPreview(imported)
let richImported = parsed(resolved)
precondition(has(.stronglyEmphasized, on: "Kind", in: richImported))
precondition(NoteStrongsLinks.references(in: imported) == ["G26"])
print("Actual production rich-link parser on iOS: inner/outer emphasis, code, repeated Unicode links, highlights and imported references PASS")

let mixedSource = "😀 Before [**kind** word][grace].\r\n\r\nJohn 3:16 For God so loved the world.\r\n\r\nAfter [*care*][grace].\r\n\r\n[grace]: berean://lexicon/G26\r\n"
let blocks = NoteScriptureBlock.candidates(in: mixedSource)
precondition(blocks.count == 1)
let segments = NoteReferencePreview.renderedSegments(in: mixedSource, verifiedScripture: blocks)
let markdown = segments.compactMap { if case .markdown(let text) = $0 { text } else { nil } }.joined()
// The production block renderer passes one paragraph/table cell at a time to
// this inline parser. Exercise those original fragment lines, including CRLF.
var richFragments = AttributedString()
markdown.enumerateLines { line, _ in richFragments += parsed(line) }
precondition(has(.stronglyEmphasized, on: "kind", in: richFragments))
precondition(has(.emphasized, on: "care", in: richFragments))
precondition(!String(richFragments.characters).contains("[grace]"))
precondition(segments.compactMap { if case .reference(let card) = $0 { card.range } else { nil } } == blocks.map(\.range))
precondition(blocks.allSatisfy { $0.isCurrent(in: mixedSource) })
print("Actual iOS rich fragments retain document-wide references and original Scripture ranges PASS")

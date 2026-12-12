import Foundation
import Testing
import BereanNotes
import BereanReference

@Suite("Dedicated note block links")
struct NoteReferenceBlockLinksTests {
    @Test func formattedDictionaryHeadersOwnExactVisibleIDNavigation() {
        let source = "😀 Before\r\n**h07225** רֵאשִׁית;\r\nBeginning.\r\n\r\n==G3056 λόγος;==\r\nWord.\r\n\r\nh0**3068** יהוה;\r\nDivine name."
        let links = NoteReferenceBlockLinks.links(in: source, markdownSpans: MarkdownLiveSpans.spans(source), verifiedScripture: [])
        #expect(links.map { (source as NSString).substring(with: $0.range) } == ["h07225", "G3056", "h0**3068"])
        #expect(links.map { DeepLink.parse($0.url.absoluteString) } == [.lexicon(strongsNum: "H7225"), .lexicon(strongsNum: "G3056"), .lexicon(strongsNum: "H3068")])
        for text in ["\\**G5485** grace;\nDefinition", "[**G5485** grace;](https://example.test)\nDefinition",
                     "**G5485** grace;\n`Definition`", "```\n**G5485** grace;\nDefinition\n```"] {
            #expect(NoteReferenceBlockLinks.links(in: text, markdownSpans: MarkdownLiveSpans.spans(text), verifiedScripture: []).isEmpty)
        }
    }

    @Test func usesExactUTF16HeaderTokensAndExistingRoutes() throws {
        let source = """
            😀 Ordinary John 3:17 and H430 sit in prose.

            **Baruch 6:73 LXX** Extracted text.

              h07225 רֵאשִׁית;
            Beginning.

            G3056 λόγος;
            Word.
            """
        let candidate = try #require(NoteScriptureBlock.candidates(in: source).first)
        let spans = MarkdownLiveSpans.spans(source)
        let links = NoteReferenceBlockLinks.links(in: source, markdownSpans: spans, verifiedScripture: [candidate])
        let text = source as NSString
        #expect(links.map { text.substring(with: $0.range) } == ["Baruch 6:73 LXX", "h07225", "G3056"])
        let scripture = try #require(links.first)
        #expect(scripture.url.scheme == "berean-note")
        #expect(String(scripture.url.absoluteString.dropFirst("berean-note:".count)).removingPercentEncoding == "Baruch 6:73 LXX")
        #expect(links.dropFirst().map { DeepLink.parse($0.url.absoluteString) } == [.lexicon(strongsNum: "H7225"), .lexicon(strongsNum: "G3056")])
        #expect(NoteReferenceBlockLinks.links(in: source, markdownSpans: spans, verifiedScripture: []) == Array(links.dropFirst()))
    }

    @Test func excludesStaleProofAndStillLiteralCodeAtTheSameOffset() throws {
        let original = "Intro\nJohn 3:16 Extracted text."
        let block = try #require(NoteScriptureBlock.candidates(in: original).first)
        let edited = original.replacingOccurrences(of: "Extracted", with: "Different")
        #expect(NoteReferenceBlockLinks.links(in: edited, markdownSpans: MarkdownLiveSpans.spans(edited), verifiedScripture: [block]).isEmpty)

        let fenced = "`````\nJohn 3:16 Extracted text.\nH7225 רֵאשִׁית;\nBeginning.\n`````"
        #expect(block.isCurrent(in: fenced))
        #expect(NoteReferenceBlockLinks.links(in: fenced, markdownSpans: MarkdownLiveSpans.spans(fenced), verifiedScripture: [block]).isEmpty)
    }

    @Test func leavesExplicitMarkdownDestinationsAndInlineCodeAlone() {
        let source = """
            [John 3:16](https://example.test/scripture) Extracted text.

            H7225 [Beginning](https://example.test/dictionary);
            Definition.

            `G3056 λόγος;`
            Word.
            """
        let spans = MarkdownLiveSpans.spans(source)
        #expect(NoteReferenceBlockLinks.links(in: source, markdownSpans: spans,
            verifiedScripture: NoteScriptureBlock.candidates(in: source)).isEmpty)
        let explicit = spans.compactMap { span -> String? in
            if case .link(let destination) = span.kind { return destination }
            return nil
        }
        #expect(Set(explicit) == ["https://example.test/scripture", "https://example.test/dictionary"])
    }
}

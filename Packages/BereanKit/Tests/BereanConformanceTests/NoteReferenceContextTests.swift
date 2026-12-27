import Foundation
import Testing
import BereanNotes

@Suite("Document-wide note reference context") struct NoteReferenceContextTests {
    @Test func nativeProjectionRetainsDefinitionsAcrossScriptureCardsWithoutChangingRawProjection() throws {
        let source = "😀 Before [**kind** word][grace].\r\n\r\nJohn 3:16 For God so loved the world.\r\n\r\nAfter [*care*][grace].\r\n\r\n[grace]: berean://lexicon/G26\r\n"
        let blocks = NoteScriptureBlock.candidates(in: source)
        #expect(blocks.count == 1)
        let raw = NoteReferencePreview.segments(in: source, verifiedScripture: blocks)
        let rendered = NoteReferencePreview.renderedSegments(in: source, verifiedScripture: blocks)
        let original = source as NSString
        let reconstructed = raw.map { segment in
            switch segment {
            case .markdown(let text): text
            case .reference(let card): original.substring(with: card.range)
            }
        }.joined()
        #expect(reconstructed.utf8.elementsEqual(source.utf8))
        let markdown = rendered.compactMap { if case .markdown(let text) = $0 { text } else { nil } }.joined()
        #expect(markdown.contains("[**kind** word](berean://lexicon/G26)"))
        #expect(markdown.contains("[*care*](berean://lexicon/G26)"))
        #expect(!markdown.contains("[grace]"))
        let rawCards = raw.compactMap { if case .reference(let card) = $0 { card } else { nil } }
        let renderedCards = rendered.compactMap { if case .reference(let card) = $0 { card } else { nil } }
        #expect(rawCards == renderedCards)
        #expect(renderedCards.map(\.range) == blocks.map(\.range))
        #expect(blocks.allSatisfy { $0.isCurrent(in: source) })
    }

    @Test func fragmentUsesFirstDocumentDefinitionAndPreparedContextIsImmutable() {
        var source = "[term]: berean://lexicon/H1\n\n[Father][term]\n\n[term]: berean://lexicon/H2\n"
        let snapshot = MarkdownLiveSpans.ReferencePreview(source)
        let range = (source as NSString).range(of: "[Father][term]")
        #expect(snapshot.source(in: range) == "[Father](berean://lexicon/H1)")
        source = source.replacingOccurrences(of: "lexicon/H1", with: "lexicon/H3")
        #expect(snapshot.source(in: range) == "[Father](berean://lexicon/H1)")
        #expect(MarkdownLiveSpans.ReferencePreview(source).source(in: range) == "[Father](berean://lexicon/H3)")
        #expect(snapshot.originalSource.contains("lexicon/H1"))
    }

    @Test func invalidAndSplitSurrogateRangesFailWithoutClampingOrOverflow() {
        let preview = MarkdownLiveSpans.ReferencePreview("😀 [Love][entry]\n[entry]: berean://lexicon/G26")
        for range in [NSRange(location: NSNotFound, length: 0), NSRange(location: 0, length: Int.max),
                      NSRange(location: -1, length: 1), NSRange(location: 1, length: 1),
                      NSRange(location: 1, length: 0)] {
            #expect(preview.source(in: range) == nil)
        }
        #expect(preview.source(in: NSRange(location: 0, length: 2)) == "😀")
        #expect(preview.source(in: NSRange(location: preview.originalSource.utf16.count, length: 0)) == "")
    }

    @Test func partialReferenceSlicesStayLiteralAndCompleteSlicesResolve() {
        let source = "Before [Love][entry] after.\n[entry]: berean://lexicon/G26"
        let preview = MarkdownLiveSpans.ReferencePreview(source)
        let original = source as NSString
        let link = original.range(of: "[Love][entry]")
        let partial = NSRange(location: link.location + 1, length: link.length - 2)
        #expect(preview.source(in: partial) == original.substring(with: partial))
        #expect(preview.source(in: link) == "[Love](berean://lexicon/G26)")
        #expect(preview.completeSource == "Before [Love](berean://lexicon/G26) after.\n")
    }
}

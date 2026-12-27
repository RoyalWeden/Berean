import Foundation
import Testing
import BereanNotes

@Suite("Imported note reference links") struct NoteReferenceStyleLinksTests {
    private func links(_ source: String) -> [(String, String)] {
        let text = source as NSString
        return MarkdownLiveSpans.spans(source).compactMap { span in
            guard case .link(let href) = span.kind else { return nil }
            return (text.substring(with: span.range), href)
        }
    }

    @Test func rendersFullCollapsedAndShortcutLinksWithOriginalOffsets() {
        let source = "😀 [Love][ GRACE ] and [Mercy][]; [Father].\n\n[grace]: <berean://lexicon/G26> \"Love\"\n[mercy]: berean-lexicon:H2617\n[father]: berean-native-dev://lexicon/H1\n"
        let result = links(source)
        #expect(result.map(\.0) == ["Love", "Mercy", "Father"])
        #expect(result.map(\.1) == ["berean://lexicon/G26", "berean-lexicon:H2617", "berean-native-dev://lexicon/H1"])
        #expect(NoteStrongsLinks.references(in: source) == ["G26", "H2617", "H1"])
        #expect((source as NSString).substring(with: MarkdownLiveSpans.spans(source).first { if case .link = $0.kind { true } else { false } }?.range ?? NSRange(location: 0, length: 0)) == "Love")
    }

    @Test func onlyRenderedUsesCreateBacklinksAndFirstDefinitionWins() {
        let source = "[word][shared]\n[shared]: berean://lexicon/H430\n[SHARED]: berean://lexicon/H1\n[unused]: berean://lexicon/G26\n[missing][unknown]\n"
        #expect(links(source).map(\.1) == ["berean://lexicon/H430"])
        #expect(NoteStrongsLinks.references(in: source) == ["H430"])
    }

    @Test func codeImagesCommentsEscapesWikiAndUnresolvedLinksStayLiteral() {
        let source = """
        `[code][term]`
        ```markdown
        [fenced][term]
        [hidden]: berean://lexicon/G26
        ```
        ![image][term]
        <!-- [comment][term] -->
        \\[escaped][term]
        [[wiki|term]]
        [unknown][missing]
        [visible][term]
        [term]: berean://lexicon/H430
        """
        #expect(links(source).map(\.0) == ["visible"])
        #expect(NoteStrongsLinks.references(in: source) == ["H430"])
    }

    @Test func definitionsAreHiddenWithoutChangingSourceOrFormattedLabels() {
        let source = "[**Love**][ term ]\r\n\r\n[TERM]: berean://lexicon/G26\r\n"
        let spans = MarkdownLiveSpans.spans(source)
        #expect(links(source).map(\.0) == ["**Love**"])
        #expect(spans.contains { $0.kind == .bold && (source as NSString).substring(with: $0.range) == "Love" })
        #expect(spans.contains { $0.kind == .hidden && (source as NSString).substring(with: $0.range).hasPrefix("[TERM]:") })
        let preview = MarkdownLiveSpans.resolvingReferenceLinksForPreview(source)
        #expect(preview.contains("[**Love**](berean://lexicon/G26)"))
        #expect(!preview.contains("[TERM]:"))
    }
    @Test func normalizesUnicodeLabelsWithoutCombiningAdjacentShortcuts() {
        let source = "[Straße] [Second] [words][NEW   WORD]\n[STRASSE]: berean://lexicon/H1\n[second]: berean://lexicon/H2\n[new word]: berean://lexicon/G26"
        #expect(links(source).map(\.0) == ["Straße", "Second", "words"])
        #expect(NoteStrongsLinks.references(in: source) == ["H1", "H2", "G26"])
    }

    @Test func permitsAngledAndEscapedParenthesesWithoutAcceptingBrokenDefinitions() {
        let source = #"[angle][a] [escaped][b] [broken][c]"# + "\n" + #"[a]: <https://example.test/word)>"# + "\n" + #"[b]: https://example.test/word\)"# + "\n" + #"[c]: https://example.test/(broken"#
        #expect(links(source).map(\.0) == ["angle", "escaped"])
        #expect(links(source).map(\.1) == ["https://example.test/word)", "https://example.test/word)"])
        let preview = MarkdownLiveSpans.resolvingReferenceLinksForPreview(source)
        #expect(preview.contains("[angle](https://example.test/word%29)"))
        #expect(preview.contains("[c]: https://example.test/(broken"))
    }

    @Test func codeInsideALinkLabelIsFormattedButWholeCodeIsNeverALink() {
        let source = "[code `value`][term] and `[literal][term]`\n[term]: berean://lexicon/H430"
        #expect(links(source).map(\.0) == ["code `value`"])
        #expect(NoteStrongsLinks.references(in: source) == ["H430"])
        let preview = MarkdownLiveSpans.resolvingReferenceLinksForPreview(source)
        #expect(preview.contains("[code `value`](berean://lexicon/H430)"))
        #expect(preview.contains("`[literal][term]`"))
    }

}

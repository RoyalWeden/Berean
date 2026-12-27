import Foundation
import Testing
import BereanNotes

struct NoteLexiconBlockTests {
    @Test func recognizesVisibleFormattedHeadingsAndPreservesRawRanges() throws {
        for heading in ["**h03068** יהוה;", "*h03068 יהוה;*", "==h03068== יהוה;",
                        "<mark class=\"hl-blue\">h03068</mark> יהוה;", "<u>h03068</u> יהוה;",
                        "  **h03068\u{00A0}יהוה;**", "h0**3068** יהוה;"] {
            let definition = "The **divine** name."
            let source = "😀 Before\r\n\r\n" + heading + "\r\n" + definition + "\r\nAfter"
            let block = try #require(NoteLexiconBlock.detect(in: source).first)
            let raw = source as NSString
            #expect(block.number == "H3068")
            #expect(raw.substring(with: block.heading) == heading)
            #expect(raw.substring(with: block.definition) == definition)
            #expect(raw.substring(with: block.range) == heading + "\r\n" + definition)
            let token = raw.substring(with: block.numberRange)
            #expect(token == (heading.hasPrefix("h0**") ? "h0**3068" : "h03068"))
        }
    }

    @Test func formattingDoesNotUnprotectLiteralOrStructuredEntries() {
        for source in ["\\**G5485** grace;\nDefinition", "\\G5485 grace;\nDefinition",
                       "**G5485** grace;\n\t ", "**G5485** grace;\n# Heading",
                       "[**G5485** grace;](https://example.test)\nDefinition",
                       "**G5485** grace;\n[Definition](https://example.test)",
                       "`**G5485** grace;`\nDefinition", "> **G5485** grace;\n> Definition",
                       "- **G5485** grace;\nDefinition", "```\n**G5485** grace;\nDefinition\n```",
                       "| **G5485** grace; |\n| --- |\n| Definition |"] {
            #expect(NoteLexiconBlock.detect(in: source).isEmpty, "Unexpected block: \(source)")
        }
    }

    @Test func detectsCopiedEntriesWithoutChangingUTF16Source() throws {
        let text = "😀 Before\r\n\r\nG5485 χάρις cháris;\r\nfrom G5463; grace:—favour\r\n\r\nAfter"
        let block = try #require(NoteLexiconBlock.detect(in: text).first)
        #expect(block.number == "G5485")
        #expect((text as NSString).substring(with: block.heading) == "G5485 χάρις cháris;")
        #expect((text as NSString).substring(with: block.definition) == "from G5463; grace:—favour")
        #expect((text as NSString).substring(with: block.range) == "G5485 χάρις cháris;\r\nfrom G5463; grace:—favour")
    }
    @Test func recognizesHebrewAndAdjacentEntries() {
        let text = "h03068 יהוה Yehovah;\nThe divine name\nG5485 χάρις cháris;\nGrace"
        #expect(NoteLexiconBlock.detect(in: text).map(\.number) == ["H3068", "G5485"])
    }
    @Test func doesNotBoxPlainReferencesOrUnfinishedEntries() {
        for text in ["G5485", "G5485\nGrace", "G5485 grace;", "G5485 grace;\n\nNext",
                     "G0 word;\nDefinition", "G123456 word;\nDefinition", "Word G5485 grace;\nDefinition",
                     "G5485 grace;\n# Heading"] {
            #expect(NoteLexiconBlock.detect(in: text).isEmpty, "Unexpected block: \(text)")
        }
    }
    @Test func excludesCodeLinksTablesAndOtherStructuredBlocks() {
        for text in ["```\nG5485 grace;\nDefinition\n```", "~~~\nG5485 grace;\nDefinition\n~~~",
                     "`G5485 grace;`\nDefinition", "[G5485 grace;](url)\nDefinition",
                     "# G5485 grace;\nDefinition", "> G5485 grace;\n> Definition",
                     "- G5485 grace;\nDefinition", "| G5485 grace; |\n| --- |\n| Definition |"] {
            #expect(NoteLexiconBlock.detect(in: text).isEmpty, "Unexpected block: \(text)")
        }
    }
    @Test func stopsAtTwoLinesAndSupportsLoneCarriageReturns() throws {
        let text = "H3068 יהוה;\rDivine name\rMy commentary"
        let block = try #require(NoteLexiconBlock.detect(in: text).first)
        #expect((text as NSString).substring(with: block.range) == "H3068 יהוה;\rDivine name")
    }
}

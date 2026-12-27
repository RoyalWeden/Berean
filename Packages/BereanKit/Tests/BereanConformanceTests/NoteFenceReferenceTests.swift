import Foundation
import Testing
import BereanNotes

@Suite("Literal code and automatic note blocks") struct NoteFenceReferenceTests {
    @Test func shorterFenceCannotExposeReferenceBlocks() {
        let markdown = "````markdown\n```\nH776 earth\na literal definition\n`````\nG25 love\na real definition"
        #expect(NoteLexiconBlock.detect(in: markdown).map(\.number) == ["G25"])
        let source = markdown as NSString
        #expect(MarkdownLiveSpans.spans(markdown).contains {
            $0.kind == .codeBlock && source.substring(with: $0.range) == "H776 earth"
        })
    }
    @Test func differentMarkerAndInfoCannotCloseCode() {
        let markdown = "~~~swift\n```\nH776 earth\nliteral\n~~~not a closer\nG25 love\nalso literal\n~~~\nH430 God\nreal definition"
        #expect(NoteLexiconBlock.detect(in: markdown).map(\.number) == ["H430"])
    }
    @Test func unterminatedLongFenceKeepsReferencesLiteral() {
        let markdown = "````\n```\nH776 earth\nliteral definition"
        #expect(NoteLexiconBlock.detect(in: markdown).isEmpty)
        #expect(NoteScriptureBlock.candidates(in: "````\n```\nJohn 3:16 For God so loved the world").isEmpty)
    }
    @Test func slashCompletionStaysLiteralInsideNestedFence() {
        let markdown = "````\n```\n/head"
        #expect(NoteSlashCompletion.detect(in: markdown, selection: NSRange(location: markdown.utf16.count, length: 0)) == nil)
        let prose = markdown + "\n````\n/head"
        #expect(NoteSlashCompletion.detect(in: prose, selection: NSRange(location: prose.utf16.count, length: 0))?.query == "head")
    }
    @Test func sharedBoundaryAllowsWhitespaceAndLongerClose() throws {
        let fence = try #require(NoteCodeFence(opening: "  ````swift"))
        #expect(!fence.closes("```"))
        #expect(!fence.closes("~~~~"))
        #expect(!fence.closes("````swift"))
        #expect(fence.closes("\t`````  "))
        #expect(NoteCodeFence(opening: "```a``b```") == nil)
    }
}

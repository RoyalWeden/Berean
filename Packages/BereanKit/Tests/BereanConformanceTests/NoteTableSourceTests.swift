import Foundation
import Testing
import BereanNotes

@Suite("source preserving GFM tables")
struct NoteTableSourceTests {
    @Test func optionalOuterPipesAndIndentation() {
        for (header, rule, body) in [
            ("Word | Meaning", "--- | ---", "love | charity"),
            ("| Word | Meaning", "| --- | ---", "| love | charity"),
            ("Word | Meaning |", "--- | --- |", "love | charity |"),
            ("  | Word | Meaning |", "  | --- | --- |", "  | love | charity |"),
            ("| Word | Meaning |", "--- | ---", "love | charity |")
        ] {
            let source = [header, rule, body].joined(separator: "\r\n")
            let original = source
            let spans = MarkdownLiveSpans.spans(source)
            #expect(spans.filter { $0.kind == .tableHeader }.count == 1)
            #expect(spans.filter { $0.kind == .tableRow }.count == 2)
            #expect(spans.filter { $0.kind == .tableRule }.count == 1)
            #expect(source == original)
            for span in spans { #expect(span.range.upperBound <= source.utf16.count) }
        }
    }

    @Test func metadataKeepsActualDelimitersAndFullUTF16Cells() throws {
        let source = "📝 prefix\r\n  🕊️ \\| name | `C\\|D`  " as NSString
        let start = source.range(of: "  🕊️").location
        let range = NSRange(location: start, length: source.length - start)
        let row = try #require(MarkdownLiveSpans.tableRow(in: source, range: range))
        #expect(row.cells.map { source.substring(with: $0) } == ["🕊️ \\| name ", " `C\\|D`  "])
        #expect(row.delimiters.count == 1)
        #expect(!row.hasLeadingPipe && !row.hasTrailingPipe)
        #expect(row.indentation == NSRange(location: start, length: 2))
        #expect(row.cells == MarkdownLiveSpans.tableCells(in: source, range: range))
        #expect(row.delimiters.allSatisfy { source.character(at: $0) == 124 })
        let outer = "   | a | b |  " as NSString
        let outerRow = try #require(MarkdownLiveSpans.tableRow(in: outer, range: NSRange(location: 0, length: outer.length)))
        #expect(outerRow.hasLeadingPipe && outerRow.hasTrailingPipe)
        #expect(outerRow.cells.map { outer.substring(with: $0) } == [" a ", " b "])
        #expect(outerRow.delimiters == [3, 7, 11])
    }

    @Test func literalPipeProseAndInvalidBlocksStayLiteral() {
        for source in [
            "A | B", "A | B\n--- | --- | ---", "A | B\n--- | nope",
            "    A | B\n    --- | ---", "\tA | B\n\t--- | ---",
            "# A | B\n--- | ---", "> A | B\n--- | ---",
            "  # A | B\n  --- | ---", "  > A | B\n  --- | ---",
            "- A | B\n--- | ---", "1. A | B\n--- | ---",
            "```\nA | B\n--- | ---\n```", "A\n---"
        ] {
            let spans = MarkdownLiveSpans.spans(source)
            #expect(!spans.contains { $0.kind == .tableHeader })
            if source == "A | B" {
                #expect(!spans.contains { $0.kind == .tableRow })
                #expect(MarkdownLiveSpans.plainText(source) == source)
            }
        }
    }

    @Test func escapedPipeTablesKeepSourceCoordinates() throws {
        let source = "prefix 📝\r\n\r\n 🕊️ \\| name | `C\\|D`\r\n :--- | ---: \r\n α | β\r\n"
        let ns = source as NSString
        let spans = MarkdownLiveSpans.spans(source)
        let header = try #require(spans.first { $0.kind == .tableHeader })
        #expect(ns.substring(with: header.range) == " 🕊️ \\| name | `C\\|D`")
        let cells = MarkdownLiveSpans.tableCells(in: ns, range: header.range)
        #expect(cells.map { ns.substring(with: $0) } == ["🕊️ \\| name ", " `C\\|D`"])
        let hiddenBackslashes = spans.filter { $0.kind == .hidden && ns.substring(with: $0.range) == "\\" }
        #expect(hiddenBackslashes.count == 2)
        #expect(hiddenBackslashes.allSatisfy { $0.range.location >= header.range.location && $0.range.upperBound <= header.range.upperBound })
        #expect(ns.substring(with: NSRange(location: 0, length: header.range.location)) == "prefix 📝\r\n\r\n")
    }

    @Test func tableBodyStopsAtPlainParagraphOrOversizedRow() {
        let source = "A | B\n--- | ---\nx | y\nordinary paragraph\nz | q\n"
        let spans = MarkdownLiveSpans.spans(source)
        #expect(spans.filter { $0.kind == .tableRow }.count == 2)
        let oversized = "A | B\n--- | ---\nx | y | z\nq | r"
        #expect(MarkdownLiveSpans.spans(oversized).filter { $0.kind == .tableRow }.count == 1)
        let short = "A | B\n--- | ---\n| x |"
        #expect(MarkdownLiveSpans.spans(short).filter { $0.kind == .tableRow }.count == 2)
        let single = "| A |\n| --- |\n| x |"
        #expect(MarkdownLiveSpans.spans(single).filter { $0.kind == .tableHeader }.count == 1)
    }
}

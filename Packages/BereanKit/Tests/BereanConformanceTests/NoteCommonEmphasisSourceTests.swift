import Foundation
import Testing
import BereanNotes

@Suite("Exact source ownership of note formatting") struct NoteCommonEmphasisSourceTests {
    @Test(arguments: [false, true])
    func canonicalEquivalentLinesNeverReuseDifferentUTF16Offsets(composedFirst: Bool) {
        // Separate prefixes keep parameterized runs independent of each other's cache.
        let prefix = composedFirst ? "Composed first: " : "Decomposed first: "
        let composed = prefix + String(repeating: "café ", count: 12) + "**mercy**"
        let decomposed = prefix + String(repeating: "cafe\u{301} ", count: 12) + "**mercy**"
        #expect(composed == decomposed)
        #expect(composed.utf16.count != decomposed.utf16.count)
        for source in composedFirst ? [composed, decomposed, composed] : [decomposed, composed, decomposed] {
            let spans = MarkdownLiveSpans.spans(source)
            let text = source as NSString
            let rangesValid = spans.allSatisfy { $0.range.location >= 0 && $0.range.location <= text.length && $0.range.length <= text.length - $0.range.location }
            #expect(rangesValid)
            guard rangesValid else { continue } // Report stale offsets without crashing the test process.
            #expect(spans.filter { $0.kind == .bold }.map { text.substring(with: $0.range) } == ["mercy"])
            let expected = source.replacingOccurrences(of: "**", with: "")
            #expect(MarkdownLiveSpans.plainText(source).utf8.elementsEqual(expected.utf8))
        }
    }
}

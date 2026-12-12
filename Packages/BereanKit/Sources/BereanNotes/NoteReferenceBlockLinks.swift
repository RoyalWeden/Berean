import Foundation
import BereanReference

/// Navigation targets owned by reference blocks, independent of inline auto-link preferences.
public enum NoteReferenceBlockLinks {
    public struct Link: Equatable, Sendable {
        public let range: NSRange
        public let url: URL
    }

    public static func links(in text: String, markdownSpans: [MarkdownLiveSpans.Span],
                             verifiedScripture: [NoteScriptureBlock]) -> [Link] {
        var links = verifiedScripture.compactMap { block -> Link? in
            guard block.isCurrent(in: text),
                  let reference = block.reference.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                  let url = URL(string: "berean-note:" + reference) else { return nil }
            return Link(range: block.referenceRange, url: url)
        }

        for block in NoteLexiconBlock.detect(in: text, spans: markdownSpans) {
            guard let url = URL(string: "berean-native-dev://lexicon/" + block.number) else { continue }
            links.append(Link(range: block.numberRange, url: url))
        }

        guard !links.isEmpty else { return [] }
        let protected = NoteStrongsLinks.protectedRanges(in: NoteImages.maskingSources(text), markdownSpans: markdownSpans)
        return links.filter { link in
            !protected.contains { NSIntersectionRange($0, link.range).length > 0 }
        }
    }
}

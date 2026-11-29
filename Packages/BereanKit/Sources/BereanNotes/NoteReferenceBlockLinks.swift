import Foundation
import BereanReference

/// Navigation targets owned by reference blocks, independent of inline auto-link preferences.
public enum NoteReferenceBlockLinks {
    public struct Link: Equatable, Sendable {
        public let range: NSRange
        public let url: URL
    }

    // A prefilter only. The dictionary block detector owns the actual grammar.
    private static let possibleDictionary = try! NSRegularExpression(pattern: #"(?m)^\h*[HhGg][0-9]"#)

    public static func links(in text: String, markdownSpans: [MarkdownLiveSpans.Span],
                             verifiedScripture: [NoteScriptureBlock]) -> [Link] {
        let source = text as NSString
        var links = verifiedScripture.compactMap { block -> Link? in
            guard block.isCurrent(in: text),
                  let reference = block.reference.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                  let url = URL(string: "berean-note:" + reference) else { return nil }
            return Link(range: block.referenceRange, url: url)
        }

        if possibleDictionary.firstMatch(in: text, range: NSRange(location: 0, length: source.length)) != nil {
            for block in NoteLexiconBlock.detect(in: text, spans: markdownSpans) {
                // Find the source token in the heading, since canonicalizing
                // a zero-padded or lowercase number changes its spelling/length.
                let position = source.rangeOfCharacter(from: .whitespaces.inverted, range: block.heading).location
                guard position != NSNotFound else { continue }
                let remainder = NSRange(location: position, length: block.heading.upperBound - position)
                let end = source.rangeOfCharacter(from: .whitespaces, range: remainder).location
                guard end != NSNotFound,
                      let url = URL(string: "berean-native-dev://lexicon/" + block.number) else { continue }
                links.append(Link(range: NSRange(location: position, length: end - position), url: url))
            }
        }

        guard !links.isEmpty else { return [] }
        let protected = NoteStrongsLinks.protectedRanges(in: NoteImages.maskingSources(text), markdownSpans: markdownSpans)
        return links.filter { link in
            !protected.contains { NSIntersectionRange($0, link.range).length > 0 }
        }
    }
}

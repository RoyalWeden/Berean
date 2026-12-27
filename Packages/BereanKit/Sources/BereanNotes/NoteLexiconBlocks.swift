import Foundation
import BereanReference

/// The two-line dictionary format used by the original editor and dictionary Copy.
/// These are presentation ranges only: detection never rewrites a saved note.
public struct NoteLexiconBlock: Equatable, Sendable {
    public let range: NSRange
    public let heading: NSRange
    public let definition: NSRange
    public let number: String
    /// Source extent of the visible ID, excluding surrounding formatting delimiters.
    /// Delimiters between ID characters remain inside this extent and stay hidden.
    public let numberRange: NSRange

    public static func detect(in text: String, spans: [MarkdownLiveSpans.Span]? = nil) -> [Self] {
        let source = text as NSString
        let spans = spans ?? MarkdownLiveSpans.spans(text)
        var hidden = IndexSet()
        for span in spans where span.kind == .hidden && span.range.location >= 0
            && span.range.length > 0 && span.range.location <= source.length
            && span.range.length <= source.length - span.range.location {
            hidden.insert(integersIn: span.range.location..<span.range.upperBound)
        }
        func visible(_ range: NSRange) -> (text: String, offsets: [Int]) {
            var units: [UInt16] = [], offsets: [Int] = []
            for offset in range.location..<range.upperBound where !hidden.contains(offset) {
                let unit = source.character(at: offset)
                // Match the original rich editor's length-preserving whitespace normalization.
                units.append([0x00A0, 0x2007, 0x202F, 0x2009].contains(unit) ? 0x20 : unit)
                offsets.append(offset)
            }
            return (String(decoding: units, as: UTF16.self), offsets)
        }
        var lines: [NSRange] = []
        var offset = 0
        while offset < source.length {
            var next = 0, end = 0
            source.getLineStart(nil, end: &next, contentsEnd: &end, for: NSRange(location: offset, length: 0))
            lines.append(NSRange(location: offset, length: end - offset))
            guard next > offset else { break }
            offset = next
        }
        func eligible(_ line: NSRange) -> Bool {
            !spans.contains { span in
                guard NSIntersectionRange(span.range, line).length > 0 else { return false }
                switch span.kind {
                case .code, .codeBlock, .heading, .quote, .bullet, .task, .tableRow, .tableRule,
                     .tableHeader, .rule, .image, .structure, .link, .wikilink: return true
                default: return false
                }
            }
        }
        var blocks: [Self] = []
        var i = 0
        while i + 1 < lines.count {
            let heading = lines[i], definition = lines[i + 1]
            guard eligible(heading), eligible(definition) else { i += 1; continue }
            let projected = visible(heading)
            let line = projected.text as NSString
            guard let match = header.firstMatch(in: projected.text, range: NSRange(location: 0, length: line.length)),
                  let number = StrongsId.normalize(line.substring(with: match.range(at: 1))) else { i += 1; continue }
            let body = visible(definition).text.trimmingCharacters(in: .whitespaces)
            if !body.isEmpty, !body.hasPrefix("#") {
                let token = match.range(at: 1)
                let first = projected.offsets[token.location], last = projected.offsets[token.upperBound - 1]
                blocks.append(Self(range: NSRange(location: heading.location, length: NSMaxRange(definition) - heading.location),
                                   heading: heading, definition: definition, number: number,
                                   numberRange: NSRange(location: first, length: last - first + 1)))
                i += 2
            } else { i += 1 }
        }
        return blocks
    }

    private static let header = try! NSRegularExpression(pattern: #"^\h*([HGhg][0-9]{1,5})(?=[ \t]+\S)"#)
}

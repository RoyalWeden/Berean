import Foundation

/// A conservative single-line reference-link resolver for imported note source.
/// It adds styling ranges, never replaces or serializes the saved Markdown.
enum NoteReferenceStyleLinks {
    private static let definition = try! NSRegularExpression(pattern:
        #"(?m)^[ ]{0,3}\[((?:\\.|[^\[\]\\\r\n])+)\]:[ \t]*(?:<((?:\\.|[^<>\\\r\n])*)>|((?:\\.|[^\s<>\\])+))(?:[ \t]+(?:"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|\((?:\\.|[^)\\])*\)))?[ \t]*\r?$"#)
    private static let use = try! NSRegularExpression(pattern:
        #"!?\[((?:\\.|[^\[\]\\\r\n])+)\](?:\[((?:\\.|[^\[\]\\\r\n])*)\])?"#)
    private static let comments = try! NSRegularExpression(pattern: #"<!--[\s\S]*?(?:-->|$)"#)
    private static let escapedPunctuation = try! NSRegularExpression(pattern: #"\\([!-/:-@\[-`{-~])"#)

    private struct Resolution {
        var spans: [MarkdownLiveSpans.Span] = []
        var replacements: [(NSRange, String)] = []
    }

    static func spans(in text: String, existing: [MarkdownLiveSpans.Span]) -> [MarkdownLiveSpans.Span] {
        resolve(text, existing: existing).spans
    }

    static func previewSource(in text: String, existing: [MarkdownLiveSpans.Span]) -> String {
        let resolution = resolve(text, existing: existing)
        guard !resolution.replacements.isEmpty else { return text }
        let preview = NSMutableString(string: text)
        for (range, replacement) in resolution.replacements.sorted(by: { $0.0.location > $1.0.location }) {
            preview.replaceCharacters(in: range, with: replacement)
        }
        return preview as String
    }

    private static func resolve(_ text: String, existing: [MarkdownLiveSpans.Span]) -> Resolution {
        guard text.contains("]:") else { return Resolution() }
        let source = text as NSString
        let full = NSRange(location: 0, length: source.length)
        let inlineCode = existing.filter { $0.kind == .code }.map(\.range)
        var protected = existing.compactMap { span -> NSRange? in
            switch span.kind {
            case .codeBlock, .structure, .link, .wikilink, .image: return span.range
            default: return nil
            }
        }
        protected += comments.matches(in: text, range: full).map(\.range)
        func overlaps(_ range: NSRange) -> Bool {
            protected.contains { NSIntersectionRange($0, range).length > 0 }
                || inlineCode.contains { NSLocationInRange(range.location, $0) || NSLocationInRange(range.upperBound - 1, $0) }
        }
        func unescape(_ value: String) -> String {
            escapedPunctuation.stringByReplacingMatches(in: value,
                range: NSRange(location: 0, length: (value as NSString).length), withTemplate: "$1")
        }
        func key(_ label: String) -> String {
            label.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                .folding(options: .caseInsensitive, locale: Locale(identifier: "en_US_POSIX"))
        }
        var destinations: [String: String] = [:]
        var result: [MarkdownLiveSpans.Span] = []
        var replacements: [(NSRange, String)] = []
        for match in definition.matches(in: text, range: full) where !overlaps(match.range) {
            let label = key(source.substring(with: match.range(at: 1)))
            let destinationRange = match.range(at: 2).location == NSNotFound ? match.range(at: 3) : match.range(at: 2)
            let rawDestination = source.substring(with: destinationRange)
            let destination = unescape(rawDestination)
            // Keep unsupported/invalid destinations literal instead of inventing a target.
            guard !label.isEmpty, label.utf16.count <= 999, !destination.isEmpty,
                  destination.rangeOfCharacter(from: CharacterSet(charactersIn: "<>\r\n")) == nil,
                  match.range(at: 2).location != NSNotFound || balancedParentheses(rawDestination) else { continue }
            if destinations[label] == nil { destinations[label] = destination }
            result.append(.init(match.range, .hidden))
            replacements.append((match.range, ""))
        }
        guard !destinations.isEmpty else { return Resolution() }
        protected += result.map(\.range)
        for match in use.matches(in: text, range: full) {
            let whole = match.range
            guard !overlaps(whole), !isEscaped(whole.location, source), source.character(at: whole.location) != 33 else { continue }
            // An unresolved inline link or wiki construct must not turn into a shortcut.
            if whole.location > 0, source.character(at: whole.location - 1) == 91 { continue }
            if whole.upperBound < source.length, [40, 58, 93].contains(source.character(at: whole.upperBound)) { continue }
            let labelRange = match.range(at: 1)
            let explicit = match.range(at: 2)
            let lookup = explicit.location != NSNotFound && explicit.length > 0 ? explicit : labelRange
            guard let href = destinations[key(source.substring(with: lookup))] else { continue }
            result.append(.init(labelRange, .link(href)))
            // Read-only previews parse blocks independently. Inline their resolved target
            // in a disposable copy; editor/source offsets remain those of the original.
            let allowed = CharacterSet.urlFragmentAllowed.union(CharacterSet(charactersIn: "%#[]"))
                .subtracting(CharacterSet(charactersIn: "()"))
            let destination = href.addingPercentEncoding(withAllowedCharacters: allowed) ?? href
            replacements.append((whole, "[" + source.substring(with: labelRange) + "](" + destination + ")"))
            result.append(.init(NSRange(location: whole.location, length: labelRange.location - whole.location), .hidden))
            result.append(.init(NSRange(location: labelRange.upperBound, length: whole.upperBound - labelRange.upperBound), .hidden))
        }
        return Resolution(spans: result, replacements: replacements)
    }

    private static func isEscaped(_ offset: Int, _ source: NSString) -> Bool {
        var start = offset
        while start > 0, source.character(at: start - 1) == 92 { start -= 1 }
        return (offset - start) % 2 == 1
    }

    private static func balancedParentheses(_ text: String) -> Bool {
        var depth = 0
        var escaped = false
        for character in text {
            if escaped { escaped = false; continue }
            if character == "\\" { escaped = true; continue }
            if character == "(" { depth += 1 }
            if character == ")" { depth -= 1; if depth < 0 { return false } }
        }
        return depth == 0
    }
}

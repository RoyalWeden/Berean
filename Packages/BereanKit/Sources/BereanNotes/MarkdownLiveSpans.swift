import Foundation

/// Live-preview spans for a Markdown note (ADR-0014): the editor keeps the note's Markdown source byte-for-byte in its
/// text storage and only *styles* it — markup characters are hidden (null glyphs), formatted runs get fonts/colours,
/// list markers draw as bullets. Nothing is re-serialized, so every construct of the existing ProseMirror dialect
/// (callouts, columns, threads, Study Trail embeds, tables, images, highlights with colours, wikilinks) survives editing.
/// Ranges are UTF-16 (NSString) ranges.
public enum MarkdownLiveSpans {
    public enum Kind: Equatable, Sendable {
        case hidden
        case bold, italic, strike, underline, code
        case highlight(String?)          // colour name or nil (==text==)
        case link(String)                // URL
        case wikilink(String)            // target note title
        case heading(Int)
        case quote                       // a blockquote / callout line (whole line)
        case calloutLabel(String)        // the "[!type]" marker, drawn as its label
        case bullet                      // list marker drawn as "•"
        case task(Bool)                  // "[ ]" / "[x]" drawn as a box
        case codeBlock                   // fenced code (whole line, fences included)
        case tableRow, tableRule         // "| a | b |" rows; the "|---|" separator row
        case tableHeader
        case rule                        // horizontal rule line
        case image(String)               // alt text (the image source is hidden)
        case structure                   // berean:* comment lines (columns/threads/trail) — hidden but kept
    }

    public struct Span: Equatable, Sendable {
        public var range: NSRange
        public var kind: Kind
        public init(_ range: NSRange, _ kind: Kind) { self.range = range; self.kind = kind }
    }

    static func rx(_ p: String, _ o: NSRegularExpression.Options = []) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: o) }
    nonisolated(unsafe) static let heading = rx("^(#{1,6})([ \\t]+)")
    nonisolated(unsafe) static let quote = rx("^((?:> ?)+)")
    nonisolated(unsafe) static let callout = rx("^\\[!([A-Za-z]+)\\][ \\t]?")
    nonisolated(unsafe) static let list = rx("^([ \\t\\u00A0]*)([-*+]|\\d+[.)])([ \\t]+)")
    nonisolated(unsafe) static let task = rx("^\\[([ xX])\\][ \\t]")
    nonisolated(unsafe) static let ruleLine = rx("^[ \\t]*(?:-[ \\t]*){3,}$|^[ \\t]*(?:\\*[ \\t]*){3,}$|^[ \\t]*(?:_[ \\t]*){3,}$")
    nonisolated(unsafe) static let tableRule = rx("^[ \\t]*\\|?[ \\t]*:?-{3,}:?[ \\t]*(?:\\|[ \\t]*:?-{3,}:?[ \\t]*)*\\|?[ \\t]*$")
    nonisolated(unsafe) static let structureLine = rx("^[ \\t]*<!--\\s*/?berean:[^>]*-->[ \\t]*$")

    // Inline patterns, applied in order; earlier matches win (code spans first, so their contents stay literal).
    nonisolated(unsafe) static let inline: [(NSRegularExpression, (NSTextCheckingResult, NSString) -> [Span])] = [
        (rx("(?<!`)(`+)(?!`)(.+?)(?<!`)\\1(?!`)"), { m, _ in [Span(m.range(at: 1), .hidden), Span(m.range(at: 2), .code), Span(NSRange(location: NSMaxRange(m.range(at: 2)), length: m.range(at: 1).length), .hidden)] }),
        (rx("!\\[([^\\]]*)\\]\\(([^()\\\\]*(?:\\\\.[^()\\\\]*)*)\\)"), { m, s in
            let rawAlt = s.substring(with: m.range(at: 1)) as NSString
            let w = rawAlt.range(of: "|w", options: .backwards)
            let altLen = w.location == NSNotFound ? rawAlt.length : w.location
            let altRange = NSRange(location: m.range(at: 1).location, length: altLen)
            return [Span(NSRange(location: m.range.location, length: 2), .hidden), Span(altRange, .image(rawAlt.substring(to: altLen))),
                    Span(NSRange(location: NSMaxRange(altRange), length: NSMaxRange(m.range) - NSMaxRange(altRange)), .hidden)]
        }),
        (rx("\\[\\[([^\\]|]+)\\|([^\\]]+)\\]\\]"), { m, s in
            [Span(NSRange(location: m.range.location, length: m.range(at: 2).location - m.range.location), .hidden),
             Span(m.range(at: 2), .wikilink(s.substring(with: m.range(at: 1)))), Span(NSRange(location: NSMaxRange(m.range(at: 2)), length: 2), .hidden)]
        }),
        (rx("\\[\\[([^\\]]+)\\]\\]"), { m, s in
            [Span(NSRange(location: m.range.location, length: 2), .hidden), Span(m.range(at: 1), .wikilink(s.substring(with: m.range(at: 1)))),
             Span(NSRange(location: NSMaxRange(m.range(at: 1)), length: 2), .hidden)]
        }),
        (rx("\\[([^\\]]+)\\]\\(([^)\\s]+)(?:\\s+\"[^\"]*\")?\\)"), { m, s in
            [Span(NSRange(location: m.range.location, length: 1), .hidden), Span(m.range(at: 1), .link(s.substring(with: m.range(at: 2)))),
             Span(NSRange(location: NSMaxRange(m.range(at: 1)), length: NSMaxRange(m.range) - NSMaxRange(m.range(at: 1))), .hidden)]
        }),
        (rx("<mark class=\"hl-([a-z]+)\">(.+?)</mark>"), { m, s in
            [Span(NSRange(location: m.range.location, length: m.range(at: 2).location - m.range.location), .hidden),
             Span(m.range(at: 2), .highlight(s.substring(with: m.range(at: 1)))), Span(NSRange(location: NSMaxRange(m.range(at: 2)), length: 7), .hidden)]
        }),
        (rx("<u>(.+?)</u>"), { m, _ in wrap(m, 3, 4, .underline) }),
        (rx("\\*\\*(?=\\S)(.+?)(?<=\\S)\\*\\*"), { m, _ in wrap(m, 2, 2, .bold) }),
        (rx("__(?=\\S)(.+?)(?<=\\S)__"), { m, _ in wrap(m, 2, 2, .bold) }),
        (rx("~~(?=\\S)(.+?)(?<=\\S)~~"), { m, _ in wrap(m, 2, 2, .strike) }),
        (rx("==(?=\\S)(.+?)(?<=\\S)=="), { m, _ in wrap(m, 2, 2, .highlight(nil)) }),
        (rx("(?<![*\\w])\\*(?=[^\\s*])(.+?)(?<=[^\\s*])\\*(?![*\\w])"), { m, _ in wrap(m, 1, 1, .italic) }),
        (rx("(?<![_\\w])_(?=[^\\s_])(.+?)(?<=[^\\s_])_(?![_\\w])"), { m, _ in wrap(m, 1, 1, .italic) }),
    ]

    static func wrap(_ m: NSTextCheckingResult, _ open: Int, _ close: Int, _ k: Kind) -> [Span] {
        [Span(NSRange(location: m.range.location, length: open), .hidden), Span(m.range(at: 1), k),
         Span(NSRange(location: NSMaxRange(m.range) - close, length: close), .hidden)]
    }

    /// All spans of a document. Table recognition uses adjacent source lines;
    /// pipe-containing prose is not promoted to a table without a separator.
    public static func spans(_ text: String) -> [Span] {
        let existing = baseSpans(text)
        return existing + NoteReferenceStyleLinks.spans(in: text, existing: existing)
    }

    /// A disposable display copy for block-by-block rich previews, Share and Print.
    /// Saved source and all editor/navigation ranges remain unchanged.
    public static func resolvingReferenceLinksForPreview(_ text: String) -> String {
        ReferencePreview(text).completeSource
    }

    /// Immutable document context for independently rendered fragments. All ranges
    /// refer to original UTF-16 source, never an already transformed display copy.
    public struct ReferencePreview: Sendable {
        public let originalSource: String
        private let edits: [(NSRange, String)]

        public init(_ text: String) {
            originalSource = text
            edits = text.contains("]:") ? NoteReferenceStyleLinks.previewEdits(in: text,
                existing: MarkdownLiveSpans.baseSpans(text)).sorted { $0.0.location > $1.0.location } : []
        }

        public var completeSource: String {
            source(in: NSRange(location: 0, length: originalSource.utf16.count)) ?? originalSource
        }

        /// Invalid or split-surrogate ranges fail explicitly. A slice cutting a
        /// reference keeps its literal source rather than applying half an edit.
        public func source(in range: NSRange) -> String? {
            let original = originalSource as NSString
            guard range.location >= 0, range.length >= 0, range.location <= original.length,
                  range.length <= original.length - range.location else { return nil }
            func isScalarBoundary(_ offset: Int) -> Bool {
                guard offset > 0, offset < original.length else { return true }
                return !(0xD800...0xDBFF).contains(original.character(at: offset - 1))
                    || !(0xDC00...0xDFFF).contains(original.character(at: offset))
            }
            guard isScalarBoundary(range.location), isScalarBoundary(range.upperBound) else { return nil }
            let contained = edits.filter { $0.0.location >= range.location && $0.0.upperBound <= range.upperBound }
            let text = original.substring(with: range)
            guard !contained.isEmpty else { return text }
            let display = NSMutableString(string: text)
            for (edit, replacement) in contained {
                display.replaceCharacters(in: NSRange(location: edit.location - range.location, length: edit.length), with: replacement)
            }
            return display as String
        }
    }

    private static func baseSpans(_ text: String) -> [Span] {
        let source = text as NSString
        var lines: [(range: NSRange, spans: [Span])] = []
        var fence: NoteCodeFence?, start = 0
        while start < source.length {
            var end = 0, contentsEnd = 0
            source.getLineStart(nil, end: &end, contentsEnd: &contentsEnd,
                                for: NSRange(location: start, length: 0))
            let range = NSRange(location: start, length: contentsEnd - start)
            lines.append((range, lineSpans(source, range, inFence: &fence)))
            guard end > start else { break }
            start = end
        }
        func candidate(_ index: Int) -> TableRow? {
            guard lines.indices.contains(index), !lines[index].spans.contains(where: {
                switch $0.kind {
                case .codeBlock, .heading, .quote, .bullet, .task, .structure, .rule: true
                default: false
                }
            }) else { return nil }
            guard let row = tableRow(in: source, range: lines[index].range) else { return nil }
            let line = source.substring(with: NSRange(location: row.indentation.upperBound,
                length: row.range.upperBound - row.indentation.upperBound))
            let full = NSRange(location: 0, length: (line as NSString).length)
            guard list.firstMatch(in: line, range: full) == nil,
                  heading.firstMatch(in: line, range: full) == nil,
                  quote.firstMatch(in: line, range: full) == nil else { return nil }
            return row
        }
        var index = 0
        while index + 1 < lines.count {
            guard lines[index].spans.first?.kind != .tableRule,
                  let header = candidate(index), let separator = candidate(index + 1),
                  header.cells.count == separator.cells.count else { index += 1; continue }
            let genuineRule = lines[index + 1].spans.first?.kind == .tableRule
            let legacyRule = !genuineRule && index + 2 < lines.count
                && separator.cells.allSatisfy { source.substring(with: $0).trimmingCharacters(in: .whitespaces) == "—" }
                && candidate(index + 2)?.cells.count == header.cells.count
            guard genuineRule || legacyRule else { index += 1; continue }
            func markRow(_ row: Int, header: Bool) {
                lines[row].spans.removeAll { $0.kind == .tableRow || $0.kind == .tableHeader }
                lines[row].spans.insert(Span(lines[row].range, .tableRow), at: 0)
                if header { lines[row].spans.insert(Span(lines[row].range, .tableHeader), at: 1) }
                lines[row].spans += tableEscapeSpans(in: source, range: lines[row].range)
            }
            markRow(index, header: true)
            lines[index + 1].spans = [Span(lines[index + 1].range, .tableRule)]
            var body = index + 2
            while body < lines.count, let row = candidate(body), row.cells.count <= header.cells.count,
                  lines[body].spans.first?.kind != .tableRule {
                // An adjacent new header belongs to its own table.
                if body + 1 < lines.count, let next = candidate(body + 1),
                   next.cells.count == row.cells.count, lines[body + 1].spans.first?.kind == .tableRule { break }
                markRow(body, header: false)
                body += 1
            }
            index = body
        }
        return lines.flatMap(\.spans)
    }

    /// An escaped pipe is literal in a table cell, including inside inline code.
    private static func tableEscapeSpans(in text: NSString, range: NSRange) -> [Span] {
        var spans: [Span] = []
        var escaped = false
        for offset in range.location..<range.upperBound {
            let character = text.character(at: offset)
            if character == 124, escaped {
                spans.append(Span(NSRange(location: offset - 1, length: 1), .hidden))
            }
            escaped = character == 92 && !escaped
        }
        return spans
    }

    /// Source-position metadata; virtual outside edges never point at content characters.
    public struct TableRow: Equatable, Sendable {
        public let range: NSRange
        public let cells: [NSRange]
        public let delimiters: [Int]
        public let hasLeadingPipe: Bool
        public let hasTrailingPipe: Bool
        public let indentation: NSRange
    }

    /// Parse one GFM-style row without deciding whether its surrounding block is a table.
    /// Up to three leading spaces are indentation; all cell whitespace remains in its range.
    public static func tableRow(in text: NSString, range: NSRange) -> TableRow? {
        guard range.location >= 0, range.length > 0, range.location <= text.length,
              range.length <= text.length - range.location else { return nil }
        var start = range.location
        while start < range.upperBound, text.character(at: start) == 32 { start += 1 }
        guard start - range.location <= 3, start < range.upperBound,
              text.character(at: start) != 9 else { return nil }
        var end = range.upperBound
        while end > start, text.character(at: end - 1) == 32 || text.character(at: end - 1) == 9 { end -= 1 }
        var pipes: [Int] = [], escaped = false
        for offset in start..<end {
            let character = text.character(at: offset)
            guard character != 10, character != 13 else { return nil }
            if character == 124, !escaped { pipes.append(offset) }
            escaped = character == 92 && !escaped
        }
        guard let first = pipes.first, let last = pipes.last else { return nil }
        let leading = first == start, trailing = last == end - 1
        let cellStart = leading ? start + 1 : start
        let cellEnd = trailing ? end - 1 : range.upperBound
        guard cellStart <= cellEnd else { return nil }
        let inner = pipes.filter { $0 >= cellStart && $0 < cellEnd }
        let starts = [cellStart] + inner.map { $0 + 1 }
        let ends = inner + [cellEnd]
        let cells = zip(starts, ends).map { NSRange(location: $0, length: $1 - $0) }
        return TableRow(range: range, cells: cells, delimiters: pipes,
                        hasLeadingPipe: leading, hasTrailingPipe: trailing,
                        indentation: NSRange(location: range.location, length: start - range.location))
    }

    public static func tableCells(in text: NSString, range: NSRange) -> [NSRange] {
        tableRow(in: text, range: range)?.cells ?? []
    }

    static func lineSpans(_ s: NSString, _ r: NSRange, inFence: inout NoteCodeFence?) -> [Span] {
        let line = s.substring(with: r) as NSString
        let full = NSRange(location: 0, length: line.length)
        func abs(_ x: NSRange) -> NSRange { NSRange(location: r.location + x.location, length: x.length) }
        if let fence = inFence {
            if fence.closes(line as String) {
                inFence = nil
                return [Span(r, .codeBlock), Span(r, .hidden)]
            }
            return [Span(r, .codeBlock)]
        }
        if let fence = NoteCodeFence(opening: line as String) {
            inFence = fence
            return [Span(r, .codeBlock), Span(r, .hidden)]
        }
        if structureLine.firstMatch(in: line as String, range: full) != nil { return [Span(r, .structure), Span(r, .hidden)] }
        if ruleLine.firstMatch(in: line as String, range: full) != nil, r.length > 0 { return [Span(r, .rule)] }
        if tableRule.firstMatch(in: line as String, range: full) != nil, line.contains("|") { return [Span(r, .tableRule)] }
        var spans: [Span] = []
        var bodyStart = 0
        if let m = heading.firstMatch(in: line as String, range: full) {
            spans += [Span(r, .heading(m.range(at: 1).length)), Span(abs(m.range), .hidden)]
            bodyStart = NSMaxRange(m.range)
        } else if let m = quote.firstMatch(in: line as String, range: full) {
            spans += [Span(r, .quote), Span(abs(m.range), .hidden)]
            bodyStart = NSMaxRange(m.range)
            let rest = NSRange(location: bodyStart, length: line.length - bodyStart)
            if let c = callout.firstMatch(in: line as String, range: rest) {
                spans.append(Span(abs(c.range), .calloutLabel(line.substring(with: c.range(at: 1)).lowercased())))
                bodyStart = NSMaxRange(c.range)
            }
        }
        if line.hasPrefix("|") || (line.hasSuffix("|") && line.components(separatedBy: "|").count > 2) {
            spans.append(Span(r, .tableRow))
        }
        let rest = NSRange(location: bodyStart, length: line.length - bodyStart)
        if let m = list.firstMatch(in: line as String, range: rest), m.range.location == bodyStart {
            let marker = m.range(at: 2)
            if (line.substring(with: marker)).first.map({ "-*+".contains($0) }) == true { spans.append(Span(abs(marker), .bullet)) }
            bodyStart = NSMaxRange(m.range)
            let after = NSRange(location: bodyStart, length: line.length - bodyStart)
            if let t = task.firstMatch(in: line as String, range: after), t.range.location == bodyStart {
                spans.append(Span(abs(NSRange(location: t.range.location, length: 3)), .task(line.substring(with: t.range(at: 1)) != " ")))
                bodyStart = NSMaxRange(t.range)
            }
        }
        spans += inlineSpans(line, NSRange(location: bodyStart, length: line.length - bodyStart)).map { Span(abs($0.range), $0.kind) }
        return spans
    }

    /// Common emphasis comes from Foundation's Markdown source positions, so
    /// delimiter runs can combine styles without changing text-storage indices.
    /// Berean's extended marks remain source-preserving overlays.
    static func inlineSpans(_ line: NSString, _ range: NSRange) -> [Span] {
        let common = commonEmphasis(line, range)
        var claimed = IndexSet()
        var accepted: [NSRange] = []
        var out: [Span] = []
        for (re, make) in inline {
            for m in re.matches(in: line as String, range: range) {
                let mr = m.range
                let made = make(m, line)
                if let common, made.contains(where: { $0.kind == .bold || $0.kind == .italic }) {
                    // Preserve the native editor's existing punctuation-only
                    // marks (e.g. A**\\|**B), which CommonMark leaves literal.
                    // Parsed delimiter runs and literal code still take priority.
                    if made.filter({ $0.kind == .hidden }).contains(where: { marker in
                        common.hidden.contains { NSIntersectionRange($0.range, marker.range).length > 0 }
                    }) || common.code.contains(where: { NSIntersectionRange($0, mr).length > 0 }) { continue }
                }
                let isCode = made.contains { $0.kind == .code }
                if isCode {
                    if let common, let body = made.first(where: { $0.kind == .code })?.range,
                       !common.code.contains(where: { NSIntersectionRange($0, body).length > 0 }) { continue }
                    guard !claimed.intersects(integersIn: mr.location..<mr.upperBound) else { continue }
                } else {
                    // An outer mark may enclose an already parsed code/link or
                    // another style; only reusing its delimiters is forbidden.
                    guard !made.filter({ $0.kind == .hidden }).contains(where: {
                        claimed.intersects(integersIn: $0.range.location..<$0.range.upperBound)
                    }) else { continue }
                    guard accepted.allSatisfy({ old in
                        NSIntersectionRange(old, mr).length == 0 || NSIntersectionRange(old, mr) == old || NSIntersectionRange(old, mr) == mr
                    }) else { continue }
                }
                if isCode { claimed.insert(integersIn: mr.location..<mr.upperBound) }
                else {
                    for sp in made where sp.kind == .hidden { claimed.insert(integersIn: sp.range.location..<sp.range.upperBound) }
                }
                accepted.append(mr)
                out += made
            }
        }
        if let common { out += common.styles + common.hidden }
        return out
    }

    private struct CommonEmphasis {
        let styles: [Span]
        let hidden: [Span]
        let code: [NSRange]
    }

    /// Bounded, process-local memoization keeps unchanged note lines out of
    /// Foundation's parser during typing. Values use local UTF-16 offsets.
    private final class CommonEmphasisCache: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [Data: CommonEmphasis] = [:]
        private var order: [String] = []
        private var units = 0

        func value(for source: String) -> CommonEmphasis? {
            // String equality folds canonical Unicode forms, but their UTF-16
            // offsets can differ. Formatting snapshots belong to exact bytes.
            let key = Data(source.utf8)
            lock.lock(); defer { lock.unlock() }
            return values[key]
        }

        func insert(_ value: CommonEmphasis, for source: String) {
            let size = source.utf16.count
            guard size <= 4_096 else { return }
            let key = Data(source.utf8)
            lock.lock(); defer { lock.unlock() }
            guard values[key] == nil else { return }
            while order.count >= 512 || units + size > 65_536 {
                let oldest = order.removeFirst()
                units -= oldest.utf16.count
                values.removeValue(forKey: Data(oldest.utf8))
            }
            values[key] = value
            order.append(source)
            units += size
        }
    }

    private static let commonEmphasisCache = CommonEmphasisCache()

    private static func commonEmphasis(_ line: NSString, _ range: NSRange) -> CommonEmphasis? {
        let source = line.substring(with: range)
        guard source.contains("*") || source.contains("_") || source.contains("`") else { return nil }
        let local: CommonEmphasis
        if let cached = commonEmphasisCache.value(for: source) { local = cached }
        else {
            guard let parsed = parseCommonEmphasis(source) else { return nil }
            commonEmphasisCache.insert(parsed, for: source)
            local = parsed
        }
        func shifted(_ value: NSRange) -> NSRange { NSRange(location: range.location + value.location, length: value.length) }
        return CommonEmphasis(styles: local.styles.map { Span(shifted($0.range), $0.kind) },
                              hidden: local.hidden.map { Span(shifted($0.range), .hidden) },
                              code: local.code.map(shifted))
    }

    private static func parseCommonEmphasis(_ source: String) -> CommonEmphasis? {
        guard let parsed = try? AttributedString(markdown: source, options: .init(
            interpretedSyntax: .inlineOnlyPreservingWhitespace, appliesSourcePositionAttributes: true)) else { return nil }
        let line = source as NSString
        let range = NSRange(location: 0, length: line.length)
        var represented = IndexSet(), styles: [Span] = [], code: [NSRange] = []
        for run in parsed.runs {
            guard let position = run.markdownSourcePosition,
                  let indices = Range(position, in: source) else { continue }
            let local = NSRange(indices, in: source)
            guard local.location >= 0, local.upperBound <= (source as NSString).length else { continue }
            represented.insert(integersIn: local.location..<local.upperBound)
            let absolute = NSRange(location: range.location + local.location, length: local.length)
            if let intent = run.inlinePresentationIntent {
                if intent.contains(.code) { code.append(absolute) }
                if intent.contains(.stronglyEmphasized) { styles.append(Span(absolute, .bold)) }
                if intent.contains(.emphasized) { styles.append(Span(absolute, .italic)) }
            }
        }
        // Don't treat emphasis-like characters inside URLs/wiki destinations as
        // visible syntax. Those fields keep the existing Berean link identities.
        var metadata = IndexSet()
        for (regex, make) in inline.dropFirst().prefix(4) {
            for match in regex.matches(in: line as String, range: range) {
                for span in make(match, line) where span.kind == .hidden {
                    metadata.insert(integersIn: span.range.location..<span.range.upperBound)
                }
            }
        }
        var hidden = IndexSet()
        for (offset, character) in source.utf16.enumerated() where character == 42 || character == 95 {
            let absolute = range.location + offset
            if !represented.contains(offset), !metadata.contains(absolute) { hidden.insert(absolute) }
        }
        return CommonEmphasis(styles: styles, hidden: hidden.rangeView.map { Span(NSRange($0), .hidden) }, code: code)
    }

    /// The text a reader sees: hidden markup removed, bullets as "•", task boxes as ☐/☑, callout markers as their label.
    public static func plainText(_ text: String, range: NSRange? = nil) -> String {
        let s = text as NSString
        let r = range ?? NSRange(location: 0, length: s.length)
        var hidden = IndexSet(), replace: [Int: (Int, String)] = [:]
        for sp in spans(text) {
            switch sp.kind {
            case .hidden: hidden.insert(integersIn: sp.range.location..<NSMaxRange(sp.range))
            case .bullet: replace[sp.range.location] = (sp.range.length, "•")
            case .task(let on): replace[sp.range.location] = (sp.range.length, on ? "☑" : "□")
            case .calloutLabel(let t): replace[sp.range.location] = (sp.range.length, t.capitalized + ": ")
            default: break
            }
        }
        var out = ""
        var cursor = r.location
        var visibleStart = cursor
        while cursor < r.upperBound {
            let substitution = replace[cursor]
            if substitution != nil || hidden.contains(cursor) {
                if cursor > visibleStart {
                    out += s.substring(with: NSRange(visibleStart..<cursor))
                }
                if let (length, replacement) = substitution {
                    out += replacement
                    cursor += length
                } else {
                    cursor += 1
                }
                visibleStart = cursor
            } else {
                cursor += 1
            }
        }
        if visibleStart < r.upperBound {
            out += s.substring(with: NSRange(visibleStart..<r.upperBound))
        }
        // Lines that were entirely hidden leave empty lines; collapse runs of 3+ newlines.
        while out.contains("\n\n\n") { out = out.replacingOccurrences(of: "\n\n\n", with: "\n\n") }
        return out
    }
}

import Foundation

/// A display-only fragment surrounding a particular mention. Keep neither the
/// rest of the note nor hidden link destinations in the inspector's view state.
public struct StudyCitationExcerpt: Sendable, Equatable {
    public enum Mark: Sendable, Equatable {
        case bold, italic, underline, strike, code, link, passage
        case highlight(String?)
    }
    public struct Part: Sendable, Equatable {
        public let text: String
        public let marks: [Mark]
    }
    public let parts: [Part]
    public var text: String { parts.map(\.text).joined() }

    /// Resolve the document before cropping. A bracket, emphasis delimiter or
    /// reference definition can be far outside the visible excerpt.
    struct Document {
        private let source: NSString
        private let spans: [MarkdownLiveSpans.Span]

        init(_ content: String) {
            source = content as NSString
            spans = MarkdownLiveSpans.spans(content)
        }

        func excerpt(at reference: NSRange) -> StudyCitationExcerpt? {
            guard reference.location >= 0, reference.location < source.length,
                  reference.length > 0, reference.length <= source.length - reference.location else { return nil }
            let line = source.lineRange(for: reference)
            var area = line
            let local = spans.filter { NSIntersectionRange($0.range, line).length > 0 }
            if let row = local.first(where: { $0.kind == .tableRow }),
               let cell = MarkdownLiveSpans.tableCells(in: source, range: row.range)
                .first(where: { $0.contains(reference.location) }) {
                area = cell
            }

            var visible = IndexSet(integersIn: area.location..<area.upperBound)
            var styles: [(NSRange, Mark)] = [(reference, .passage)]
            for span in local {
                let mark: Mark
                switch span.kind {
                case .hidden, .structure, .rule, .tableRule, .bullet, .task, .calloutLabel:
                    visible.remove(integersIn: span.range.location..<span.range.upperBound)
                    continue
                case .bold, .heading, .tableHeader: mark = .bold
                case .italic, .quote: mark = .italic
                case .underline: mark = .underline
                case .strike: mark = .strike
                case .code, .codeBlock: mark = .code
                case .highlight(let color): mark = .highlight(color)
                case .link, .wikilink: mark = .link
                case .image, .tableRow: continue
                }
                styles.append((span.range, mark))
            }
            // Count visible composed characters rather than bytes or raw
            // Markdown. A wiki target can be invisible, with its alias just
            // beyond the anchor. Never slice a surrogate or combining sequence.
            let split = reference.location
            func collect(backwards: Bool, limit: Int) -> (parts: [Part], clipped: Bool) {
                var result: [Part] = []
                var remaining = limit
                var cursor = split
                var pending = ""
                var previous: [Mark] = []
                func flush() {
                    guard !pending.isEmpty else { return }
                    result.append(.init(text: pending, marks: previous))
                    pending = ""
                }
                while let offset = backwards ? visible.integerLessThan(cursor)
                                             : visible.integerGreaterThanOrEqualTo(cursor) {
                    guard remaining > 0 else { flush(); return (result, true) }
                    let cluster = source.rangeOfComposedCharacterSequence(at: offset)
                    let value = source.substring(with: cluster)
                    cursor = backwards ? cluster.location : cluster.upperBound
                    let marks = styles.compactMap { $0.0.contains(offset) ? $0.1 : nil }
                    if marks != previous { flush(); previous = marks }
                    if backwards { pending = value + pending } else { pending += value }
                    remaining -= 1
                }
                flush()
                return (result, false)
            }
            let before = collect(backwards: true, limit: 52)
            let after = collect(backwards: false, limit: 146)
            var parts = Array(before.parts.reversed()) + after.parts
            // Find a word edge near the crop without cutting short references
            // or discarding an entire unbroken token.
            if before.clipped, let first = parts.first,
               let space = first.text.prefix(15).firstIndex(where: \.isWhitespace) {
                parts[0] = .init(text: String(first.text[space...]), marks: first.marks)
            }
            if after.clipped, let last = parts.last,
               let space = last.text.suffix(15).lastIndex(where: \.isWhitespace) {
                parts[parts.count - 1] = .init(text: String(last.text[..<space]), marks: last.marks)
            }
            if let first = parts.first {
                parts[0] = .init(text: String(first.text.drop(while: \.isWhitespace)), marks: first.marks)
            }
            if let last = parts.last {
                parts[parts.count - 1] = .init(text: String(last.text.reversed().drop(while: \.isWhitespace).reversed()), marks: last.marks)
            }
            parts.removeAll { $0.text.isEmpty }
            guard !parts.isEmpty else { return nil }
            if before.clipped { parts.insert(.init(text: "…", marks: []), at: 0) }
            if after.clipped { parts.append(.init(text: "…", marks: [])) }
            return .init(parts: parts)
        }
    }
}

/// Only values needed by the My Notes inspector cross the reader actor.
public struct StudyNoteConnections: Sendable {
    public struct Source: Sendable, Identifiable {
        public let id: String
        public let title: String
        public let excerpt: StudyCitationExcerpt?

        init(id: String, title: String, excerpt: StudyCitationExcerpt?) {
            self.id = id
            self.title = title.isEmpty ? "Untitled" : title
            self.excerpt = excerpt
        }

        init(_ note: Note, excerpt: StudyCitationExcerpt?) {
            self.init(id: note.id, title: note.title, excerpt: excerpt)
        }
    }

    public struct Connection: Sendable {
        public let destination: ReaderNoteMarkers.Destination
        public let excerpt: StudyCitationExcerpt?
    }

    public struct Group: Sendable {
        public let source: Source
        public private(set) var destinations: [ReaderNoteMarkers.Destination]

        /// Merge only adjacent links with the same visible excerpt and note.
        /// Do this after per-verse disclosure, so a preview still shows exactly
        /// the promised number of destinations in their original order.
        public static func grouping(_ connections: [Connection]) -> [Self] {
            var groups: [Self] = []
            for item in connections {
                let link = item.destination
                if let last = groups.indices.last, groups[last].source.id == link.noteID,
                   let excerpt = item.excerpt, groups[last].source.excerpt?.text == excerpt.text {
                    groups[last].destinations.append(link)
                } else {
                    groups.append(.init(source: Source(id: link.noteID, title: link.noteTitle, excerpt: item.excerpt),
                                        destinations: [link]))
                }
            }
            return groups
        }
    }

    public let byVerse: [Int: [Connection]]
    public let mentions: [Source]

    init(_ data: NoteCrossReferences) throws {
        var excerpts: [String: [NSRange: StudyCitationExcerpt]] = [:]
        // A long attached note can point to many passages and be attached
        // across a range. Parse it once and reuse each anchored fragment.
        let links = Dictionary(grouping: data.byVerse.values.joined(), by: { $0.note.id })
        for (id, links) in links {
            try Task.checkCancellation()
            guard let note = links.first?.note else { continue }
            let doc = StudyCitationExcerpt.Document(note.content)
            for range in Set(links.map(\.sourceRange)) {
                excerpts[id, default: [:]][range] = doc.excerpt(at: range)
            }
        }
        byVerse = data.byVerse.mapValues { rows in
            rows.map { Connection(destination: .init($0), excerpt: excerpts[$0.note.id]?[$0.sourceRange]) }
        }
        mentions = try data.indirect.map { note in
            try Task.checkCancellation()
            let excerpt = data.indirectAnchors[note.id].flatMap {
                StudyCitationExcerpt.Document(note.content).excerpt(at: $0)
            }
            return Source(note, excerpt: excerpt)
        }
    }
}

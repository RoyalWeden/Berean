import Foundation
import BereanBible
import BereanReference
import BereanText

/// A read-only projection. Source ranges and saved note text are never rewritten.
public enum NoteReferencePreview {
    public struct Card: Equatable, Sendable {
        public enum Kind: Equatable, Sendable { case scripture, lexicon(String) }
        public let kind: Kind
        public let range: NSRange
        public let heading: String
        public let body: String
    }
    public enum Segment: Equatable, Sendable {
        case markdown(String)
        case reference(Card)
    }

    /// Only corpus-verified, current Scripture candidates may become cards.
    /// Dictionary copies use the same structural detector as the native editors.
    public static func segments(in text: String, verifiedScripture: [NoteScriptureBlock]) -> [Segment] {
        project(text, verifiedScripture: verifiedScripture, preview: nil)
    }

    /// Native read-only presentation resolves references using the complete note.
    /// The original projection above retains its exact source-reconstruction contract.
    public static func renderedSegments(in text: String, verifiedScripture: [NoteScriptureBlock]) -> [Segment] {
        project(text, verifiedScripture: verifiedScripture, preview: MarkdownLiveSpans.ReferencePreview(text))
    }

    private static func project(_ text: String, verifiedScripture: [NoteScriptureBlock],
                                preview: MarkdownLiveSpans.ReferencePreview?) -> [Segment] {
        let source = text as NSString
        func display(_ range: NSRange) -> String { preview?.source(in: range) ?? source.substring(with: range) }
        let spans = MarkdownLiveSpans.spans(text)
        let protected = spans.filter {
            switch $0.kind {
            case .code, .codeBlock, .heading, .quote, .bullet, .task, .tableRow, .tableRule,
                 .tableHeader, .rule, .image, .structure, .link, .wikilink: true
            default: false
            }
        }.map(\.range)
        func eligible(_ range: NSRange) -> Bool {
            range.location >= 0 && range.length > 0 && range.location <= source.length
                && range.length <= source.length - range.location
                && !protected.contains { NSIntersectionRange($0, range).length > 0 }
        }
        var cards = verifiedScripture.compactMap { block -> Card? in
            guard block.isCurrent(in: text), eligible(block.range) else { return nil }
            var start = block.referenceRange.upperBound
            // A bold/italic heading's closing syntax belongs to its heading,
            // not the beginning of the quoted text. Preserve body formatting.
            for hidden in spans.filter({ $0.kind == .hidden }).sorted(by: { $0.range.location < $1.range.location }) {
                if hidden.range.location <= start && hidden.range.upperBound > start { start = hidden.range.upperBound }
            }
            guard start <= block.range.upperBound else { return nil }
            let body = display(NSRange(location: start, length: block.range.upperBound - start))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return Card(kind: .scripture, range: block.range, heading: block.reference, body: body)
        }
        cards += NoteLexiconBlock.detect(in: text, spans: spans).compactMap { block -> Card? in
            guard eligible(block.range) else { return nil }
            return Card(kind: .lexicon(block.number), range: block.range,
                        heading: display(block.heading).trimmingCharacters(in: .whitespaces),
                        body: display(block.definition).trimmingCharacters(in: .whitespaces))
        }
        cards.sort { $0.range.location < $1.range.location }
        var result: [Segment] = [], cursor = 0
        for card in cards where card.range.location >= cursor {
            if Task.isCancelled { return [] }
            if card.range.location > cursor {
                result.append(.markdown(display(NSRange(location: cursor, length: card.range.location - cursor))))
            }
            result.append(.reference(card))
            cursor = card.range.upperBound
        }
        if cursor < source.length { result.append(.markdown(display(NSRange(location: cursor, length: source.length - cursor)))) }
        return result
    }
}

/// Bounded, cancellable canonical verification for read-only note surfaces.
/// App-level edition resolution happens before entering this shared pipeline.
public enum NoteScriptureBlockVerification {
    public struct Candidate: Sendable {
        public let block: NoteScriptureBlock
        public let reference: ParsedRef
        public let textId: String
        public init(block: NoteScriptureBlock, reference: ParsedRef, textId: String) {
            self.block = block; self.reference = reference; self.textId = textId
        }
    }
    private struct Chapter: Hashable { let text: String; let book: String; let chapter: Int }

    public static func verified(_ candidates: [Candidate], in source: String, bible: BibleService,
                                replacer: Bool, rules: [WordReplacerRule] = WordReplacer.defaultRules,
                                threshold: Double = 0.9, maxChapterReads: Int = 32) async -> [NoteScriptureBlock] {
        var cache: [Chapter: [ChapterVerseRow]] = [:], result: [NoteScriptureBlock] = []
        let threshold = NoteScriptureSelection.threshold(threshold)
        candidateLoop: for candidate in candidates {
            guard !Task.isCancelled else { return [] }
            guard candidate.block.isCurrent(in: source) else { continue }
            let reference = candidate.reference
            let end = reference.endChapter ?? reference.chapter
            guard reference.chapter >= 0, end >= reference.chapter, end <= 999 else { continue }
            var chapters: [Int: [ChapterVerseRow]] = [:]
            for chapter in reference.chapter...end {
                let address = PassageAliases.resolve(reference.bookId, chapter: chapter, textId: candidate.textId)
                let key = Chapter(text: candidate.textId, book: address.bookId, chapter: address.chapter)
                if cache[key] == nil {
                    guard cache.count < max(0, maxChapterReads) else { continue candidateLoop }
                    cache[key] = await bible.queryChapter(address.bookId, address.chapter, textId: candidate.textId)
                }
                guard !Task.isCancelled else { return [] }
                guard let rows = cache[key], !rows.isEmpty else { continue candidateLoop }
                chapters[chapter] = rows
            }
            guard let rows = NoteScriptureSelection.rows(for: reference, chapters: chapters, textId: candidate.textId) else { continue }
            let actual = rows.map { row in
                let body = VerseDisplay.text(row.text, tagged: row.textTagged, textId: candidate.textId,
                                             replacerEnabled: replacer, rules: rules)
                return (candidate.textId == "lxx" ? row.title.map { $0 + " " } ?? "" : "") + body
            }.joined(separator: " ")
            guard !actual.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  NoteScriptureBlock.matchRatio(candidate: candidate.block.body, actual: actual) >= threshold else { continue }
            result.append(candidate.block)
        }
        return result
    }
}

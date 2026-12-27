import Foundation

/// Presentation source for a saved note in list, gallery, board and peek surfaces.
/// Idiom meanings are stored separately from the optional editor body by the legacy apps.
public enum NoteBrowsePreview {
    public static func source(for note: Note) -> String {
        if note.type == "idiom", let meaning = note.idiomMeaning,
           !meaning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return meaning
        }
        return note.content
    }
}

/// A bounded display copy, never an editor baseline. One hit far down a long
/// note should not make the main thread style every preceding paragraph.
public enum NotePreviewWindow {
    public static func leading(_ source: String, limit: Int = 8_192) -> String {
        guard limit > 0 else { return "" }
        if source.utf8.count <= limit { return source }
        var prefix = String(source.unicodeScalars.prefix(limit + 1))
        guard prefix.unicodeScalars.count > limit else { return prefix }
        prefix.removeLast() // remove the cluster straddling the SQLite scalar boundary
        if let dangling = prefix.range(of: #"!?\[[^\]\r\n]*(?:\](?:\([^)]*)?)?\z|data:image/[^)]*\z"#,
                                       options: [.regularExpression, .caseInsensitive]) {
            prefix.removeSubrange(dangling.lowerBound...)
        }
        return prefix
    }


    /// A reference definition may sit below the visible window. Resolve
    /// only edits contained in this fragment, without exposing its target.
    private static func fragment(_ text: String, range: NSRange, limit: Int) -> String? {
        let piece = (text as NSString).substring(with: range)
        if piece.contains("["), text.contains("]:") {
            guard let resolved = MarkdownLiveSpans.ReferencePreview(text).source(in: range) else { return nil }
            return leading(resolved, limit: limit)
        }
        return piece
    }

    /// Match search terms like the rich renderer without breaking composed
    /// characters. Only the first sixteen are decorated in a single row.
    public static func terms(_ query: String, phrase: Bool = false) -> [String] {
        let value = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return [] }
        let words = NotesService.unicodeWords(value)
        if words.isEmpty { return [value] }
        return phrase ? [words.joined(separator: " ")] : Array(words.prefix(16))
    }

    static func containsHit(_ text: String, terms: [String]) -> Bool {
        terms.contains { !$0.isEmpty && text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    /// Prefer a complete line containing the first hit. When a single line
    /// is too long, take a word-aligned piece of prose only. Avoid fragments
    /// inside inline destinations, encoded images and editor-only metadata.
    public static func source(_ text: String, terms: [String], limit: Int = 8_192) -> String {
        let lead = leading(text, limit: limit)
        guard limit >= 128, lead.utf8.count < text.utf8.count else { return lead }
        func resolvedLead() -> String {
            guard lead.contains("["), text.contains("]:") else { return lead }
            return fragment(text, range: NSRange(location: 0, length: lead.utf16.count), limit: limit) ?? lead
        }
        guard !terms.isEmpty else { return resolvedLead() }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let needles = terms.prefix(16).filter { !$0.isEmpty }
        if containsHit(lead, terms: needles) { return resolvedLead() }
        guard let hit = needles.compactMap({ text.range(of: $0, options: options) })
            .min(by: { $0.lowerBound < $1.lowerBound }) else { return resolvedLead() }

        let ns = text as NSString
        let line = ns.lineRange(for: NSRange(hit, in: text))
        if line.length <= limit {
            guard let excerpt = fragment(text, range: line, limit: limit),
                  !excerpt.contains("<!--"), !excerpt.localizedCaseInsensitiveContains("data:image/"),
                  containsHit(excerpt, terms: needles) else { return resolvedLead() }
            return excerpt
        }

        guard let lineRange = Range(line, in: text),
              !["](", "]:", "][", "data:", "<!--", "://"].contains(where: {
                  text.range(of: $0, options: .caseInsensitive, range: lineRange) != nil
              }) else { return lead }
        let side = min(256, (limit - 4) / 3)
        var start = text.index(hit.lowerBound, offsetBy: -side, limitedBy: lineRange.lowerBound) ?? lineRange.lowerBound
        var end = text.index(hit.upperBound, offsetBy: side, limitedBy: lineRange.upperBound) ?? lineRange.upperBound
        if start != lineRange.lowerBound, let space = text[start..<hit.lowerBound].firstIndex(where: \.isWhitespace) {
            start = text.index(after: space)
        }
        if end != lineRange.upperBound, let space = text[hit.upperBound..<end].lastIndex(where: \.isWhitespace) {
            end = space
        }
        let section = String(text[start..<end])
        guard section.unicodeScalars.count <= limit - 2 else { return lead }
        return (start == lineRange.lowerBound ? "" : "…") + section + (end == lineRange.upperBound ? "" : "…")
    }
}

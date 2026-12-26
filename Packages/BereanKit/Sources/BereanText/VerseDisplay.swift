import BereanCore

public struct DisplayToken: Equatable, Sendable { public var word: String, isRedLetter: Bool, isItalic: Bool }
public struct StudyToken: Equatable, Sendable { public var word: String, strongs: [String], isRedLetter: Bool, isItalic: Bool }

/// Verse display text as the reader shows and copies it — port of the display functions in
/// src/lib/verseUtils.ts (word replacer, Strong's restorations, "the" suppression before a restored name).
public enum VerseDisplay {
    static func nums(_ s: TaggedToken.Strongs?) -> [String] {
        switch s { case .none: return []; case .one(let x): return [x]; case .many(let a): return a }
    }
    static func stripTrailingPunct(_ w: String) -> String {
        var u = Array(w.utf16)
        while let l = u.last, [0x2C, 0x3B, 0x3A, 0x2E, 0x21, 0x3F].contains(l) { u.removeLast() }
        return String(decoding: u, as: UTF16.self)
    }

    /// Tokens after replacement with suppressed "the"s removed (shared by text and token builders).
    static func processed(_ tokens: [TaggedToken], replace: Bool, rules: [WordReplacerRule]) -> [TaggedToken] {
        let compiled = replace && !tokens.isEmpty ? WordReplacer.compiled(rules) : nil
        let active = replace ? rules.filter { $0.enabled && $0.strongsNum != nil } : []
        var p = tokens.map { t -> TaggedToken in
            guard let compiled, !t.isParenthetical, !t.isStrongsBracket else { return t }
            var t = t
            t.word = WordReplacer.applyStrongs(WordReplacer.apply(t.word, compiled: compiled), strongs: t.strongs, rules: active)
            return t
        }
        var suppressed = Set<Int>()
        if !active.isEmpty {
            for (i, t) in p.enumerated() {
                if t.isParenthetical || t.isStrongsBracket || t.strongs == nil { continue }
                let n = nums(t.strongs)
                if !active.contains(where: { n.contains($0.strongsNum!) }) { continue }
                var j = i - 1
                while j >= 0 {
                    let prev = p[j]
                    if prev.isParenthetical || prev.isStrongsBracket { j -= 1; continue }
                    if JSText.lower(stripTrailingPunct(prev.word)) == "the" { suppressed.insert(j) }
                    break
                }
            }
        }
        p = p.enumerated().filter { !$0.element.isParenthetical && !$0.element.isStrongsBracket && !suppressed.contains($0.offset) && !$0.element.word.isEmpty }.map(\.element)
        return p
    }

    /// `buildVerseDisplayText`.
    public static func text(_ text: String, tagged: String?, textId: String, replacerEnabled: Bool, rules: [WordReplacerRule], hideSuppliedWords: Bool = false) -> String {
        let replace = replacerEnabled && !rules.isEmpty
        let tokens = textId == "kjva" && !(tagged ?? "").isEmpty ? TaggedText.parse(tagged!) : []
        if !tokens.isEmpty, replace || hideSuppliedWords {
            return kjvaTokens(tokens, replace: replace, rules: rules, hideSuppliedWords: hideSuppliedWords)
                .map(\.word).joined(separator: " ")
        }
        return replace ? WordReplacer.apply(text, rules: rules) : text
    }

    /// The rendered tokens of a KJVA tagged verse — exactly the words `buildVerseDisplayTokens` shows (replacer,
    /// Strong's restorations, "the" suppression) but keeping each token's Strong's numbers, for renderers that
    /// draw Strong's chips. Native KJVA rendering fills red-letter gaps in supplied words between
    /// explicitly red ordinary words. Other texts keep their parsed visible tokens.
    public static func renderTokens(_ text: String, tagged: String?, textId: String, replacerEnabled: Bool, rules: [WordReplacerRule], hideSuppliedWords: Bool = false) -> [TaggedToken] {
        guard let tagged, !tagged.isEmpty else { return [] }
        let tokens = TaggedText.parse(tagged)
        if textId == "kjva" {
            var rendered = kjvaTokens(tokens, replace: replacerEnabled && !rules.isEmpty, rules: rules, hideSuppliedWords: hideSuppliedWords)
            var previousOrdinary: Int?
            // The visible tokens already exclude particles, alignment brackets and empty words.
            // Only ordinary, explicitly red neighbors can color an intervening italic run.
            for index in rendered.indices where !rendered[index].isItalic {
                if let previousOrdinary, rendered[previousOrdinary].isRedLetter, rendered[index].isRedLetter {
                    for supplied in (previousOrdinary + 1)..<index {
                        rendered[supplied].isRedLetter = true
                    }
                }
                previousOrdinary = index
            }
            return rendered
        }
        return tokens.filter { !$0.hasNoPlainText }
    }

    private static func kjvaTokens(_ tokens: [TaggedToken], replace: Bool, rules: [WordReplacerRule], hideSuppliedWords: Bool) -> [TaggedToken] {
        processed(hideSuppliedWords ? tokens.filter { !$0.isItalic } : tokens, replace: replace, rules: rules)
    }

    /// `buildVerseDisplayTokens` (red-letter / italic flags for renderers without Strong's chips).
    public static func tokens(_ text: String, tagged: String?, textId: String, replacerEnabled: Bool, rules: [WordReplacerRule]) -> [DisplayToken] {
        let replace = replacerEnabled && !rules.isEmpty
        let tokens = textId == "kjva" && !(tagged ?? "").isEmpty ? TaggedText.parse(tagged!) : []
        if tokens.isEmpty {
            return [DisplayToken(word: replace ? WordReplacer.apply(text, rules: rules) : text, isRedLetter: false, isItalic: false)]
        }
        return processed(tokens, replace: replace, rules: rules).map { DisplayToken(word: $0.word, isRedLetter: $0.isRedLetter, isItalic: $0.isItalic) }
    }

    /// `buildVerseStudyTokens` (word + its Strong's numbers; particles attach "(H853)" to the previous word).
    public static func studyTokens(_ text: String, tagged: String?, textId: String, replacerEnabled: Bool, rules: [WordReplacerRule]) -> [StudyToken] {
        let replace = replacerEnabled && !rules.isEmpty
        let tokens = (tagged ?? "").isEmpty ? [] : TaggedText.parse(tagged!)
        if tokens.isEmpty { return [StudyToken(word: replace ? WordReplacer.apply(text, rules: rules) : text, strongs: [], isRedLetter: false, isItalic: false)] }
        let compiled = replace ? WordReplacer.compiled(rules) : nil
        let active = replace ? rules.filter { $0.enabled && $0.strongsNum != nil } : []
        var out: [StudyToken] = []
        for t in tokens {
            if t.isStrongsBracket { continue }
            let n = nums(t.strongs)
            if t.isParenthetical {
                if !out.isEmpty && !n.isEmpty { out[out.count - 1].strongs += n.map { "(\($0))" } }
                continue
            }
            var w = t.word
            if let compiled { w = WordReplacer.applyStrongs(WordReplacer.apply(w, compiled: compiled), strongs: t.strongs, rules: active) }
            if w.isEmpty { continue }
            out.append(StudyToken(word: w, strongs: n, isRedLetter: t.isRedLetter, isItalic: t.isItalic))
        }
        return out
    }

    static let tagRegex = JSRegex(#"\*?([^{}*]+)\{([^}]*)\}"#)

    /// `findMatchWordIndices` — word indices carrying a Strong's number (gloss-word fallback for untagged text).
    public static func matchWordIndices(tagged: String?, plainText: String, strongsNum: String, fallbackWords: [String]) -> [Int] {
        if let tagged, !tagged.isEmpty {
            var indices: [Int] = []
            for (i, m) in tagRegex.allMatches(tagged).enumerated() {
                let tag = JSText.trim(m[2] ?? "")
                if !tag.isEmpty && JSText.upper(tag) == JSText.upper(strongsNum) { indices.append(i) }
            }
            if !indices.isEmpty { return indices }
        }
        guard !fallbackWords.isEmpty, !plainText.isEmpty else { return [] }
        var out: [Int] = []
        for (idx, word) in plainText.split(separator: " ", omittingEmptySubsequences: false).enumerated() {
            let clean = String(JSText.lower(String(word)).unicodeScalars.filter { ("a"..."z").contains($0) }.map(Character.init))
            if clean.utf16.count >= 4 && fallbackWords.contains(where: { $0 == clean || $0 == clean + "s" || $0 + "s" == clean }) { out.append(idx) }
        }
        return out
    }

    static let parenRegex = JSRegex(#"\([^)]*\)"#)
    static let glossPunct = JSRegex(#"[××+\-]"#)
    static let glossSplit = JSRegex(#"[,\s]+"#)

    /// `extractGlossWords`.
    public static func glossWords(_ shortDef: String) -> [String] {
        let s = glossSplit.replaceAll(glossPunct.replaceAll(parenRegex.replaceAll(JSText.lower(shortDef), with: " "), with: " "), with: "\u{0}")
        return s.split(separator: "\u{0}", omittingEmptySubsequences: false)
            .map { String($0.unicodeScalars.filter { ("a"..."z").contains($0) }.map(Character.init)) }
            .filter { $0.utf16.count >= 4 }
    }

    /// A bounded excerpt of display words around the first valid occurrence match.
    /// When the verse ends near the match, use the remaining budget for earlier words.
    /// The offsets stay in the full verse's coordinate space for styling visible matches.
    public static func matchingWordWindow(wordCount: Int, matchIndices: Set<Int>, maximumWords: Int = 14) -> Range<Int> {
        guard wordCount > 0 else { return 0..<0 }
        let count = min(wordCount, max(1, maximumWords))
        let first = matchIndices.lazy.filter { (0..<wordCount).contains($0) }.min() ?? 0
        let leadingWords = min(4, count - 1)
        let start = min(max(0, first - leadingWords), wordCount - count)
        return start..<(start + count)
    }

    /// `getWordWindow` — a 14-word window around the first match for long verses (nil = show all).
    public static func wordWindow(_ text: String, matchIndices: [Int]) -> (text: String, indices: [Int])? {
        guard let firstMatch = matchIndices.first, text.utf16.count >= 160 else { return nil }
        let words = text.split(separator: " ").map(String.init)
        if firstMatch < 10 || firstMatch >= words.count { return nil }
        let start = max(0, firstMatch - 3), end = min(words.count, start + 14)
        if start >= end { return nil }
        let prefix = start > 0, suffix = end < words.count
        var parts: [String] = []
        if prefix { parts.append("…") }
        parts += words[start..<end]
        if suffix { parts.append("…") }
        let off = prefix ? 1 : 0
        return (parts.joined(separator: " "), matchIndices.filter { $0 >= start && $0 < end }.map { $0 - start + off })
    }
}

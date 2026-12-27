import Foundation

/// Optional reading corrections AFTER the original phonemizer. The input is
/// already spoken text, never a reader string, reference or stored annotation.
/// Require matching English words and known phonemes. Unknown output stays
/// intact so a dictionary change cannot silently retarget a nearby word.
public enum KokoroPronunciation {
    private enum Term { case yea, yeshua, yehovah }

    public static func reading(_ ipa: String, for prepared: String, american: Bool) -> String {
        let source = prepared.lowercased()
        guard source.contains("yea") || source.contains("yeshuwa") || source.contains("yehovuh") else {
            return ipa
        }
        var tokens: [Term: [Bool]] = [:]
        for word in source.split(whereSeparator: { !$0.isLetter }) {
            switch word {
            case "yea", "yeah": tokens[.yea, default: []].append(word == "yea")
            case "yeshuwa": tokens[.yeshua, default: []].append(true)
            case "yehovuh": tokens[.yehovah, default: []].append(true)
            default: break
            }
        }
        guard !tokens.isEmpty else { return ipa }
        var matches: [Term: [(Substring, String)]] = [:]
        for word in ipa.split(whereSeparator: { $0.isWhitespace || $0.isPunctuation }) {
            let possessive = word.last == "z" ? "z" : ""
            switch word {
            case "jˈɛə", "jˈɛəɹ":
                matches[.yea, default: []].append((word, "jˈeɪ"))
            case "jˈɛshjuːwə", "jˈɛshjuːwəz":
                matches[.yeshua, default: []].append((word, "jɛʃˈuːwɑː" + possessive))
            case "jˈɛhəvˌʌ", "jˈɛhəvˌʌz":
                let sound = american ? "jɛhˈoʊvə" : "jɛhˈəʊvə"
                matches[.yehovah, default: []].append((word, sound + possessive))
            default: break
            }
        }
        var edits: [(Substring, String)] = []
        for (term, replacements) in matches {
            guard let flags = tokens[term], replacements.count == flags.count else { continue }
            for (apply, entry) in zip(flags, replacements) where apply { edits.append(entry) }
        }
        guard !edits.isEmpty else { return ipa }
        var result = "", start = ipa.startIndex
        for (word, sound) in edits.sorted(by: { $0.0.startIndex < $1.0.startIndex }) {
            result += ipa[start..<word.startIndex]
            result += sound
            start = word.endIndex
        }
        return result + ipa[start...]
    }
}

import Foundation
import BereanBible
import BereanText

func assertMatches(_ query: String, _ text: String, _ expected: [String],
                   mode: WordMode = .all, rules: [WordReplacerRule] = []) {
    let terms = ScriptureMatchDisplay(query: ScriptureDisplayQuery(query, mode: mode),
                                      replacerEnabled: !rules.isEmpty, rules: rules)
    let actual = terms.ranges(in: text).sorted { $0.lowerBound < $1.lowerBound }.map { String(text[$0]) }
    precondition(actual == expected, "\(query) in \(text): \(actual) != \(expected)")
}

let verse = "The house of Bethel. In the beginning God created the heaven and the earth."
assertMatches("\"the beginning\"", verse, ["the beginning"])
assertMatches("“the beginning”", verse, ["the beginning"], mode: .any)
assertMatches("the beginning", verse, ["the beginning"], mode: .phrase)
assertMatches("the beginning", "🕯️ The,  beginning, the; beginning. Bethel the beginnings the.",
              ["The,  beginning", "the; beginning"], mode: .phrase)
assertMatches("faith", "Faith, faithful, unfaithful, Faithfulness.", ["Faith", "faith", "Faith"])
assertMatches("faith", "Faith, faithful, unfaithful, Faithfulness.", ["Faith"], mode: .phrase)
assertMatches("the", "Bethel, the, other, therefore", ["the", "the"])
assertMatches("faith hope", "Hope in the faithful", ["Hope", "faith"], mode: .any)
assertMatches("20", "20 men of fourscore and a score", ["20", "score"])
assertMatches("G5485", "G5485 grace", [])
assertMatches("H 430", "H 430", [])
assertMatches("G5485 race", "grace", ["race"])
assertMatches("God", "Ā God. Gód", ["God", "Gód"])
assertMatches("“(a+b)”", "a (a+b) example", ["(a+b)"])
assertMatches("“   ”", "a b c", [])

let restored = WordReplacerRule(id: "display", queries: ["LORD"], replacement: "Yah", wholeWord: true, enabled: true)
assertMatches("“the LORD”", "The Yah, and the LORD.", ["The Yah", "the LORD"], rules: [restored])
assertMatches("Yah", "The LORD.", ["LORD"], rules: [restored])
let late = String(repeating: "first ", count: 30) + "one two three the beginning of the world."
let parsedPhrase = ScriptureDisplayQuery("“the beginning”", mode: .any)
precondition(parsedPhrase.quoted && parsedPhrase.mode == .phrase && !parsedPhrase.isSingleWord)
let phrase = ScriptureMatchDisplay(query: parsedPhrase, replacerEnabled: false, rules: [])
let cut = ScriptureMatchDisplay.compactStart(in: late, matches: phrase.ranges(in: late))!
let rich = AttributedString(late)
let from = AttributedString.Index(cut, within: rich)!
let compact = AttributedString("… ") + AttributedString(rich[from...])
precondition(String(compact.characters) == "… one two three the beginning of the world.")
precondition(ScriptureMatchDisplay.compactStart(in: verse, matches: phrase.ranges(in: verse)) == nil)
precondition(ScriptureDisplayQuery("faith", mode: .all).isSingleWord)

let padded = ScriptureDisplayQuery("“  faith  ”", mode: .all)
precondition(padded.isSingleWord && padded.text == "faith" && padded.mode == .phrase)
precondition(phrase.isPhrase)
print("Scripture display checks passed for phrases, prefixes, numbers, mixed Strong’s, replacements and compact rows")

// Set the first argument to the repository data directory to check the real
// FTS engine as well. BibleService opens only the bundled edition, read-only.
if let directory = CommandLine.arguments.dropFirst().first {
    let bible = BibleService { $0 == "kjva" ? directory + "/kjva.db" : nil }
    let cases: [(String, WordMode)] = [("faith", .all), ("faith", .phrase),
                                         ("“the beginning”", .any), ("faith hope", .all)]
    for (raw, mode) in cases {
        let query = ScriptureDisplayQuery(raw, mode: mode)
        let result = await ScriptureSearch.run(query.text, in: ["kjva"], mode: query.mode,
                                                replacer: false, bible: bible)
        precondition(!result.hits.isEmpty)
        let display = ScriptureMatchDisplay(query: query, replacerEnabled: false, rules: [])
        for hit in result.hits {
            let emphasis = display.ranges(in: hit.text)
            precondition(!emphasis.isEmpty, "Missing emphasis in \(hit.bookId) \(hit.chapter):\(hit.verseNum)")
            if query.mode == .phrase {
                precondition(emphasis.allSatisfy { ScriptureSearch.stripForPhrase(String(hit.text[$0])) == query.text })
            }
        }
        print("KJVA \(raw) (\(query.mode.rawValue)): \(result.hits.count) matching verses checked")
    }
}

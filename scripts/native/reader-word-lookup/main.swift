import Foundation
import CoreGraphics
import BereanBible
import BereanReference
import BereanText

func display(_ tagged: String, edition: String = "kjva", rules: [WordReplacerRule] = [], hide: Bool = false) -> ReaderVerse {
    let tokens = VerseDisplay.renderTokens("", tagged: tagged, textId: edition, replacerEnabled: !rules.isEmpty,
                                           rules: rules, hideSuppliedWords: hide)
    return ReaderVerse(verse: 10, title: "Heading", words: tokens.map { token in
        let numbers: [String]
        switch token.strongs {
        case .none: numbers = []
        case .one(let id): numbers = [id]
        case .many(let ids): numbers = ids
        }
        return ReaderVerse.Word(text: token.word, italic: token.isItalic, red: token.isRedLetter, strongs: numbers)
    }, marks: [.init(start: 0, end: 2, color: "yellow")])
}

let row = display("🕯️{} *the{} “firstfruits,”{H7225|H6529|H7225} ~{H853} !and{G2532}")
let copy = row.displayText
let first = (copy as NSString).range(of: "firstfruits")
for offset in 0..<copy.utf16.count {
    let hit = ReaderWordLookup.hit(in: [row], verse: 10, bodyStart: 15, character: offset + 15)
    if NSLocationInRange(offset, first) {
        precondition(hit?.word == "firstfruits" && hit?.numbers == ["H7225", "H6529"] && hit?.range == first)
    } else if offset >= copy.utf16.count - 3 {
        precondition(hit?.numbers == ["G2532"])
    } else { precondition(hit == nil) }
}
precondition(row.displayText == copy && row.marks.count == 1 && row.words.last?.red == true)
for invalid in [-1, 0, 14, 15 + copy.utf16.count, NSNotFound] {
    precondition(ReaderWordLookup.hit(in: [row], verse: 10, bodyStart: 15, character: invalid) == nil)
}
precondition(ReaderWordLookup.hit(in: [row], verse: 1, bodyStart: 0, character: first.location) == nil)
precondition(ReaderWordLookup(display("word{H0|G0|broken}"), offset: 1) == nil)
let accents = display("e\u{301}cho{G0401} rest{H12}")
precondition(ReaderWordLookup(accents, offset: 1)?.numbers == ["G401"])
precondition(ReaderWordLookup(accents, offset: 6)?.word == "rest")
let rule = WordReplacerRule(id: "test", queries: [], replacement: "Sacred Name", wholeWord: true, enabled: true, strongsNum: "H3068")
let restored = display("*supplied{} the{} LORD,{H3068} spoke{H1696}", rules: [rule], hide: true)
precondition(restored.displayText == "Sacred Name, spoke")
precondition(ReaderWordLookup(restored, offset: 0)?.word == "Sacred Name")
precondition(ReaderWordLookup(restored, offset: 6) == nil)
precondition(ReaderWordLookup(restored, offset: 8)?.numbers == ["H3068"])
precondition(ReaderWordLookup(restored, offset: 14)?.numbers == ["H1696"])
let session = ReaderWordSession(workspace: "a", tab: "b", passage: "c")
for index in -1..<7 {
    let allowed = session.isCurrent(workspace: index == 0 ? "stale" : "a", tab: index == 1 ? nil : "b",
                                    passage: index == 2 ? "other" : "c", showingCodes: index == 3,
                                    comparing: index == 4, selecting: index == 5, finding: index == 6)
    precondition(allowed == (index == -1))
}
precondition(session.id != ReaderWordSession(workspace: "a", tab: "b", passage: "c").id)
var intent = ReaderBodyTapIntent()
@MainActor func begin(_ time: TimeInterval, selection: Bool = false) {
    intent.begin(verse: 10, point: .zero, time: time, hasNativeSelection: selection)
}
begin(0)
precondition(intent.finish(point: .zero, time: 0.1, hasNativeSelection: false)?.rejectsNativeSelection == true)
begin(0.15)
precondition(intent.finish(point: .zero, time: 0.2, hasNativeSelection: true) == nil)
begin(1)
precondition(intent.finish(point: CGPoint(x: 11, y: 0), time: 1.1, hasNativeSelection: false) == nil)
begin(2)
precondition(intent.finish(point: .zero, time: 2.6, hasNativeSelection: false) == nil)
begin(3, selection: true)
precondition(intent.finish(point: .zero, time: 3.1, hasNativeSelection: false) == nil)
print("Reader body offsets, punctuation, multi-key tags, replacements, session guards and tap intent passed")

if CommandLine.arguments.count > 1 {
    let data = CommandLine.arguments[1]
    let lexicon = LexiconService(lexiconPath: { data + ($0 == "H" ? "/strongs_hebrew.db" : "/strongs_greek.db") },
                                 textPath: { data + ($0 == "lxx" ? "/lxx_brenton.db" : "/kjva.db") })
    var checked = 0
    for number in ["H7225", "G746", "H3068", "G26"] {
        guard let snapshot = try await lexicon.loadEntrySnapshot(number, quickLimit: 60) else { fatalError(number) }
        precondition(!snapshot.entry.lemma.isEmpty && !snapshot.entry.gloss.isEmpty)
        for verse in snapshot.occurrences {
            guard let tagged = verse.textTagged else { fatalError("missing tags") }
            for hide in [true, false] {
                let rendered = display(tagged, edition: verse.textId, rules: hide ? WordReplacer.defaultRules : [], hide: hide)
                var start = 0
                for token in rendered.words {
                    defer { start += token.text.utf16.count + 1 }
                    if token.strongs.contains(number) {
                        guard let index = token.text.firstIndex(where: { $0.isLetter || $0.isNumber }) else { continue }
                        let offset = start + index.utf16Offset(in: token.text)
                        let hit = ReaderWordLookup(rendered, offset: offset)
                        precondition(hit?.numbers.contains(number) == true)
                        precondition((rendered.displayText as NSString).substring(with: hit!.range) == hit!.word)
                        checked += 1
                    }
                }
            }
        }
    }
    print("Verified \(checked) real KJVA and Brenton lookups, including hidden supplied words and restored names")
}

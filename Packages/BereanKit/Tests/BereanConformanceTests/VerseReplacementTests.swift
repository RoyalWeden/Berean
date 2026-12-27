import Testing
import BereanText

@Suite struct VerseReplacementTests {
    @Test func replacementsKeepOrderUnicodeAndPossessive() {
        let rules = [
            WordReplacerRule(id: "name", queries: [], replacement: "Yehovah", wholeWord: false, enabled: true, strongsNum: "H3068"),
            WordReplacerRule(id: "phrase", queries: ["Jesus Christ"], replacement: "Messiah", wholeWord: true, enabled: true),
            WordReplacerRule(id: "word", queries: ["Jesus"], replacement: "Yeshua", wholeWord: true, enabled: true),
            WordReplacerRule(id: "christ", queries: ["Christ"], replacement: "Messiah", wholeWord: true, enabled: true),
            WordReplacerRule(id: "unicode", queries: ["éon"], replacement: "age", wholeWord: false, enabled: true),
            WordReplacerRule(id: "off", queries: ["Messiah"], replacement: "wrong", wholeWord: false, enabled: false),
        ]
        let tagged = "the{} ~{H853} LORD's.{H3068} Jesus{G1} Christ{G2} Éon{G3} éon{G4}"
        let shown = VerseDisplay.renderTokens("", tagged: tagged, textId: "kjva", replacerEnabled: true, rules: rules)
        #expect(shown.map(\.word) == ["Yehovah's.", "Yeshua", "Messiah", "Age", "age"])
        #expect(WordReplacer.apply("Jesus Christ; Jesus; Éon éon", rules: rules) == "Messiah; Yeshua; Age age")
        #expect(VerseDisplay.renderTokens("", tagged: tagged, textId: "kjva", replacerEnabled: false, rules: rules).map(\.word)
                == ["the", "LORD's.", "Jesus", "Christ", "Éon", "éon"])
        let study = VerseDisplay.studyTokens("", tagged: tagged, textId: "kjva", replacerEnabled: true, rules: rules)
        #expect(study.map(\.word) == ["the", "Yehovah's.", "Yeshua", "Messiah", "Age", "age"])
        #expect(study.first?.strongs == ["(H853)"])
        #expect(study.first { $0.word == "Yehovah's." }?.strongs == ["H3068"])
    }

    @Test func disabledRulesCannotCarryAcrossEdits() {
        var rules = [WordReplacerRule(id: "word", queries: ["Grace"], replacement: "Favor",
                                     wholeWord: true, enabled: true)]
        func study(_ active: [WordReplacerRule]) -> [String] {
            VerseDisplay.studyTokens("", tagged: "Grace{G5485} grace{G5485}", textId: "kjva",
                                     replacerEnabled: true, rules: active).map(\.word)
        }
        #expect(study(rules) == ["Favor", "Favor"])
        rules[0].enabled = false
        #expect(study(rules) == ["Grace", "grace"])
        #expect(study([]) == ["Grace", "grace"])
    }
}

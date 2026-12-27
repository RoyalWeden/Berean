import Foundation
import Testing
import BereanText

struct KokoroVoiceTests {
    @Test func originalVoicesAndLocalPresetKeepSeparateIdentities() throws {
        let voices = KokoroVoice.catalogIDs.compactMap { KokoroVoice(catalogID: $0) }
        #expect(voices.count == 26)
        #expect(Set(voices).count == voices.count)
        #expect(voices.allSatisfy { $0.synthesisSpeed == 1 && $0.requiredAssets == [$0.catalogID!] })
        #expect(KokoroVoice(catalogID: "am_adam") == nil)
        #expect(KokoroVoice(catalogID: "am_santa") == nil)
        #expect(KokoroVoice(catalogID: "../voice") == nil)
        #expect(KokoroVoice(catalogID: "bm_lewis")?.american == false)
        let preset = KokoroVoice.baritone
        #expect(preset.american)
        #expect(preset.catalogID == nil)
        #expect(preset.requiredAssets == ["am_onyx", "am_michael"])
        #expect(preset.synthesisSpeed == 0.855)
    }

    @Test func selectOnlyTheMatchingStyleRows() throws {
        var base = Data(count: 510 * 256 * 4)
        var extra = base
        func put(_ val: Float, row: Int, slot: Int, in data: inout Data) {
            let offset = (row * 256 + slot) * 4
            var bits = val.bitPattern.littleEndian
            withUnsafeBytes(of: &bits) { data.replaceSubrange(offset..<(offset + 4), with: $0) }
        }
        for slot in [0, 127, 128, 255] {
            put(2.5, row: 9, slot: slot, in: &base)
            put(-1.5, row: 9, slot: slot, in: &extra)
        }
        put(7.25, row: 509, slot: 0, in: &base)
        let voice = try #require(KokoroVoice(catalogID: "am_onyx"))
        let unmodified = try voice.style(tokenCount: 11) { _ in base }
        #expect(unmodified[0] == 2.5 && unmodified[128] == 2.5)
        let mix = try KokoroVoice.baritone.style(tokenCount: 11) { $0 == "am_onyx" ? base : extra }
        #expect(mix.count == 256)
        #expect(mix[0] == 2.02 && mix[127] == 2.02)
        #expect(mix[128] == 0.42 && mix[255] == 0.42)
        for count in [511, 512] {
            let last = try voice.style(tokenCount: count) { _ in base }
            #expect(last[0] == 7.25)
        }
        for count in [Int.min, 1, 513, Int.max] {
            #expect(throws: KokoroVoice.Failure.invalidTokenCount) {
                try voice.style(tokenCount: count) { _ in base }
            }
        }
        #expect(throws: KokoroVoice.Failure.invalidStyle("am_michael")) {
            try KokoroVoice.baritone.style(tokenCount: 11) { $0 == "am_onyx" ? base : Data() }
        }
        put(.infinity, row: 9, slot: 101, in: &base)
        #expect(throws: KokoroVoice.Failure.invalidStyle("am_onyx")) {
            try voice.style(tokenCount: 11) { _ in base }
        }
    }

    @Test func tokenBoundariesSignalRatherThanHideDroppedEndings() throws {
        let vocabulary: [String: Int64] = ["$": 0, "a": 1, "̃": 2, "�": 3]
        let tokenizer = try KokoroTokenizer(vocabulary: vocabulary, boundaryID: 0)
        #expect(tokenizer.encode("🧪").isSilent)
        #expect(tokenizer.encode("a\u{0303}🧪").ids == [0, 1, 2, 0])
        let unknown = try KokoroTokenizer(vocabulary: vocabulary, boundaryID: 0, unknownID: 3)
        #expect(unknown.encode("🧪").ids == [0, 3, 0])
        for n in [1, 509, 510, 511, 512, 10_000] {
            let result = tokenizer.encode(String(repeating: "a", count: n))
            #expect(result.ids.count == min(n + 2, 512))
            #expect(result.truncated == (n > 510))
            #expect(result.ids.last == (n > 510 ? 1 : 0))
        }
        #expect(throws: KokoroTokenizer.Failure.self) {
            try KokoroTokenizer(vocabulary: ["$": 0, "aa": 2], boundaryID: 0)
        }
        #expect(throws: KokoroTokenizer.Failure.self) {
            try KokoroTokenizer(vocabulary: ["$": 0, "a": 178], boundaryID: 0)
        }
    }

    @Test func correctionsNeedBothMatchingSpeechAndExactPhonemes() {
        let speech = SpokenText.prepare("Yea, Yeshua! Yehovah's.").spokenText
        #expect(speech == "Yea, Yeshuwa! Yehovuh's.")
        let ipa = "jˈɛə, jˈɛshjuːwə! jˈɛhəvˌʌz."
        let reading = KokoroPronunciation.reading(ipa, for: speech, american: true)
        #expect(reading == "jˈeɪ, jɛʃˈuːwɑː! jɛhˈoʊvəz.")
        #expect(KokoroPronunciation.reading(reading, for: speech, american: true) == reading)
        #expect(KokoroPronunciation.reading("jˈɛhəvˌʌ", for: "Yehovuh", american: false) == "jɛhˈəʊvə")
        #expect(KokoroPronunciation.reading("jˈɛə, jˈɛə, jˈɛə!", for: "Yeah, yea, yeah!", american: true)
                == "jˈɛə, jˈeɪ, jˈɛə!")
        #expect(KokoroPronunciation.reading("jˈɛəɹ and", for: "Yea and", american: false) == "jˈeɪ and")
        for source in ["Yeah", "years", "yeast", "Yea and yea", "Yea, yeah."] {
            #expect(KokoroPronunciation.reading("jˈɛə", for: source, american: true) == "jˈɛə")
        }
        #expect(KokoroPronunciation.reading("ajˈɛə jˈɛəx", for: "yea", american: true) == "ajˈɛə jˈɛəx")
    }
}

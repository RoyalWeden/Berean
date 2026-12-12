import BereanBible
import BereanNotes
import BereanReference
import Foundation
import Testing

@Suite("Read-only note reference cards")
struct NoteReferencePreviewTests {
    @Test func formattedDictionaryCardsPreserveHeadingAndDefinitionMarkdown() throws {
        let source = "😀 Before.\r\n\r\n**h07225** רֵאשִׁית;\r\nBeginning with *emphasis*.\r\n\r\n==G3056 λόγος;==\r\nWord.\r\n\r\nAfter."
        let segments = NoteReferencePreview.segments(in: source, verifiedScripture: [])
        let cards = segments.compactMap { segment -> NoteReferencePreview.Card? in
            if case .reference(let card) = segment { return card }; return nil
        }
        #expect(cards.map(\.kind) == [.lexicon("H7225"), .lexicon("G3056")])
        #expect(cards.map(\.heading) == ["**h07225** רֵאשִׁית;", "==G3056 λόγος;=="])
        #expect(cards.map(\.body) == ["Beginning with *emphasis*.", "Word."])
        let reconstructed = segments.map { segment in
            switch segment {
            case .markdown(let text): text
            case .reference(let card): (source as NSString).substring(with: card.range)
            }
        }.joined()
        #expect(reconstructed == source)
    }

    @Test func preservesBodyFormattingNumbersAndNeighboringMarkdown() throws {
        let source = """
        😀 Before **the quotation**.

        **Baruch 6:73 LXX** Better **therefore** is the just man.

        John 3:16–17
        16 For God so loved the world.
        17 For God sent not his Son.

        H7225 רֵאשִׁית;
        Beginning with *emphasis*.

        | A | B |
        | --- | --- |
        | One | Two |
        """
        let blocks = NoteScriptureBlock.candidates(in: source)
        #expect(blocks.count == 2)
        let segments = NoteReferencePreview.segments(in: source, verifiedScripture: blocks)
        let cards = segments.compactMap { segment -> NoteReferencePreview.Card? in
            if case .reference(let card) = segment { return card }; return nil
        }
        #expect(cards.count == 3)
        #expect(cards[0].heading == "Baruch 6:73 LXX")
        #expect(cards[0].body == "Better **therefore** is the just man.")
        #expect(cards[1].body == "16 For God so loved the world.\n17 For God sent not his Son.")
        #expect(cards[2].kind == .lexicon("H7225"))
        #expect(cards[2].body == "Beginning with *emphasis*.")
        #expect(cards.map(\.range.location) == cards.map(\.range.location).sorted())
        #expect(segments.contains { if case .markdown(let text) = $0 { return text.contains("😀 Before **the quotation**.") }; return false })
        #expect(segments.contains { if case .markdown(let text) = $0 { return text.contains("| A | B |") }; return false })
    }

    @Test func unverifiedStaleAndLiteralCopiesStayMarkdown() throws {
        let original = "Intro\nJohn 3:16 Quoted words."
        let block = try #require(NoteScriptureBlock.candidates(in: original).first)
        #expect(NoteReferencePreview.segments(in: original, verifiedScripture: []) == [.markdown(original)])
        let changed = original.replacingOccurrences(of: "Quoted", with: "Changed")
        #expect(NoteReferencePreview.segments(in: changed, verifiedScripture: [block]) == [.markdown(changed)])
        let fenced = "`````\nJohn 3:16 Quoted words.\nH7225 רֵאשִׁית;\nBeginning.\n`````"
        #expect(block.isCurrent(in: fenced))
        #expect(NoteReferencePreview.segments(in: fenced, verifiedScripture: [block]) == [.markdown(fenced)])
        let explicit = "[John 3:16](https://example.test) Quoted words.\n\n`H7225 רֵאשִׁית;`\nBeginning."
        #expect(NoteReferencePreview.segments(in: explicit, verifiedScripture: []) == [.markdown(explicit)])
    }
}

@Suite("Canonical read-only Scripture verification", .enabled(if: bibleDataPresent && dataFile("lxx_brenton") != nil))
struct NoteReferencePreviewVerificationTests {
    private let bible = BibleService(resolvePath: { dataFile($0 == "lxx" ? "lxx_brenton" : $0) })
    private func candidate(_ source: String, text: String) throws -> NoteScriptureBlockVerification.Candidate {
        let block = try #require(NoteScriptureBlock.candidates(in: source).first)
        return .init(block: block, reference: try #require(Reference.parse(block.reference)), textId: text)
    }

    @Test func corpusProofRejectsUnrelatedProseAndKeepsBothAliasDirections() async throws {
        for (text, storedBook, storedChapter, label) in [("lxx", "LJE", 1, "Baruch 6:73 LXX"), ("kjva", "BAR", 6, "Letter of Jeremiah 1:73")] {
            let row = try #require(await bible.queryVerse(storedBook, storedChapter, 73, textId: text))
            let source = label + " " + row.text
            let input = try candidate(source, text: text)
            #expect(await NoteScriptureBlockVerification.verified([input], in: source, bible: bible, replacer: false) == [input.block])
            let prose = label + " The gardener planted roses around a bright orange bicycle."
            let unverified = try candidate(prose, text: text)
            #expect(await NoteScriptureBlockVerification.verified([unverified], in: prose, bible: bible, replacer: false).isEmpty)
            #expect(await NoteScriptureBlockVerification.verified([input], in: source.replacingOccurrences(of: "Better", with: "Different"), bible: bible, replacer: false).isEmpty)
            // An edit outside this exact block may retain the block's proof;
            // the view separately requires an exact full-request snapshot.
            #expect(await NoteScriptureBlockVerification.verified([input], in: source + "\n\nOther text", bible: bible, replacer: false) == [input.block])
        }
    }

    @Test func readBudgetNeverAcceptsPartialCoverageAndReusesSameChapter() async throws {
        let first = try #require(await bible.queryVerse("JHN", 3, 16))
        let second = try #require(await bible.queryVerse("JHN", 3, 17))
        let source = "John 3:16 " + first.text + "\n\nJohn 3:17 " + second.text
        let blocks = NoteScriptureBlock.candidates(in: source)
        let candidates = try blocks.map { block in
            NoteScriptureBlockVerification.Candidate(block: block, reference: try #require(Reference.parse(block.reference)), textId: "kjva")
        }
        #expect(blocks.count == 2)
        #expect(await NoteScriptureBlockVerification.verified(candidates, in: source, bible: bible, replacer: false, maxChapterReads: 1) == blocks)
        #expect(await NoteScriptureBlockVerification.verified(candidates, in: source, bible: bible, replacer: false, maxChapterReads: 0).isEmpty)
        let crossSource = "Baruch 5:2–6:2 LXX\n2 Public text only."
        let cross = try candidate(crossSource, text: "lxx")
        #expect(await NoteScriptureBlockVerification.verified([cross], in: crossSource, bible: bible, replacer: false, threshold: 0, maxChapterReads: 1).isEmpty)
    }

    @Test func cancelledPreviewDoesNotReturnVerifiedCards() async throws {
        let row = try #require(await bible.queryVerse("JHN", 3, 16))
        let source = "John 3:16 " + row.text
        let input = try candidate(source, text: "kjva")
        let task = Task {
            try? await Task.sleep(for: .seconds(1))
            return await NoteScriptureBlockVerification.verified([input], in: source, bible: bible, replacer: false)
        }
        task.cancel()
        #expect(await task.value.isEmpty)
    }
}

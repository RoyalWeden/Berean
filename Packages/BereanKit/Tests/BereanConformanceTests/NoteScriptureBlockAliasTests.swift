import Testing
import BereanBible
import BereanNotes
import BereanReference

@Suite("Scripture block verification across the Letter of Jeremiah alias")
struct NoteScriptureBlockAliasTests {
    private let bible = BibleService(resolvePath: { dataFile($0 == "lxx" ? "lxx_brenton" : $0) })

    @Test(.enabled(if: bibleDataPresent && dataFile("lxx_brenton") != nil), arguments: ["kjva", "lxx"])
    func copiedBlocksVerifyUnderBothNames(_ textId: String) async throws {
        let bookId = textId == "lxx" ? "LJE" : "BAR"
        let chapter = textId == "lxx" ? 1 : 6
        let suffix = textId == "lxx" ? " LXX" : ""
        let installed = await bible.queryChapter(bookId, chapter, textId: textId)
        try #require(installed.map(\.verseNum) == Array(1...73))

        for label in ["Baruch 6", "Letter of Jeremiah 1"] {
            for (range, numbers) in [("1", [1]), ("73", [73]), ("2–4", [2, 3, 4]), ("1,72–73", [1, 72, 73])] {
                let header = "\(label):\(range)\(suffix)"
                let quoted = installed.filter { numbers.contains($0.verseNum) }
                let source = if quoted.count == 1 {
                    "\(header) \(quoted[0].text)"
                } else {
                    ([header] + quoted.map { "\($0.verseNum) \($0.text)" }).joined(separator: "\n")
                }
                let block = try #require(NoteScriptureBlock.candidates(in: source).first)
                let reference = try #require(Reference.parse(block.reference))
                let rows = await bible.queryReaderChapter(reference.bookId, reference.chapter, textId: textId)
                let selected = try #require(NoteScriptureSelection.rows(for: reference,
                    chapters: [reference.chapter: rows], textId: textId))

                #expect(block.isCurrent(in: source))
                #expect(selected == quoted)
                #expect(NoteScriptureBlock.matchRatio(candidate: block.body,
                                                     actual: selected.map(\.text).joined(separator: " ")) == 1)
            }
        }
    }

    @Test(.enabled(if: bibleDataPresent && dataFile("lxx_brenton") != nil))
    func rangeFromBaruchIntoTheLetterKeepsBothChapterEndpoints() async throws {
        let reference = try #require(Reference.parse("Baruch 5:2–6:2 LXX"))
        let baruch = await bible.queryReaderChapter("BAR", 5, textId: "lxx")
        let letter = await bible.queryReaderChapter("BAR", 6, textId: "lxx")
        let ordinary = try #require(Reference.parse("Baruch 5:1 LXX"))
        let baruchFirst = try #require(NoteScriptureSelection.rows(for: ordinary, chapters: [5: baruch], textId: "lxx")?.first)
        #expect(baruchFirst.bookId == "BAR" && baruchFirst.chapter == 5 && baruchFirst.verseNum == 1)

        let selected = try #require(NoteScriptureSelection.rows(for: reference,
            chapters: [5: baruch, 6: letter], textId: "lxx"))
        #expect(selected == baruch.filter { $0.verseNum >= 2 } + Array(letter.prefix(2)))
        #expect(selected.suffix(2).map(\.bookId) == ["LJE", "LJE"])
        #expect(selected.suffix(2).map(\.verseNum) == [1, 2])
        #expect(NoteScriptureSelection.rows(for: reference, chapters: [5: baruch], textId: "lxx") == nil)
    }

    @Test(.enabled(if: bibleDataPresent && dataFile("lxx_brenton") != nil))
    func canonicalAddressStillRequiresCorrectUniqueAndCompleteRows() async throws {
        let reference = try #require(Reference.parse("Baruch 6:71–73 LXX"))
        let letter = await bible.queryReaderChapter("BAR", 6, textId: "lxx")
        let wrongEditionRows = await bible.queryChapter("BAR", 6, textId: "kjva")
        let repeated = try #require(letter.first)
        #expect(NoteScriptureSelection.rows(for: reference, chapters: [6: letter], textId: "lxx")?.map(\.verseNum) == [71, 72, 73])
        #expect(NoteScriptureSelection.rows(for: reference, chapters: [6: letter.filter { $0.verseNum != 72 }], textId: "lxx") == nil)
        #expect(NoteScriptureSelection.rows(for: reference, chapters: [6: letter + [repeated]], textId: "lxx") == nil)
        #expect(NoteScriptureSelection.rows(for: reference, chapters: [6: wrongEditionRows], textId: "lxx") == nil)
    }

    @Test func nonBibleTextsUseTheExactParsedAddress() throws {
        let reference = try #require(Reference.parse("Baruch 6:1"))
        let baruch = ChapterVerseRow(bookId: "BAR", chapter: 6, verseNum: 1, text: "Example", textTagged: nil, title: nil)
        let letter = ChapterVerseRow(bookId: "LJE", chapter: 1, verseNum: 1, text: "Example", textTagged: nil, title: nil)
        #expect(NoteScriptureSelection.rows(for: reference, chapters: [6: [baruch]], textId: "hermas") == [baruch])
        #expect(NoteScriptureSelection.rows(for: reference, chapters: [6: [letter]], textId: "hermas") == nil)
    }
}

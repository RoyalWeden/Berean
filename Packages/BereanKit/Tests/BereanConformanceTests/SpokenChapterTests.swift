import Testing
import BereanBible
import BereanText

struct SpokenChapterTests {
    private func row(_ number: Int, _ text: String, tagged: String? = nil, chapter: Int = 0) -> ChapterVerseRow {
        ChapterVerseRow(bookId: "TEST", chapter: chapter, verseNum: number,
                        text: text, textTagged: tagged, title: nil)
    }

    @Test func sparseSelectionsUseStoredIDsAndReaderOrder() throws {
        var start = row(3, "First")
        start.displayVerseNum = 1
        start.displayVerseEndNum = 2
        let rows = [start, row(4, "second"), row(8, "third"), row(10, "fourth."), row(13, "Last.")]
        let chapter = try #require(SpokenChapter(textID: "lxx", readerRows: rows))
        #expect(chapter.verses.first?.label == "1–2")
        #expect(chapter.verses.first?.number == 3)
        #expect(chapter.chapter == 0)
        #expect(chapter.range(selected: [], through: .lastSelected) == 0..<5)
        #expect(chapter.range(selected: [1, 2], through: .chapter) == nil)
        #expect(chapter.range(selected: [10, 4], through: .chapter) == 1..<5)
        #expect(chapter.range(selected: [4], through: .lastSelected) == 1..<5)
        let span = try #require(chapter.range(selected: [10, 4], through: .lastSelected))
        #expect(span == 1..<4)
        let chunks = chapter.chunks(in: span)
        #expect(chunks.map(\.text) == ["second third fourth."])
        #expect(chunks.first?.startVerseIndex == 1)
        #expect(chunks.first?.endVerseIndex == 3)
        let queue = chapter.verses.map(\.speech.words)
        let clock = KokoroWordTimeline(chunk: try #require(chunks.first), queue: queue, duration: 4.4)
        #expect(clock.events.map { chapter.verses[$0.verseIndex].number } == [4, 8, 10])
        #expect(chapter.range(from: 8, to: 8) == 2..<3)
        #expect(chapter.range(from: 8, to: 999) == 2..<5)
        #expect(chapter.range(from: 10, to: 8) == nil)
        #expect(chapter.range(from: 7) == nil)
        #expect(chapter.chunks(in: -1..<3).isEmpty)
        #expect(chapter.chunks(in: 2..<Int.max).isEmpty)
    }

    @Test func respectsReplacementsAndDropsOnlySilentRows() throws {
        let rules = [WordReplacerRule(id: "test", queries: ["Lord"], replacement: "Yehovah",
                                      wholeWord: true, enabled: true, strongsNum: "H3068")]
        let rows = [row(0, "  "), row(1, "The Lord spoke.", tagged: "The{} LORD{H3068} spoke.{}"),
                    row(4, "Yeshua came.")]
        let voice = try #require(SpokenChapter(textID: "kjva", readerRows: rows, rules: rules))
        #expect(voice.verses.map(\.number) == [1, 4])
        #expect(voice.verses.map(\.speech.spokenText) == [" Yehovuh spoke.", "Yeshuwa came."])
        #expect(voice.verses.first?.speech.words.map(\.wordIndex) == [0, 1, 2])
        #expect(rows[1].text == "The Lord spoke.")
        #expect(SpokenChapter(textID: "kjva", readerRows: [row(1, " ")]) == nil)
        #expect(SpokenChapter(textID: "kjva", readerRows: [row(1, "A"), row(1, "B")]) == nil)
        #expect(SpokenChapter(textID: "kjva", readerRows: [row(1, "A"), row(2, "B", chapter: 1)]) == nil)
    }
}

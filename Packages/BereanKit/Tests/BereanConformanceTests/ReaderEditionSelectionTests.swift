import BereanBible
import Testing

@Suite("Reader edition selection", .enabled(if: bibleDataPresent && dataFile("lxx_brenton") != nil))
struct ReaderEditionSelectionTests {
    private let bible = BibleService(resolvePath: { dataFile($0 == "lxx" ? "lxx_brenton" : $0) })

    private func installed(_ book: String, _ chapter: Int, _ edition: String) async -> Set<Int> {
        let rows = await bible.queryChapter(book, chapter, textId: edition)
        return Set(PsalmSuperscription.apply(rows, textId: edition, bookId: book, chapter: chapter).map(\.verseNum))
    }

    @Test func titledPsalmKeepsDisjointVerseBodiesAndActiveFocus() async {
        let source = ReaderEditionSelection(verses: [1, 3, 5], active: 3)
        let target = await source.projection(book: "PSA", chapter: 3, from: "kjva", destinationChapter: 3, to: "lxx",
                                            installed: installed("PSA", 3, "lxx"))
        #expect(target.selection == ReaderEditionSelection(verses: [2, 4, 6], active: 4))
        let returned = await target.selection.projection(book: "PSA", chapter: 3, from: "lxx", destinationChapter: 3, to: "kjva",
                                              installed: installed("PSA", 3, "kjva"))
        #expect(returned.selection == source)
    }

    @Test func splitPsalmProjectsOnlyOntoTheDisplayedChapter() async {
        let source = ReaderEditionSelection(verses: [9, 10, 13, 14, 15], active: 14)
        let first = await source.projection(book: "PSA", chapter: 116, from: "kjva", destinationChapter: 114, to: "lxx",
                                           installed: installed("PSA", 114, "lxx"))
        #expect(first.selection == ReaderEditionSelection(verses: [9], active: 9))
        let second = await source.projection(book: "PSA", chapter: 116, from: "kjva", destinationChapter: 115, to: "lxx",
                                            installed: installed("PSA", 115, "lxx"))
        #expect(second.selection == ReaderEditionSelection(verses: [1, 4, 6], active: 4))
        #expect(first.matchedSourceCount == 1)
        // Two source verses share the combined raw destination row.
        #expect(second.matchedSourceCount == 4)
        let none = source.projection(book: "PSA", chapter: 116, from: "kjva", destinationChapter: 114, to: "lxx",
                                     installed: [1, 2])
        #expect(none.selection.verses.isEmpty)
        #expect(none.matchedSourceCount == 0)
    }

    @Test func combinedRowLosesOriginIdentityButFreshSelectionCoversBothVerses() async {
        let source = ReaderEditionSelection(verses: [14], active: 14)
        let combined = await source.projection(book: "PSA", chapter: 116, from: "kjva", destinationChapter: 115, to: "lxx",
                                              installed: installed("PSA", 115, "lxx"))
        #expect(combined.selection == ReaderEditionSelection(verses: [4], active: 4))
        // Reversing a fresh user selection covers both verses. This is why an
        // untouched round trip requires a separate exact origin snapshot.
        let freshlySelected = await combined.selection.projection(book: "PSA", chapter: 115, from: "lxx", destinationChapter: 116, to: "kjva",
                                                        installed: installed("PSA", 116, "kjva"))
        #expect(freshlySelected.selection == ReaderEditionSelection(verses: [13, 14], active: 13))
        #expect(freshlySelected.selection != source)
        #expect(freshlySelected.matchedSourceCount == 1)
    }

    @Test func matchesJonahChapterBoundaryAndLetterOfJeremiahAlias() async {
        let jonah = ReaderEditionSelection(verses: [15, 17], active: 17)
        let jonahTarget = await jonah.projection(book: "JON", chapter: 1, from: "kjva", destinationChapter: 2, to: "lxx",
                                                installed: installed("JON", 2, "lxx"))
        #expect(jonahTarget.selection == ReaderEditionSelection(verses: [1], active: 1))
        let letter = ReaderEditionSelection(verses: [3, 73], active: 73)
        let letterTarget = await letter.projection(book: "BAR", chapter: 6, from: "kjva", destinationChapter: 1, to: "lxx",
                                                  installed: installed("LJE", 1, "lxx"))
        #expect(letterTarget.selection == letter)
    }
}

import Testing
import BereanBible

@Suite(.enabled(if: dataFile("kjva") != nil && dataFile("lxx") != nil, "Comparison corpora absent"))
struct ComparisonAvailabilityTests {
    let service = BibleService(resolvePath: { dataFile($0) })

    @Test func excludesUnavailableBooksAndChapters() async {
        #expect(await service.comparisonEditions(forBook: "ROM", chapter: 5, from: "kjva",
                                                 candidates: ["lxx", "kjva", "enoch", "missing"]) == ["kjva"])
        #expect(await service.comparisonEditions(forBook: "PHM", chapter: 1, from: "kjva",
                                                 candidates: ["kjva", "lxx"]) == ["kjva"])
        #expect(await service.comparisonEditions(forBook: "GEN", chapter: 999, from: "kjva",
                                                 candidates: ["kjva", "lxx"]).isEmpty)
        #expect(await service.comparisonEditions(forBook: "GEN", chapter: 0, from: "kjva",
                                                 candidates: ["kjva", "lxx"]).isEmpty)
    }

    @Test func retainsRealMappedEditionsInStableOrder() async {
        #expect(await service.comparisonEditions(forBook: "GEN", chapter: 1, from: "kjva",
                                                 candidates: [" LXX ", "kjva", "lxx", "KJVA"]) == ["lxx", "kjva"])
        #expect(await service.comparisonEditions(forBook: "PSA", chapter: 116, from: "kjva",
                                                 candidates: ["kjva", "lxx"]) == ["kjva", "lxx"])
        #expect(await service.comparisonEditions(forBook: "JON", chapter: 2, from: "lxx",
                                                 candidates: ["lxx", "kjva"]) == ["lxx", "kjva"])
    }

    @Test func checksActualChapterRowsIncludingProloguesAndGaps() async {
        #expect(await service.comparisonEditions(forBook: "SIR", chapter: 0, from: "kjva",
                                                 candidates: ["lxx", "missing", "kjva"]) == ["lxx", "kjva"])
        #expect(await service.hasChapter("SIR", 0))
        #expect(!(await service.hasChapter("SIR", 0, textId: "missing")))
        #expect(await service.hasChapter("JOSA", 15, textId: "lxx"))
        #expect(!(await service.hasChapter("JOSA", 16, textId: "lxx")))
        #expect(await service.hasChapter("JOSA", 18, textId: "lxx"))
    }

    @Test(.enabled(if: dataFile("lxx_brenton") != nil, "Brenton corpus absent"))
    func mapsLetterOfJeremiahToTheStoredAddressInEachEdition() async {
        let service = BibleService(resolvePath: { dataFile($0 == "lxx" ? "lxx_brenton" : $0) })
        #expect(await service.comparisonEditions(forBook: "BAR", chapter: 6, from: "kjva",
                                                 candidates: ["lxx", "kjva", "lxx"]) == ["lxx", "kjva"])
        #expect(await service.comparisonEditions(forBook: "LJE", chapter: 1, from: "lxx",
                                                 candidates: ["kjva", "lxx"]) == ["kjva", "lxx"])
        #expect(!(await service.hasChapter("BAR", 6, textId: "lxx")))
        #expect(!(await service.hasChapter("LJE", 1, textId: "kjva")))
    }
}

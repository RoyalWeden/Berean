import BereanBible
import BereanCore
import BereanReference
import BereanWorkspace
import Testing

struct ScriptureChapterScopeStateTests {
    @Test func validatesAndNormalizesWithoutChangingOtherTexts() throws {
        let kjva = try #require(ScriptureChapterScope(textId: "kjva", bookId: "LJE", chapter: 1))
        #expect(kjva.bookId == "BAR" && kjva.chapter == 6)
        #expect(kjva.contains(textId: "kjva", bookId: "LJE", chapter: 1))
        #expect(!kjva.contains(textId: "lxx", bookId: "LJE", chapter: 1))
        let lxx = try #require(ScriptureChapterScope(textId: "lxx", bookId: "BAR", chapter: 6))
        #expect(lxx.bookId == "LJE" && lxx.chapter == 1)
        #expect(ScriptureChapterScope(kjva.value) == kjva)
        #expect(ScriptureChapterScope(textId: "other", bookId: "LJE", chapter: 1)?.bookId == "LJE")
        #expect(ScriptureChapterScope(["textId": "kjva", "bookId": "SIR", "chapter": 0])?.chapter == 0)
        let invalidValues: [JSValue] = [.null, "GEN 1", ["textId": "", "bookId": "GEN", "chapter": 1],
                                 ["textId": "kjva", "bookId": "GEN", "chapter": -1],
                                 ["textId": "kjva", "bookId": "GEN", "chapter": 1.5],
                                 ["textId": "kjva", "bookId": "GEN", "chapter": 1000]]
        for invalid in invalidValues {
            #expect(ScriptureChapterScope(invalid) == nil)
        }
    }

    @Test func coldLaunchAndViewportIncludeChapterButKeepOldUnscopedFingerprints() throws {
        var warm = try #require((try JSON.parse("{\"query\":\"the\",\"scopeTexts\":[\"kjva\"],\"bookIds\":[\"REV\"],\"filters\":{\"legacy\":true}}")).objectValue)
        let previousFields = ["query", "scopeTexts", "wordMode", "bookIds", "testament", "tagFilter", "tagFilterAll", "nativeSearchFocusText", "sort", "grouping"]
        let unscoped = SearchViewports.configuration(in: warm)
        #expect(unscoped == SearchViewports.fingerprint(.array(previousFields.map { warm[$0] ?? .null })))
        warm[ScriptureChapterScope.stateKey] = try #require(ScriptureChapterScope(textId: "kjva", bookId: "REV", chapter: 22)).value
        #expect(SearchViewports.configuration(in: warm) != unscoped)
        let split = TabFields.split(type: .search, state: SearchOptionsStore.capturing(warm))
        #expect(split.sync[ScriptureChapterScope.stateKey] == nil)
        let cold = SearchOptionsStore.restoring(TabFields.merge(type: .search, sync: split.sync, local: split.local))
        #expect(cold[ScriptureChapterScope.stateKey] == warm[ScriptureChapterScope.stateKey])
        #expect(cold["filters"]?["legacy"] == true)
        #expect(SearchViewports.configuration(in: cold) == SearchViewports.configuration(in: warm))
        var reset = cold
        reset.remove(JSString(ScriptureChapterScope.stateKey))
        let reopened = SearchOptionsStore.restoring(SearchOptionsStore.capturing(reset))
        #expect(reopened[ScriptureChapterScope.stateKey] == nil)
        #expect(SearchViewports.configuration(in: reopened) == unscoped)
    }
}

@Suite("chapter-scoped scripture search", .enabled(if: bibleDataPresent))
struct ScriptureChapterScopeSearchTests {
    private var bible: BibleService { BibleService(resolvePath: { dataFile($0 == "lxx" ? "lxx_brenton" : $0) }) }
    private var lexicon: LexiconService {
        LexiconService(lexiconPath: { dataFile($0 == "H" ? "strongs_hebrew" : "strongs_greek") }, textPath: { dataFile($0 == "lxx" ? "lxx_brenton" : $0) })
    }

    @Test func chapterFilterPrecedesLimitAndIntersectsOtherScopes() async throws {
        let scope = try #require(ScriptureChapterScope(textId: "kjva", bookId: "REV", chapter: 22))
        let broad = await ScriptureSearch.run("the", in: ["kjva"], mode: .all, replacer: false, bible: bible)
        #expect(!broad.hits.contains { $0.bookId == "REV" && $0.chapter == 22 && $0.verseNum == 21 })
        let narrow = await ScriptureSearch.run("the", in: ["kjva", "lxx"], mode: .all, replacer: false, bible: bible, chapterScope: scope)
        #expect(narrow.hits.contains { $0.verseNum == 21 })
        #expect(narrow.hits.allSatisfy { scope.contains(textId: $0.textId, bookId: $0.bookId, chapter: $0.chapter) })
        #expect(narrow.truncatedTexts.isEmpty)
        let wrongBook = await ScriptureSearch.run("the", in: ["kjva"], mode: .all, bookIds: ["GEN"], bible: bible, chapterScope: scope)
        let wrongText = await ScriptureSearch.run("the", in: ["lxx"], mode: .all, bible: bible, chapterScope: scope)
        let wrongTestament = await ScriptureSearch.run("the", in: ["kjva"], mode: .all, testament: "OT", bible: bible, chapterScope: scope)
        #expect(wrongBook.hits.isEmpty && wrongText.hits.isEmpty && wrongTestament.hits.isEmpty)
        let tagged = await ScriptureSearch.run("the", in: ["kjva"], mode: .all, replacer: false, bible: bible, chapterScope: scope) {
            $0 == "REV" && $1 == 22 && $2 == 21
        }
        #expect(tagged.hits.map(\.verseNum) == [21])
    }

    @Test func phrasePrologueAndAliasUseActualEditionAddresses() async throws {
        let john = try #require(ScriptureChapterScope(textId: "kjva", bookId: "JHN", chapter: 3))
        let phrase = await ScriptureSearch.run("so loved the world", in: ["kjva", "lxx"], mode: .phrase, bible: bible, chapterScope: john)
        #expect(phrase.hits.map(\.verseNum) == [16])
        let prologue = try #require(ScriptureChapterScope(textId: "kjva", bookId: "SIR", chapter: 0))
        let sirach = await ScriptureSearch.run("the", in: ["kjva"], mode: .all, bible: bible, chapterScope: prologue)
        #expect(!sirach.hits.isEmpty && sirach.hits.allSatisfy { $0.bookId == "SIR" && $0.chapter == 0 })
        for (text, book, chapter) in [("kjva", "LJE", 1), ("lxx", "BAR", 6)] {
            let scope = try #require(ScriptureChapterScope(textId: text, bookId: book, chapter: chapter))
            let found = await ScriptureSearch.run("gods", in: ["kjva", "lxx"], mode: .all, bible: bible, chapterScope: scope)
            #expect(!found.hits.isEmpty && found.hits.allSatisfy { scope.contains(textId: $0.textId, bookId: $0.bookId, chapter: $0.chapter) })
        }
    }

    @Test func directStrongsAndRestoredNameBridgeStayInsideChapter() async throws {
        let scope = try #require(ScriptureChapterScope(textId: "kjva", bookId: "PSA", chapter: 23))
        let direct = try #require(await ScriptureSearch.strongs("H3068", lexicon: lexicon, chapterScope: scope))
        #expect(direct.contains { $0.verseNum == 1 })
        #expect(direct.allSatisfy { scope.contains(textId: $0.textId, bookId: $0.bookId, chapter: $0.chapter) })
        let bridge = await ScriptureSearch.run("Yehovah my shepherd", in: ["kjva", "lxx"], mode: .all, bible: bible, lexicon: lexicon, chapterScope: scope)
        #expect(bridge.hits.contains { $0.verseNum == 1 })
        #expect(bridge.hits.allSatisfy { scope.contains(textId: $0.textId, bookId: $0.bookId, chapter: $0.chapter) })
        #expect(await ScriptureSearch.strongs("ordinary words", lexicon: lexicon, chapterScope: scope) == nil)
        let unavailable = try #require(ScriptureChapterScope(textId: "kjva", bookId: "GEN", chapter: 999))
        #expect(await ScriptureSearch.strongs("H3068", lexicon: lexicon, chapterScope: unavailable)?.isEmpty == true)
    }
}

struct SavedScriptureChapterRecoveryTests {
    @Test func corruptSavedScopesRemainDistinctFromNoChapter() throws {
        #expect(ScriptureChapterScope.Saved(nil) == .absent)
        #expect(ScriptureChapterScope.Saved(.null) == .absent)
        let malformed: [JSValue] = ["John 3", .array([]), 7,
            ["textId": "kjva", "bookId": "JHN", "chapter": 3.5],
            ["textId": "kjva", "bookId": "JHN", "chapter": "3"],
            ["textId": "kjva", "bookId": "JHN", "chapter": .null]]
        for raw in malformed { #expect(ScriptureChapterScope.Saved(raw) == .malformed) }
        let chapter = try #require(ScriptureChapterScope(textId: "kjva", bookId: "JHN", chapter: 3))
        #expect(ScriptureChapterScope.Saved(chapter.value) == .chapter(chapter))
    }

    @Test func malformedScopeSurvivesHistoryAndColdStorageUntilExplicitRecovery() throws {
        var state = try #require((try JSON.parse(#"{"query":"love","scopeTexts":["kjva"],"bookIds":["JHN"],"nativeSearchChapter":{"textId":"kjva","bookId":"JHN","chapter":3.5}}"#)).objectValue)
        let before = SearchViewports.configuration(in: state)
        let stored = SearchOptionsStore.capturing(state)
        let split = TabFields.split(type: .search, state: stored)
        #expect(split.sync[ScriptureChapterScope.stateKey] == nil)
        let cold = SearchOptionsStore.restoring(TabFields.merge(type: .search, sync: split.sync, local: split.local))
        #expect(cold[ScriptureChapterScope.stateKey] == state[ScriptureChapterScope.stateKey])
        #expect(ScriptureChapterScope.Saved(cold[ScriptureChapterScope.stateKey]) == .malformed)
        #expect(SearchViewports.configuration(in: cold) == before)
        state.remove(JSString(ScriptureChapterScope.stateKey))
        let cleared = SearchOptionsStore.restoring(SearchOptionsStore.capturing(state))
        #expect(ScriptureChapterScope.Saved(cleared[ScriptureChapterScope.stateKey]) == .absent)
        #expect(cleared["scopeTexts"] == cold["scopeTexts"] && cleared["bookIds"] == cold["bookIds"])
        #expect(SearchViewports.configuration(in: cleared) != before)
    }

    @Test func tagCandidatesCannotOverrideAnExcludedEditionOrFocus() throws {
        let chapter = try #require(ScriptureChapterScope(textId: "kjva", bookId: "GEN", chapter: 1))
        let excluded = ScriptureChapterScope.Filters(texts: ["lxx"], books: ["GEN"], testament: "all", focus: nil)
        #expect(excluded.candidateTexts(for: chapter).isEmpty)
        let focusedElsewhere = ScriptureChapterScope.Filters(texts: ["kjva", "lxx"], books: [], testament: "all", focus: "lxx")
        #expect(focusedElsewhere.candidateTexts(for: chapter).isEmpty)
        #expect(focusedElsewhere.candidateTexts(for: nil) == ["lxx"])
        let allowed = ScriptureChapterScope.Filters(texts: ["lxx", "kjva"], books: [], testament: "all", focus: nil)
        #expect(allowed.candidateTexts(for: chapter) == ["kjva"])
        #expect(allowed.candidateTexts(for: nil) == ["lxx", "kjva"])
    }
}

@Suite("saved chapter availability", .enabled(if: bibleDataPresent))
struct SavedScriptureChapterAvailabilityTests {
    private var bible: BibleService { BibleService(resolvePath: { dataFile($0 == "lxx" ? "lxx_brenton" : $0) }) }

    @Test func missingChaptersAndContradictoryFiltersFailClosed() async throws {
        let source = try #require(ScriptureChapterScope(textId: "kjva", bookId: "GEN", chapter: 1))
        let allowed = ScriptureChapterScope.Filters(texts: ["kjva"], books: ["GEN"], testament: "OT", focus: nil)
        #expect(await source.isAvailable(in: allowed, bible: bible))
        let stale = try #require(ScriptureChapterScope(textId: "kjva", bookId: "GEN", chapter: 999))
        #expect(await stale.isAvailable(in: allowed, bible: bible) == false)
        let wrong: [ScriptureChapterScope.Filters] = [
            .init(texts: ["lxx"], books: ["GEN"], testament: "all", focus: nil),
            .init(texts: ["kjva"], books: ["JHN"], testament: "all", focus: nil),
            .init(texts: ["kjva"], books: ["GEN"], testament: "NT", focus: nil),
            .init(texts: ["kjva", "lxx"], books: ["GEN"], testament: "all", focus: "lxx")]
        for filters in wrong { #expect(await source.isAvailable(in: filters, bible: bible) == false) }
    }

    @Test func actualProloguesAndLetterAliasesRemainAvailable() async throws {
        for (text, book, chapter) in [("kjva", "SIR", 0), ("kjva", "LJE", 1), ("lxx", "BAR", 6)] {
            let source = try #require(ScriptureChapterScope(textId: text, bookId: book, chapter: chapter))
            let filters = ScriptureChapterScope.Filters(texts: [text], books: [source.bookId], testament: "all", focus: nil)
            #expect(await source.isAvailable(in: filters, bible: bible))
        }
    }
}

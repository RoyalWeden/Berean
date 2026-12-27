import Testing
import Synchronization
import BereanCore
import BereanSync
import BereanSQLite
@testable import BereanBible
import BereanText

/// Repository `data/` (symlinked in worktrees; downloaded in CI). Tests skip when absent.
let repoDataDir: String = {
    var parts = #filePath.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
    parts.removeLast(5)   // …/Packages/BereanKit/Tests/BereanConformanceTests/<file>
    return parts.joined(separator: "/") + "/data"
}()
func dataFile(_ textId: String) -> String? {
    let p = "\(repoDataDir)/\(textId).db"
    return (try? SQLiteConnection(readOnlyPath: p)) != nil ? p : nil
}
let bibleDataPresent = dataFile("kjva") != nil

extension ChapterVerseRow {
    var json: JSValue {
        var o = JSObject()
        o["book_id"] = .string(JSString(bookId)); o["chapter"] = .number(Double(chapter)); o["verse_num"] = .number(Double(verseNum)); o["text"] = .string(JSString(text))
        if hasTaggedColumn { o["text_tagged"] = textTagged.map { .string(JSString($0)) } ?? .null }
        if hasTitleColumn { o["title"] = title.map { .string(JSString($0)) } ?? .null }
        return .object(o)
    }
}
extension VerseSearchRow {
    var json: JSValue {
        var o = JSObject()
        o["book_id"] = .string(JSString(bookId)); o["chapter"] = .number(Double(chapter)); o["verse_num"] = .number(Double(verseNum)); o["text"] = .string(JSString(text))
        if hasTaggedColumn { o["text_tagged"] = textTagged.map { .string(JSString($0)) } ?? .null }
        return .object(o)
    }
}
func digest(_ rows: [JSValue]) -> JSObject {
    var o = JSObject()
    o["count"] = .number(Double(rows.count))
    o["hash"] = .string(JSString(SyncHash.shortHash(JSON.stringify(.array(rows)).units)))
    return o
}

@Suite("bible golden", .enabled(if: bibleDataPresent, "data/*.db not present")) struct BibleConformanceTests {
    let g: JSObject
    let svc = BibleService(resolvePath: { dataFile($0) })
    init() throws { g = try Golden.load("bible") }

    @Test func booksChaptersAndVerses() async throws {
        var failures: [String] = []
        for (textId, tv) in g["texts"]!.object.entries {
            let t = tv.object
            let books = await svc.getBooks(textId.string)
            let booksJSON = JSValue.array(books.map { b in
                var o = JSObject()
                o["id"] = .string(JSString(b.id)); o["name"] = .string(JSString(b.name)); o["short_name"] = .string(JSString(b.shortName))
                o["testament"] = .string(JSString(b.testament)); o["chapters_count"] = .number(Double(b.chaptersCount))
                return .object(o)
            })
            if booksJSON != t["books"]! { failures.append("\(textId) books differ") }
            for c in t.arr("chapters") {
                let rows = await svc.queryChapter(c["bookId"]!.str, c["chapter"]!.int, textId: textId.string)
                let d = digest(rows.map(\.json))
                if d["count"] != c["count"] || d["hash"] != c["hash"] { failures.append("\(textId) \(c["bookId"]!.str) \(c["chapter"]!.int)") }
            }
            if let first = t.arr("firstChapterFull").first {
                let rows = await svc.queryChapter(first["book_id"]!.str, 1, textId: textId.string)
                if JSValue.array(rows.map(\.json)) != t["firstChapterFull"]! { failures.append("\(textId) first chapter full") }
                let v = await svc.queryVerse(first["book_id"]!.str, 1, 1, textId: textId.string)
                var vo = JSObject()
                if let v {
                    vo["verse_num"] = .number(Double(v.verseNum)); vo["text"] = .string(JSString(v.text))
                    if v.hasTaggedColumn { vo["text_tagged"] = v.textTagged.map { .string(JSString($0)) } ?? .null }
                }
                if (v == nil ? JSValue.null : .object(vo)) != t["verse"]! { failures.append("\(textId) verse") }
                if await svc.queryVerse(first["book_id"]!.str, 1, 9999, textId: textId.string) != nil { failures.append("\(textId) missing verse") }
            }
        }
        #expect(failures.isEmpty, Comment(rawValue: "\(failures.count) mismatches:\n" + failures.prefix(30).joined(separator: "\n")))
    }

    @Test func queryVersesSample() async {
        let got = await svc.queryVerses([("GEN", 1, 1), ("GEN", 1, 3), ("JHN", 3, 16), ("PSA", 119, 176), ("GEN", 1, 9999), ("XYZ", 1, 1), ("GEN", 1, 1)], textId: "kjva")
        var o = JSObject()
        for (k, v) in got {
            var e = JSObject()
            e["text"] = .string(JSString(v.text))
            if let tt = v.textTagged { e["text_tagged"] = .string(JSString(tt)) }
            if let t = v.title { e["title"] = .string(JSString(t)) }
            o[JSString(k)] = .object(e)
        }
        #expect(JSValue.object(o) == g["versesSample"]!)
    }

    /// Exact order required (ADR-0008: `ORDER BY rank, v.id` is stable across SQLite builds).
    @Test func search() async {
        var failures: [String] = []
        for c in g.arr("search") {
            let books = c["bookIds"]?.arrayValue?.map(\.str)
            let rows = await svc.searchText(c["query"]!.str, textId: c["text"]!.str, mode: WordMode(rawValue: c["mode"]!.str)!,
                                            bookIds: books, chapter: c["chapter"]?.numberValue.map { Int($0) })
            let d = digest(rows.map(\.json))
            let first = rows.prefix(3).map { "\($0.bookId).\($0.chapter).\($0.verseNum)" }
            if d["count"] != c["count"] || d["hash"] != c["hash"] || first != c["first"]!.array.map(\.str) {
                failures.append("\(c["text"]!.str) \(c["query"]!.str.debugDescription) \(c["mode"]!.str) \(books ?? []): got \(rows.count) \(first), want \(c["count"]!.int)")
            }
        }
        #expect(failures.isEmpty, Comment(rawValue: "SQLite \(SQLiteConnection.libraryVersion) — \(failures.count) mismatches:\n" + failures.prefix(30).joined(separator: "\n")))
    }

    @Test func passageFilterAppliesBeforeSearchLimit() async {
        let unfiltered = await svc.searchText("the")
        #expect(unfiltered.count == ScriptureSearch.perTextLimit)
        #expect(!unfiltered.contains { $0.bookId == "REV" && $0.chapter == 22 && $0.verseNum == 21 })

        let filtered = await ScriptureSearch.run("the", in: ["kjva"], mode: .all, replacer: false, bible: svc) {
            $0 == "REV" && $1 == 22 && $2 == 21
        }
        #expect(filtered.hits.map(\.verseNum) == [21])
        #expect(filtered.truncatedTexts.isEmpty)
    }

    @Test func queryHelpers() {
        for c in g.arr("fts") {
            #expect(BibleText.safeFtsQuery(c["query"]!.str, phrase: c["mode"]!.str == "phrase") == c["result"]!.str, "\(c["query"]!.str)")
        }
        for c in g.arr("numberWords") {
            #expect(BibleText.numberTokenAlternates(c["token"]!.str) == c["result"]!.array.map(\.str), "\(c["token"]!.str)")
        }
    }
}

/// B-15 evidence: the platform SQLite has FTS5 and the bundled corpora's FTS tables work on it.
@Suite struct SQLiteEnvironmentTests {
    @Test func fts5Available() throws {
        let db = try SQLiteConnection(readOnlyPath: ":memory:")
        let options = try db.query("PRAGMA compile_options").compactMap { $0.values.first?.string }
        print("SQLite \(SQLiteConnection.libraryVersion); FTS5=\(options.contains("ENABLE_FTS5")); \(options.filter { $0.hasPrefix("ENABLE_") }.joined(separator: ","))")
        #expect(options.contains("ENABLE_FTS5"))
    }
}

/// Every book of every shipped text is navigable: it has chapters, each chapter has verses, and single-chapter books
/// and prologue chapters (0) are listed (owner report 2026-11-12: single-chapter books showed no chapter to pick).
@Suite("book and chapter catalog", .enabled(if: bibleDataPresent)) struct BookCatalogTests {
    static let texts = ["kjva", "kjv", "lxx_brenton", "enoch", "jubilees", "apoc_elijah", "recog_clement", "hermas", "hermas_taylor", "asc_isaiah",
                        "ep_barnabas", "t12p", "gad", "t_job", "1clement", "apoc_abraham", "didache_hoole", "t_jacob", "2baruch"]

    @Test func startupBookListsMatchTheReader() async {
        let service = BibleService(resolvePath: { dataFile($0) })
        let reference = BibleService(resolvePath: { dataFile($0) })
        let lists = await service.bookLists(for: Self.texts + ["kjva", "missing"])
        #expect(lists.count == Self.texts.count + 1)
        #expect(lists["missing"]?.isEmpty == true)
        for id in Self.texts {
            let expected = await reference.getBooks(id)
            #expect(lists[id] == expected, "catalog drift in \(id)")
        }
    }

    @Test func catalogOnlyReleasesItsOwnConnections() async {
        let opens = Mutex<[String: Int]>([:])
        let service = BibleService { id in
            opens.withLock { $0[id, default: 0] += 1 }
            return dataFile("kjva")
        }
        _ = await service.getBooks("reader")
        let lists = await service.bookLists(for: ["reader", "catalog", "catalog"])
        #expect(lists["reader"] == lists["catalog"])
        #expect(opens.withLock { $0 } == ["reader": 1, "catalog": 1])
        _ = await service.getBooks("reader")
        _ = await service.getBooks("catalog")
        #expect(opens.withLock { $0 } == ["reader": 1, "catalog": 2])
    }

    @Test(arguments: texts) func everyBookHasNavigableChapters(_ textId: String) async {
        let svc = BibleService(resolvePath: { dataFile($0) })
        guard dataFile(textId) != nil else { return }
        let books = await svc.getBooks(textId)
        #expect(!books.isEmpty, "\(textId) has no books")
        for b in books {
            let chapters = await svc.chapterNumbers(b.id, textId: textId)
            #expect(!chapters.isEmpty, "\(textId) \(b.id) has no chapters")
            #expect(b.chaptersCount >= 1, "\(textId) \(b.id) chapter count \(b.chaptersCount)")
            for c in [chapters.first!, chapters.last!] {
                let rows = await svc.queryChapter(b.id, c, textId: textId)
                #expect(!rows.isEmpty, "\(textId) \(b.id) \(c) empty")
            }
        }
    }

    @Test func singleChapterAndPrologueBooks() async {
        let svc = BibleService(resolvePath: { dataFile($0) })
        for id in ["OBA", "PHM", "2JN", "3JN", "JUD", "PRA", "SUS", "BEL", "PRM"] { let c = await svc.chapterNumbers(id, textId: "kjva"); #expect(c == [1], "\(id)") }
        let sir = await svc.chapterNumbers("SIR", textId: "kjva"), cl = await svc.chapterNumbers("1CL", textId: "1clement"), ob = await svc.chapterNumbers("OBA", textId: "lxx_brenton")
        #expect(sir.first == 0); #expect(cl.first == 0); #expect(ob == [1])
    }
}

@Suite("multi-text scripture search", .enabled(if: bibleDataPresent)) struct ScriptureSearchTests {
    let all = BookCatalogTests.texts.filter { $0 != "kjv" && $0 != "lxx_brenton" } + ["lxx"]
    func svc() -> BibleService { BibleService(resolvePath: { dataFile($0 == "lxx" ? "lxx_brenton" : $0) }) }

    @Test func allTextsFindsExtraBiblicalTexts() async {
        let r = await ScriptureSearch.run("watchers", in: all, mode: .all, bible: svc())
        let texts = Set(r.hits.map(\.textId))
        #expect(texts.contains("enoch"), "\(texts)")
        #expect(texts.count >= 2)
        let one = await ScriptureSearch.run("watchers", in: ["kjva"], mode: .all, bible: svc())
        #expect(one.hits.allSatisfy { $0.textId == "kjva" })
        #expect(r.hits.count > one.hits.count)
    }

    @Test func phraseModeFiltersExactPhrase() async {
        let r = await ScriptureSearch.run("so loved the world", in: ["kjva"], mode: .phrase, bible: svc())
        #expect(!r.hits.isEmpty)
        #expect(r.hits.allSatisfy { ScriptureSearch.stripForPhrase($0.text).contains("so loved the world") })
        #expect(r.hits.contains { $0.bookId == "JHN" && $0.chapter == 3 && $0.verseNum == 16 })
    }

    @Test func noDuplicatesAndReplacerVariants() async {
        // "Yehovah" is the restored rendering of LORD: the variants find KJV "LORD" verses.
        let lex = LexiconService(lexiconPath: { dataFile($0 == "H" ? "strongs_hebrew" : "strongs_greek") }, textPath: { dataFile($0 == "lxx" ? "lxx_brenton" : $0) })
        let r = await ScriptureSearch.run("Yehovah my shepherd", in: ["kjva"], mode: .all, bible: svc(), lexicon: lex)
        #expect(r.hits.contains { $0.bookId == "PSA" && $0.chapter == 23 && $0.verseNum == 1 })
        #expect(Set(r.hits).count == r.hits.count)
    }

    @Test func bookFilterAndShortQuery() async {
        let r = await ScriptureSearch.run("love", in: ["kjva"], mode: .all, bookIds: ["1JN"], bible: svc())
        #expect(!r.hits.isEmpty && r.hits.allSatisfy { $0.bookId == "1JN" })
        let short = await ScriptureSearch.run("a", in: ["kjva"], mode: .all, bible: svc())
        #expect(short.hits.isEmpty)
    }

    @Test func searchLimitProbesForExtraMatchingRows() async {
        let bible = svc()
        let exact = await bible.searchTextBatch("beginning", textId: "kjva", mode: .all,
                                                matching: { $0 == "GEN" && $1 == 1 && $2 == 1 }, rowLimit: 1)
        #expect(exact.rows.count == 1)
        #expect(!exact.reachedLimit)
        let capped = await bible.searchTextBatch("God", textId: "kjva", mode: .all, rowLimit: 1)
        #expect(capped.rows.count == 1)
        #expect(capped.reachedLimit)
        let any = await bible.searchTextBatch("beginning God", textId: "kjva", mode: .any, rowLimit: 1)
        #expect(!any.rows.isEmpty)
        #expect(any.reachedLimit)
    }

    @Test func testamentScopesEachEditionBeforeTheResultLimit() async {
        let bible = svc()
        let unscoped = await ScriptureSearch.run("God", in: ["kjva"], mode: .all, replacer: false, bible: bible)
        #expect(unscoped.truncatedTexts.contains("kjva"))
        let books = await bible.getBooks("kjva").filter { $0.testament == "NT" }.map(\.id)
        let explicit = await ScriptureSearch.run("God", in: ["kjva"], mode: .all, bookIds: books,
                                                 replacer: false, bible: bible)
        let scoped = await ScriptureSearch.run("God", in: ["kjva", "lxx"], mode: .all, testament: "NT",
                                               replacer: false, bible: bible)
        #expect(!scoped.hits.isEmpty)
        #expect(scoped.hits == explicit.hits)
        #expect(scoped.truncatedTexts == explicit.truncatedTexts)
        #expect(scoped.hits.count > unscoped.hits.filter { books.contains($0.bookId) }.count)
        let conflicting = await ScriptureSearch.run("God", in: ["kjva"], mode: .all, bookIds: ["GEN"],
                                                    testament: "NT", replacer: false, bible: bible)
        #expect(conflicting.hits.isEmpty)
    }

    @Test func deterministicOrder() async {
        let a = await ScriptureSearch.run("grace", in: all, mode: .any, bible: svc())
        let b = await ScriptureSearch.run("grace", in: all, mode: .any, bible: svc())
        #expect(a.hits == b.hits)
    }
}

@Suite("strong's number search", .enabled(if: bibleDataPresent)) struct StrongsQueryTests {
    @Test func numbersAndWords() async throws {
        let lex = LexiconService(lexiconPath: { dataFile($0 == "H" ? "strongs_hebrew" : "strongs_greek") }, textPath: { dataFile($0 == "lxx" ? "lxx_brenton" : $0) })
        let g = await ScriptureSearch.strongs("G5485", lexicon: lex)
        #expect((g?.count ?? 0) > 100)
        let both = await ScriptureSearch.strongs("H7225 H430", lexicon: lex)
        let genesis = try #require(both?.first { $0.bookId == "GEN" && $0.chapter == 1 && $0.verseNum == 1 })
        #expect(genesis.matchWordIndices == [2, 3])
        #expect(genesis.matchedStrongs == ["H7225", "H430"])
        let common = try #require(await ScriptureSearch.strongs("H3068", lexicon: lex))
        let full = await lex.allOccurrences("H3068")
        let compact = await lex.occurrences("H3068")
        #expect(common.count > compact.count)
        #expect(common.map { "\($0.textId)|\($0.bookId)|\($0.chapter)|\($0.verseNum)" }
                == full.map { "\($0.textId)|\($0.bookId)|\($0.chapter)|\($0.verseNum)" })
        #expect(await ScriptureSearch.strongs("H3068 H3068", lexicon: lex) == common)
        let none = await ScriptureSearch.strongs("grace", lexicon: lex)
        #expect(none == nil)
    }
}


@Suite("Strong's search snippets") struct StrongsSnippetTests {
    @Test func restoredNameKeepsMatchWhenArticleDisappears() throws {
        let hit = ScriptureHit(textId: "kjva", bookId: "PSA", chapter: 23, verseNum: 1,
                               text: "The Lord is my shepherd.",
                               textTagged: "The{} LORD{H3068} *is{} my{} shepherd.{H7462}",
                               matchWordIndices: [1, 4], matchedStrongs: ["H3068", "H7462"])
        let raw = try #require(hit.strongsSnippet(replacerEnabled: false))
        #expect(raw.text == "The Lord is my shepherd.")
        #expect(raw.indices == [1, 4])
        let rendered = try #require(hit.strongsSnippet(replacerEnabled: true))
        #expect(rendered.text == "Yehovah is my shepherd.")
        #expect(rendered.indices == [0, 3])
    }

    @Test func matchingRenderedAndPlainSnippetsStillRemapIndices() throws {
        let rules = [
            WordReplacerRule(id: "phrase", queries: ["The Lord"], replacement: "Yehovah",
                             wholeWord: true, enabled: true),
            WordReplacerRule(id: "name", queries: [], replacement: "Yehovah",
                             wholeWord: true, enabled: true, strongsNum: "H3068")
        ]
        let hit = ScriptureHit(textId: "kjva", bookId: "PSA", chapter: 23, verseNum: 1,
                               text: "The Lord is my shepherd.",
                               textTagged: "The{} LORD{H3068} *is{} my{} shepherd.{H7462}",
                               matchWordIndices: [1, 4], matchedStrongs: ["H3068", "H7462"])
        #expect(WordReplacer.apply(hit.text, rules: rules) == "Yehovah is my shepherd.")
        let snippet = try #require(hit.strongsSnippet(replacerEnabled: true, rules: rules))
        #expect(snippet.text == "Yehovah is my shepherd.")
        #expect(snippet.indices == [0, 3])
    }
}

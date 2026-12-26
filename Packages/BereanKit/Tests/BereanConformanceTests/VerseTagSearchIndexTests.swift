import BereanBible
import BereanCore
import Testing
import BereanSQLite
import BereanStore
@testable import BereanNotes

struct VerseTagSearchIndexTests {
    @Test func coordinateReadMatchesDetailedMembersAndSurfacesFailure() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let tags = VerseTagsService(db: db)
        try tags.addMembers(newTagNames: ["Chapter"], ranges: [.init(bookId: "BAR", chapter: 6, whole: true)], label: "Chapter")
        let all = try tags.addMembers(newTagNames: ["Verses"], ranges: [
            .init(bookId: "LJE", chapter: 1, spans: [(3, 5)]),
            .init(bookId: "JHN", chapter: 3, spans: [(16, 16)])], label: "Verses")
        let ids = all.map(\.id)
        #expect(ids.count == 2)
        try db.run("INSERT INTO verse_tag_verse VALUES (?, 'orphan', 'GEN', 1, 1)", [.text(ids[0])])
        for selected in [ids, [ids[0]], [ids[1]], [], ["missing"]] {
            let fast = try tags.searchIndex(for: selected)
            let detail = VerseTagSearchIndex(members: try tags.members(selected))
            for every in [true, false] {
                #expect(fast.locations(tagIds: selected, requireAll: every) == detail.locations(tagIds: selected, requireAll: every))
            }
        }
        try db.exec("DROP TABLE verse_tag_verse")
        #expect(throws: SQLiteError.self) { try tags.searchIndex(for: ids) }
        #expect(try tags.searchIndex(for: []).locations(tagIds: [], requireAll: false).isEmpty)
    }

    private func member(_ id: String, tag: String = "a", book: String, chapter: Int, verses: [Int] = [], whole: Bool = false) -> TagMemberDetail {
        TagMemberDetail(memberId: id, tagId: tag, tagName: tag, tagColor: nil, tagColorSlot: nil,
                        kind: whole ? "chapter" : "verse", label: id, ranges: .array([]),
                        verses: verses.map { TaggedVerse(bookId: book, chapter: chapter, verse: $0) },
                        wholeChapters: whole ? [(bookId: book, chapter: chapter)] : [])
    }

    @Test func equivalentSpellingMatchesBothEditionsAndAppearsOnce() {
        let original = [member("old-baruch", book: "BAR", chapter: 6, verses: [5]),
                        member("old-letter", book: "LJE", chapter: 1, verses: [5])]
        let index = VerseTagSearchIndex(members: original)
        for (book, chapter) in [("BAR", 6), ("LJE", 1), ("lJe", 1)] {
            #expect(index.matches(bookId: book, chapter: chapter, verse: 5, tagIds: ["a"], requireAll: false))
        }
        #expect(index.locations(tagIds: ["a"], requireAll: false) == [.init(bookId: "BAR", chapter: 6, verse: 5)])
        #expect(!index.matches(bookId: "BAR", chapter: 5, verse: 5, tagIds: ["a"], requireAll: false))
        #expect(!index.matches(bookId: "LJE", chapter: 2, verse: 5, tagIds: ["a"], requireAll: false))
        #expect(!index.matches(bookId: "LJE", chapter: 1, verse: 6, tagIds: ["a"], requireAll: false))
        #expect(original.map(\.memberId) == ["old-baruch", "old-letter"])
        #expect(original.map(\.verses.first?.bookId) == ["BAR", "LJE"])
    }

    @Test func wholeChapterCoversAliasesAndSuppressesDuplicateVerseRows() {
        let index = VerseTagSearchIndex(members: [member("whole", book: "LJE", chapter: 1, whole: true),
                                                 member("part", book: "BAR", chapter: 6, verses: [1, 73])])
        #expect(index.matches(bookId: "BAR", chapter: 6, verse: nil, tagIds: ["a"], requireAll: true))
        #expect(index.matches(bookId: "BAR", chapter: 6, verse: 73, tagIds: ["a"], requireAll: true))
        #expect(index.locations(tagIds: ["a"], requireAll: false) == [.init(bookId: "BAR", chapter: 6)])
    }

    @Test func allTagsIntersectsWholeChapterWithSpecificVersesWithoutPromotion() {
        let index = VerseTagSearchIndex(members: [member("whole", tag: "a", book: "LJE", chapter: 1, whole: true),
                                                 member("part", tag: "b", book: "BAR", chapter: 6, verses: [5, 8])])
        #expect(index.locations(tagIds: ["a", "b"], requireAll: true) == [.init(bookId: "BAR", chapter: 6, verse: 5), .init(bookId: "BAR", chapter: 6, verse: 8)])
        #expect(index.locations(tagIds: ["a", "b"], requireAll: false) == [.init(bookId: "BAR", chapter: 6)])
        #expect(!index.matches(bookId: "LJE", chapter: 1, verse: nil, tagIds: ["a", "b"], requireAll: true))
        #expect(!index.matches(bookId: "LJE", chapter: 1, verse: 6, tagIds: ["a", "b"], requireAll: true))
        #expect(index.matches(bookId: "LJE", chapter: 1, verse: 5, tagIds: ["a", "b"], requireAll: true))
        #expect(index.locations(tagIds: ["b", "b"], requireAll: true).count == 2)
        #expect(index.locations(tagIds: ["a", "missing"], requireAll: true).isEmpty)
        #expect(index.locations(tagIds: ["a", "missing"], requireAll: false).count == 1)
    }

    @Test func ordinaryBooksAndProloguesKeepTheirIdentityAndStableOrder() {
        let index = VerseTagSearchIndex(members: [member("john", book: "JHN", chapter: 3, verses: [18, 16, 16]),
                                                 member("sirach", book: "SIR", chapter: 0, whole: true),
                                                 member("genesis", book: "GEN", chapter: 1, verses: [1])])
        let rows = index.locations(tagIds: ["a"], requireAll: false)
        #expect(rows.first == .init(bookId: "GEN", chapter: 1, verse: 1))
        #expect(rows.filter { $0.bookId == "JHN" }.map(\.verse) == [16, 18])
        #expect(rows.contains(.init(bookId: "SIR", chapter: 0)))
        #expect(!index.matches(bookId: "JHN", chapter: 3, verse: nil, tagIds: ["a"], requireAll: false))
        #expect(!index.matches(bookId: "SIR", chapter: 1, verse: 1, tagIds: ["a"], requireAll: false))
        #expect(index.locations(tagIds: [], requireAll: true).isEmpty)
        #expect(index.matches(bookId: "GEN", chapter: 999, verse: nil, tagIds: [], requireAll: false))
        #expect(!VerseTagSearchIndex().matches(bookId: "GEN", chapter: 1, verse: 1, tagIds: ["a"], requireAll: false))
    }

    @Test(.enabled(if: bibleDataPresent && dataFile("lxx_brenton") != nil))
    func sameTagFiltersActualKjvaAndLxxSearchBeforeScopeLimits() async throws {
        let bible = BibleService(resolvePath: { dataFile($0 == "lxx" ? "lxx_brenton" : $0) })
        let kjva = await bible.searchText("the", textId: "kjva", bookIds: ["BAR"], chapter: 6)
        let lxx = await bible.searchText("the", textId: "lxx", bookIds: ["LJE"], chapter: 1)
        let number = try #require(Set(kjva.map(\.verseNum)).intersection(lxx.map(\.verseNum)).sorted().first)
        for storedBook in ["BAR", "LJE"] {
            let index = VerseTagSearchIndex(members: [member("tag", book: storedBook, chapter: storedBook == "BAR" ? 6 : 1, verses: [number])])
            let found = await ScriptureSearch.run("the", in: ["kjva", "lxx"], mode: .all, replacer: false, bible: bible) {
                index.matches(bookId: $0, chapter: $1, verse: $2, tagIds: ["a"], requireAll: true)
            }
            #expect(found.hits.count == 2)
            #expect(Set(found.hits.map(\.textId)) == ["kjva", "lxx"])
            #expect(found.hits.allSatisfy { $0.verseNum == number })
            let scope = try #require(ScriptureChapterScope(textId: "lxx", bookId: "BAR", chapter: 6))
            let scoped = await ScriptureSearch.run("the", in: ["kjva", "lxx"], mode: .all, replacer: false, bible: bible, chapterScope: scope) {
                index.matches(bookId: $0, chapter: $1, verse: $2, tagIds: ["a"], requireAll: true)
            }
            #expect(scoped.hits.map(\.bookId) == ["LJE"])
            #expect(scoped.truncatedTexts.isEmpty)
        }
    }
}

extension VerseTagSearchIndexTests {
    @Test func openingMembersPreservesGapsAndChapterBoundaries() throws {
        var sparse = member("start", book: "JHN", chapter: 3, verses: [17, 13, 14, 17, 20, 19])
        sparse.verses += member("next", book: "JHN", chapter: 4, verses: [15]).verses
        sparse.verses += member("other", book: "GEN", chapter: 3, verses: [18]).verses
        #expect(sparse.firstChapterRuns == [13...14, 17...17, 19...20])
        #expect(member("chapter", book: "SIR", chapter: 0, whole: true).firstChapterRuns.isEmpty)
    }

    @Test func mergingMissingOrSameTagsLeavesOriginalMembershipIntact() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let tags = VerseTagsService(db: db)
        let list = try tags.addMembers(newTagNames: ["A", "B"], ranges: [
            .init(bookId: "JHN", chapter: 3, spans: [(1, 1), (3, 5)]),
            .init(bookId: "SIR", chapter: 0, whole: true)], label: "Example")
        let a = try #require(list.first { $0.name == "A" }?.id)
        let b = try #require(list.first { $0.name == "B" }?.id)
        let original = try tags.members([a,b])
        #expect(original.count == 2)
        #expect(original.allSatisfy { $0.firstChapterRuns == [1...1, 3...5] && $0.wholeChapters.first?.chapter == 0 })
        for (source, target) in [(a,a), (a,"missing")] {
            #expect(throws: VerseTagsService.MergeError.self) { _ = try tags.merge(source, into: target) }
            #expect(try tags.members([a,b]) == original)
        }
        try tags.merge("missing", into: b)
        #expect(try tags.members([a,b]) == original)
        try db.exec("CREATE TRIGGER fail_merge BEFORE DELETE ON verse_tags BEGIN SELECT RAISE(ABORT, 'blocked'); END")
        #expect(throws: SQLiteError.self) { _ = try tags.merge(a, into: b) }
        #expect(try tags.members([a,b]) == original)
        try db.exec("DROP TRIGGER fail_merge")
        try tags.merge(a, into: b)
        #expect(try tags.members([a]).isEmpty)
        #expect(try tags.members([b]).count == 2)
    }
}

import Testing
import BereanReference

@Suite("Baruch and Letter of Jeremiah identity") struct PassageAliasTests {
    @Test func bothNamesResolveToTheStoredChapterOfEachEdition() {
        for (book, chapter) in [("BAR", 6), ("LJE", 1)] {
            #expect(PassageAliases.resolve(book, chapter: chapter, textId: "kjva") == .init(bookId: "BAR", chapter: 6))
            #expect(PassageAliases.resolve(book, chapter: chapter, textId: "lxx") == .init(bookId: "LJE", chapter: 1))
            #expect(PassageAliases.map(book, chapter: chapter, from: "kjva", to: "lxx") == .init(bookId: "LJE", chapter: 1))
            #expect(PassageAliases.map(book, chapter: chapter, from: "lxx", to: "kjva") == .init(bookId: "BAR", chapter: 6))
        }
    }
    @Test func storedAnnotationSpellingsRemainReadableWithoutMigration() {
        for (book, chapter) in [("BAR", 6), ("LJE", 1)] {
            for source in ["kjva", "lxx"] {
                for target in ["kjva", "lxx"] {
                    #expect(Set(PassageAliases.annotationChapters(book, chapter: chapter, from: source, to: target)) ==
                            Set([.init(bookId: "BAR", chapter: 6), .init(bookId: "LJE", chapter: 1)]))
                }
            }
            #expect(PassageAliases.canonicalChapters(book, chapter: chapter, textId: "lxx") == [.init(bookId: "BAR", chapter: 6)])
        }
    }
    @Test func otherChaptersAndEditionsKeepTheirOwnMeaning() {
        for chapter in 1...5 {
            #expect(PassageAliases.resolve("BAR", chapter: chapter, textId: "lxx") == .init(bookId: "BAR", chapter: chapter))
        }
        #expect(PassageAliases.resolve("LJE", chapter: 2, textId: "kjva") == .init(bookId: "LJE", chapter: 2))
        #expect(PassageAliases.resolve("BAR", chapter: 6, textId: "hermas") == .init(bookId: "BAR", chapter: 6))
        #expect(PassageAliases.equivalentChapters("PSA", chapter: 9, from: "lxx", to: "kjva") == [.init(bookId: "PSA", chapter: 9), .init(bookId: "PSA", chapter: 10)])
        #expect(PassageAliases.map("JER", chapter: 26, from: "kjva", to: "lxx") == .init(bookId: "JER", chapter: 33))
    }
}

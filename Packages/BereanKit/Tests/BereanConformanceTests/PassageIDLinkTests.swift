import Testing
import BereanReference

struct PassageIDLinkTests {
    @Test func everyDeclaredBookIDRoundTripsWithoutAliasSubstitution() throws {
        for book in Reference.allBooks {
            let link = try #require(DeepLink.nativeDevPassageURL(bookId: book.id, chapter: 1, verse: 3, endVerse: 5, textId: "test"))
            #expect(DeepLink.parse(link.absoluteString) == .verse(bookId: book.id, chapter: 1, verse: 3,
                                                                endVerse: 5, textId: "test"))
        }
    }

    @Test(arguments: ["HER_VIS", "HER_MAN", "HER_SIM"])
    func hermasLinksKeepRawChapterAndEdition(_ book: String) throws {
        for edition in ["hermas", "hermas_taylor"] {
            let route = DeepLinkRoute.verse(bookId: book, chapter: 9, verse: 2, endVerse: 4, textId: edition)
            let url = try #require(DeepLink.nativeDevPassageURL(bookId: book, chapter: 9, verse: 2, endVerse: 4, textId: edition))
            #expect(DeepLink.parse(url.absoluteString) == route)
            #expect(DeepLink.parse("berean://verse/\(book.lowercased())/9/2-4?text=\(edition)") == route)
            #expect(DeepLink.parse("berean-dev://verse/\(book)/9/2-4?text=\(edition)") == route)
        }
    }

    @Test(arguments: ["HER_", "HER_M", "HER_XYZ", "UNLISTED_BOOK", "HER_MAN_EXTRA", "HER_MAN%2F"])
    func unknownStorageTokensDoNotBecomeBooks(_ token: String) {
        #expect(DeepLink.nativeDevPassageURL(bookId: token, chapter: 1, textId: "hermas") == nil)
        #expect(DeepLink.parse("berean-native-dev://verse/\(token)/1?text=hermas") == nil)
    }
}

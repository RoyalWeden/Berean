import Testing
import BereanReference
import BereanBible

@Suite("Compound work quick navigation") struct CompoundReferenceTests {
    @Test func recognitionsBookAndChapterDoNotBecomeBookOneAndVerse() {
        for input in ["rec 7 6", "rec7 6", "rec7:6", "rec 7:6", "REC. 7 6", "recog 7 6", "roc7 6", "rcl7 6",
                      "Recognitions 7 6", "Recognitions of Clement Book 7 Chapter 6", "rec Book VII 6",
                      "  rec\t7\n6  "] {
            let result = Reference.parse(input)
            #expect(result?.bookId == "RCL7", Comment(rawValue: input))
            #expect(result?.chapter == 6, Comment(rawValue: input))
            #expect(result?.verse == nil, Comment(rawValue: input))
        }
        let verse = Reference.parse("rec7 6:2")
        #expect(verse?.bookId == "RCL7")
        #expect(verse?.chapter == 6)
        #expect(verse?.verse == 2)
        #expect(Reference.parse("rec3 12")?.chapter == 2) // displayed 12, stored 2
        #expect(Reference.parse("rec3 2") == nil) // displayed chapters 2–11 do not exist
    }

    @Test func narrowTitlesKeepTheDisplayedVolumeAndEditionSpecificSection() {
        #expect(Reference.workSectionLabel("RCL10", chapter: 44, textId: "recog_clement") == "Book 10 · Ch. 44")
        #expect(Reference.workSectionLabel("RCL3", chapter: 2, textId: "recog_clement") == "Book 3 · Ch. 12")
        #expect(Reference.workSectionLabel("RCL11", chapter: 1, textId: "recog_clement") == nil)
        #expect(Reference.workSectionLabel("PSA", chapter: 119, textId: "kjva") == nil)
        #expect(Reference.workSectionLabel("HER_MAN", chapter: 9, textId: "hermas") == "Mandate 5.1")
        #expect(Reference.workSectionLabel("HER_MAN", chapter: 9, textId: "hermas_taylor") == "Mandate 5.2")
        #expect(Reference.workSectionLabel("HER_VIS", chapter: 25, textId: "hermas") == "Vision 5")
        #expect(Reference.workSectionLabel("HER_VIS", chapter: 25, textId: "unknown") == nil)
    }

    @Test func hermasShortSectionsRetainEditionSpecificChapterMaps() {
        for input in ["her vis2 3:1", "hermas vis 2 3:1", "Shepherd of Hermas Vision 2.3:1"] {
            for edition in [HermasText.robertsDonaldson, .taylor] {
                let result = Reference.parse(input, hermas: edition)
                #expect(result?.bookId == "HER_VIS")
                #expect(result?.chapter == 7)
                #expect(result?.verse == 1)
            }
        }
        for input in ["her man5 2", "her mand 5.2", "hermas command5 2", "hermas commands 5 2"] {
            #expect(Reference.parse(input, hermas: .robertsDonaldson)?.bookId == "HER_MAN")
            #expect(Reference.parse(input, hermas: .robertsDonaldson)?.chapter == 10)
            #expect(Reference.parse(input, hermas: .taylor)?.chapter == 9)
        }
        for input in ["her sim9 2", "hermas parable 9.2", "shep hermas parables9 2"] {
            #expect(Reference.parse(input)?.bookId == "HER_SIM")
            #expect(Reference.parse(input)?.chapter == 30)
        }
    }

    @Test func recognitionsQuickVerseRangesKeepBookChapterAndEdition() {
        for input in ["rec 7 6:2-4", "rec7:6:2–4", "rec Book VII Chapter 6.2 - 4", "Recognitions of Clement Book 7 Chapter 6:2-4"] {
            let result = Reference.parse(input)
            #expect(result?.bookId == "RCL7", Comment(rawValue: input))
            #expect(result?.chapter == 6, Comment(rawValue: input))
            #expect(result?.verse == 2, Comment(rawValue: input))
            #expect(result?.endVerse == 4, Comment(rawValue: input))
        }
        let qualified = Reference.parse("rec7 6:2-4 LXX")
        #expect(qualified?.forcedTranslation == "LXX")
        #expect(qualified?.endVerse == 4)
        #expect(Reference.parse("rec3 12:1-3")?.chapter == 2)
        for input in ["rec7 6:2-201", "rec7 6:0-4", "rec7 6:2-0", "rec11 6:2-4", "rec7 6:2-4 extra"] {
            #expect(Reference.parse(input) == nil, Comment(rawValue: input))
        }
    }

    @Test func invalidCompoundAddressesNeverFallThroughToAnotherBookOrVerse() {
        for input in ["rec 0 6", "rec 11 6", "rec7 0", "rec7 999", "rec7 6:0", "rec7 6:201",
                      "her vis6 1", "her vis2 99", "her man13 1", "her sim11 1",
                      "her vis0 1", "her man5 0", "rec7 6 trailing", "her sim9 2 trailing"] {
            #expect(Reference.parse(input) == nil, Comment(rawValue: input))
        }
        // A bare section name has no work identity; do not invent one.
        for input in ["vision2 3", "mandate5 2", "similitude9 2"] {
            #expect(Reference.parse(input) == nil, Comment(rawValue: input))
        }
    }

    @Test func ordinaryReferencesAndCanonicalWorkAddressesKeepTheirMeaning() {
        #expect(Reference.parse("Gen 7 6")?.bookId == "GEN")
        #expect(Reference.parse("Gen 7 6")?.chapter == 7)
        #expect(Reference.parse("Gen 7 6")?.verse == 6)
        #expect(Reference.parse("RCL7 6:2")?.bookId == "RCL7")
        #expect(Reference.parse("Recognitions 4:35")?.bookId == "RCL4")
        #expect(Reference.parse("Recognitions 4:35")?.chapter == 35)
        #expect(Reference.parse("Hermas 7")?.bookId == "HER_VIS")
        #expect(Reference.parse("Hermas 7")?.chapter == 7)
        #expect(Reference.parse("Jude 1:5")?.verse == 5)
        #expect(Reference.parse("Baruch 6")?.bookId == "BAR")
        #expect(Reference.parse("Letter of Jeremiah 1")?.bookId == "LJE")
        #expect(Reference.parse("Isaiah 66:3 LXX")?.forcedTranslation == "LXX")
    }

    @Test(.enabled(if: dataFile("recog_clement") != nil && dataFile("hermas") != nil && dataFile("hermas_taylor") != nil,
                   "compound work corpora not installed"))
    func shorthandAddressesExistInReadOnlyInstalledCorpora() async throws {
        let bible = BibleService(resolvePath: { dataFile($0) })
        for (query, text, edition) in [("rec7 6", "recog_clement", HermasText.robertsDonaldson),
                                       ("her vis2 3", "hermas", .robertsDonaldson),
                                       ("her man5 2", "hermas", .robertsDonaldson),
                                       ("her man5 2", "hermas_taylor", .taylor),
                                       ("her sim9 2", "hermas_taylor", .taylor)] {
            let ref = try #require(Reference.parse(query, hermas: edition))
            let chapters = await bible.chapterNumbers(ref.bookId, textId: text)
            #expect(chapters.contains(ref.chapter), Comment(rawValue: "\(text): \(query)"))
            let rows = await bible.queryChapter(ref.bookId, ref.chapter, textId: text)
            #expect(!rows.isEmpty)
        }
        // The shorthand identifies the dedicated work, never a similarly numbered Bible book.
        let ref = try #require(Reference.parse("rec 7 6"))
        #expect(await bible.chapterNumbers(ref.bookId, textId: "kjva").isEmpty)
    }
}

// Run from the repository root with scripts/native/compare-editions/check.py.
import Foundation
import BereanBible
import BereanCore
import BereanReference

@main struct CompareEditionChecks {
    static func main() async {
        var fresh = BibleState(bookId: "JHN", chapter: 1).object
        fresh["compareMode"] = .bool(true)
        precondition(!CompareColumn.hasSavedColumns(in: fresh))
        precondition(CompareColumn.resolved(in: fresh).map(\.text) == ["kjva"])
        let saved: JSValue = ["textId": "lxx", "bookId": "JHN", "chapter": 1,
                              "nativePinnedPassage": true, "legacyField": "retained"]
        fresh["compareColumns"] = .array([saved])
        precondition(CompareColumn.hasSavedColumns(in: fresh))
        let resolved = CompareColumn.resolved(in: fresh)
        precondition(resolved.count == 1 && resolved[0].record == saved.objectValue)
        precondition(resolved[0].text == "lxx" && resolved[0].isPinned)
        // An older LXX column can store Baruch 6 and display Letter of
        // Jeremiah 1. Its viewport keeps the raw key, while selection follows
        // the displayed address and exactly one column with the original ID.
        var aliases = fresh
        let columnID = UUID()
        var source = JSValue(dictionaryLiteral: ("textId", "lxx"), ("bookId", "BAR"), ("chapter", 6)).objectValue!
        source[CompareViewports.columnIDField] = .string(JSString(columnID.uuidString))
        aliases["compareColumns"] = .array([.object(source)])
        let displayed = CompareColumn.resolved(in: aliases)[0]
        let selection = displayed.selectionBookmarkColumn!
        precondition(selection.destination.bookID == "LJE" && selection.destination.chapter == 1)
        precondition(displayed.bookmarkColumn?.destination.bookID == "BAR" && displayed.bookmarkColumn?.destination.chapter == 6)
        precondition(CompareColumn.contains(selection, in: aliases))
        var other = source
        other[CompareViewports.columnIDField] = .string(JSString(UUID().uuidString))
        aliases["compareColumns"] = .array([.object(other), .object(source)])
        precondition(CompareColumn.contains(selection, in: aliases))
        aliases["compareColumns"] = .array([.object(other)])
        precondition(!CompareColumn.contains(selection, in: aliases))
        aliases["compareColumns"] = .array([.object(source), .object(source)])
        precondition(!CompareColumn.contains(selection, in: aliases))
        source["chapter"] = .number(2)
        aliases["compareColumns"] = .array([.object(source)])
        precondition(!CompareColumn.contains(selection, in: aliases))
        print("Displayed aliases, stored bookmarks, reordered columns and ambiguous selection owners passed.")
        let bible = BibleService(resolvePath: { text in
            let name = text == "lxx" ? "lxx_brenton" : text
            return URL(fileURLWithPath: "data/\(name).db").path
        })
        let pairs: [(String, Int, String, String?)] = [
            ("JHN", 1, "kjva", nil), ("JHN", 1, "kjv", nil), ("ROM", 5, "kjva", nil),
            ("GEN", 1, "kjva", "lxx"), ("GEN", 1, "lxx", "kjva"), ("GEN", 999, "kjva", nil),
            ("PSA", 116, "kjva", "lxx"), ("PSA", 151, "lxx", nil),
            ("BAR", 6, "kjva", "lxx"), ("LJE", 1, "lxx", "kjva"),
            ("HER_MAN", 1, "hermas", "hermas_taylor"), ("HER_MAN", 9, "hermas", nil),
            ("RCL7", 6, "recog_clement", nil)
        ]
        for (book, chapter, source, expected) in pairs {
            let companion = await CompareEditionPolicy.companion(book: book, chapter: chapter, source: source, bible: bible)
            precondition(companion == expected, "\(source) \(book) \(chapter) got \(companion ?? "none")")
        }
        let missing = BibleService(resolvePath: { _ in nil })
        let absent = await CompareEditionPolicy.companion(book: "GEN", chapter: 1, source: "kjva", bible: missing)
        precondition(absent == nil)
        print("Comparison defaults passed with actual installed chapters, aliases, Hermas section boundaries and missing corpora.")

        // Opening Compare from a warm reader must agree with a fresh lookup,
        // including absent companions and the two names for Baruch 6.
        var defaults = 0
        for edition in ["kjva", "lxx"] {
            var cached: [ChapterEditionAvailability.Books: ChapterEditionAvailability] = [:]
            for book in await bible.getBooks(edition) {
                for chapter in await bible.chapterNumbers(book.id, textId: edition) {
                    let source = ChapterEdition(book: book.id, chapter: chapter, text: edition)
                    guard let books = ChapterEditionAvailability.Books(source) else { preconditionFailure() }
                    if cached[books] == nil {
                        let kjva = await bible.chapterNumbers(books.kjva, textId: "kjva")
                        let lxx = await bible.chapterNumbers(books.lxx, textId: "lxx")
                        cached[books] = ChapterEditionAvailability(books: books, kjva: Set(kjva), lxx: Set(lxx))
                    }
                    let warm = cached[books]?.counterpart(of: source)
                    let fresh = await CompareEditionPolicy.companion(book: book.id, chapter: chapter, source: edition, bible: bible)
                    precondition(warm?.text == fresh, "Companion disagreement at \(source.key)")
                    defaults += 1
                }
            }
        }
        precondition(defaults > 2_000)
        print("Verified \(defaults) warm and cold Compare defaults.")

        let gap = await PreparedReaderChapter.load(.init(book: "EXO", chapter: 25, text: "lxx"), bible: bible)
        precondition(gap.rows.first { $0.verseNum == 7 }?.title?.contains("v.6 not in LXX") == true)
        precondition(gap.alignedRows == gap.rawRows && gap.alignedRows != gap.rows)
        let psalm = await PreparedReaderChapter.load(.init(book: "PSA", chapter: 3, text: "lxx"), bible: bible)
        precondition(psalm.alignedRows == psalm.rows && psalm.rawRows != psalm.rows)
        precondition(psalm.rows.first?.readerVerseNum == 1 && psalm.rows.first?.verseNum == 2)
        let tagged = await PreparedReaderChapter.load(.init(book: "JHN", chapter: 1, text: "kjva"), bible: bible)
        let absentChapter = await PreparedReaderChapter.load(.init(book: "JHN", chapter: 1, text: "lxx"), bible: bible)
        precondition(tagged.hasStrongs && !absentChapter.hasStrongs && absentChapter.rows.isEmpty)
        print("Verified prepared Strong’s, Psalm title and separate LXX gap rendering.")

        func linked(_ book: String, _ chapter: Int, _ verse: Int, _ other: String, _ destination: Int) -> Int? {
            CompareEditionPolicy.linkedVerse(verse, source: .init(bookId: book, chapter: chapter), from: "kjva",
                                             destination: .init(bookId: other, chapter: destination), to: "lxx")
        }
        precondition(linked("GEN", 1, 3, "GEN", 1) == 3)
        precondition(linked("GEN", 1, 3, "EXO", 1) == nil)
        precondition(linked("JOL", 2, 1, "JOL", 3) == nil)
        precondition(linked("JOL", 2, 28, "JOL", 3) == 1)
        precondition(linked("BAR", 6, 2, "LJE", 1) == 2)
        precondition(linked("PSA", 3, 1, "PSA", 3) == 2)
        precondition(linked("JON", 1, 17, "JON", 2) == 1)
        precondition(linked("JON", 1, 17, "JON", 1) == nil)
        precondition(linked("MAL", 4, 4, "MAL", 3) == 24)
        for chapter in [1, 9] {
            let address = PassageAliases.Chapter(bookId: "HER_MAN", chapter: chapter)
            let linked = CompareEditionPolicy.linkedVerse(1, source: address, from: "hermas",
                                                           destination: address, to: "hermas_taylor")
            precondition(linked == (chapter == 1 ? 1 : nil))
        }
        for (book, chapter, from, to, expected) in [
            ("JOL", 2, "kjva", "lxx", [2, 3]), ("MAL", 3, "lxx", "kjva", [3, 4]),
            ("PSA", 9, "lxx", "kjva", [9, 10]), ("JON", 2, "lxx", "kjva", [1, 2])
        ] {
            let chapters = CompareEditionPolicy.alignedChapters(book, chapter: chapter, from: from, to: to)
            precondition(chapters.map(\.chapter) == expected)
        }

        func passage(_ book: String, _ chapter: Int, _ edition: String) async -> [ChapterVerseRow] {
            let rows = await bible.queryReaderChapter(book, chapter, textId: edition)
            return PsalmSuperscription.apply(rows, textId: edition, bookId: book, chapter: chapter)
        }
        let brenton = await passage("PSA", 115, "lxx")
        let kjv = await passage("PSA", 116, "kjva")
        let combined = brenton.first { $0.verseNum == 4 }!
        precondition(combined.readerVerseLabel == "4–5")
        precondition(CompareEditionPolicy.exactVerse(4, in: brenton) == 4)
        precondition(CompareEditionPolicy.exactVerse(5, in: brenton) == nil)
        precondition(CompareEditionPolicy.exactVerse(0, in: brenton) == nil)
        precondition(CompareEditionPolicy.exactVerse(11, in: brenton) == nil)
        let matches = kjv.filter { CompareEditionPolicy.includedInPrevious(combined, edition: "lxx", opposite: $0, from: "kjva") }
        precondition(matches.map(\.verseNum) == [13, 14])
        let psalm3 = await passage("PSA", 3, "lxx")
        precondition(psalm3.first?.verseNum == 2 && psalm3.first?.readerVerseNum == 1)
        precondition(CompareEditionPolicy.exactVerse(1, in: psalm3) == nil)
        precondition(CompareEditionPolicy.exactVerse(2, in: psalm3) == 2)
        // Raw keys and separate display slots must survive both map directions.
        var checked = 0
        for (source, target) in [("kjva", "lxx"), ("lxx", "kjva")] {
            for (book, chapters) in [("PSA", Array(1...151)), ("JOL", [2, 3]), ("JON", [1, 2]), ("MAL", [3, 4])] {
                var placements = Set<String>()
                for chapter in chapters {
                    for row in await passage(book, chapter, source) {
                        guard let mapped = PsalmSuperscription.verseCounterpart(book, chapter: chapter,
                            verse: row.verseNum, from: source, to: target) else { continue }
                        let slot = CompareEditionPolicy.alignedKey(for: row, from: source, to: target, mapped: mapped)
                        let inserted = placements.insert("\(mapped.chapter):\(slot)").inserted
                        precondition(inserted, "Dropped a row in \(source) \(book) \(chapter):\(row.verseNum)")
                        if source == "kjva" && book == "PSA" && chapter == 116 && row.verseNum == 14 {
                            precondition(mapped.verse == 4 && slot == 5)
                        }
                        checked += 1
                    }
                }
            }
        }
        print("Checked \(checked) mapped records in both directions, including Psalm superscriptions, splits, merges and chapter boundaries.")
    }
}

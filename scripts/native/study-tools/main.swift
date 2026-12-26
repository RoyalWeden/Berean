import Foundation
import BereanBible
import BereanNotes
import BereanReference
import BereanSQLite
import BereanStore

@main struct StudyToolsChecks {
    static func checkInstalledPassages() async {
        let bible = BibleService(resolvePath: { text in
            let name = text == "lxx" ? "lxx_brenton" : text
            return URL(fileURLWithPath: "data/\(name).db").path
        })
        let editions = availableTexts + [TextInfo(id: "kjv", name: "KJV", short: "KJV")]
        let known = Set(Reference.allBooks.map(\.id))
        var checked = Set<String>()
        var chapterCount = 0
        var bookCount = 0
        for edition in editions {
            let books = await bible.getBooks(edition.id)
            precondition(!books.isEmpty, "Missing edition \(edition.id)")
            for book in books {
                precondition(known.contains(book.id), "Unknown ID \(book.id)")
                let chapters = await bible.chapterNumbers(book.id, textId: edition.id)
                precondition(!chapters.isEmpty, "No chapters for \(edition.id) \(book.id)")
                for chapter in chapters {
                    guard let url = DeepLink.nativeDevPassageURL(bookId: book.id, chapter: chapter, textId: edition.id) else {
                        preconditionFailure("Missing link for \(edition.id) \(book.id) \(chapter)")
                    }
                    precondition(DeepLink.parse(url.absoluteString) == .verse(bookId: book.id, chapter: chapter,
                                                                              textId: edition.id))
                    chapterCount += 1
                }
                let chapter = chapters[0]
                let rows = await bible.queryChapter(book.id, chapter, textId: edition.id)
                let verses = Set(rows.lazy.map(\.verseNum).filter { $0 > 0 }.prefix(2))
                let offer = StudyToolsPassage(textID: edition.id, book: book.id, chapter: chapter,
                                              verses: verses, edition: edition.short)
                precondition(offer != nil, "No study source for \(book.id) \(edition.id)")
                let draft = StudyMessageDraft.appending(offer!, to: "Thought")
                let readable = StudyMessageDraft.readable(draft)
                precondition(!readable.contains("://") && StudyMessageDraft.editing(readable, previous: draft) == draft)
                checked.insert(book.id)
                bookCount += 1
            }
        }
        print("Checked \(chapterCount) chapters, \(bookCount) book/edition pairs and \(checked.count) IDs across \(editions.count) texts.")
    }

    static func main() async throws {
        await checkInstalledPassages()
        let john = StudyToolsPassage(textID: "kjva", book: "JHN", chapter: 1, verses: [1, 2, 8], edition: "KJVA")!
        let psalm = StudyToolsPassage(textID: "lxx", book: "PSA", chapter: 3, verses: [2], edition: "LXX")!
        let chapter = StudyToolsPassage(textID: "kjva", book: "GEN", chapter: 2, verses: [], edition: "KJVA")!
        let merged = StudyToolsPassage(textID: "lxx", book: "PSA", chapter: 115, verses: [4], edition: "LXX")!
        precondition(john.label == "John 1:1–2, 8 · KJVA")
        precondition(psalm.label.hasSuffix("3:1 · LXX"))
        precondition(merged.label.hasSuffix("115:4–5 · LXX"))
        precondition(chapter.label == "Genesis 2 · KJVA")
        precondition(StudyToolsPassage(textID: "kjva", book: "UNKNOWN", chapter: 1, verses: [], edition: "KJVA") == nil)
        precondition(StudyToolsPassage(textID: "lxx", book: "PSA", chapter: 3, verses: [1, -1], edition: "LXX") == nil)

        var recent = "bad,tags,tags,trail"
        for tool in [StudyTool.messages, .calendar, .notes, .messages] {
            recent = tool.remembered(in: recent)
        }
        precondition(recent == "messages,notes,calendar")
        let ordered = StudyTool.matches("  ", recent: recent)
        precondition(ordered.prefix(3) == [.messages, .notes, .calendar])
        precondition(Set(ordered).count == ordered.count && ordered.count == StudyTool.allCases.count)
        for (query, expected) in [("strong's", StudyTool.lexicon), ("greek number", .lexicon), ("graph", .tags),
                                  ("chat", .messages), ("record", .trail), ("today", .calendar), ("help", .gettingStarted)] {
            precondition(StudyTool.matches(query, recent: recent) == [expected])
        }
        precondition(StudyTool.matches("unrelated", recent: recent).isEmpty)

        var offers = StudyMessageDraft()
        offers.offer(john, in: "a")
        offers.offer(john, in: "a")
        offers.offer(psalm, in: "a")
        offers.offer(chapter, in: "b")
        precondition(offers.pending(in: "a") == [john, psalm])
        precondition(offers.pending(in: "b") == [chapter] && offers.pending(in: "c").isEmpty)
        offers.remove(john, in: "b")
        offers.remove(john, in: "a")
        precondition(offers.pending(in: "b") == [chapter] && offers.pending(in: "a") == [psalm])

        offers.discard(workspace: "b")
        precondition(offers.pending(in: "b").isEmpty && offers.pending(in: "a") == [psalm])
        for (edition, title, book, chapter) in [("kjva", "KJVA", "BAR", 6), ("lxx", "LXX", "LJE", 1),
                                               ("hermas_taylor", "Hermas (Taylor)", "HER_MAN", 1),
                                               ("hermas", "Hermas", "HER_MAN", 1),
                                               ("hermas_taylor", "Hermas (Taylor)", "HER_VIS", 1),
                                               ("hermas", "Hermas", "HER_SIM", 1),
                                               ("recog_clement", "Recog. Clement", "RCL7", 6),
                                               ("1clement", "1 Clement", "1CL", 0)] {
            guard let test = StudyToolsPassage(textID: edition, book: book, chapter: chapter, verses: [1, 4], edition: title) else {
                preconditionFailure("Missing source for \(book) in \(edition)")
            }
            let stored = StudyMessageDraft.appending(test, to: "")
            let readable = StudyMessageDraft.readable(stored)
            precondition(!readable.contains("://") && readable.contains(title))
            precondition(StudyMessageDraft.editing(readable + "Text", previous: stored) == stored + "Text")
            precondition(ChatReferenceLinks.markdown(stored) == stored)
            for (verse, line) in zip([1, 4], test.links.components(separatedBy: "\n")) {
                let destination = String(line.components(separatedBy: "](")[1].dropLast())
                precondition(DeepLink.parse(destination) == .verse(bookId: book, chapter: chapter, verse: verse, textId: edition))
            }
        }

        let original = "Existing thought\nA second line"
        let draft = StudyMessageDraft.appending(psalm, to: StudyMessageDraft.appending(john, to: original))
        let plain = StudyMessageDraft.readable(draft)
        precondition(plain.hasPrefix(original + "\n"))
        precondition(!plain.contains("://") && !plain.contains("]("))
        precondition(StudyMessageDraft.editing(plain, previous: draft) == draft)
        let edited = StudyMessageDraft.editing(plain + "More notes", previous: draft)
        precondition(edited == draft + "More notes")
        let altered = StudyMessageDraft.editing(plain.replacingOccurrences(of: "John 1:8", with: "John 1:9"), previous: draft)
        precondition(!altered.contains("/JHN/1/8") && altered.contains("/JHN/1/1-2"))
        let repeated = StudyMessageDraft.appending(john, to: draft)
        precondition(StudyMessageDraft.editing(StudyMessageDraft.readable(repeated), previous: repeated) == repeated)
        let matchingLine = StudyMessageDraft.appending(psalm, to: psalm.label + "\nThought")
        precondition(StudyMessageDraft.editing(StudyMessageDraft.readable(matchingLine) + "New", previous: matchingLine)
                     == matchingLine + "New")
        let pasted = StudyMessageDraft.appending(merged, to: "  Preserve whitespace  \n")
        precondition(pasted.hasPrefix("  Preserve whitespace  \n["))
        precondition(StudyMessageDraft.editing("", previous: pasted).isEmpty)
        let legacy = "[Original link](https://example.com)\n# Existing heading"
        precondition(StudyMessageDraft.readable(legacy) == legacy)
        precondition(StudyMessageDraft.editing(legacy, previous: draft) == legacy)
        let rendered = ChatReferenceLinks.markdown(draft)
        precondition(rendered == draft)
        for link in [psalm.links, merged.links, chapter.links] {
            let address = link.components(separatedBy: "](")[1].dropLast()
            guard case let .verse(book, ch, raw, _, text, _) = DeepLink.parse(String(address)) else {
                preconditionFailure("Lost the source link")
            }
            let source = link == psalm.links ? psalm : link == merged.links ? merged : chapter
            precondition(book == source.book && ch == source.chapter && raw == source.ranges.first?.lowerBound && text == source.textID)
        }

        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let messages = ChatsService(db: db)
        let empty = try messages.all()
        precondition(empty.isEmpty)
        let service = StudyTrailService(db: db)
        let ids = { UUID().uuidString }
        for passage in [john, psalm, chapter] {
            let new = try passage.startTrail(in: service, name: "  Collected  ", at: 100, makeID: ids)
            let stops = try service.stops(in: new.id)
            let connections = try service.connections(in: new.id)
            precondition(new.complete && stops.count == 1 && stops[0].translation == passage.textID)
            precondition(connections.count == passage.ranges.count)
            for (connection, range) in zip(connections, passage.ranges) {
                guard case let .scripture(book, chapter, start, end) = connection.destination else {
                    preconditionFailure("Expected a linked Scripture range")
                }
                precondition(book == passage.book && chapter == passage.chapter && start == range.lowerBound)
                precondition((end ?? start) == range.upperBound && connection.fromStopId == stops[0].id)
            }
        }
        let trails = try service.trails()
        precondition(trails.count == 3 && trails.allSatisfy { $0.name == "Collected" })
        let stillEmpty = try messages.all()
        precondition(stillEmpty.isEmpty)
        let saved = try messages.upsert(chatId: "saved", title: "Reading", messages: [messages.noteMessage(draft)])
        let restored = try messages.chat(saved.id)
        precondition(restored?.messages.first?.content == draft)
        precondition(restored?.messages.first?.kind == .note)
        precondition(restored?.messages.count == 1)
        try db.exec("CREATE TRIGGER prevent_stop BEFORE INSERT ON trail_nodes BEGIN SELECT RAISE(ABORT, 'forced'); END")
        let failed = try john.startTrail(in: service, name: "Retain on failure", at: 105, makeID: ids)
        let partial = try service.trails().first { $0.id == failed.id }
        precondition(!failed.complete && partial?.stopCount == 0)
        print("Study tools, recents, search, workspace offers, edition-aware draft links and disposable trail creation passed.")
    }
}

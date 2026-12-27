func makeNote(_ title: String, _ text: String, ref: String? = nil, meaning: String? = nil) -> Note {
    Note(id: title, type: meaning == nil ? "general" : "idiom", title: title, content: text, verseRef: ref,
         color: "blue", icon: nil, status: nil, createdAt: 123, updatedAt: 123, tags: [], importedAt: nil,
         folderId: nil, textId: "kjva", idiomTerm: nil, idiomMeaning: meaning, idiomAliases: nil,
         idiomAutoVariants: false, idiomData: nil, deletedAt: nil, pinned: false, aiExcluded: false)
}

@MainActor func check() {
    func snippet(_ saved: Note, _ draft: NoteDraftRecord? = nil) -> String {
        String(IOSTabExcerpt.noteExcerpt(NoteShelfPreview(saved)!, draft: draft).text.characters)
    }
    let plain = makeNote("Study", "# Study\n\nA **new** hope.")
    precondition(snippet(plain) == "A new hope.")
    let details = IOSTabExcerpt.noteExcerpt(NoteShelfPreview(plain)!, draft: nil)
    precondition(details.text.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })
    let draft = NoteDraftRecord(baseline: NoteDraftBaseline(note: plain), title: plain.title,
                                content: "# Study\nDraft **words**", updatedAt: 124)
    precondition(snippet(plain, draft) == "Draft words")
    precondition(IOSTabExcerpt.noteExcerpt(NoteShelfPreview(plain)!, draft: draft).caption == "Draft")
    precondition(snippet(makeNote("Another", "Other"), draft) == "Other")
    precondition(!snippet(makeNote("Empty", " ")).isEmpty)
    precondition(snippet(makeNote("Verse only", "", ref: "GEN.1.1")).contains("Genesis"))
    precondition(snippet(makeNote("Idiom", "", meaning: "Bread of life")) == "Bread of life")
    let table = makeNote("Table", "| A | B |\n| --- | --- |\n| 1 | 2 |")
    precondition(snippet(table).contains("1 · 2") && !snippet(table).contains("---"))
    precondition(snippet(makeNote("Words", "==שלום== **κόσμος**")) == "שלום κόσμος")
    let long = makeNote("Long", String(repeating: "a", count: 100_000))
    precondition(snippet(long).count <= 281)
    print("Tab excerpts passed formatting, title removal, drafts, empty notes, attachments, idioms, tables, Unicode and length limits.")
}
check()

@MainActor
func checkShelfSearch() {
    func scripture(_ title: String, book: String, chapter: Int, selected: Int? = nil,
                   viewport: Int, text: String = "kjva", viewportKey: String? = nil,
                   compare: Bool = false) -> BereanWorkspace.Tab {
        var reader = BibleState(bookId: book, chapter: chapter)
        reader.verse = selected
        reader.translation = text
        reader.compareMode = compare
        let position = ReaderViewport(offset: 360, verse: viewport)!
        let state = ReaderViewports.updating(reader.object, chapter: viewportKey ?? ChapterEdition(reader).key,
                                            position: position)
        return BereanWorkspace.Tab(id: title, spaceId: .scripture, type: TabType.bible.rawValue, title: title, state: state)
    }

    func matches(_ query: String, _ tab: BereanWorkspace.Tab, liveVerse: Int? = nil) -> Bool {
        let terms = query.replacingOccurrences(of: "–", with: "-").split(whereSeparator: \.isWhitespace)
        return tab.matchesShelfSearch(terms, liveVerse: liveVerse)
    }

    let selected = scripture("Psalms 29:3", book: "PSA", chapter: 29, selected: 3, viewport: 2)
    let chapter = scripture("Romans 8", book: "ROM", chapter: 8, viewport: 28)
    func preview(_ tab: BereanWorkspace.Tab, live: Int? = nil) -> Int? {
        IOSTabExcerpt.previewVerse(tab, reader: BibleState(tab.state), liveVerse: live)
    }
    precondition(preview(selected) == 3 && preview(selected, live: 1) == 3)
    precondition(preview(chapter) == 28 && preview(chapter, live: 12) == 12)
    precondition(matches("Psalm 29:2", selected) && matches("Psalm 29:3", selected))
    let genesis = scripture("Exodus 1", book: "GEN", chapter: 1, selected: 5, viewport: 18)
    precondition(matches("Gen 1:1", genesis))
    precondition(matches(" kjva   Genesis 1:18 ", genesis))
    precondition(matches("Genesis 1:5", genesis))
    precondition(matches("Exodus 1", genesis))
    precondition(!matches("Exodus 1:18", genesis))
    precondition(matches("Genesis 1:27", genesis, liveVerse: 27))
    precondition(!matches("Genesis 1:18", genesis, liveVerse: 27))
    precondition(!genesis.navigationSearchText.contains("1:18"))

    let wrongChapter = scripture("Genesis 1", book: "GEN", chapter: 1, selected: 5, viewport: 18,
                                 viewportKey: "kjva|GEN|2")
    let wrongEdition = scripture("Genesis 1", book: "GEN", chapter: 1, selected: 5, viewport: 18,
                                 viewportKey: "lxx|GEN|1")
    let compare = scripture("Genesis 1", book: "GEN", chapter: 1, selected: 5, viewport: 18, compare: true)
    for tab in [wrongChapter, wrongEdition, compare] {
        precondition(!matches("Genesis 1:18", tab))
        precondition(matches("Genesis 1:5", tab))
    }

    let psalm = scripture("Psalm 3", book: "PSA", chapter: 3, selected: 2, viewport: 5, text: "lxx")
    precondition(matches("Brenton Psalm 3:4", psalm))
    precondition(!matches("Psalm 3:5", psalm))

    let merged = scripture("Psalm 115", book: "PSA", chapter: 115, selected: 1, viewport: 4, text: "lxx")
    precondition(matches("Psalm 115:4–5 LXX", merged))
    precondition(matches("Psalm 115:4", merged))
    precondition(matches("Psalm 115:5", merged))

    let recognitions = scripture("Recognitions", book: "RCL3", chapter: 10, selected: 1, viewport: 3, text: "recog_clement")
    precondition(matches("Rec 3 20:3", recognitions))
    precondition(!matches("Rec 3 10:3", recognitions))

    let hermas = scripture("Hermas", book: "HER_MAN", chapter: 9, selected: 1, viewport: 7, text: "hermas_taylor")
    precondition(matches("Taylor Mandate 5.2:7", hermas))
    precondition(!matches("Mandate 5.1:7", hermas))

    let letter = scripture("Letter of Jeremiah", book: "LJE", chapter: 1, selected: 1, viewport: 17, text: "lxx")
    precondition(matches("Letter of Jeremiah 1:17", letter))
    precondition(matches("Baruch 6:17", letter))
    precondition(!matches("Letter of Jeremiah 6:17", letter))

    // Reading hints describe the saved top line. Keep the selected passage in
    // the title and preview. Do not borrow the last single reader in Compare.
    func copyPreview(_ tab: BereanWorkspace.Tab, live: Int? = nil) -> Int? {
        IOSTabExcerpt.previewVerse(tab, reader: BibleState(tab.state), liveVerse: live, distinguishCopy: true)
    }
    precondition(copyPreview(selected) == 2 && preview(selected) == 3)
    precondition(copyPreview(selected, live: 2) == 2 && copyPreview(selected, live: 1) == 3)
    precondition(copyPreview(merged) == 4 && copyPreview(psalm) == 5)
    precondition(copyPreview(wrongChapter) == 5 && copyPreview(compare) == 5)
    precondition(selected.shelfReadingPlace()?.address == "Psalms 29:2")
    precondition(selected.shelfReadingPlace()?.shortLabel == "at v. 2")
    precondition(chapter.shelfReadingPlace()?.shortLabel == "v. 28")
    precondition(chapter.shelfReadingPlace()?.detail == "Last read at Romans 8:28")
    precondition(merged.shelfReadingPlace()?.number == "4–5")
    precondition(psalm.shelfReadingPlace()?.number == "4")
    precondition(recognitions.shelfReadingPlace()?.address.contains("20:3") == true)
    precondition(hermas.shelfReadingPlace()?.address.contains("5.2:7") == true)
    let same = scripture("Romans 8", book: "ROM", chapter: 8, selected: 28, viewport: 28)
    let unnamed = scripture("One bible", book: "ROM", chapter: 8, viewport: 28)
    let pair = scripture("Compare", book: "ROM", chapter: 8, viewport: 28, compare: true)
    precondition(!matches("Romans 8:28", pair))
    var opening = chapter
    opening.state = ReaderViewports.updating(chapter.state, chapter: "kjva|ROM|8",
        position: ReaderViewport(offset: 0, verse: 1)!)
    var range = scripture("Romans 8", book: "ROM", chapter: 8, selected: 26, viewport: 28)
    range.state["endVerse"] = .number(29)
    precondition(copyPreview(range) == 26 && copyPreview(same) == 28)
    for hidden in [wrongChapter, wrongEdition, compare, pair, opening, same, range, unnamed] {
        precondition(hidden.shelfReadingPlace() == nil, "unexpected reading hint: \(hidden.title)")
    }

    let note = BereanWorkspace.Tab(id: "draft", spaceId: .notes, type: TabType.note.rawValue, title: "Study draft")
    precondition(matches("draft Notes", note))
    precondition(matches(" ", note))
    precondition(!matches("Study 1:27", note, liveVerse: 27))
    print("Tab search passed partial references, copy excerpts and reading hints, viewport isolation, aliases, reader numbering, and existing title and selection matches.")
}
checkShelfSearch()

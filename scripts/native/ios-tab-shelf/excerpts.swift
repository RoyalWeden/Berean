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

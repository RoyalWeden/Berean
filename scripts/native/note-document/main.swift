func fixture(body: String, meaning: String?) -> Note {
    Note(id: "owned-renderer-fixture", type: "idiom", title: "Mercy", content: body,
         verseRef: nil, color: "blue", icon: nil, status: nil, createdAt: 1, updatedAt: 1,
         tags: [], importedAt: nil, folderId: nil, textId: "kjva", idiomTerm: "mercy",
         idiomMeaning: meaning, idiomAliases: nil, idiomAutoVariants: false, idiomData: nil,
         deletedAt: nil, pinned: false, aiExcluded: false)
}
func previewWords(_ note: Note, query: String) -> String {
    String(noteSearchPreview(note, query: query).characters)
}
let note = fixture(body: "# Context\n\nA **body** with ==emphasis==.",
                   meaning: "**Kindness** with *care* and ==patience==.")
let document = NotePresentationDocument(note: note)
let shared = noteReadableShareText(note: note)
precondition(shared == "Mercy\n\nKindness with care and patience.\n\nContext\n\nA body with emphasis.", shared)
let html = NotePrintMarkup.document(title: note.title, body: document.body, scriptureBlocks: [], preface: document.preface)
precondition(html.contains("<strong>Kindness</strong>") && html.contains("<em>care</em>") && html.contains("patience</mark>"))
precondition(html.contains("<h1>Context</h1>") && html.contains("<strong>body</strong>"))
precondition(!html.contains("**Kindness**") && !html.contains("==patience=="))
let attributed = try NSAttributedString(data: Data(html.utf8), options: [.documentType: NSAttributedString.DocumentType.html], documentAttributes: nil)
precondition(attributed.string.contains("Kindness with care and patience.") && attributed.string.contains("Context"))

let scripture = "John 3:16 For God so loved the world, that he gave his only begotten Son."
let candidates = NoteScriptureBlock.candidates(in: scripture)
precondition(!candidates.isEmpty)
let offsetDocument = NotePresentationDocument(note: fixture(body: scripture, meaning: "בראשית — **Kindness**"))
let references = NotePrintMarkup.document(title: "Reference", body: offsetDocument.body,
    scriptureBlocks: candidates, preface: offsetDocument.preface)
precondition(references.components(separatedBy: "<p class=\"reference-block\">").count == 2)
precondition(references.contains("John 3:16") && references.contains("בראשית"))

let separated = NotePresentationDocument(note: fixture(body: "# Context\n\nIndependent body", meaning: "```\nLiteral meaning"))
let fenced = NotePrintMarkup.document(title: "Separated", body: separated.body, scriptureBlocks: [], preface: separated.preface)
precondition(fenced.contains("<pre>Literal meaning</pre>") && fenced.contains("<h1>Context</h1>"))
let escaped = NotePrintMarkup.document(title: "<script>bad</script>", body: "<img src=\"https://invalid.example/x\">", scriptureBlocks: [], preface: "<script>bad</script>")
precondition(!escaped.contains("<script>") && !escaped.contains("<img src=\"https://"))
var ordinary = note
ordinary.type = "general"
precondition(noteReadableShareText(note: ordinary) == "Mercy\n\nContext\n\nA body with emphasis.")
precondition(noteReadableShareText(note: note, body: "Unsaved **draft**").contains("Unsaved draft"))
precondition(previewWords(note, query: "patience").contains("Kindness with care and patience."))
precondition(previewWords(note, query: "body").contains("A body with emphasis."))
var aliases = note
aliases.idiomAliases = ["A **liberal** spirit"]
precondition(previewWords(aliases, query: "liberal").contains("A liberal spirit"))
precondition(!previewWords(aliases, query: "liberal").contains("**"))
precondition(previewWords(ordinary, query: "Context").contains("Context"))
var multilingual = ordinary
multilingual.content = String(repeating: "Opening context. ", count: 40) + "\n\n**שָׁלוֹם** and *λόγος* explain this passage."
let hebrewExcerpt = previewWords(multilingual, query: "שָׁלוֹם")
let greekExcerpt = previewWords(multilingual, query: "λόγος")
precondition(hebrewExcerpt.contains("שָׁלוֹם") && hebrewExcerpt.hasPrefix("…"))
precondition(greekExcerpt.contains("λόγος") && greekExcerpt.hasPrefix("…"))
precondition(!hebrewExcerpt.contains("**") && !greekExcerpt.contains("*"))
var deepNote = ordinary
deepNote.content = String(repeating: "An earlier passage. ", count: 4_200) + "\n\nRead **Λόγος** and *light* by [grace][g].\n\n[g]: berean://verse/JHN.1.1"
let deepExcerpt = noteSearchPreview(deepNote, query: "λόγος")
let deepPlain = String(deepExcerpt.characters)
precondition(deepPlain.contains("Read Λόγος and light by grace."), deepPlain)
precondition(!deepPlain.contains("berean://") && !deepPlain.contains("[g]") && deepPlain.count < 160)
precondition(deepExcerpt.runs.allSatisfy { $0.link == nil })
precondition(deepExcerpt.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true && $0.backgroundColor != nil })
precondition(deepExcerpt.runs.contains { $0.inlinePresentationIntent?.contains(.emphasized) == true })
precondition(deepNote.content.contains("**Λόγος**"))
let aliasExcerpt = noteSearchPreview(aliases, query: "liberal")
precondition(aliasExcerpt.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })
func browseSnippet(_ note: Note, _ query: String) -> NoteSearchSnippet {
    let preview = QuickNotePreview(note, terms: NotePreviewWindow.terms(query), browse: true)
    return NoteSearchSnippet(preview, title: note.title, query: query)
}
let beyond = browseSnippet(deepNote, "λόγος")
precondition(beyond.row == deepExcerpt)
guard let focused = beyond.context else { fatalError("Long note preview omits its only match") }
precondition(String(focused.characters) == "Read Λόγος and light by grace.")
precondition(focused.runs.allSatisfy { $0.link == nil })
precondition(focused.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true && $0.backgroundColor != nil })
precondition(browseSnippet(note, "kindness").context == nil)
precondition(browseSnippet(note, "body").context != nil)
let headword = browseSnippet(note, "Mercy")
precondition(headword.context == nil && String(headword.row.characters).contains("Kindness"))
precondition(browseSnippet(aliases, "liberal").context != nil)
var paragraph = ordinary
paragraph.content = String(repeating: "earlier ", count: 80) + "*Café* " + String(repeating: "after ", count: 100)
let cafe = browseSnippet(paragraph, "cafe")
guard let nearby = cafe.context else { fatalError("Lower match in a short document needs context") }
precondition(nearby.characters.count > cafe.row.characters.count && nearby.characters.count <= 350)
precondition(nearby.runs.contains { $0.inlinePresentationIntent?.contains(.emphasized) == true && $0.backgroundColor != nil })
let hiddenLink = fixture(body: "[Read here](https://example.test/needle)", meaning: nil)
precondition(browseSnippet(hiddenLink, "needle").context == nil)
print("Palette preview shows rich deep matches before the beginning, without duplicating early text PASS")
print("Notes search renders short rich matches in long documents and alternate idiom forms PASS")
print("Actual-source Notes share/print, query-relevant rich idiom excerpts, independent fences, reference offsets and HTML safety PASS")

let referenceSource = "A [**kind** word][grace].\n\n[grace]: berean://lexicon/G26"
var imported = ordinary
imported.content = referenceSource
precondition(noteReadableShareText(note: imported) == "Mercy\n\nA kind word.")
let importedHTML = NotePrintMarkup.document(title: "Imported", body: referenceSource, scriptureBlocks: [])
precondition(importedHTML.contains("<strong>kind</strong>") && !importedHTML.contains("[grace]"), importedHTML)
let richImported = notePreviewExcerpt(referenceSource, singleLine: true)
precondition(String(richImported.characters) == "A kind word.")
let referenceTable = "| Term | Meaning |\n|---|---|\n| [Mercy][grace] | **Kindness** |\n\n[grace]: berean://lexicon/G26"
let tableExcerpt = noteExcerptText(referenceTable)
precondition(tableExcerpt.contains("Mercy · Kindness") && !tableExcerpt.contains("[grace]"))
precondition(NotePresentationDocument(note: imported).body == referenceSource)
print("Imported reference links: actual rich excerpt, Share, table excerpt and Print formatting PASS")

let nestedLinkHTML = NotePrintMarkup.document(title: "Nested", body: "**Around [*kind* word](https://example.test) too** and [code `value`](https://example.test).", scriptureBlocks: [])
precondition(nestedLinkHTML.contains("<strong>") && nestedLinkHTML.contains("<em>") && nestedLinkHTML.contains("<code>value</code>"), nestedLinkHTML)
print("Actual rich link labels retain inner bold/italic/code and outer emphasis PASS")

let mixedSource = "😀 Before [**kind** word][grace].\r\n\r\n" + scripture + "\r\n\r\nAfter [*care*][grace].\r\n\r\n[grace]: berean://lexicon/G26\r\n"
let mixedBlocks = NoteScriptureBlock.candidates(in: mixedSource)
precondition(mixedBlocks.count == 1)
let mixedHTML = NotePrintMarkup.document(title: "Mixed", body: mixedSource, scriptureBlocks: mixedBlocks)
precondition(mixedHTML.contains("<strong>kind</strong>") && mixedHTML.contains("<em>care</em>") && !mixedHTML.contains("[grace]"), mixedHTML)
precondition(mixedHTML.components(separatedBy: "<p class=\"reference-block\">").count == 2)
precondition(mixedBlocks.allSatisfy { $0.isCurrent(in: mixedSource) })
print("Actual Print keeps document-wide link context around unchanged Scripture block ranges PASS")

let headingTitle = notePreviewTitle(" ## The **Λόγος** and *light* ## ")
precondition(String(headingTitle.characters) == "The Λόγος and light")
let titleHit = noteMatchedText(headingTitle, query: "λογο")!
precondition(titleHit.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true && $0.backgroundColor != nil })
let titleLinks = notePreviewTitle("[John](berean://verse/John.1.1), [[Creation]], ==the Word== and `word`")
precondition(String(titleLinks.characters) == "John, Creation, the Word and word")
precondition(titleLinks.runs.allSatisfy { $0.link == nil })
precondition(titleLinks.runs.contains { $0.backgroundColor != nil })
precondition(titleLinks.runs.contains { $0.inlinePresentationIntent?.contains(.code) == true })
for title in ["1 John", "3. Promises", "#study", "   ", "שָׁלוֹם"] {
    precondition(String(notePreviewTitle(title).characters) == (title == "   " ? "Untitled" : title))
}
let savedHeading = "## All things through **the Word**"
let titleAtRest = noteTitleDisplay(savedHeading, editing: false)!
precondition(String(titleAtRest.characters) == "All things through the Word")
precondition(titleAtRest.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })
precondition(noteTitleDisplay(savedHeading, editing: true) == nil)
precondition(noteNavigationTitle(savedHeading) == "All things through the Word")
precondition(noteNavigationTitle("[*Light*](berean://verse/John.1.1)") == "Light")
precondition(noteNavigationTitle("") == "Untitled")
for literal in ["", "1 John", "שָׁלוֹם", "#study", "Two & three", "A_B"] {
    precondition(noteTitleDisplay(literal, editing: false) == nil)
}
print("Rich, noninteractive heading and note titles preserve meaningful text and matched emphasis PASS")

let richMatch = notePreviewExcerpt(String(repeating: "old ", count: 80) + "**Λόγος** and *light* קוֹל", singleLine: true)
let matched = noteMatchedText(richMatch, query: "λογο light", excerpt: true)!
precondition(String(matched.characters).hasPrefix("…"))
precondition(!String(matched.characters).contains("*"))
precondition(matched.runs.filter { $0.backgroundColor != nil }.count == 2)
precondition(matched.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true && $0.backgroundColor != nil })
precondition(matched.runs.contains { $0.inlinePresentationIntent?.contains(.emphasized) == true && $0.backgroundColor != nil })
precondition(noteMatchedText(richMatch, query: "Λόγος light", mode: .phrase) == nil)
precondition(noteMatchedText(richMatch, query: "Λόγος and", mode: .phrase) != nil)
precondition(noteMatchedText(richMatch, query: "missing") == nil)
precondition(noteMatchedText(AttributedString("See 🍇"), query: "🍇") != nil)
print("Notes search emphasis, phrase boundaries and rich excerpt checks passed")

// Verify the real Transferable can be consumed as text by a system item
// provider. No pasteboard, external share service or user library is used.
func checkListTransfers() async throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    let path = dir.appendingPathComponent("sharing.sqlite").path
    let db = try SQLiteConnection(readWritePath: path, create: true)
    try Migrator.migrate(db)
    let service = NotesService(db: db, now: { 39 })
    let earlier = String(repeating: "Reading through the chapter. ", count: 240)
    let first = try service.create(.init(id: "long", type: "idiom", title: "Study",
                                          content: earlier + "\n\nA **final** line.",
                                          idiomMeaning: "A *separate* meaning.")).note
    let day = try service.create(.init(id: "day", type: "daily", title: "Daily — 2026-12-22",
                                       content: "A **daily** reflection.")).note
    let reader = StudyNoteReader(databasePath: path)
    let rows = try await reader.noteList().notes
    let longKey = rows.first { $0.id == first.id }!.key
    let dailyKey = rows.first { $0.id == day.id }!.key

    func receive(_ keys: [NoteListKey], bulk: Bool) async throws -> String {
        let provider = NSItemProvider()
        provider.register(SharedListNotes(reader: reader, keys: keys, useDailyTitles: bulk))
        precondition(provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier))
        return try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadTransferable(type: String.self) { continuation.resume(with: $0) }
        }
    }

    let single = try await receive([longKey], bulk: false)
    precondition(single == noteReadableShareText(note: first))
    precondition(single.contains("A separate meaning.") && single.hasSuffix("A final line."))
    let ordered = try await receive([dailyKey, longKey], bulk: true)
    let dailyTitle = NotesService.dailyDisplayTitle("2026-12-22")
    precondition(ordered == noteReadableShareText(note: day, title: dailyTitle) + "\n\n" + single)
    print("System text transfer delivered a full idiom, the last line and ordered daily notes PASS")
}
try await checkListTransfers()

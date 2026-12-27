import SwiftUI
import BereanBible
import BereanCore
import BereanNotes
import BereanReference
import BereanText
import BereanWorkspace

/// A small semantic preview for a visible tab. Keep only a few lines, never
/// the note document, a rendered reader or a screenshot of the workspace.
@MainActor
struct IOSTabExcerpt {
    var caption = ""
    var text = AttributedString()

    init(_ string: String, caption: String = "") {
        self.caption = caption
        text = AttributedString(String(string.prefix(360)))
    }

    /// Ordinarily quote the title's selection. For several copies of the
    /// same selection, distinguish them by the text at each reading position.
    /// The caption states exactly which verse supplied the excerpt.
    static func previewVerse(_ tab: BereanWorkspace.Tab, reader: BibleState, liveVerse: Int?,
                             distinguishCopy: Bool = false) -> Int? {
        guard let selected = reader.verse else {
            return tab.shelfViewportVerse(in: ChapterEdition(reader), liveVerse: liveVerse)
        }
        guard distinguishCopy, let place = tab.shelfReadingPlace(),
              liveVerse == nil || liveVerse == place.verse else { return selected }
        return place.verse
    }

    struct Request: Equatable {
        let tab: BereanWorkspace.Tab
        let notesRevision: Int
        let draftRevision: UUID?
        let verse: Int?
        let replacer: Bool
        let rules: [WordReplacerRule]
    }

    private static func activeDraft(_ tab: BereanWorkspace.Tab, app: AppModel) -> NoteDraftRecord? {
        guard tab.tabType == .note, let id = tab.state["noteId"]?.stringValue?.string,
              app.activeTab?.id == tab.id else { return nil }
        // Never display an abandoned recovery checkpoint or a different editor's draft.
        let drafts = app.activeNoteDraftIDs.compactMap { app.noteDraftRecords[$0] }.filter { $0.noteID == id }
        return drafts.count == 1 ? drafts.first : nil
    }

    static func request(for tab: BereanWorkspace.Tab, app: AppModel, distinguishCopy: Bool = false) -> Request {
        let scripture = tab.tabType == .bible
        let reader = scripture ? BibleState(tab.state) : nil
        let verse = reader.flatMap { state in
            let edition = ChapterEdition(state)
            let liveVerse = app.scriptureReadingPositions[tab.id]?[edition.key]?.verse
            return previewVerse(tab, reader: state, liveVerse: liveVerse, distinguishCopy: distinguishCopy)
        }
        return Request(tab: tab, notesRevision: tab.tabType == .note ? app.notesRevision : 0,
                       draftRevision: activeDraft(tab, app: app)?.revision, verse: verse,
                       replacer: scripture && app.wordReplacerEnabled,
                       rules: scripture && app.wordReplacerEnabled ? app.wordReplacerRules : [])
    }

    static func load(_ request: Request, app: AppModel) async -> Self {
        let tab = request.tab
        switch tab.tabType {
        case .bible:
            let state = BibleState(tab.state)
            if state.compareMode {
                let comparisons = CompareColumn.resolved(in: tab.state).map(\.label)
                if comparisons.count > 1 { return Self(comparisons.joined(separator: "  /  "), caption: "Compare") }
            }
            let edition = ChapterEdition(state)
            guard let row = await readingRow(edition, verse: request.verse, app: app),
                  !Task.isCancelled else { return Self("Passage unavailable") }
            let hidden = Set((tab.state["hiddenAnnotations"]?.arrayValue ?? []).compactMap { $0.stringValue?.string })
            let visible = row.hidingTextAnnotations(hidden, textId: state.translation)
            let verse = VerseDisplay.text(visible.text, tagged: visible.textTagged, textId: state.translation,
                replacerEnabled: request.replacer, rules: request.rules,
                hideSuppliedWords: hidden.contains(AnnotationFilters.kjvaSuppliedWords))
            let chapter = Reference.readerChapterLabel(edition.book, edition.chapter, textId: edition.text)
            // Imported labels can be generic or describe an earlier location.
            // Keep the stored label and include the actual chapter in that case.
            let place: String?
            if state.verse == row.verseNum {
                // navigationLabel already renders the selected reference, even
                // for singular/plural Psalm titles and folded verse numbers.
                place = nil
            } else if state.verse != nil, request.verse == row.verseNum {
                place = "At verse " + row.readerVerseLabel
            } else if state.verse != nil {
                // A stale selection fell back to the first available row.
                place = chapter + ":" + row.readerVerseLabel
            } else if tab.navigationLabel.contains(chapter) {
                place = "Verse " + row.readerVerseLabel
            } else {
                place = chapter + ":" + row.readerVerseLabel
            }
            let caption = [state.translation == "lxx" ? "LXX" : nil, place]
                .compactMap { $0 }.joined(separator: " · ")
            return Self(verse, caption: caption)
        case .note:
            return note(tab, app: app)
        case .lexicon:
            if let id = tab.state["strongsNum"]?.stringValue?.string, !id.isEmpty {
                guard let entry = await app.lexicon.entry(id) else { return Self("Entry unavailable") }
                return Self(entry.gloss.isEmpty ? entry.definition : entry.gloss, caption: entry.lemma)
            }
            let query = tab.state["searchQuery"]?.stringValue?.string ?? ""
            return Self(query.isEmpty ? "Strong’s numbers, words and meanings" : query)
        case .search:
            return search(tab)
        case .youtube:
            return Self(tab.state["url"]?.stringValue?.string ?? "Watch alongside a passage")
        case .calendar: return Self("Daily notes, arranged by date")
        case .history: return Self("Return to a passage, note or search")
        case .tags: return Self("Tagged passages and notes")
        case .settings: return Self(tab.state["section"]?.stringValue?.string ?? "Reading and app preferences")
        default: return Self(tab.navigationDetail)
        }
    }

    private static func readingRow(_ edition: ChapterEdition, verse: Int?, app: AppModel) async -> ChapterVerseRow? {
        let number = verse ?? 1
        func match(_ rows: [ChapterVerseRow]) -> ChapterVerseRow? {
            rows.first { $0.verseNum == number } ?? rows.first { $0.verseNum > 0 } ?? rows.first
        }
        if let ready = app.readerChapterCache[edition] { return match(ready.rows) }
        // A long tab list must not evict the reader's warm chapters. Usually one
        // verse suffices. Psalms need a complete chapter to fold numbered titles.
        if edition.book != "PSA",
           let row = await app.bible.queryReaderVerse(edition.book, edition.chapter, number, textId: edition.text) {
            return ChapterVerseRow(bookId: edition.book, chapter: edition.chapter, verseNum: row.verseNum,
                                   text: row.text, textTagged: row.textTagged, title: nil)
        }
        guard !Task.isCancelled else { return nil }
        let rows = await app.bible.queryReaderChapter(edition.book, edition.chapter, textId: edition.text)
        return match(PsalmSuperscription.apply(rows, textId: edition.text, bookId: edition.book, chapter: edition.chapter))
    }

    private static func note(_ tab: BereanWorkspace.Tab, app: AppModel) -> Self {
        guard let id = tab.state["noteId"]?.stringValue?.string else {
            switch tab.state["listFolderId"]?.stringValue?.string {
            case "all": return Self("All notes")
            case "trash": return Self("Recently deleted notes")
            case "sys:daily": return Self("Daily notes, arranged by date")
            case "sys:verse": return Self("Notes connected to Scripture")
            case nil: return Self("Folders, recent notes and saved passages")
            default: return Self("Notes in this folder")
            }
        }
        guard let saved = try? app.notes?.tabShelfPreview(id) else { return Self("Note unavailable") }
        return noteExcerpt(saved, draft: activeDraft(tab, app: app))
    }

    static func noteExcerpt(_ saved: NoteShelfPreview, draft: NoteDraftRecord?) -> Self {
        let draft = draft?.noteID == saved.id ? draft : nil
        let title = draft?.title ?? saved.title
        let source: String
        if let draft {
            if saved.isIdiom, let fields = draft.idiomFields {
                let meaning = fields.meaning ?? ""
                source = meaning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? draft.content : meaning
            } else {
                source = saved.usesIdiomMeaning ? saved.source : draft.content
            }
        } else {
            source = saved.source
        }
        var result = Self("", caption: draft == nil ? "" : "Draft")
        result.text = notePreviewExcerpt(String(source.prefix(960)), limit: 280, singleLine: true, skippingFirstLineMatching: title)
        if result.text.characters.isEmpty {
            if let ref = saved.verseRef, !ref.isEmpty {
                result.text = AttributedString(NoteAttachmentLabel.display(ref, textId: saved.textId))
            } else if !saved.tags.isEmpty {
                result.text = AttributedString(saved.tags.prefix(3).map { "#" + $0 }.joined(separator: " "))
            } else {
                let when = Date(timeIntervalSince1970: Double(draft?.updatedAt ?? saved.updatedAt) / 1000)
                result.text = AttributedString("Edited " + when.formatted(date: .abbreviated, time: .shortened))
            }
        }
        return result
    }

    private static func search(_ tab: BereanWorkspace.Tab) -> Self {
        let state = tab.state
        let query = state["query"]?.stringValue?.string ?? ""
        let title = query.isEmpty || tab.navigationLabel.contains(query) ? "" : query
        if case .chapter(let chapter) = ScriptureChapterScope.Saved(state[ScriptureChapterScope.stateKey]) {
            let label = Reference.readerChapterLabel(chapter.bookId, chapter.chapter, textId: chapter.textId)
            return Self(label + " · " + textInfo(chapter.textId).short, caption: title)
        }
        let texts = state["scopeTexts"]?.arrayValue?.compactMap { $0.stringValue?.string }
        let books = state["bookIds"]?.arrayValue?.compactMap { $0.stringValue?.string } ?? []
        let editions = texts.map { $0.count == 1 ? textInfo($0[0]).short : "\($0.count) texts" } ?? "All texts"
        let scope: String?
        if books.count == 1 { scope = Reference.bookName(books[0]) }
        else if !books.isEmpty { scope = "\(books.count) books" }
        else {
            switch state["testament"]?.stringValue?.string {
            case "OT": scope = "Old Testament"
            case "NT": scope = "New Testament"
            case "Apocrypha": scope = "Apocrypha"
            default: scope = nil
            }
        }
        return Self([scope, editions].compactMap { $0 }.joined(separator: " · "), caption: title)
    }
}

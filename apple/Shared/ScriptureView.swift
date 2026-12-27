import SwiftUI
#if os(iOS)
import UIKit
#endif
import TipKit
import CoreTransferable
import UniformTypeIdentifiers
import BereanCore
import BereanBible
import BereanText
import BereanReference
import BereanWorkspace
import BereanNotes

#if os(iOS)
/// A Back entry can own an editor above Scripture. Keep only its route, never
/// a draft. The existing workspace/tab/note bookmark restores the actual caret.
struct VerseNoteVisit: Equatable {
    let edition: ChapterEdition
    let verse: Int
    let noteID: String
    let direct: Bool
}
#endif

struct ScriptureHistoryRestore {
    let tabID: String
    let edition: ChapterEdition
    let position: ScriptureReadingPosition
    let revision = UUID()
    #if os(iOS)
    var verseNote: VerseNoteVisit?
    #endif
}

struct ScriptureReadingPosition: Equatable {
    let offset: CGFloat
    let verse: Int?
    var atEnd = false
    var selectedVerses: Set<Int> = []
    var returnEdition: ChapterEdition?
    var viewportWidth: CGFloat?
    var verseOffsetFromTop: CGFloat?
    var isSemanticEditionArrival = false

    var persisted: ReaderViewport? {
        ReaderViewport(offset: Double(offset), verse: verse, atEnd: atEnd, selectedVerses: selectedVerses,
                       width: viewportWidth.map { Double($0) }, verseOffset: verseOffsetFromTop.map { Double($0) })
    }

    init(_ position: ReaderViewport) {
        offset = CGFloat(position.offset); verse = position.verse; atEnd = position.atEnd
        selectedVerses = position.selectedVerses; viewportWidth = position.width.map { CGFloat($0) }
        verseOffsetFromTop = position.verseOffset.map { CGFloat($0) }
    }

    init(offset: CGFloat, verse: Int?, atEnd: Bool = false, selectedVerses: Set<Int> = [],
         returnEdition: ChapterEdition? = nil, viewportWidth: CGFloat? = nil, verseOffsetFromTop: CGFloat? = nil) {
        self.offset = offset; self.verse = verse; self.atEnd = atEnd; self.selectedVerses = selectedVerses
        self.returnEdition = returnEdition; self.viewportWidth = viewportWidth; self.verseOffsetFromTop = verseOffsetFromTop
    }
}

struct ScriptureEditionSelectionLease {
    let session: String
    let source: ChapterEdition
    let target: ChapterEdition
    let original: ReaderEditionSelection
    let projected: ReaderEditionSelection
}

struct ScriptureEditionSelectionNotice: Equatable {
    let id = UUID()
    let session: String
    let source: ChapterEdition
    let target: ChapterEdition
    let matched: Int
    let total: Int
}

struct ScriptureEditionTransition {
    let source: ChapterEdition
    let target: ChapterEdition
    let position: ScriptureReadingPosition?
    let mappedAnchor: Int?
    var needsViewportRestore = true
}

struct ScriptureEditionArrival {
    let edition: ChapterEdition
    let offset: CGFloat

    func returnEdition(at currentOffset: CGFloat) -> ChapterEdition? {
        abs(currentOffset - offset) <= 1 ? edition : nil
    }
}

@MainActor final class ScripturePositionReader {
    #if os(iOS)
    var mountedVisit: NavigationGestureVisit?
    #endif
    var capture: (Int?) -> ScriptureReadingPosition? = { _ in nil }
    var find: (String, Int) -> (current: Int, total: Int) = { _, _ in (0, 0) }
}

struct ChapterEdition: Hashable {
    let book: String
    let chapter: Int
    let text: String

    init(_ state: BibleState) {
        book = state.bookId
        chapter = state.chapter
        text = state.translation
    }

    init(book: String, chapter: Int, text: String) {
        self.book = book
        self.chapter = chapter
        self.text = text
    }

    var key: String { "\(text)|\(book)|\(chapter)" }

    var address: PassageAliases.Chapter {
        PassageAliases.resolve(book, chapter: chapter, textId: text)
    }

    var counterpart: Self? {
        let other: String
        if ChapterMap.isLxx(text) { other = "kjva" }
        else if ChapterMap.isKjv(text) { other = "lxx" }
        else { return nil }
        let mapped = PassageAliases.map(book, chapter: chapter, from: text, to: other)
        return Self(book: mapped.bookId, chapter: mapped.chapter, text: other)
    }
}

struct ChapterEditionAvailability {
    struct Books: Hashable {
        let kjva: String
        let lxx: String

        init?(_ source: ChapterEdition) {
            guard let target = source.counterpart else { return nil }
            if ChapterMap.isLxx(source.text) {
                kjva = target.book
                lxx = source.address.bookId
            } else {
                kjva = source.address.bookId
                lxx = target.book
            }
        }
    }

    let books: Books
    let kjva: Set<Int>
    let lxx: Set<Int>

    func counterpart(of source: ChapterEdition) -> ChapterEdition? {
        guard Books(source) == books, let target = source.counterpart else { return nil }
        let chapters = ChapterMap.isLxx(target.text) ? lxx : kjva
        return chapters.contains(target.chapter) ? target : nil
    }
}

private struct AdjacentChapters {
    let source: ChapterEdition
    let previous: ChapterEdition?
    let next: ChapterEdition?

    func destination(_ direction: Int) -> ChapterEdition? { direction < 0 ? previous : next }
}

/// Preserve raw rows for previews while sharing the exact reader preparation.
/// Most text/string storage remains shared through Swift copy-on-write values.
struct PreparedReaderChapter: Sendable {
    let rawRows: [ChapterVerseRow]
    /// The aligned grid supplies its own gap cells. Keep the rows from
    /// before LXX gap notices were added. These arrays share storage with
    /// either the raw or standalone rows until a transformation is needed.
    let alignedRows: [ChapterVerseRow]
    let rows: [ChapterVerseRow]
    let hasStrongs: Bool

    static func load(_ edition: ChapterEdition, bible: BibleService) async -> Self {
        let raw = await bible.queryReaderChapter(edition.book, edition.chapter, textId: edition.text)
        let aligned = PsalmSuperscription.apply(raw, textId: edition.text, bookId: edition.book, chapter: edition.chapter)
        var rows = aligned
        if !aligned.isEmpty, edition.text == "lxx", MissingLxxVerses.eligible(bookId: edition.book, chapter: edition.chapter) {
            let kjv = await bible.queryReaderChapter(edition.book, edition.chapter, textId: "kjva")
            rows = MissingLxxVerses.annotate(aligned, comparingTo: kjv)
        }
        let hasStrongs = rows.contains { row in
            guard let tagged = row.textTagged, !tagged.isEmpty else { return false }
            return VerseDisplay.renderTokens(row.text, tagged: tagged, textId: edition.text,
                replacerEnabled: false, rules: []).contains { token in
                    switch token.strongs {
                    case .none: return false
                    case .one(let number): return !number.isEmpty
                    case .many(let numbers): return numbers.contains { !$0.isEmpty }
                    }
                }
        }
        return Self(rawRows: raw, alignedRows: aligned, rows: rows, hasStrongs: hasStrongs)
    }
}

struct ReaderAnnotationWarning: View {
    let unavailable: [String]
    let retry: () -> Void

    var body: some View {
        if !unavailable.isEmpty {
            HStack {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                Text("Couldn’t refresh " + unavailable.formatted(.list(type: .and)))
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button("Retry", action: retry)
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Retry loading annotations")
            }
            .padding(.horizontal, 12).padding(.vertical, 4)
        }
    }
}

/// Warm navigation reuses the complete reader input. On a cold visit
/// Scripture can render while the note index prepares fixed-gutter markers.
struct ScriptureChapterPresentation {
    let unavailable: Set<String>
    let rows: [ChapterVerseRow]
    let notesRevision: Int?
    let tagsRevision: Int
    let highlightsRevision: Int
    let attachments: [Int: [String]]
    let chapterCitations: Set<String>
    let verseCitations: [Int: [ReaderNoteMarkers.Destination]]
    let indirectMentions: [Int: [ReaderNoteMarkers.Mention]]
    let verseTags: [Int: [TagLite]]
    let chapterTags: [TagLite]
    let highlights: [Int: [Highlight]]
}

extension AppModel {
    /// Prepared Scripture is immutable for the lifetime of an installed text database.
    /// Share in-flight work; cancelling a view must not cancel another reader's load.
    func readerChapter(_ edition: ChapterEdition) async -> PreparedReaderChapter {
        if let cached = readerChapterCache[edition] {
            touchReaderChapter(edition)
            return cached
        }
        let pending: Task<PreparedReaderChapter, Never>
        if let existing = readerChapterLoads[edition] { pending = existing }
        else {
            let bible = bible
            // Coalesce the reader, Compare and Presenter on the same
            // immutable input. Preparing text does not require a UI turn.
            pending = Task.detached(priority: Task.currentPriority) {
                await PreparedReaderChapter.load(edition, bible: bible)
            }
            readerChapterLoads[edition] = pending
        }
        let chapter = await pending.value
        // Every waiter publishes before returning, even if it resumes before the
        // creator. A reader must never observe completed work without its cache.
        if readerChapterCache[edition] == nil {
            readerChapterLoads.removeValue(forKey: edition)
            readerChapterCache[edition] = chapter
            touchReaderChapter(edition)
            #if os(iOS)
            trimReaderChapters(to: 6)
            #else
            trimReaderChapters(to: 10)
            #endif
            readerChapterRevision += 1
        }
        return chapter
    }

    func trimReaderChapters(to limit: Int) {
        guard readerChapterOrder.count > limit else { return }
        var protected = Set(visibleReaderEditions.values.joined())
        if let tab = activeTab, tab.tabType == .bible { protected.insert(ChapterEdition(BibleState(tab.state))) }
        while readerChapterOrder.count > limit,
              let index = readerChapterOrder.firstIndex(where: { !protected.contains($0) }) {
            let removed = readerChapterOrder.remove(at: index)
            readerChapterCache.removeValue(forKey: removed)
            readerPresentations.removeValue(forKey: removed)
        }
    }

    func readerHasStrongs(in editions: [ChapterEdition]) -> Bool {
        _ = readerChapterRevision
        return editions.contains { readerChapterCache[$0]?.hasStrongs == true }
    }

    private func touchReaderChapter(_ edition: ChapterEdition) {
        guard readerChapterOrder.last != edition else { return }
        readerChapterOrder.removeAll { $0 == edition }
        readerChapterOrder.append(edition)
    }

    /// Only publish results for a still-resident chapter at the requested
    /// revision. A cancelled visit must not recreate an evicted cache entry.
    func prepareReaderNotes(_ edition: ChapterEdition, revision: Int, retry: Bool = false) async {
        guard !Task.isCancelled, notesRevision == revision else { return }
        if let cached = readerPresentations[edition], cached.notesRevision == revision,
           !retry || cached.unavailable.isDisjoint(with: ["Notes", "References", "Citations"]) { return }
        let chapter = await readerChapter(edition)
        guard !Task.isCancelled, notesRevision == revision else { return }
        let result = try? await studyNoteReader?.markers(book: edition.book, chapter: edition.chapter, text: edition.text,
                                                         verses: Set(chapter.rows.map(\.verseNum)))
        guard !Task.isCancelled, notesRevision == revision, readerChapterCache[edition] != nil else { return }
        let previous = readerPresentations[edition]
        guard let updated = readerPresentation(edition, markers: result ?? .unavailable) else { return }
        // Empty→empty and unrelated note edits need no new TextKit layout.
        if updated.attachments != previous?.attachments ?? [:] ||
            updated.chapterCitations != previous?.chapterCitations ?? [] ||
            updated.verseCitations != previous?.verseCitations ?? [:] ||
            updated.indirectMentions != previous?.indirectMentions ?? [:] ||
            updated.unavailable != previous?.unavailable ?? [] {
            readerChapterRevision += 1
        }
    }

    func readerPresentation(_ edition: ChapterEdition, retry: Bool = false,
                            markers: ReaderNoteMarkers? = nil) -> ScriptureChapterPresentation? {
        _ = readerChapterRevision // Observe completed asynchronous preparation.
        guard let chapter = readerChapterCache[edition] else { return nil }
        let rows = chapter.rows
        touchReaderChapter(edition)
        let cached = readerPresentations[edition]
        if markers == nil, !retry, let cached, cached.tagsRevision == tagsRevision,
           cached.highlightsRevision == highlightsRevision { return cached }

        // Annotation writes are independent. A highlight or tag change must not
        // synchronously rerun the chapter's Notes/citation queries on the main
        // actor, particularly while the native reader is updating its selection.
        var unavailable = cached?.unavailable ?? []
        func read<T>(_ category: String, previous: T, _ fetch: () throws -> T?) -> T {
            guard let result = try? fetch() else {
                unavailable.insert(category)
                return previous
            }
            unavailable.remove(category)
            return result
        }
        var attachments = cached?.attachments ?? [:]
        var chapterCitations = cached?.chapterCitations ?? []
        var verseCitations = cached?.verseCitations ?? [:]
        var indirectMentions = cached?.indirectMentions ?? [:]
        if let markers {
            attachments = read("Notes", previous: attachments) { markers.attachments }
            chapterCitations = read("Citations", previous: chapterCitations) { markers.chapterCitations }
            (verseCitations, indirectMentions) = read("References", previous: (verseCitations, indirectMentions)) {
                markers.references.map { ($0.links, $0.mentions) }
            }
        }
        let chapterVerseTags: [Int: [TagLite]]
        let chapterTags: [TagLite]
        if !retry, let cached, cached.tagsRevision == tagsRevision {
            chapterVerseTags = cached.verseTags
            chapterTags = cached.chapterTags
        } else {
            let previous = (verseTags: cached?.verseTags ?? [:], chapterTags: cached?.chapterTags ?? [])
            let tags = read("Tags", previous: previous) {
                try verseTags?.forReaderChapter(edition.book, edition.chapter)
            }
            chapterVerseTags = tags.verseTags
            chapterTags = tags.chapterTags
        }
        let chapterHighlights: [Int: [Highlight]]
        if !retry, let cached, cached.highlightsRevision == highlightsRevision {
            chapterHighlights = cached.highlights
        } else {
            chapterHighlights = read("Highlights", previous: cached?.highlights ?? [:]) {
                try highlights?.readerChapter(edition.book, edition.chapter, textId: edition.text)
            }
        }
        let presentation = ScriptureChapterPresentation(unavailable: unavailable, rows: rows,
            notesRevision: markers == nil ? cached?.notesRevision : notesRevision,
            tagsRevision: tagsRevision, highlightsRevision: highlightsRevision,
            attachments: attachments, chapterCitations: chapterCitations, verseCitations: verseCitations, indirectMentions: indirectMentions,
            verseTags: chapterVerseTags, chapterTags: chapterTags, highlights: chapterHighlights)
        readerPresentations[edition] = presentation
        return presentation
    }

    fileprivate func adjacentChapters(to source: ChapterEdition) async -> AdjacentChapters {
        let address = source.address
        let chapters = await bible.chapterNumbers(address.bookId, textId: source.text)
        let index = chapters.firstIndex(of: address.chapter)
        let previous = index.flatMap { $0 > 0 ? chapters[$0 - 1] : nil }
        let next = index.flatMap { chapters.indices.contains($0 + 1) ? chapters[$0 + 1] : nil }
        let siblings = previous == nil || next == nil ? await books(for: source.text) : []
        let bookIndex = siblings.firstIndex { $0.id == address.bookId }

        func destination(_ chapter: Int?, delta: Int) async -> ChapterEdition? {
            if let chapter { return ChapterEdition(book: address.bookId, chapter: chapter, text: source.text) }
            guard !Task.isCancelled, let bookIndex, siblings.indices.contains(bookIndex + delta) else { return nil }
            let book = siblings[bookIndex + delta].id
            let chapters = await bible.chapterNumbers(book, textId: source.text)
            guard let number = delta < 0 ? chapters.last : chapters.first else { return nil }
            return ChapterEdition(book: book, chapter: number, text: source.text)
        }

        return await AdjacentChapters(source: source, previous: destination(previous, delta: -1),
                                      next: destination(next, delta: 1))
    }

    func installedCounterpart(of source: ChapterEdition) async -> ChapterEdition? {
        guard let target = source.counterpart else { return nil }
        return await bible.hasChapter(target.book, target.chapter, textId: target.text) ? target : nil
    }

    func switchChapterEdition(in tabId: String, from source: ChapterEdition, to fallback: ChapterEdition,
                              position: ScriptureReadingPosition? = nil, selected: ReaderEditionSelection? = nil) {
        guard let tab = activeTab, tab.id == tabId, tab.tabType == .bible else { return }
        let reader = BibleState(tab.state)
        guard !reader.compareMode, ChapterEdition(reader) == source, source.counterpart == fallback else { return }
        let session = currentSessionId
        let generation = navigationGestureGeneration
        let request = UUID()
        scriptureEditionRequests[tabId] = request
        let origin = selected ?? ReaderEditionSelection(verses: [], active: nil)
        let roundTrip = scriptureEditionSelections[tabId].flatMap { lease -> ScriptureEditionSelectionLease? in
            guard lease.session == session, lease.target == source, lease.projected == origin else { return nil }
            // The picker uses KJVA, while saved tabs and links can still open KJV.
            let previousText = lease.source.text
            let sameEdition = previousText == fallback.text
                || (ChapterMap.isKjv(previousText) && ChapterMap.isKjv(fallback.text))
            return sameEdition ? lease : nil
        }
        let exactAnchor = position?.verse.flatMap {
            PsalmSuperscription.verseCounterpart(source.book, chapter: source.chapter, verse: $0,
                                                 from: source.text, to: fallback.text)
        }
        let viewportReturn = position?.returnEdition.flatMap { previous in
            previous.address.bookId == fallback.book && previous.text == fallback.text ? previous : nil
        }
        let selectionTarget = origin.active.map { verse in
            let mapped = PsalmSuperscription.verseCounterpart(source.book, chapter: source.chapter, verse: verse,
                                                              from: source.text, to: fallback.text)
            return ChapterEdition(book: fallback.book, chapter: mapped?.chapter ?? fallback.chapter, text: fallback.text)
        }
        let target = roundTrip?.source ?? selectionTarget ?? viewportReturn ?? exactAnchor.map {
            ChapterEdition(book: fallback.book, chapter: $0.chapter, text: fallback.text)
        } ?? fallback

        Task {
            defer {
                if scriptureEditionRequests[tabId] == request { scriptureEditionRequests.removeValue(forKey: tabId) }
            }
            let prepared = await readerChapter(target)
            guard !prepared.rows.isEmpty, scriptureEditionRequests[tabId] == request,
                  currentSessionId == session, navigationGestureGeneration == generation,
                  let tab = activeTab, tab.id == tabId, tab.tabType == .bible else { return }
            var reader = BibleState(tab.state)
            guard !reader.compareMode, ChapterEdition(reader) == source else { return }
            let installed = Set(prepared.rows.map(\.verseNum))
            let projected: ReaderEditionSelection
            let matched: Int
            if let roundTrip {
                projected = ReaderEditionSelection(verses: roundTrip.original.verses.intersection(installed),
                                                   active: roundTrip.original.active)
                matched = origin.verses.count
            } else {
                (projected, matched) = origin.projection(book: source.address.bookId, chapter: source.address.chapter,
                    from: source.text, destinationChapter: target.address.chapter, to: target.text, installed: installed)
            }
            if let position { saveScripturePosition(tabId: tabId, edition: source, position: position) }
            // The outgoing viewport is captured above. A deferred callback
            // from either earlier visit must not replace the new arrival.
            advanceScriptureEditionPositionEpochs(in: tabId, from: source, to: target)
            let mappedAnchor = position?.verse.flatMap { verse in
                ReaderEditionSelection.counterparts(book: source.address.bookId, chapter: source.address.chapter,
                    verse: verse, from: source.text, destinationChapter: target.address.chapter, to: target.text)
                    .intersection(installed).min()
            }
            let groups = consecutiveVerseRuns(projected.verses)
            reader.translation = target.text
            reader.bookId = target.book
            reader.chapter = target.chapter
            reader.verse = projected.active
            // A contiguous selection with a non-leading active verse needs the
            // same exact-set record as a disjoint selection to preserve focus.
            reader.endVerse = groups.count == 1 && groups[0].lowerBound == projected.active
                && groups[0].count > 1 ? groups[0].upperBound : nil
            let savedGroups = projected.verses.count > 1 && reader.endVerse == nil ? groups : []
            let passage = ResolvedPassage(textId: target.text, bookId: target.book, chapter: target.chapter,
                                          verse: reader.verse, endVerse: reader.endVerse, verseGroups: savedGroups)
            update(tabId) {
                $0.state = reader.merged(into: $0.state)
                $0.state.remove("endChapter")
                if savedGroups.isEmpty { $0.state.remove("nativeSelectedVerses") }
                else { $0.state["nativeSelectedVerses"] = passage.savedSelection }
                $0.title = Reference.readerChapterLabel(target.book, target.chapter, textId: target.text)
            }
            scriptureEditionSources[tabId] = ScriptureEditionTransition(source: source, target: target,
                position: position, mappedAnchor: mappedAnchor)
            if roundTrip == nil, !origin.verses.isEmpty {
                scriptureEditionSelections[tabId] = ScriptureEditionSelectionLease(session: session, source: source,
                    target: target, original: origin, projected: projected)
                if matched < origin.verses.count {
                    scriptureEditionSelectionNotices[tabId] = ScriptureEditionSelectionNotice(session: session,
                        source: source, target: target, matched: matched, total: origin.verses.count)
                }
            }
            recordRecent(textId: target.text, bookId: target.book, chapter: target.chapter, verse: reader.verse,
                         endVerse: reader.endVerse, verseGroups: savedGroups)
            #if os(iOS)
            readerNavigationFeedback()
            #endif
        }
    }

    func savedScripturePosition(tabId: String, edition: ChapterEdition) -> ScriptureReadingPosition? {
        if let position = scriptureReadingPositions[tabId]?[edition.key] { return position }
        guard let tab = findTab(tabId), let saved = ReaderViewports.position(in: tab.state, chapter: edition.key) else { return nil }
        let position = ScriptureReadingPosition(saved)
        scriptureReadingPositions[tabId, default: [:]][edition.key] = position
        return position
    }

    func saveScripturePosition(tabId: String, edition: ChapterEdition, position: ScriptureReadingPosition,
                               expectedEpoch: UInt64? = nil) {
        guard let tab = findTab(tabId), tab.tabType == .bible,
              expectedEpoch.map({ $0 == scripturePositionEpoch(for: tabId, edition: edition) }) ?? true else { return }
        if let restore = scriptureHistoryRestore, restore.tabID == tabId, restore.edition == edition { return }
        scriptureReadingPositions[tabId, default: [:]][edition.key] = position
        guard let persisted = position.persisted else { return }
        guard ReaderViewports.position(in: tab.state, chapter: edition.key) != persisted else { return }
        update(tabId, recordHistory: false) {
            $0.state = ReaderViewports.updating($0.state, chapter: edition.key, position: persisted)
        }
        if let keys = findTab(tabId)?.state[ReaderViewports.field]?.objectValue?.entries.map({ $0.0.string }) {
            let retained = Set(keys)
            scriptureReadingPositions[tabId] = scriptureReadingPositions[tabId]?.filter { retained.contains($0.key) }
        }
    }

    func restoreScripturePosition(tabId: String, edition: ChapterEdition) -> ScriptureReadingPosition? {
        if let transition = scriptureEditionSources[tabId], transition.target == edition {
            guard transition.needsViewportRestore else { return savedScripturePosition(tabId: tabId, edition: edition) }
            // SwiftUI may apply the projected selection after the native
            // reader restores the viewport. Keep the scoped arrival marker.
            scriptureEditionSources[tabId]?.needsViewportRestore = false
            let isLetter = PassageAliases.isLetterOfJeremiah(edition.book, chapter: edition.chapter)
            guard let saved = transition.position ?? savedScripturePosition(tabId: tabId, edition: transition.source) else {
                guard isLetter, let tab = findTab(tabId), let verse = BibleState(tab.state).verse else { return nil }
                return ScriptureReadingPosition(offset: 0, verse: verse, returnEdition: transition.source)
            }
            if saved.returnEdition == edition, var original = savedScripturePosition(tabId: tabId, edition: edition) {
                original.returnEdition = transition.source
                return original
            }
            let verse = transition.mappedAnchor
            var arrival = ScriptureReadingPosition(offset: 0, verse: verse, returnEdition: transition.source,
                                                   verseOffsetFromTop: saved.verseOffsetFromTop)
            arrival.isSemanticEditionArrival = true
            return arrival
        }
        scriptureEditionSources.removeValue(forKey: tabId)
        return savedScripturePosition(tabId: tabId, edition: edition)
    }

}

struct ChapterTagTarget: Identifiable {
    let bookId: String
    let chapter: Int
    let textId: String

    init(_ state: BibleState) {
        bookId = state.bookId
        chapter = state.chapter
        textId = state.translation
    }

    var id: String { "\(textId)/\(bookId)/\(chapter)" }
    var label: String { Reference.readerChapterLabel(bookId, chapter, textId: textId) }
    var ranges: [TagRange] { [TagRange(bookId: bookId, chapter: Double(chapter), whole: true)] }
}

struct SharedVerseSelection: Transferable {
    let label: String
    let rows: [ChapterVerseRow]
    let clipboard: VerseClipboard

    var reference: String { clipboard.reference(label) }

    var fileName: String {
        reference.replacingOccurrences(of: ":", with: " ") + ".txt"
    }

    var formattedText: String { clipboard.passage(label, rows: rows) }

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: { (selection: Self) in selection.formattedText })
            .suggestedFileName { $0.fileName }
    }
}

/// Search and occurrence rows carry raw text. In Psalms, resolve the complete displayed
/// row before copying so a hit on the title can include its attached body and vice versa.
struct SharedScriptureVerse: Transferable {
    let passage: ResolvedPassage
    let row: ChapterVerseRow
    let bible: BibleService
    let clipboard: VerseClipboard

    init(passage: ResolvedPassage, text: String, tagged: String?, bible: BibleService, clipboard: VerseClipboard) {
        self.passage = passage
        self.row = ChapterVerseRow(bookId: passage.bookId, chapter: passage.chapter, verseNum: passage.verse ?? 1,
                                   text: text, textTagged: tagged, title: nil)
        self.bible = bible
        self.clipboard = clipboard
    }

    var reference: String { clipboard.reference(passage.label) }

    func formattedText() async -> String {
        if row.bookId == "PSA" {
            let raw = await bible.queryReaderChapter(row.bookId, row.chapter, textId: clipboard.textId)
            let prepared = clipboard.readerRows(raw, bookId: row.bookId, chapter: row.chapter,
                                                from: row.verseNum, through: row.verseNum)
            if !prepared.isEmpty { return clipboard.passage(passage.label, rows: prepared) }
        }
        return clipboard.passage(passage.label, rows: [row])
    }

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: { (verse: Self) async throws -> String in await verse.formattedText() })
    }
}

extension AppModel {
    func verseClipboard(textId: String, hiddenAnnotations: Set<String> = []) -> VerseClipboard {
        VerseClipboard(textId: textId, replacerEnabled: wordReplacerEnabled, rules: wordReplacerRules,
                       hiddenAnnotations: hiddenAnnotations)
    }
}

/// One chapter and edition per native verse selection. Keep the display numbering even when storage IDs differ.
func clipboardSelectionLabel(_ rows: [ChapterVerseRow], textId: String) -> String {
    guard let first = rows.first else { return "" }
    return ResolvedPassage(textId: textId, bookId: first.bookId, chapter: first.chapter, verse: first.verseNum,
                           verseGroups: consecutiveVerseRuns(Set(rows.map(\.verseNum)))).label
}

extension ChapterVerseRow {
    func hidingTextAnnotations(_ hidden: Set<String>, textId: String) -> Self {
        guard textId != "kjva",
              AnnotationFilters.keys[textId]?.contains(where: { hidden.contains($0.id) }) == true else { return self }
        var row = self
        row.text = AnnotationFilters.strip(text, textId: textId, hidden: hidden)
        row.textTagged = textTagged.map { AnnotationFilters.stripTagged($0, textId: textId, hidden: hidden) }
        return row
    }
}

private struct SharedScriptureChapter: Transferable {
    let label: String
    let bookId: String
    let chapter: Int
    let bible: BibleService
    let clipboard: VerseClipboard

    var reference: String { clipboard.reference(label) }

    func formattedText() async throws -> String {
        let textId = clipboard.textId
        let rows = await bible.queryReaderChapter(bookId, chapter, textId: textId)
        guard !rows.isEmpty else { throw CocoaError(.fileReadNoSuchFile) }
        let prepared = PsalmSuperscription.apply(rows, textId: textId, bookId: bookId, chapter: chapter)
        return clipboard.passage(label, rows: prepared, wholeChapter: true)
    }

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: { (chapter: Self) async throws -> String in
            try await chapter.formattedText()
        })
        .suggestedFileName { $0.reference + ".txt" }
    }
}

func editionMarkedReference(_ label: String, textId: String) -> String {
    let text = textId.lowercased()
    if ChapterMap.isKjv(text) || ChapterMap.isLxx(text) {
        return "\(label) \(textInfo(text).short)"
    }
    guard let edition = availableTexts.first(where: { $0.id == text }) else { return label }
    return "\(label) [\(edition.short)]"
}

struct ChapterExportActions: View {
    @Environment(AppModel.self) private var app
    let state: BibleState
    let tabId: String
    var hasText = true
    /// The Mac toolbar owns presentation, so its anchor outlives this menu content.
    var shareChapter: (() -> Void)? = nil

    var body: some View {
        let chapterLabel = Reference.readerChapterLabel(state.bookId, state.chapter, textId: state.translation)
        let hidden = Set((app.findTab(tabId)?.state["hiddenAnnotations"]?.arrayValue ?? []).compactMap { $0.stringValue?.string })
        let clipboard = app.verseClipboard(textId: state.translation, hiddenAnnotations: hidden)
        let chapter = SharedScriptureChapter(label: chapterLabel, bookId: state.bookId, chapter: state.chapter,
                                            bible: app.bible, clipboard: clipboard)
        let reference = chapter.reference
        Button("Copy Chapter", systemImage: "doc.on.doc") {
            Task {
                do {
                    Clipboard.copy(try await chapter.formattedText())
                    AccessibilityNotification.Announcement("Chapter copied").post()
                } catch {
                    app.userMessage = "This chapter has no text to copy."
                }
            }
        }
        .disabled(!hasText)
        Button("Copy Chapter Reference", systemImage: "number") {
            Clipboard.copy(reference)
            AccessibilityNotification.Announcement("Reference copied").post()
        }
        if let url = DeepLink.nativeDevPassageURL(bookId: state.bookId, chapter: state.chapter, textId: state.translation) {
            Button("Copy Link", systemImage: "link") {
                Clipboard.copy(url.absoluteString)
                AccessibilityNotification.Announcement("Chapter link copied").post()
            }
            .disabled(!hasText)
        }
        Button("Save Chapter as Text…", systemImage: "square.and.arrow.down") {
            Task {
                do {
                    let text = try await chapter.formattedText()
                    NoteFileTransfer.export(text, suggestedName: reference + ".txt", title: "Save Chapter as Text", type: .plainText) { outcome in
                        if case .failed(let message) = outcome {
                            app.userMessage = "Could not save the chapter. \(message)"
                        }
                    }
                } catch {
                    app.userMessage = "This chapter has no text to save."
                }
            }
        }
        .disabled(!hasText)
        if let shareChapter {
            Button("Share Chapter…", systemImage: "square.and.arrow.up", action: shareChapter)
                .disabled(!hasText)
        } else {
            ShareLink(item: chapter, preview: SharePreview(reference)) {
                Label("Share Chapter…", systemImage: "square.and.arrow.up")
            }
            .disabled(!hasText)
        }
    }
}

#if os(macOS)
/// Audience scroll samples update the native overlay without rerendering the chapter's verse input.
private struct ScripturePresenterCoverageReader: View {
    @Environment(AppModel.self) private var app
    let reader: ChapterTextView
    let tabId: String
    let edition: ChapterEdition

    var body: some View {
        var nativeReader = reader
        if let coverage {
            nativeReader.presenterRange = coverage.range
            nativeReader.presenterPaused = coverage.paused
        }
        return nativeReader
    }

    private var coverage: AppModel.PresenterCoverage? {
        guard app.presenterOpen, let coverage = app.presenterCoverage,
              coverage.tabId == tabId, coverage.edition == edition,
              coverage.columnID == nil, coverage.columnIdentity == nil,
              let tab = app.activeTab, tab.id == tabId, tab.tabType == .bible else { return nil }
        let current = BibleState(tab.state)
        guard !current.compareMode, ChapterEdition(current) == edition else { return nil }
        return coverage
    }
}
#endif

/// A Scripture tab: chapter text with KJV italics and red letter, the word replacer's restorations (Yehovah,
/// Yeshua, …) on by default as in the existing app, optional Strong's numbers that open the lexicon, and a
/// selectable verse that drives the study inspector.
struct ScriptureView: View {
    @State private var readerInstance = UUID()
    @State private var wordSession: ReaderWordSession?
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var colorScheme
    let tabId: String
    #if os(iOS)
    var findRequest: Int = 0
    var editionFlipRequest: Int = 0
    var wordLookupRequest: Int = 0
    var readerDock: IOSReaderDock? = nil
    @State private var chapterSwipe = ChapterSwipeDeck()
    #endif
    private enum CopyAction {
        case verses, reference
    }

    @State private var copiedAction: CopyAction?
    @State private var copyFeedbackID = UUID()
    private var presentation: ScriptureChapterPresentation? { app.readerPresentation(ChapterEdition(state)) }
    private var loadedChapter: String? { presentation == nil ? nil : chapterKey(state) }
    @State private var chapterPull: ChapterPullCue?
    private struct ChapterStepArrival {
        let chapter: ChapterEdition
        let atEnd: Bool
    }
    @State private var chapterStepArrival: ChapterStepArrival?
    @AppStorage("chapterPullNavigation") private var chapterPullNavigation = true
    private var verses: [ChapterVerseRow] { presentation?.rows ?? [] }
    private struct SelectionScope: Equatable {
        let tab: String
        let chapter: ChapterEdition
        let destination: SelectionDestination
        let disjoint: JSValue?
    }
    private var selectionScope: SelectionScope {
        SelectionScope(tab: tabId, chapter: ChapterEdition(state), destination: SelectionDestination(state),
            disjoint: app.findTab(tabId)?.state["nativeSelectedVerses"])
    }
    @State private var storedSelectionScope: SelectionScope?
    @State private var storedSelectedVerse: Int?
    private var selectedVerse: Int? {
        get { storedSelectionScope == selectionScope ? storedSelectedVerse : state.verse }
        nonmutating set { storedSelectedVerse = newValue }
    }
    private struct SelectionDestination: Equatable {
        let verse: Int?
        let endVerse: Int?

        init(_ state: BibleState) {
            verse = state.verse
            endVerse = state.endVerse
        }

        init(verse: Int?, endVerse: Int?) {
            self.verse = verse
            self.endVerse = endVerse
        }
    }

    @State private var pendingSelectionDestination: SelectionDestination?
    /// Verses selected by clicking verse numbers (⇧-click extends from `anchor`), as in the existing reader.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var storedSelection: Set<Int> = []
    private var selection: Set<Int> {
        get { storedSelectionScope == selectionScope ? storedSelection : passageSelection(state) }
        nonmutating set { storedSelectionScope = selectionScope; storedSelection = newValue }
    }
    @State private var storedAnchor: Int?
    private var anchor: Int? {
        get { storedSelectionScope == selectionScope ? storedAnchor : state.verse }
        nonmutating set { storedAnchor = newValue }
    }
    @State private var markerRetry = 0

    private struct MarkerVisit: Equatable {
        let edition: ChapterEdition
        let revision: Int
        let retry: Int
    }

    private var chapterStudy: ReaderChapterStudy? {
        guard let presentation else { return nil }
        let relatedNotes = presentation.chapterCitations
            .union((presentation.verseCitations[0] ?? []).map(\.noteID))
            .union(presentation.indirectMentions[0]?.map(\.id) ?? [])
        let tags = presentation.chapterTags.map { "#" + $0.name }
        guard !relatedNotes.isEmpty || !tags.isEmpty else { return nil }
        var details: [String] = []
        if !relatedNotes.isEmpty {
            details.append("\(relatedNotes.count) \(relatedNotes.count == 1 ? "related note" : "related notes")")
        }
        if !tags.isEmpty { details.append("Chapter tags: " + tags.joined(separator: ", ")) }
        return ReaderChapterStudy(symbol: relatedNotes.isEmpty ? "tag" : "arrow.triangle.branch",
                                  summary: details.joined(separator: " · "),
                                  opensCrossReferences: !relatedNotes.isEmpty)
    }

    private func openChapterStudy() {
        if chapterStudy?.opensCrossReferences == true {
            openInspector("crossrefs", noteLinks: true)
        } else {
            openInspector("notes")
        }
    }
    @AppStorage("crossrefSource") private var crossRefSource = "tske"
    private var highlights: [Int: [Highlight]] { presentation?.highlights ?? [:] }
    @State private var pickerShown = false
    @State private var numberingExplanation: String?
    @State private var shownEditionSelectionNotice: UUID?
    #if os(macOS)
    @Environment(\.isSecondaryStudyPane) private var secondaryPane
    private enum VersePopover { case highlight, export }
    @State private var versePopover: VersePopover?
    @State private var displayOptionsShown = false
    @State private var chapterShareRequest: NativeShareRequest?
    @State private var chapterShareTask: Task<Void, Never>?
    @State private var chapterShareGeneration = UUID()
    #endif
    @AppStorage("scriptureWidth") private var scriptureWidth = ScriptureWidth.normal
    @AppStorage("showVerseNumbers") private var showVerseNumbers = true
    @AppStorage("showRedLetters") private var showRedLetters = true
    @State private var scrollTargetScope: SelectionScope?
    @State private var storedScrollTarget: Int?
    private var scrollTarget: Int? {
        get {
            let chapter = ChapterEdition(state)
            if historyRestore(for: state) != nil { return nil }
            if let jump = app.scriptureJumpRequest, jump.tabID == tabId, jump.chapter == chapter { return state.verse }
            if app.scriptureEditionSources[tabId]?.target == chapter { return nil }
            if scrollTargetScope == selectionScope { return storedScrollTarget }
            let next = passageSelection(state)
            return app.savedScripturePosition(tabId: tabId, edition: chapter)?.selectedVerses == next ? nil : state.verse
        }
        nonmutating set { scrollTargetScope = selectionScope; storedScrollTarget = newValue }
    }
    @State private var scrollRevision: UUID?
    @State private var chapterStepTask: Task<Void, Never>?
    private var verseTags: [Int: [TagLite]] { presentation?.verseTags ?? [:] }
    private var chapterTags: [TagLite] { presentation?.chapterTags ?? [] }
    @State private var tagging: (ranges: [TagRange], label: String, kind: String)?

    @State private var loadedEditionAvailability: ChapterEditionAvailability?
    private var editionAvailability: ChapterEditionAvailability? {
        guard let books = editionAvailabilityBooks(state) else { return nil }
        if loadedEditionAvailability?.books == books { return loadedEditionAvailability }
        return app.readerEditionAvailability[books]
    }
    @State private var positionReader = ScripturePositionReader()
    #if os(macOS)
    @State private var strongsTooltips: [String: String] = [:]
    #endif
    @State private var chapterFindQuery = ""
    @State private var chapterFindVisible = false
    #if os(iOS)
    @State private var chapterFindHeight: CGFloat = 52
    #endif
    @State private var chapterFindAutomatic = false
    @State private var chapterFindActivity = UUID()
    @State private var chapterFindResult = (current: 0, total: 0)
    @FocusState private var chapterFindFocused: Bool

    #if os(macOS)
    @State private var separateStudy: PassageStudyPreview?
    #endif
    #if os(iOS)
    private struct TappedTag: Identifiable {
        let tag: TagLite
        let verse: Int?
        var id: String { tag.id }
    }
    private struct TappedVerse: Identifiable {
        let row: ChapterVerseRow
        var id: Int { row.verseNum }
    }
    @State private var tappedTag: TappedTag?
    @State private var tappedVerse: TappedVerse?
    @State private var afterVerseSheet = DeferredTabDestination()
    @State private var verseSheetCopyFeedback: UUID?
    private enum VerseSheetPage: Hashable { case notes, crossReferences, noteEditor(String) }
    private static let verseSheetCompactDetent = PresentationDetent.height(300)
    @State private var verseSheetPath: [VerseSheetPage] = []
    private var verseSheetIsEditingNote: Bool {
        if case .noteEditor = verseSheetPath.last { return true }
        return false
    }
    @State private var directVerseNoteID: String?
    @State private var verseSheetDetent = Self.verseSheetCompactDetent
    #endif

    @State private var chapterNeighbors: AdjacentChapters?

    private func canStep(_ delta: Int, from reader: BibleState) -> Bool {
        guard let chapterNeighbors, chapterNeighbors.source == ChapterEdition(reader) else { return true }
        return chapterNeighbors.destination(delta) != nil
    }

    private func pullDestination(_ direction: Int, from reader: BibleState) -> ChapterEdition? {
        guard chapterPullNavigation, chapterNeighbors?.source == ChapterEdition(reader) else { return nil }
        return chapterNeighbors?.destination(direction)
    }

    private var strongsEditions: [ChapterEdition] {
        if state.compareMode, let tab = app.findTab(tabId) {
            return CompareColumn.resolved(in: tab.state).map {
                ChapterEdition(book: $0.book, chapter: $0.chapter, text: $0.text)
            }
        }
        return [ChapterEdition(state)]
    }

    var state: BibleState { BibleState(app.findTab(tabId)?.state ?? JSObject()) }

    #if os(iOS)
    /// Keep the first line readable. The return control lives in the same
    /// floating toolbar as the picker and tucks away with it.
    @ViewBuilder private func sourceNoteButton(_ st: BibleState) -> some View {
        if let back = app.noteReturn, back.readerTabId == tabId,
           back.chapterKey == "\(st.translation)|\(st.bookId)|\(st.chapter)" {
            Button { app.returnToSourceNote(back) } label: {
                Image(systemName: "arrow.turn.up.left")
                    .frame(width: 44, height: 44).contentShape(.circle)
            }
            .buttonStyle(.interactivePlain)
            .readerControlGlass()
            .accessibilityLabel("Back to note \(back.title)")
            .accessibilityIdentifier("reader-return-note")
            .opacity(app.readerChromeHidden ? 0 : 1)
            .offset(y: app.readerChromeHidden ? -12 : 0)
            .allowsHitTesting(!app.readerChromeHidden)
            .accessibilityHidden(app.readerChromeHidden)
        }
    }
    #endif

    /// The tab's `hiddenAnnotations` (same key and shape as the original reader's tab state).
    var hiddenAnnotations: Set<String> {
        Set((app.findTab(tabId)?.state["hiddenAnnotations"]?.arrayValue ?? []).compactMap { $0.stringValue?.string })
    }

    @ViewBuilder private func readerDocument(_ st: BibleState) -> some View {
        #if os(macOS)
        // A concrete container keeps the toolbar outside the per-tab identity.
        // Group alone forwards the modifier and rebuilds the native controls.
        ZStack {
            Group {
                if st.compareMode { CompareView(tabId: tabId) }
                else { chapterBody(st) }
            }
            .id(tabId)
        }
        #else
        Group {
            if st.compareMode {
                CompareView(tabId: tabId, readerControls: AnyView(iosPassageControls(st)), readerDock: readerDock)
            } else { chapterBody(st) }
        }
        #endif
    }

    var body: some View {
        let st = state
        let edition = ChapterEdition(st)
        let positionEpoch = app.scripturePositionEpoch(for: tabId, edition: edition)
        readerDocument(st)
        .onChange(of: Set(strongsEditions + [edition]), initial: true) { _, current in
            app.visibleReaderEditions[readerInstance] = current
        }
        .onDisappear { app.visibleReaderEditions.removeValue(forKey: readerInstance) }
        #if os(iOS)
        .navigationTitle(Reference.readerChapterLabel(st.bookId, st.chapter, textId: st.translation))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .readerClearTopEdge()
        .onAppear { app.readerChromeHidden = false }
        .onChange(of: wordLookupRequest) { beginWordLookup(state) }
        .onChange(of: editionFlipRequest) {
            guard !st.compareMode, let target = ChapterEdition(st).counterpart else { return }
            flipEdition(st, to: target)
        }
        #endif
        .toolbar {
            #if os(macOS)
            if !secondaryPane { toolbar(st) }
            #else
            toolbar(st)
            #endif
        }
        .onChange(of: chapterKey(st)) {
            wordSession = nil
            numberingExplanation = nil
            #if os(macOS)
            cancelChapterShare()
            #endif
        }
        #if os(macOS)
        .onChange(of: tabId) { resetMacReaderInteraction() }
        .onChange(of: isActiveMacReader) { _, isActive in
            if !isActive {
                dismissMacToolbarPopovers()
                cancelChapterShare()
            }
        }
        #endif
        .onDisappear {
            wordSession = nil
            chapterStepTask?.cancel()
            #if os(macOS)
            dismissMacToolbarPopovers()
            cancelChapterShare()
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            #if os(iOS)
            if phase != .active {
                chapterStepTask?.cancel()
                chapterSwipe.arrival = nil
                chapterSwipe.reset()
                chapterPull = nil
            }
            #endif
            guard phase != .active, !st.compareMode, app.activeTab?.id == tabId,
                  !state.compareMode, ChapterEdition(state) == edition,
                  positionEpoch == app.scripturePositionEpoch(for: tabId, edition: edition),
                  let position = positionReader.capture(nil) else { return }
            app.saveScripturePosition(tabId: tabId, edition: edition, position: position, expectedEpoch: positionEpoch)
            app.saveNow()
        }
        .task(id: strongsEditions) {
            for edition in strongsEditions {
                guard !Task.isCancelled else { return }
                _ = await app.readerChapter(edition)
            }
        }
        .task(id: st.compareMode || scenePhase == .background ? nil : ChapterEdition(st)) {
            guard !st.compareMode, scenePhase != .background else { return }
            let source = ChapterEdition(st)
            let neighbors = await app.adjacentChapters(to: source)
            guard !Task.isCancelled, !state.compareMode, ChapterEdition(state) == source else { return }
            chapterNeighbors = neighbors
            // Warm actual neighboring chapters, including prologues and book boundaries.
            for target in [neighbors.next, neighbors.previous].compactMap({ $0 }) {
                guard !Task.isCancelled else { return }
                _ = await app.readerChapter(target)
            }
        }
        .task(id: editionAvailabilityBooks(st)) {
            guard let books = editionAvailabilityBooks(st), editionAvailability?.books != books else { return }
            async let kjva = app.bible.chapterNumbers(books.kjva, textId: "kjva")
            async let lxx = app.bible.chapterNumbers(books.lxx, textId: "lxx")
            let availability = await ChapterEditionAvailability(books: books, kjva: Set(kjva), lxx: Set(lxx))
            guard !Task.isCancelled, editionAvailabilityBooks(state) == books else { return }
            // Keep warm tab chrome synchronous instead of querying after every mount.
            if app.readerEditionAvailability.count >= 128,
               let old = app.readerEditionAvailability.keys.first(where: { $0 != books }) {
                app.readerEditionAvailability.removeValue(forKey: old)
            }
            app.readerEditionAvailability[books] = availability
            loadedEditionAvailability = availability
        }
        #if os(macOS)
        .modifier(PassageStudySheet(tabID: tabId, presented: $separateStudy))
        #endif
        .sheet(isPresented: Binding(get: { tagging != nil }, set: { if !$0 { tagging = nil } })) {
            if let t = tagging { TagPickerView(ranges: t.ranges, label: t.label, kind: t.kind) }
        }
    }

    private func editionAvailabilityBooks(_ state: BibleState) -> ChapterEditionAvailability.Books? {
        state.compareMode ? nil : ChapterEditionAvailability.Books(ChapterEdition(state))
    }

    private func chapterKey(_ state: BibleState) -> String {
        "\(state.translation)|\(state.bookId)|\(state.chapter)"
    }

    private func historyRestore(for state: BibleState) -> ScriptureHistoryRestore? {
        guard let restore = app.scriptureHistoryRestore, restore.tabID == tabId,
              restore.edition == ChapterEdition(state), app.activeTab?.id == tabId else { return nil }
        return restore
    }

    private func isHistoryRestoreCurrent(_ revision: UUID?, for state: BibleState) -> Bool {
        let edition = ChapterEdition(state)
        guard let tab = app.findTab(tabId), tab.tabType == .bible else { return false }
        let current = BibleState(tab.state)
        guard !current.compareMode, ChapterEdition(current) == edition else { return false }
        guard let restore = app.scriptureHistoryRestore, restore.tabID == tabId else { return revision == nil }
        return restore.revision == revision && restore.edition == edition && app.activeTab?.id == tabId
    }

    private func finishHistoryRestore(_ restore: ScriptureHistoryRestore, position: ScriptureReadingPosition?) {
        guard isHistoryRestoreCurrent(restore.revision, for: state) else { return }
        app.scriptureHistoryRestore = nil
        if let position { app.saveScripturePosition(tabId: tabId, edition: restore.edition, position: position) }
        #if os(iOS)
        // UIKit has laid out the *return* passage. Resolve the row again so a
        // stale callback cannot present an editor over a later visit.
        guard let source = restore.verseNote, source.edition == restore.edition,
              app.activeTab?.id == tabId, !state.compareMode, tappedVerse == nil,
              let row = verses.first(where: { $0.verseNum == source.verse }) else { return }
        guard let note = try? app.notes?.one(source.noteID), note.deletedAt == nil else {
            app.userMessage = "The verse note is no longer available."
            return
        }
        verseSheetDetent = .large
        directVerseNoteID = source.direct ? source.noteID : nil
        verseSheetPath = source.direct ? [.noteEditor(source.noteID)] : [.notes, .noteEditor(source.noteID)]
        tappedVerse = TappedVerse(row: row)
        #endif
    }

    private func restoreReaderPosition(_ state: BibleState) -> ScriptureReadingPosition? {
        let edition = ChapterEdition(state)
        if let arrival = chapterStepArrival, arrival.chapter == edition {
            chapterStepArrival = nil
            return ScriptureReadingPosition(offset: 0, verse: nil, atEnd: arrival.atEnd)
        }
        return app.restoreScripturePosition(tabId: tabId, edition: edition)
    }

    @ViewBuilder func chapterBody(_ st: BibleState) -> some View {
        let chapter = chapterKey(st)
        // Keep observation, overlays and the native viewport in separately
        // checked expressions. The full modifier chain times out on Xcode 26.
        let markers = MarkerVisit(edition: ChapterEdition(st), revision: app.notesRevision, retry: markerRetry)
        chapterControls(st, chapter: chapter)
        .task(id: markers) {
            guard !st.compareMode, !state.compareMode, ChapterEdition(state) == markers.edition else { return }
            await app.prepareReaderNotes(markers.edition, revision: markers.revision, retry: markers.retry != 0)
        }
        .onChange(of: editionSelectionNotice(for: st)?.id) { shownEditionSelectionNotice = nil }
        .onChange(of: SelectionDestination(st)) { _, destination in
            let appliedLocally = pendingSelectionDestination == destination
            pendingSelectionDestination = nil
            if appliedLocally { return }
            guard loadedChapter == chapter else { return }
            applyPassageSelection(st)
        }
        .onChange(of: app.findTab(tabId)?.state["nativeSelectedVerses"]) {
            guard loadedChapter == chapter, pendingSelectionDestination == nil else { return }
            applyPassageSelection(st, onlyIfChanged: true)
        }
        .onChange(of: app.scriptureJumpRequest?.revision) {
            guard loadedChapter == chapter, consumeVerseJump(for: st) else { return }
            applyPassageSelection(st)
        }
        .onChange(of: historyRestore(for: st)?.revision, initial: true) { _, revision in
            if revision != nil { scrollTarget = nil }
        }
        .onChange(of: chapter) { _, _ in
            if app.readerChromeHidden {
                withAnimation(reduceMotion ? nil : .snappy) { app.readerChromeHidden = false }
            }
        }
        .onDisappear { app.readerChromeHidden = false }
        .onChange(of: app.chapterStepRequest) { _, request in
            guard let request, request.tabId == tabId else { return }
            app.chapterStepRequest = nil
            step(request.delta)
        }
        .task(id: chapter) {
            if loadedChapter != chapter { _ = await app.readerChapter(ChapterEdition(st)) }
            let destination = state
            guard !Task.isCancelled, chapterKey(destination) == chapter else { return }
            let isVerseJump = consumeVerseJump(for: destination)
            if isVerseJump || storedSelectionScope != selectionScope {
                applyPassageSelection(destination, restoringReader: !isVerseJump)
            }
        }
    }

    private func currentWordSession(_ reader: BibleState) -> ReaderWordSession? {
        guard let session = wordSession, session.tab == tabId, app.activeTab?.tabType == .bible,
              session.isCurrent(workspace: app.currentSessionId, tab: app.activeTab?.id,
                                passage: chapterKey(reader), showingCodes: reader.showStrongs,
                                comparing: reader.compareMode, selecting: !selection.isEmpty,
                                finding: chapterFindVisible) else { return nil }
        return session
    }

    private func beginWordLookup(_ reader: BibleState) {
        guard let tab = app.activeTab, tab.id == tabId, tab.tabType == .bible,
              !state.compareMode, ChapterEdition(state) == ChapterEdition(reader),
              selection.isEmpty, !chapterFindVisible,
              app.readerHasStrongs(in: [ChapterEdition(reader)]) else { return }
        #if os(macOS)
        displayOptionsShown = false
        #else
        app.readerChromeHidden = false
        #endif
        setStrongCodes(false, in: reader)
        wordSession = ReaderWordSession(workspace: app.currentSessionId, tab: tabId, passage: chapterKey(reader))
    }

    private func setStrongCodes(_ enabled: Bool, in reader: BibleState) {
        guard let tab = app.activeTab, tab.id == tabId, tab.tabType == .bible,
              ChapterEdition(state) == ChapterEdition(reader), state.compareMode == reader.compareMode else { return }
        wordSession = nil
        StrongsTip().invalidate(reason: .actionPerformed)
        guard BibleState(tab.state).showStrongs != enabled else { return }
        app.update(tabId, recordHistory: false) { $0.state["showStrongs"] = .bool(enabled) }
    }

    private func wordAction(_ reader: BibleState) -> ReaderWordAction? {
        guard let id = currentWordSession(reader)?.id else { return nil }
        return ReaderWordAction(id: id) { hit, nearBottom in
            guard var current = currentWordSession(state), current.id == id else { return }
            current.lookup = hit
            current.untagged = hit == nil
            current.nearBottom = nearBottom
            wordSession = current
        }
    }

    @ViewBuilder private func wordLookupControls(_ st: BibleState, bottom: CGFloat) -> some View {
        if let session = currentWordSession(st), chapterPull == nil {
            ReaderWordLookupCard(lookup: session.lookup, untagged: session.untagged) { number in
                guard currentWordSession(state) == session, let hit = session.lookup, hit.numbers.contains(number),
                      let row = readerVerses(state).first(where: { $0.verse == hit.verse }),
                      ReaderWordLookup(row, offset: hit.range.location) == hit else { return }
                wordSession = nil
                showLexicon(number, verse: hit.verse)
            } showCodes: {
                guard currentWordSession(state)?.id == session.id else { return }
                setStrongCodes(true, in: st)
            } done: {
                if wordSession?.id == session.id { wordSession = nil }
            }
            .padding(session.nearBottom ? .top : .bottom, session.nearBottom ? 10 : 8 + bottom)
        }
    }

    @ViewBuilder private func wordLookupMenu(_ st: BibleState) -> some View {
        if !st.compareMode {
            if currentWordSession(st) != nil {
                Button("End Word Lookup", systemImage: "checkmark") { wordSession = nil }
            } else {
                Button("Look Up Words", systemImage: "text.magnifyingglass") { beginWordLookup(st) }
                    .disabled(!selection.isEmpty || chapterFindVisible)
            }
            Button(st.showStrongs ? "Hide All Codes" : "Show All Codes", systemImage: "number") {
                setStrongCodes(!st.showStrongs, in: st)
            }
        }
    }

    #if os(macOS)
    private func macWordButton(_ st: BibleState) -> some View {
        let looking = currentWordSession(st) != nil
        return Toggle(isOn: Binding(get: { st.showStrongs || looking }, set: { setStrongCodes($0, in: st) })) {
            Label(looking ? "End Word Lookup" : "Strong's Numbers", systemImage: looking ? "text.magnifyingglass" : "number")
        }
        .clickableCursor()
        .help(looking ? "End word lookup" : st.compareMode ? "Show Strong’s numbers" : "Toggle Strong’s numbers. Choose Look Up Words in Scripture Display for one word.")
        .contextMenu { wordLookupMenu(st) }
        .popoverTip(StrongsTip())
    }
    #endif

    private func chapterControls(_ st: BibleState, chapter: String) -> some View {
        let editionNotice = editionSelectionNotice(for: st)
        let showActions = loadedChapter == chapter && !verses.isEmpty && (!selection.isEmpty || editionNotice != nil)
        #if os(iOS)
        // Find remains directly above the keyboard. The same reserve at the
        // end of the chapter accommodates selection and ordinary navigation.
        let findHeight = chapterFindVisible ? chapterFindHeight + 8 : 0
        let bottomClearance = max(readerDock?.clearance ?? 0, ReaderFloatingControls.selectionHeight) + findHeight
        #else
        let bottomClearance = ReaderFloatingControls.selectionHeight
        #endif
        return chapterViewport(st, chapter: chapter, bottomClearance: bottomClearance)
        .overlay(alignment: chapterPull?.direction == -1 ? .top : .bottom) {
            if let pull = chapterPull, let target = pullDestination(pull.direction, from: st) {
                let destination = Reference.readerChapterLabel(target.book, target.chapter, textId: target.text)
                #if os(iOS)
                chapterPullPreview(pull, target: target, title: destination)
                    .padding(pull.direction < 0 ? .top : .bottom, pull.direction < 0 ? 10 : 10 + bottomClearance)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(reduceMotion ? .opacity : .move(edge: pull.direction < 0 ? .top : .bottom).combined(with: .opacity))
                #else
                Label(pull.ready ? "Release to open \(destination)" : "Pull for \(destination)",
                      systemImage: pull.direction < 0 ? "chevron.up" : "chevron.down")
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .glassEffectCompat()
                    .padding(pull.direction < 0 ? .top : .bottom, pull.direction < 0 ? 16 : 16 + bottomClearance)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
                #endif
            }
        }
        .onChange(of: ChapterEdition(st)) { _, edition in
            chapterPull = nil
            #if os(iOS)
            chapterSwipe.reset()
            #endif
            if chapterStepArrival?.chapter != edition { chapterStepArrival = nil }
            #if os(macOS)
            if chapterFindVisible { closeChapterFind() }
            #endif
        }
        #if os(iOS)
        .onChange(of: app.navigationGestureVisit) { chapterSwipe.reset() }
        .onDisappear { chapterSwipe.reset() }
        #endif
        .overlay(alignment: .bottom) {
            #if os(iOS)
            if showActions {
                VStack(spacing: 0) {
                    if !chapterFindVisible { readerDock?.notice }
                    DeferredVerseActionContent {
                        AnyView(selectionBar(st, editionNotice: editionNotice))
                    }
                }
                .padding(.bottom, findHeight)
            } else if !chapterFindVisible {
                readerDock?.navigation
            }
            #else
            if showActions {
                DeferredVerseActionContent {
                    AnyView(selectionBar(st, editionNotice: editionNotice))
                }
            }
            #endif
        }
        .overlay(alignment: wordSession?.nearBottom == true ? .top : .bottom) {
            #if os(iOS)
            wordLookupControls(st, bottom: readerDock?.clearance ?? 0)
            #else
            wordLookupControls(st, bottom: 0)
            #endif
        }
        .onChange(of: wordSession != nil && currentWordSession(st) == nil) { _, expired in
            if expired { wordSession = nil }
        }
        .onChange(of: app.wordReplacerKey) { wordSession = nil }
        .onChange(of: hiddenAnnotations) { wordSession = nil }
        .onDisappear { wordSession = nil }
        #if os(iOS)
        .overlay {
            GeometryReader { viewport in
                ChapterSwipeCard(deck: chapterSwipe, bottomInset: viewport.safeAreaInsets.bottom)
                    .frame(height: viewport.size.height + viewport.safeAreaInsets.bottom)
            }
            .allowsHitTesting(false)
        }
        #endif
    }

    private func chapterViewport(_ st: BibleState, chapter: String, bottomClearance: CGFloat) -> some View {
        VStack(spacing: 0) {
            ReaderAnnotationWarning(unavailable: presentation?.unavailable.sorted() ?? []) {
                let edition = ChapterEdition(st)
                guard !state.compareMode, ChapterEdition(state) == edition else { return }
                _ = app.readerPresentation(edition, retry: true)
                markerRetry &+= 1
                app.readerChapterRevision += 1
            }
            Group {
                if loadedChapter != chapter {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                        // A→B→A can coalesce into the same task identity while
                        // A's prepared rows have been evicted. The missing-content
                        // branch owns a load even when the parent task did not restart.
                        .task(id: ChapterEdition(st)) {
                            guard !Task.isCancelled, ChapterEdition(state) == ChapterEdition(st) else { return }
                            _ = await app.readerChapter(ChapterEdition(st))
                        }
                } else if verses.isEmpty {
                    unavailablePassage(st)
                        .onChange(of: historyRestore(for: st)?.revision, initial: true) { _, revision in
                            guard loadedChapter == chapter, verses.isEmpty,
                                  let restore = historyRestore(for: st), restore.revision == revision else { return }
                            finishHistoryRestore(restore, position: nil)
                        }
                } else {
                    #if os(macOS)
                    GeometryReader { geometry in
                        GeometryReader { underlap in
                            let titleBar = max(0, geometry.frame(in: .global).minY - underlap.frame(in: .global).minY)
                            macReader(st, actionClearance: bottomClearance, titleBarClearance: titleBar)
                                .background { readingThemeBackground }
                                .clipped()
                                .overlay(alignment: .topTrailing) {
                                    if chapterFindVisible {
                                        chapterFindBar(availableWidth: underlap.size.width - 28)
                                            .padding(.top, titleBar + 8)
                                            .padding(.horizontal, 14)
                                    }
                                }
                        }
                        .ignoresSafeArea(.container, edges: .top)
                    }
                    #else
                    GeometryReader { viewport in
                        // Extend only the native scrolling surface. Keeping the
                        // outer layout in its safe area preserves floating-action
                        // hit targets when the dock is tucked away.
                        // Keep the same scroll limit with or without a selection. Text still draws under the contextual dock.
                        iosReader(st, actionClearance: bottomClearance)
                            .frame(width: viewport.size.width,
                                   height: viewport.size.height + viewport.safeAreaInsets.top + viewport.safeAreaInsets.bottom)
                            .overlay(alignment: .top) {
                                ReaderStatusEdge(page: app.activeReaderTheme?.palette(dark: colorScheme == .dark).bg)
                                    .frame(height: 96)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            }
                            .offset(y: -viewport.safeAreaInsets.top)
                            .background { readingThemeBackground.ignoresSafeArea() }
                    }
                    #endif
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            #if os(iOS)
            .overlay(alignment: .bottom) {
                if chapterFindVisible {
                    GeometryReader { viewport in
                        chapterFindBar(availableWidth: viewport.size.width - 28)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                                if height > 0 { chapterFindHeight = height }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                            .padding(.horizontal, 14)
                            .padding(.bottom, 8)
                    }
                }
            }
            .onChange(of: findRequest) {
                chapterFindAutomatic = false
                chapterFindVisible = true
                chapterFindFocused = true
                app.readerChromeHidden = false
            }
            .overlay(alignment: .topTrailing) {
                if let pinchFontSize {
                    Text("\(Int(pinchFontSize)) pt")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: .capsule)
                        .padding(.trailing, 14)
                        .padding(.top, 10)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            #endif
        }
    }

    private func unavailablePassage(_ st: BibleState) -> some View {
        let source = ChapterEdition(st)
        return ContentUnavailableView {
            Label("Passage Unavailable", systemImage: "book.closed")
        } description: {
            Text("\(Reference.readerChapterLabel(st.bookId, st.chapter, textId: st.translation)) is unavailable in \(textInfo(st.translation).name).")
        } actions: {
            Button("Choose Passage") { pickerShown = true }
                .buttonStyle(.borderedProminent)
            if let target = editionAvailability?.counterpart(of: source) {
                Button("Open in \(textInfo(target.text).short)") {
                    app.switchChapterEdition(in: tabId, from: source, to: target)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    // MARK: verse selection (click / ⇧-click verse numbers)

    /// An explicit destination wins even if the reader mounts after the request arrived.
    private func consumeVerseJump(for state: BibleState) -> Bool {
        guard app.activeTab?.id == tabId, historyRestore(for: state) == nil,
              let request = app.scriptureJumpRequest, request.tabID == tabId,
              request.chapter == ChapterEdition(state) else { return false }
        scrollRevision = request.revision
        if app.presenterAnchor?.tabId == tabId, app.presenterAnchor?.edition == request.chapter {
            app.presenterAnchor = nil
        }
        app.scriptureJumpRequest = nil
        return true
    }

    private func applyPassageSelection(_ state: BibleState, onlyIfChanged: Bool = false, restoringReader: Bool = false) {
        let next = passageSelection(state)
        if onlyIfChanged && next == selection { return }
        let focus = state.verse.map { stored in
            verses.first(where: { $0.verseNum == stored })?.verseNum ?? next.min() ?? stored
        }
        selectedVerse = focus
        anchor = focus
        let restoringHistory = historyRestore(for: state) != nil
        let edition = ChapterEdition(state)
        let restoringEdition = app.scriptureEditionSources[tabId]?.target == edition
        let saved = app.savedScripturePosition(tabId: tabId, edition: edition)
        scrollTarget = restoringHistory || restoringEdition || (restoringReader && saved?.selectedVerses == next) ? nil : focus
        selection = next
        publishPresenterSelection(requestsFocus: !restoringReader && !restoringHistory)
    }

    private func publishPresenterSelection(requestsFocus: Bool) {
        guard app.presenterOpen, app.activeTab?.id == tabId, !state.compareMode else { return }
        let next = AppModel.PresenterSelection(tabId: tabId, edition: ChapterEdition(state), verses: selection,
                                               requestsFocus: requestsFocus, focus: selectedVerse,
                                               generation: app.navigationGestureGeneration)
        if app.presenterSelection != next { app.presenterSelection = next }
    }

    private func passageSelection(_ state: BibleState) -> Set<Int> {
        guard let storedFirst = state.verse else { return [] }
        // Older links can address a title-only storage row. It now belongs to
        // the first displayed verse, while body-row identities remain intact.
        let firstBody = verses.first
        let foldedTitle = firstBody?.displayVerseNum == 1 && storedFirst < (firstBody?.verseNum ?? storedFirst)
        let first = foldedTitle ? firstBody!.verseNum : storedFirst
        let last = max(first, state.endVerse ?? first)
        let chapterVerses = Set(verses.map(\.verseNum))
        let restored = (app.findTab(tabId).map { ResolvedPassage.savedVerses(in: $0.state, reader: state) } ?? [])
            .intersection(chapterVerses)
        if state.endVerse == nil, restored.contains(first) {
            return restored
        }
        return Set(chapterVerses.filter { (first...last).contains($0) })
    }

    func verseClick(_ v: Int, shift: Bool) {
        scrollTarget = nil
        if shift, let a = anchor {
            selection = Set(min(a, v)...max(a, v)).intersection(verses.map(\.verseNum))
        } else {
            if selection.contains(v) { selection.remove(v) } else { selection.insert(v) }
            anchor = selection.contains(v) ? v : selection.min()
        }
        selectedVerse = selection.contains(v) ? v : selection.min()
        persistLocalSelection()
    }

    private func persistLocalSelection() {
        app.invalidateScriptureEditionSelection(in: tabId)
        let destination: SelectionDestination
        if let first = selection.min(), let last = selection.max(), first != last, selection.count == last - first + 1 {
            destination = SelectionDestination(verse: first, endVerse: last)
        } else {
            // Legacy destinations represent one verse or a continuous range.
            destination = SelectionDestination(verse: selectedVerse, endVerse: nil)
        }
        let disjoint = destination.endVerse == nil && selection.count > 1 ? selection.sorted() : []
        // The native text view still has its preceding selection until the next
        // render. Save where the tap happened with the *new* set. Otherwise
        // relaunch before a scroll checkpoint treats the last tap as a jump.
        let edition = ChapterEdition(state)
        let epoch = app.scripturePositionEpoch(for: tabId, edition: edition)
        var position = positionReader.capture(nil)
        position?.selectedVerses = selection
        writeLocalSelectionDestination(destination, disjoint: disjoint)
        if let position, app.activeTab?.id == tabId, !state.compareMode,
           ChapterEdition(state) == edition, app.scriptureJumpRequest?.tabID != tabId {
            app.saveScripturePosition(tabId: tabId, edition: edition, position: position, expectedEpoch: epoch)
        }
        app.focusStudyVerse(selectedVerse, in: tabId, selectedVerses: selection.sorted())
        publishPresenterSelection(requestsFocus: true)
    }

    private func writeLocalSelectionDestination(_ destination: SelectionDestination, disjoint: [Int] = []) {
        let changed = SelectionDestination(state) != destination
        if changed { pendingSelectionDestination = destination }
        app.update(tabId, recordHistory: false) { tab in
            var reader = BibleState(tab.state)
            reader.verse = destination.verse
            reader.endVerse = destination.endVerse
            tab.state = reader.merged(into: tab.state)
            if disjoint.isEmpty || destination.verse == nil {
                tab.state.remove("nativeSelectedVerses")
            } else {
                var saved = JSObject()
                saved["passage"] = .string(JSString(chapterKey(reader)))
                saved["activeVerse"] = destination.verse.map { .number(Double($0)) }
                saved["verses"] = .array(disjoint.map { .number(Double($0)) })
                tab.state["nativeSelectedVerses"] = .object(saved)
            }
        }
        // A local click just wrote the location represented by these local
        // values. Keep its exact focus and nil scroll target through that write.
        storedSelectionScope = selectionScope
        scrollTargetScope = selectionScope
    }

    var selectedRows: [ChapterVerseRow] {
        let selected = selection
        return verses.filter { selected.contains($0.verseNum) }
    }

    /// "John 3:16", "John 3:16-18", "John 3:16-18, 21"
    func selectionLabel(_ st: BibleState) -> String {
        guard !selection.isEmpty else { return "" }
        let displayed = Set(selection.flatMap { PsalmSuperscription.readerVerseNumbers($0, bookId: st.bookId, chapter: st.chapter, textId: st.translation) })
        let runs = consecutiveVerseRuns(displayed).map { run in
            run.lowerBound == run.upperBound ? "\(run.lowerBound)" : "\(run.lowerBound)-\(run.upperBound)"
        }
        return "\(referenceChapterLabel(st)):\(runs.joined(separator: ", "))"
    }

    private func referenceChapterLabel(_ st: BibleState) -> String {
        if Reference.isHermasBook(st.bookId) {
            return Reference.readerChapterLabel(st.bookId, st.chapter, textId: st.translation)
        }
        return "\(Reference.bookName(st.bookId)) \(Reference.displayChapterString(st.bookId, st.chapter))"
    }

    /// Consecutive verse runs → tag spans.
    func selectionRanges(_ st: BibleState) -> [TagRange] {
        let spans = consecutiveVerseRuns(selection).map { (Double($0.lowerBound), Double($0.upperBound)) }
        return [TagRange(bookId: st.bookId, chapter: Double(st.chapter), spans: spans)]
    }

    func copySelection(_ st: BibleState, plain: Bool) {
        guard let text = selectionText(st, plain: plain) else { return }
        Clipboard.copy(text)
        if !plain { confirmSelectionCopy(.verses) }
    }

    private func selectionText(_ state: BibleState, plain: Bool = false) -> String? {
        let rows = selectedRows
        guard !rows.isEmpty else { return nil }
        let selection = shareSelection(state, rows: rows)
        if plain { return rows.map(selection.clipboard.body).joined(separator: " ") }
        return selection.formattedText
    }

    private func shareSelection(_ state: BibleState, rows: [ChapterVerseRow]) -> SharedVerseSelection {
        SharedVerseSelection(label: clipboardSelectionLabel(rows, textId: state.translation), rows: rows,
                             clipboard: app.verseClipboard(textId: state.translation, hiddenAnnotations: hiddenAnnotations))
    }

    @ViewBuilder private func selectedVerseExportActions(_ state: BibleState, onComplete: @escaping () -> Void = {}) -> some View {
        let rows = selectedRows
        if !rows.isEmpty {
            let selection = shareSelection(state, rows: rows)
            let links = consecutiveVerseRuns(self.selection).compactMap { run in
                DeepLink.nativeDevPassageURL(bookId: state.bookId, chapter: state.chapter, verse: run.lowerBound,
                                             endVerse: run.upperBound, textId: state.translation)?.absoluteString
            }
            if !links.isEmpty {
                Button(links.count == 1 ? "Copy Link" : "Copy Links", systemImage: "link") {
                    onComplete()
                    Clipboard.copy(links.joined(separator: "\n"))
                    AccessibilityNotification.Announcement(links.count == 1 ? "Verse link copied" : "Verse links copied").post()
                }
            }
            Button("Save Verses as Text…", systemImage: "square.and.arrow.down") {
                onComplete()
                NoteFileTransfer.export(selection.formattedText, suggestedName: selection.fileName,
                                        title: "Save Verses as Text", type: .plainText) { outcome in
                    if case .failed(let message) = outcome {
                        app.userMessage = "Could not save the verses. \(message)"
                    }
                }
            }
            ShareLink(item: selection, preview: SharePreview(selection.reference)) {
                Label("Share Verses…", systemImage: "square.and.arrow.up")
            }
        }
    }

    @discardableResult
    private func addNoteForSelection(_ state: BibleState, openEditor: Bool = true) -> String? {
        guard !selectedRows.isEmpty else { return nil }
        let links: [String] = selection.count > 1 ? selectionRanges(state).flatMap { range in
            (range.spans ?? []).compactMap { start, end in
                let firstVerse = Int(start)
                let lastVerse = Int(end)
                let numbers = firstVerse == lastVerse ? "\(firstVerse)" : "\(firstVerse)-\(lastVerse)"
                let label = "\(referenceChapterLabel(state)):\(numbers)"
                let destination = "berean://verse/\(range.bookId)/\(Int(range.chapter))/\(numbers)?text=\(state.translation)"
                guard DeepLink.parse(destination) != nil,
                      availableTexts.contains(where: { $0.id == state.translation }) else { return nil }
                return "[\(label)](\(destination))"
            }
        } : []
        let attachment = selectionRanges(state).flatMap { range in
            (range.spans ?? []).map { start, end in
                let prefix = "\(range.bookId).\(Int(range.chapter)).\(Int(start))"
                return start == end ? prefix : "\(prefix)-\(Int(end))"
            }
        }.joined(separator: ",")
        return app.newNote(verseRef: attachment,
                           textId: state.translation, title: selectionLabel(state), content: links.joined(separator: "\n\n"),
                           openEditor: openEditor)
    }

    #if os(iOS)
    /// iPhone Add Note: edit the new note inside the passage's verse sheet instead of a new Notes tab,
    /// so Back/Done return to the same reader, edition, selection and position (CC-08 / A12).
    private func addNoteInVerseSheet(_ state: BibleState) {
        guard let row = selectedRows.min(by: { $0.verseNum < $1.verseNum }),
              let id = addNoteForSelection(state, openEditor: false) else { return }
        verseSheetDetent = .large
        directVerseNoteID = id
        verseSheetPath = [.noteEditor(id)]
        tappedVerse = TappedVerse(row: row)
    }
    #endif

    private func selectionReference(_ state: BibleState) -> String {
        VerseClipboard.reference(clipboardSelectionLabel(selectedRows, textId: state.translation), textId: state.translation)
    }


    private func selectionCopyButton(_ action: CopyAction, state: BibleState) -> some View {
        let copied = copiedAction == action
        let title = action == .verses ? "Copy Verses" : "Copy Reference"
        let symbol = action == .verses ? "doc.on.doc" : "number"
        return Button {
            let text = action == .verses ? selectionText(state) : selectionReference(state)
            guard let text, !text.isEmpty else { return }
            Clipboard.copy(text)
            confirmSelectionCopy(action)
        } label: {
            Label(title, systemImage: copied ? "checkmark" : symbol)
                .foregroundStyle(copied ? Color.accentColor : Color.primary)
        }
        .accessibilityValue(copied ? "Copied" : "")
    }

    private func confirmSelectionCopy(_ action: CopyAction) {
        copiedAction = action
        copyFeedbackID = UUID()
        AccessibilityNotification.Announcement(action == .verses ? "Verses copied" : "Reference copied").post()
    }

    private func editionSelectionNotice(for st: BibleState) -> ScriptureEditionSelectionNotice? {
        guard app.activeTab?.id == tabId, !st.compareMode,
              let notice = app.scriptureEditionSelectionNotices[tabId],
              notice.session == app.currentSessionId, notice.target == ChapterEdition(st) else { return nil }
        return notice
    }

    @ViewBuilder private func selectionBar(_ st: BibleState, editionNotice: ScriptureEditionSelectionNotice?) -> some View {
        if !selection.isEmpty || editionNotice != nil {
            Group {
                if selection.isEmpty {
                    HStack(spacing: ReaderFloatingControls.actionSpacing) {
                        editionSelectionNoticeButton(editionNotice)
                        #if os(iOS)
                        readerDock?.goButton
                        #endif
                        clearSelectionButton
                    }
                } else {
                    #if os(iOS)
                    phoneSelectionActions(st, editionNotice: editionNotice)
                    #else
                    DeferredVerseActionContent {
                        AnyView(adaptiveVerseActions(st, editionNotice: editionNotice))
                    }
                    .popoverTip(editionNotice == nil ? VerseActionsTip() : nil, arrowEdge: .bottom)
                    .task { await HighlightTip.verseSelected.donate() }
                    #endif
                }
            }
                .padding(.horizontal, ReaderFloatingControls.surfaceHorizontalPadding)
                .padding(.vertical, ReaderFloatingControls.surfacePadding)
                #if os(macOS)
                .glassEffectCompat()
                #else
                .tint(.primary)
                .readerControlGlass()
                #endif
                .padding(.horizontal, 8)
                .padding(.bottom, ReaderFloatingControls.bottomPadding)
                #if os(macOS)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(selection.isEmpty ? "Verse Selection" : "Selected \(selectionLabel(st))")
                #endif
                .task(id: copyFeedbackID) {
                    guard copiedAction != nil else { return }
                    do {
                        try await Task.sleep(for: .seconds(1))
                        if !Task.isCancelled { copiedAction = nil }
                    } catch is CancellationError {
                        // A newer copy restarts the confirmation.
                    } catch {
                        copiedAction = nil
                    }
                }
                .onChange(of: selection) { copiedAction = nil }
                .onDisappear {
                    copiedAction = nil
                    shownEditionSelectionNotice = nil
                }
        }
    }

    @ViewBuilder private func editionSelectionNoticeButton(_ notice: ScriptureEditionSelectionNotice?) -> some View {
        if let notice {
            let presented = Binding(get: {
                shownEditionSelectionNotice == notice.id && editionSelectionNotice(for: state)?.id == notice.id
            }, set: { isPresented in
                if isPresented, editionSelectionNotice(for: state)?.id == notice.id {
                    shownEditionSelectionNotice = notice.id
                } else if shownEditionSelectionNotice == notice.id {
                    shownEditionSelectionNotice = nil
                }
            })
            Button {
                presented.wrappedValue.toggle()
            } label: {
                Text("\(notice.matched) of \(notice.total)")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .buttonStyle(VerseActionButtonStyle(width: max(54, ReaderFloatingControls.actionWidth)))
            .accessibilityLabel("\(notice.matched) of \(notice.total) selected verses match this chapter")
            .accessibilityHint("Shows how the selection carries across editions")
            .verseActionHelp("Selection across editions")
            .popover(isPresented: presented, arrowEdge: .top) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Selection across editions").font(.headline)
                    Text(notice.matched == 0
                         ? "None of the selected verses match this chapter."
                         : "Only the matching verses in this chapter are selected.")
                    Text("Switch back to \(textInfo(notice.source.text).short) before changing the selection to restore the original verses.")
                }
                .font(.callout)
                .frame(maxWidth: 260, alignment: .leading)
                .padding(14)
                .presentationCompactAdaptation(.popover)
                #if os(macOS)
                .onExitCommand { presented.wrappedValue = false }
                #endif
            }
        }
    }

    #if os(iOS)
    private func phoneSelectionActions(_ st: BibleState, editionNotice: ScriptureEditionSelectionNotice?) -> some View {
        let source = "\(selectionLabel(st)) · \(textInfo(st.translation).short)"
        return HStack(spacing: ReaderFloatingControls.actionSpacing) {
            selectionCopyButton(.verses, state: st)
                .buttonStyle(VerseActionButtonStyle())
                .accessibilityHint("Copy \(source) with reference")
            highlightMenu(st)
            readerDock?.goButton
            Menu {
                if let notice = editionNotice {
                    Text("\(notice.matched) of \(notice.total) verses match. Switch back to \(textInfo(notice.source.text).short) to restore the original selection.")
                }
                additionalVerseActions(st)
            } label: {
                IOSSelectionStudyLabel(source: source, partial: editionNotice != nil)
            }
            .modifier(VerseActionMenuChrome())
            clearSelectionButton
        }
        .fixedSize(horizontal: true, vertical: false)
    }
    #endif

    @ViewBuilder private func adaptiveVerseActions(_ st: BibleState, editionNotice: ScriptureEditionSelectionNotice?) -> some View {
        ViewThatFits(in: .horizontal) {
            verseActionRow(st, editionNotice: editionNotice)
            #if os(macOS)
            HStack(spacing: ReaderFloatingControls.actionSpacing) {
                primaryVerseActions(st)
                compactVerseMenu(st, includesTag: false)
                editionSelectionNoticeButton(editionNotice)
                clearSelectionButton
            }
            .fixedSize(horizontal: true, vertical: false)
            #endif
            HStack(spacing: ReaderFloatingControls.actionSpacing) {
                selectionCopyButton(.verses, state: st)
                    .buttonStyle(VerseActionButtonStyle())
                    .verseActionHelp("Copy with reference (⌘C)")
                highlightMenu(st).verseActionHelp("Highlight")
                compactVerseMenu(st)
                editionSelectionNoticeButton(editionNotice)
                clearSelectionButton
            }
            .fixedSize(horizontal: true, vertical: false)
            HStack(spacing: ReaderFloatingControls.actionSpacing) {
                Menu {
                    selectionCopyButton(.verses, state: st)
                    highlightMenu(st, iconOnly: false)
                    additionalVerseActions(st)
                } label: {
                    verseMenuLabel("Verse Actions", symbol: "ellipsis")
                }
                .modifier(VerseActionMenuChrome())
                .accessibilityLabel("Verse Actions")
                .verseActionHelp("Verse actions")
                editionSelectionNoticeButton(editionNotice)
                clearSelectionButton
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    @ViewBuilder private func primaryVerseActions(_ st: BibleState) -> some View {
        selectionCopyButton(.verses, state: st)
            .buttonStyle(VerseActionButtonStyle())
            .verseActionHelp("Copy with reference (⌘C)")
        highlightMenu(st).verseActionHelp("Highlight")
        Button("Tag Verses", systemImage: "tag") {
            tagging = (selectionRanges(st), selectionLabel(st), "verses")
        }
        .buttonStyle(VerseActionButtonStyle())
        .verseActionHelp("Tag verses")
    }

    private func verseActionRow(_ st: BibleState, editionNotice: ScriptureEditionSelectionNotice?) -> some View {
        HStack(spacing: ReaderFloatingControls.actionSpacing) {
            primaryVerseActions(st)
            #if os(macOS)
            Divider().frame(height: 16)
            selectionCopyButton(.reference, state: st)
                .buttonStyle(VerseActionButtonStyle())
                .help("Copy selected verse reference")
            Button("Add Note", systemImage: "square.and.pencil") {
                addNoteForSelection(st)
            }
            .buttonStyle(VerseActionButtonStyle())
            .help("Add note")
            Button("Cross References", systemImage: "arrow.triangle.branch") {
                openInspector("crossrefs", verse: selectedVerse ?? selection.min(), selectedVerses: selection.sorted())
            }
            .buttonStyle(VerseActionButtonStyle())
            .help("Cross references")
            if !selectedRows.isEmpty {
                compareSelectionButton
                    .buttonStyle(VerseActionButtonStyle())
                    .help("Compare selected verses")
                VerseActionPopover(title: "Export Selected Verses", symbol: "square.and.arrow.up", selection: selection,
                                   presented: versePopoverBinding(.export)) { close in
                    selectedVerseExportActions(st, onComplete: close)
                }
                .help("Save or share selected verses")
            }
            #else
            compactVerseMenu(st, includesTag: false)
            #endif
            Divider().frame(height: 16).padding(.horizontal, 3)
            editionSelectionNoticeButton(editionNotice)
            clearSelectionButton
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func compactVerseMenu(_ st: BibleState, includesTag: Bool = true) -> some View {
        Menu {
            additionalVerseActions(st, includesTag: includesTag)
        } label: {
            verseMenuLabel("More Verse Actions", symbol: "ellipsis")
        }
        .modifier(VerseActionMenuChrome())
        .accessibilityLabel("More Verse Actions")
        .verseActionHelp("More verse actions")
    }

    @ViewBuilder private func additionalVerseActions(_ st: BibleState, includesTag: Bool = true) -> some View {
        let rows = selectedRows
        #if os(iOS)
        if !rows.isEmpty {
            Section("\(selectionLabel(st)) · \(textInfo(st.translation).short)") {
                IOSSelectionStudyActions { tool in
                    let verses = rows.map(\.verseNum).sorted()
                    let focused = selectedVerse.flatMap { verses.contains($0) ? $0 : nil } ?? verses.first
                    app.showPassageStudy(tool, in: tabId, source: ChapterEdition(st), verse: focused, selected: verses)
                }
            }
        }
        #else
        selectionCopyButton(.reference, state: st)
        #endif
        if includesTag {
            Button("Tag Verses", systemImage: "tag") {
                tagging = (selectionRanges(st), selectionLabel(st), "verses")
            }
        }
        if !rows.isEmpty {
            Button("Add Note", systemImage: "square.and.pencil") {
                #if os(iOS)
                addNoteInVerseSheet(st)
                #else
                addNoteForSelection(st)
                #endif
            }
            #if os(macOS)
            Button("Cross References", systemImage: "arrow.triangle.branch") {
                openInspector("crossrefs", verse: selectedVerse ?? selection.min(), selectedVerses: selection.sorted())
            }
            #endif
            Button("Study Tools", systemImage: "books.vertical") { app.showStudyTools = true }
            compareSelectionButton
        }
        #if os(iOS)
        if rows.count == 1, let row = rows.first {
            Button("Open in New Tab", systemImage: "plus.square") {
                app.openScripture(bookId: row.bookId, chapter: row.chapter, verse: row.verseNum,
                                  textId: st.translation, intent: .newTab)
            }
        }
        Divider()
        selectionCopyButton(.reference, state: st)
        Menu("Share and Export", systemImage: "square.and.arrow.up") {
            selectedVerseExportActions(st)
        }
        #else
        selectedVerseExportActions(st)
        #endif
    }

    private var compareSelectionButton: some View {
        Button(selection.count == 1 ? "Compare This Verse" : "Compare Selected Verses",
               systemImage: "rectangle.split.2x1") {
            app.prepareCompareJump(in: tabId, edition: ChapterEdition(state))
            mutate { $0.compareMode = true }
        }
    }

    private func compareVerse(_ verse: ChapterVerseRow, in state: BibleState) {
        let passage = ResolvedPassage(textId: state.translation, bookId: verse.bookId, chapter: verse.chapter,
                                      verse: verse.verseNum, endVerse: nil)
        app.prepareCompareJump(in: tabId, edition: ChapterEdition(book: verse.bookId, chapter: verse.chapter, text: state.translation))
        mutate(passage: passage) {
            $0.verse = verse.verseNum
            $0.endVerse = nil
            $0.compareMode = true
        }
    }

    private func verseMenuLabel(_ title: String, symbol: String) -> some View {
        Image(systemName: symbol)
            .imageScale(.large)
            .modifier(VerseActionControlAppearance())
            .accessibilityLabel(title)
    }

    private var clearSelectionButton: some View {
        Button("Clear Selection", systemImage: "xmark") { VerseActionsTip().invalidate(reason: .actionPerformed); clearVerseSelection() }
            .buttonStyle(VerseActionButtonStyle())
            .accessibilityHint(selection.isEmpty ? "Dismisses the selection notice" : "Clears \(selectionLabel(state))")
            #if os(macOS)
            .keyboardShortcut(versePopover == nil && shownEditionSelectionNotice == nil ? .cancelAction : nil)
            .help("Clear selection (Esc)")
            #endif
    }

    private func clearVerseSelection() {
        selection = []
        anchor = nil
        selectedVerse = nil
        persistLocalSelection()
    }

    #if os(macOS)
    private func versePopoverBinding(_ target: VersePopover) -> Binding<Bool> {
        Binding(get: { versePopover == target }, set: { isPresented in
            if isPresented {
                versePopover = target
            } else if versePopover == target {
                versePopover = nil
            }
        })
    }
    #endif

    @ViewBuilder private func highlightMenu(_ st: BibleState, iconOnly: Bool = true) -> some View {
        highlightMenuBody(st, iconOnly: iconOnly)
            #if os(macOS)
            .popoverTip(iconOnly ? HighlightTip() : nil, arrowEdge: .bottom)
            #endif
            .simultaneousGesture(TapGesture().onEnded {
                HighlightTip().invalidate(reason: .actionPerformed)
                VerseActionsTip().invalidate(reason: .actionPerformed)
            })
    }

    @ViewBuilder private func highlightMenuBody(_ st: BibleState, iconOnly: Bool) -> some View {
        #if os(macOS)
        if iconOnly {
            VerseActionPopover(title: "Highlight", symbol: "highlighter", selection: selection,
                               presented: versePopoverBinding(.highlight)) { close in
                highlightActions(st, onComplete: close)
            }
        } else {
            Menu("Highlight", systemImage: "highlighter") { highlightActions(st) }
        }
        #else
        let menu = Menu {
            highlightActions(st)
        } label: {
            if iconOnly {
                verseMenuLabel("Highlight", symbol: "highlighter")
            } else {
                Label("Highlight", systemImage: "highlighter").labelStyle(.titleAndIcon)
            }
        }
        if iconOnly {
            menu.modifier(VerseActionMenuChrome())
        } else {
            menu
        }
        #endif
    }

    @ViewBuilder private func highlightActions(_ st: BibleState, onComplete: @escaping () -> Void = {}) -> some View {
        ForEach(highlightColors, id: \.self) { color in
            Button {
                onComplete()
                app.highlightVerses(selectedRows, color: color, textID: st.translation) {
                    copySelection(st, plain: false)
                }
            } label: { HighlightColorMenuLabel(color: color) }
        }
        if selectedRows.contains(where: { highlights[$0.verseNum]?.isEmpty == false }) {
            Divider()
            Button("Remove Highlights", systemImage: "eraser") {
                onComplete()
                app.removeVerseHighlights(selectedRows, textID: st.translation)
            }
        }
    }

    #if os(iOS)
    @State private var pinchFontSize: Double?
    @ScaledMetric(relativeTo: .body) private var scriptureTypeScale = 1.0

    private func chapterPullPreview(_ pull: ChapterPullCue, target: ChapterEdition, title: String) -> some View {
        let rows = app.readerChapterCache[target]?.rows
        let row = pull.direction < 0 ? rows?.last : rows?.first
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: pull.ready ? "checkmark.circle.fill" : (pull.direction < 0 ? "arrow.up.circle" : "arrow.down.circle"))
                .font(.title2).foregroundStyle(.tint)
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).lineLimit(2)
                if let row {
                    Text(chapterPreviewLine(row, target: target).body)
                        .font(.callout).lineLimit(2).truncationMode(pull.direction < 0 ? .head : .tail)
                }
                Text(pull.ready ? "Release to open" : "Keep pulling to open")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(.regularMaterial, in: .rect(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).stroke(.primary.opacity(0.1), lineWidth: 0.5) }
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        .frame(maxWidth: 380).padding(.horizontal, 16)
    }

    private func chapterPreviewLine(_ row: ChapterVerseRow, target: ChapterEdition) -> ChapterSwipeDeck.Line {
        let hidden = hiddenAnnotations
        let v = row.hidingTextAnnotations(hidden, textId: target.text)
        let text = VerseDisplay.text(v.text, tagged: v.textTagged, textId: target.text,
            replacerEnabled: app.wordReplacerEnabled, rules: app.wordReplacerRules,
            hideSuppliedWords: hidden.contains(AnnotationFilters.kjvaSuppliedWords))
        return ChapterSwipeDeck.Line(id: row.verseNum, label: row.readerVerseLabel, body: String(text.prefix(1800)))
    }

    private func chapterPreview(_ target: ChapterEdition, style: ReaderStyle) -> ChapterSwipeDeck.Page {
        let title = Reference.readerChapterLabel(target.book, target.chapter, textId: target.text)
        let rows = app.readerChapterCache[target]?.rows.prefix(14) ?? []
        let lines = rows.map { chapterPreviewLine($0, target: target) }
        let background = app.activeReaderTheme.map { ReaderTheme.color($0.palette(dark: colorScheme == .dark).bg) }
        return .init(title: title, lines: lines, style: style, background: background ?? Color(uiColor: .systemBackground))
    }

    func iosReader(_ st: BibleState, actionClearance: CGFloat) -> some View {
        let rv = readerVerses(st)
        let edition = ChapterEdition(st)
        let positionEpoch = app.scripturePositionEpoch(for: tabId, edition: edition)
        let workspaceID = app.currentSessionId
        let navigationVisit = app.navigationGestureVisit
        let ownsSwipe = {
            !chapterFindFocused && app.currentSessionId == workspaceID && app.activeTab?.id == tabId && app.activeTab?.tabType == .bible
                && !state.compareMode && ChapterEdition(state) == edition
                && app.scripturePositionEpoch(for: tabId, edition: edition) == positionEpoch
                && app.navigationGestureVisit == navigationVisit
        }
        var style = readerStyle(st)
        let baseSize = pinchFontSize ?? style.fontSize
        style.fontSize = baseSize * scriptureTypeScale
        return IOSChapterTextView(
            passageId: "\(st.translation)|\(st.bookId)|\(st.chapter)",
            header: ChapterMap.readerNumberingSummary(st.bookId, st.chapter, textId: st.translation),
            headerDetail: ChapterMap.readerNumberingNote(st.bookId, st.chapter, textId: st.translation),
            chapterTags: chapterTags.map { ($0.name, $0.color, $0.colorSlot) },
            chapterStudy: chapterStudy,
            verses: rv,
            style: style,
            baseFontSize: baseSize,
            selectedVerses: selection.union(tappedVerse.map { [$0.row.verseNum] } ?? []),
            selectionFocus: tappedVerse?.row.verseNum ?? selectedVerse,
            scrollTarget: scrollTarget,
            actionClearance: actionClearance,
            animateOutline: !reduceMotion && scenePhase == .active,
            scrollRevision: scrollRevision,
            positionEpoch: positionEpoch,
            navigationVisit: chapterFindFocused ? nil : navigationVisit,
            isNavigationVisitCurrent: { $0 == app.navigationGestureVisit },
            recentChapterArrival: {
                guard !chapterFindFocused, app.activeTab?.id == tabId,
                      let arrival = chapterSwipe.arrival,
                      arrival.accepts(app.navigationGestureVisit, at: CACurrentMediaTime()) else { return nil }
                return arrival.visit
            },
            continueChapterSwipe: { direction, visit in
                guard !chapterFindFocused, !state.compareMode, app.activeTab?.id == tabId,
                      chapterSwipe.arrival?.visit == visit, app.navigationGestureVisit == visit,
                      app.navigationPageCapture?.beginChapter() != false else { return }
                step(direction, via: .continuation(mounted: navigationVisit == visit))
            },
            positionReader: positionReader,
            onMount: { [weak app] reader in app?.liveScriptureReader = reader },
            restorePosition: { restoreReaderPosition(st) },
            historyRestore: historyRestore(for: st),
            isHistoryRestoreCurrent: {
                app.activeTab?.id == tabId && positionEpoch == app.scripturePositionEpoch(for: tabId, edition: edition)
                    && app.scriptureJumpRequest?.tabID != tabId
                    && isHistoryRestoreCurrent($0, for: st)
            },
            finishHistoryRestore: finishHistoryRestore,
            savePosition: { app.saveScripturePosition(tabId: tabId, edition: edition, position: $0, expectedEpoch: positionEpoch) },
            findQuery: chapterFindVisible ? chapterFindQuery : "",
            onFindRefresh: { query, current, total in
                guard chapterFindVisible, chapterFindQuery == query else { return }
                chapterFindResult = (current, total)
            },
            reference: { VerseClipboard.reference(copyRangeLabel(st, first: $0, last: $1), textId: st.translation) },
            wordAction: wordAction(st),
            onStrongs: { id, verse in showLexicon(id, verse: verse, from: ChapterEdition(st)) },
            onOpenStrongsTab: { id, verse in showLexicon(id, verse: verse, from: ChapterEdition(st), newTab: true) },
            onNotes: { openInspector("notes", verse: $0, from: ChapterEdition(st)) },
            onChapterNotes: openChapterStudy,
            onNumberingInfo: { numberingExplanation = ChapterMap.readerNumberingNote(st.bookId, st.chapter, textId: st.translation) },
            onCitations: { verse in
                openInspector("crossrefs", verse: verse, from: ChapterEdition(st), noteLinks: true)
            },
            onVerseTap: { verseClick($0, shift: false) },
            onTextSelection: { clearVerseSelection() },
            onVerseActions: { number in
                if let row = verses.first(where: { $0.verseNum == number }) {
                    tappedVerse = TappedVerse(row: row)
                }
            },
            onTagClick: { name, verse in
                let tags = verse.map { verseTags[$0] ?? [] } ?? chapterTags
                if let tag = tags.first(where: { $0.name == name }) {
                    tappedTag = TappedTag(tag: tag, verse: verse)
                }
            },
            onHighlight: { piece, color in highlightRange(piece.verse, piece.start, piece.end, color, st, rv) },
            onStep: { step($0) },
            canSwipeChapter: {
                ownsSwipe() && chapterNeighbors?.source == edition && chapterNeighbors?.destination($0) != nil
            },
            onChapterSwipe: { cue in
                guard let cue else { chapterSwipe.finish(commit: false, reduceMotion: reduceMotion); return }
                guard ownsSwipe(), let target = chapterNeighbors?.destination(cue.direction) else { return }
                if chapterSwipe.cue == nil, app.navigationPageCapture?.beginChapter() == false { return }
                chapterSwipe.update(cue, capture: {
                    guard let position = positionReader.capture(nil),
                          let image = app.navigationPageCapture?.capture() else { return nil }
                    return .init(image: image, visit: navigationVisit, position: position)
                }) {
                    chapterPreview(target, style: style)
                }
                chapterSwipe.loadIfEmpty {
                    _ = await app.readerChapter(target)
                    guard !Task.isCancelled, ownsSwipe() else { return nil }
                    return chapterPreview(target, style: style)
                }
                app.chapterSwipePreview = chapterSwipe
                app.exerciseNavigationGestureRaceIfRequested("chapter")
            },
            onChapterSwipeCommit: { direction in
                guard !chapterSwipe.completing else { return }
                guard ownsSwipe(), chapterSwipe.cue?.direction == direction else { chapterSwipe.reset(); return }
                chapterSwipe.finish(commit: true, reduceMotion: reduceMotion, isCurrent: { frame in
                    frame.visit == app.navigationGestureVisit && frame.position == positionReader.capture(nil)
                }) { [selection] in
                    guard ownsSwipe(), selection == self.selection else { return }
                    step(direction, via: .swipe)
                }
            },
            canPullChapter: { ownsSwipe() && pullDestination($0, from: st) != nil },
            onChapterPull: { pull in
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.2)) { chapterPull = pull }
            },
            onChapterPullCommit: { step($0, via: .pull) },
            onPinchPreview: { pinchFontSize = $0 },
            onPinchCommit: { size in
                if app.fontSize != size { app.fontSize = size }
                pinchFontSize = nil
            },
            onSearchText: { app.openSearch($0, returningTo: tabId) },
            onLexiconSearch: { app.openLexiconSearch($0, intent: .currentTab) },
            onBookSearch: { app.openBookSearch($0, bookId: st.bookId, textId: st.translation, returningTo: tabId) },
            bookName: Reference.bookName(st.bookId)
        )
        .sheet(item: $tappedVerse, onDismiss: {
            let action = afterVerseSheet.take(at: app.navigationGestureVisit)
            verseSheetCopyFeedback = nil
            verseSheetPath = []
            directVerseNoteID = nil
            verseSheetDetent = Self.verseSheetCompactDetent
            action?()
        }) { item in
            NavigationStack(path: $verseSheetPath) {
                verseSheetActions(item.row, st)
                .navigationTitle(item.row.readerReferenceLabel(textId: st.translation))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if !verseSheetIsEditingNote {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") {
                                guard !verseSheetIsEditingNote else { return }
                                tappedVerse = nil
                            }
                        }
                    }
                }
                .navigationDestination(for: VerseSheetPage.self) { page in
                    switch page {
                    case .notes:
                        VerseNotesView(bookId: item.row.bookId, chapter: item.row.chapter, verse: item.row.verseNum,
                                       textId: st.translation, editInSheet: { id, _ in verseSheetPath.append(.noteEditor(id)) })
                            .navigationTitle("Verse Notes")
                            .navigationBarTitleDisplayMode(.inline)
                    case .crossReferences:
                        CrossRefsView(bookId: item.row.bookId, chapter: item.row.chapter, verse: item.row.verseNum,
                                      textId: st.translation, sourceTabID: tabId, performDestination: finishVerseSheet)
                            .navigationTitle("Cross References")
                            .navigationBarTitleDisplayMode(.inline)
                    case .noteEditor(let id):
                        NoteDetailView(noteId: id, sourceTabID: tabId, performDestination: finishVerseSheet,
                                       returnFromSheet: {
                            // Only the currently displayed note owns this return route.
                            guard verseSheetPath.last == .noteEditor(id) else { return }
                            if directVerseNoteID == id { tappedVerse = nil }
                            else { verseSheetPath.removeLast() }
                        }, sheetReturnTitle: directVerseNoteID == id ? "Scripture" : "Verse Notes",
                           verseNoteOrigin: VerseNoteVisit(edition: ChapterEdition(st), verse: item.row.verseNum,
                                                         noteID: id, direct: directVerseNoteID == id))
                    }
                }
            }
            // Native sheet dismissal cannot ask the editor to flush or veto a
            // failed save. Use its guarded Back/Open in Notes actions instead.
            .interactiveDismissDisabled(verseSheetIsEditingNote)
            .presentationDetents([Self.verseSheetCompactDetent, .large], selection: $verseSheetDetent)
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $tappedTag) { item in
            NavigationStack {
                List { removeMenu(item.tag, bookId: st.bookId, chapter: st.chapter, verse: item.verse) }
                    .navigationTitle("#\(item.tag.name)")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { tappedTag = nil } } }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func verseSheetActions(_ row: ChapterVerseRow, _ st: BibleState) -> some View {
        List {
            Section("Highlight") { verseHighlightSwatches(row, st) }
            Section {
                HStack(spacing: 8) {
                    verseSheetShortcut("Notes", icon: "note.text", page: .notes)
                    verseSheetShortcut("Cross References", icon: "arrow.triangle.branch", page: .crossReferences)
                }
            }
            Section {
                verseActions(row, st, perform: finishVerseSheet)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    copy(row, st)
                    verseSheetCopyFeedback = UUID()
                    AccessibilityNotification.Announcement("Verse copied").post()
                } label: {
                    Label("Copy Verse", systemImage: verseSheetCopyFeedback == nil ? "doc.on.doc" : "checkmark")
                }
                .accessibilityValue(verseSheetCopyFeedback == nil ? "" : "Copied")
            }
        }
        .task(id: verseSheetCopyFeedback) {
            guard let feedback = verseSheetCopyFeedback else { return }
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled, verseSheetCopyFeedback == feedback else { return }
            verseSheetCopyFeedback = nil
        }
    }
    #endif

    @ToolbarContentBuilder
    func toolbar(_ st: BibleState) -> some ToolbarContent {
        // History Back / Forward live in the window toolbar beside the sidebar button (MacRootView), for every tab type.
        // The passage pill: ‹ Book Chapter · Text › — previous / next chapter around the passage navigator.
        #if os(macOS)
        if !st.compareMode {
            ToolbarItem(placement: .principal) {
                ControlGroup { passageControls(st) }
                    .controlGroupStyle(.navigation)
                    .popover(isPresented: $pickerShown, arrowEdge: .bottom) { picker(st, compact: false) }
                    .popover(isPresented: numberingInfoPresented, arrowEdge: .bottom) { numberingInfoPanel }
            }
        }
        #else
        if !st.compareMode {
            ToolbarItem(placement: .principal) {
                HStack(spacing: Self.readerBarSpacing) {
                    iosPassageControls(st)
                    trailingBarButtons(st)
                }
            }
        }
        #endif
        #if os(iOS)
        #else
        let hasText = st.compareMode || (loadedChapter == chapterKey(st) && !verses.isEmpty)
        ToolbarItemGroup(placement: .primaryAction) {
            Button("Scripture Display", systemImage: "textformat.size") {
                displayOptionsShown.toggle()
            }
            .clickableCursor()
            .help("Adjust Scripture font, spacing and width")
            .popover(isPresented: $displayOptionsShown, arrowEdge: .bottom) {
                Form {
                    ScriptureDisplayOptions()
                    if !st.compareMode, app.readerHasStrongs(in: strongsEditions) {
                        Section("Word Study") { wordLookupMenu(st) }
                    }
                    ScriptureAnnotationOptions()
                }
                    .formStyle(.grouped)
                    .frame(width: 360)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !st.compareMode, let target = editionAvailability?.counterpart(of: ChapterEdition(st)) {
                Toggle(isOn: Binding(get: { ChapterMap.isLxx(st.translation) }, set: { _ in
                    flipEdition(st, to: target)
                })) {
                    Label("LXX", systemImage: "arrow.left.arrow.right")
                }
                .clickableCursor()
                .help("Switch to \(textInfo(target.text).name)")
            }
        }
        if #available(macOS 26.0, *) { ToolbarSpacer(.fixed) }
        ToolbarItemGroup(placement: .primaryAction) {
            Toggle(isOn: Binding(get: { st.compareMode }, set: { app.setReaderCompareMode($0, in: tabId) })) { Label("Compare", systemImage: "rectangle.split.2x1") }
                .clickableCursor()
                .help("Compare texts side by side (⌥⌘C)")
            if app.readerHasStrongs(in: strongsEditions) {
                macWordButton(st)
            }
            Toggle(isOn: Binding(get: { st.rightPanelOpen }, set: { app.setReaderStudyPanelOpen($0, in: tabId) })) { Label("Study Panel", systemImage: "sidebar.trailing") }
                .clickableCursor()
                .help("Study panel: notes, lexicon, cross references (⌥⌘I)")
        }
        if #available(macOS 26.0, *) { ToolbarSpacer(.fixed) }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button("Tag Chapter", systemImage: "tag") {
                    let target = ChapterTagTarget(st)
                    tagging = (target.ranges, target.label, "chapter")
                }
                .disabled(!hasText)
                Divider()
                ChapterExportActions(state: st, tabId: tabId, hasText: hasText, shareChapter: { shareChapter(st) })
            } label: {
                Label("Chapter Actions", systemImage: "square.and.arrow.up")
            }
            .menuIndicator(.hidden)
            .clickableCursor()
            .help("Tag, copy, or share the chapter")
            .background { NativeShareAnchor(request: chapterShareRequest) }
        }
        #endif
    }

    #if os(macOS)
    private var isActiveMacReader: Bool {
        guard let tab = app.activeTab else { return false }
        return tab.id == tabId && tab.tabType == .bible
    }

    private func isCurrentMacPassage(_ rendered: BibleState) -> Bool {
        guard isActiveMacReader, let tab = app.activeTab else { return false }
        let current = BibleState(tab.state)
        return current.compareMode == rendered.compareMode && ChapterEdition(current) == ChapterEdition(rendered)
    }

    // Selection and scroll destinations are scoped to the tab even on the
    // first render, before onChange runs. Clear only ephemeral interactions.
    private func resetMacReaderInteraction() {
        dismissMacToolbarPopovers()
        cancelChapterShare()
        chapterStepTask?.cancel()
        chapterStepTask = nil
        chapterStepArrival = nil
        chapterPull = nil
        wordSession = nil
        pendingSelectionDestination = nil
        versePopover = nil
        separateStudy = nil
        tagging = nil
        copiedAction = nil
        shownEditionSelectionNotice = nil
        if chapterFindVisible { closeChapterFind() }
    }

    private func dismissMacToolbarPopovers() {
        pickerShown = false
        numberingExplanation = nil
        displayOptionsShown = false
    }

    private func cancelChapterShare() {
        chapterShareTask?.cancel()
        chapterShareTask = nil
        chapterShareGeneration = UUID()
        chapterShareRequest = nil
    }

    private func shareChapter(_ st: BibleState) {
        cancelChapterShare()
        let generation = chapterShareGeneration
        let edition = ChapterEdition(st)
        let hidden = hiddenAnnotations
        let replacer = app.wordReplacerEnabled
        let replacerKey = app.wordReplacerKey
        let label = Reference.readerChapterLabel(st.bookId, st.chapter, textId: st.translation)
        let chapter = SharedScriptureChapter(label: label, bookId: st.bookId, chapter: st.chapter,
                                            bible: app.bible,
                                            clipboard: app.verseClipboard(textId: st.translation, hiddenAnnotations: hidden))
        chapterShareTask = Task {
            do {
                let text = try await chapter.formattedText()
                guard !Task.isCancelled, generation == chapterShareGeneration,
                      app.activeTab?.id == tabId, ChapterEdition(state) == edition,
                      hiddenAnnotations == hidden, app.wordReplacerEnabled == replacer, app.wordReplacerKey == replacerKey else { return }
                chapterShareRequest = NativeShareRequest(text: text)
                chapterShareTask = nil
            } catch {
                guard !Task.isCancelled, generation == chapterShareGeneration,
                      app.activeTab?.id == tabId, ChapterEdition(state) == edition else { return }
                chapterShareTask = nil
                app.userMessage = "This chapter has no text to share."
            }
        }
    }
    #endif

    private var numberingInfoPresented: Binding<Bool> {
        Binding(get: { numberingExplanation != nil }, set: { if !$0 { numberingExplanation = nil } })
    }

    private var numberingInfoPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Septuagint Numbering").font(.headline)
            Text(numberingExplanation ?? "").font(.body).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Done") { numberingExplanation = nil }
            }
        }
        .padding(20)
        .frame(width: 320)
    }

    private func flipEdition(_ state: BibleState, to target: ChapterEdition) {
        let source = ChapterEdition(state)
        let preferred = selectedVerse.flatMap { selection.contains($0) ? $0 : nil } ?? selection.min()
        app.switchChapterEdition(in: tabId, from: source, to: target, position: positionReader.capture(preferred),
                                 selected: ReaderEditionSelection(verses: selection, active: selectedVerse))
    }

    @ViewBuilder private func passageControls(_ st: BibleState) -> some View {
        Button { step(-1) } label: { passageArrow("Previous Chapter", "chevron.backward") }
            .keyboardShortcut(.leftArrow, modifiers: [.command, .option]).help("Previous chapter (⌥⌘←)")
            #if os(macOS)
            .clickableCursor(canStep(-1, from: st))
            #endif
            .disabled(!canStep(-1, from: st))
        passagePickerButton(st)
        Button { step(1) } label: { passageArrow("Next Chapter", "chevron.forward") }
            .keyboardShortcut(.rightArrow, modifiers: [.command, .option]).help("Next chapter (⌥⌘→)")
            #if os(macOS)
            .clickableCursor(canStep(1, from: st))
            #endif
            .disabled(!canStep(1, from: st))
    }

    private func passagePickerButton(_ st: BibleState) -> some View {
        Button { pickerShown.toggle() } label: {
            #if os(iOS)
            let title = Text(Reference.phonePassageTitle(st.bookId, st.chapter, textId: st.translation))
                .font(.subheadline.weight(.semibold))
            // The edition-switch button carries LXX when present, leaving the
            // full two-line title for the passage and its chapter number.
            let needsEditionLabel = ChapterMap.isLxx(st.translation) && !st.compareMode
                && editionAvailability?.counterpart(of: ChapterEdition(st)) == nil
            let edition = Text(needsEditionLabel ? " LXX" : "")
                .font(.caption2.weight(.medium)).foregroundColor(.secondary)
            Text("\(title)\(edition)")
                .lineLimit(2)
                .minimumScaleFactor(0.84)
                .truncationMode(.middle)
                .multilineTextAlignment(.center)
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
            #else
            HStack(spacing: 5) {
                Text(Reference.readerChapterLabel(st.bookId, st.chapter, textId: st.translation))
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Text(textInfo(st.translation).short)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            #endif
        }
        #if os(macOS)
        .clickableCursor()
        #endif
        .accessibilityLabel("\(Reference.readerChapterLabel(st.bookId, st.chapter, textId: st.translation)), \(textInfo(st.translation).name). Choose passage or text")
        .help("Choose book, chapter or text — search every text or see history")
    }

    @ViewBuilder private func passageArrow(_ title: String, _ symbol: String) -> some View {
        #if os(iOS)
        Label(title, systemImage: symbol)
            .labelStyle(.iconOnly)
            .font(.body.weight(.semibold))
            .frame(width: 44, height: 44)
            .contentShape(.rect)
        #else
        Label(title, systemImage: symbol)
        #endif
    }

    func picker(_ st: BibleState, compact: Bool) -> some View {
        PassagePicker(textId: st.translation, currentBook: st.bookId, currentChapter: st.chapter, onPick: { passage in
            #if os(macOS)
            guard isCurrentMacPassage(st) else { return }
            pickerShown = false
            #endif
            mutate(passage: passage) {
                $0.translation = passage.textId
                $0.bookId = passage.bookId
                $0.chapter = passage.chapter
                $0.verse = passage.verse
                $0.endVerse = passage.endVerse
            }
            #if os(iOS)
            pickerShown = false
            #endif
        }, compact: compact, onPreview: compact ? { passage in
            mutate(passage: passage) {
                $0.translation = passage.textId
                $0.bookId = passage.bookId
                $0.chapter = passage.chapter
                $0.verse = nil
                $0.endVerse = nil
            }
        } : nil)
    }

    func mutate(recordHistory: Bool = true, capturePreview: Bool = true, passage: ResolvedPassage? = nil, _ f: (inout BibleState) -> Void) {
        var visited: BibleState?
        app.update(tabId, recordHistory: recordHistory, capturePreview: capturePreview) { t in
            let before = BibleState(t.state)
            var s = before; f(&s)
            t.state = s.merged(into: t.state)
            if let passage { t.state["nativeSelectedVerses"] = passage.savedSelection }
            let moved = s.bookId != before.bookId || s.chapter != before.chapter
                || s.translation != before.translation || s.verse != before.verse || s.endVerse != before.endVerse
            if moved || passage != nil {
                t.title = Reference.readerChapterLabel(s.bookId, s.chapter, textId: s.translation)
            }
            if recordHistory && moved { visited = s }
        }
        if let passage {
            if let tab = app.findTab(tabId) {
                // A picker/Go destination is navigation, unlike selecting a
                // verse in place. Stage it before a lifecycle save or restore.
                let edition = ChapterEdition(BibleState(tab.state))
                if passage.verse != nil {
                    app.requestScriptureJump(in: tabId, to: edition)
                } else {
                    app.requestScriptureOpening(in: tabId, to: edition)
                }
            }
            app.recordRecent(textId: passage.textId, bookId: passage.bookId, chapter: passage.chapter,
                             verse: passage.verse, endVerse: passage.endVerse, verseGroups: passage.verseGroups)
        } else if let v = visited { app.recordRecent(textId: v.translation, bookId: v.bookId, chapter: v.chapter, verse: v.verse, endVerse: v.endVerse) }
    }

    /// Previous / next chapter by the chapters the book really has (prologue chapter 0, gaps, Hermas numbering), then the
    /// neighbouring book — like bibleNav.ts getPrev/NextChapterRef, generalised from the actual chapter list.
    private enum ChapterStepSource: Equatable {
        case control, pull, swipe, continuation(mounted: Bool)
    }

    private func step(_ delta: Int, via origin: ChapterStepSource = .control) {
        let fromPull = origin == .pull
        let feedbackOnCommit = origin == .control || fromPull
        let capturePosition = origin != .continuation(mounted: false)
        chapterStepTask?.cancel()
        guard let source = app.findTab(tabId), app.activeTab?.id == tabId else { return }
        let reader = BibleState(source.state)
        guard canStep(delta, from: reader) else { return }
        let sourceEdition = ChapterEdition(reader)
        let workspaceID = app.currentSessionId
        let generation = app.navigationGestureGeneration
        let positionEpoch = app.scripturePositionEpoch(for: tabId, edition: sourceEdition)
        #if os(iOS)
        let frame = origin == .swipe ? chapterSwipe.sourceFrame : nil
        #endif
        func arrive(_ target: ChapterEdition) {
            guard !Task.isCancelled, app.currentSessionId == workspaceID,
                  app.navigationGestureGeneration == generation,
                  reader.compareMode || app.scripturePositionEpoch(for: tabId, edition: sourceEdition) == positionEpoch,
                  let current = app.activeTab, current.id == source.id else { return }
            let destination = BibleState(current.state)
            guard ChapterEdition(destination) == ChapterEdition(reader),
                  destination.compareMode == reader.compareMode,
                  destination.verse == reader.verse, destination.endVerse == reader.endVerse,
                  current.state["nativeSelectedVerses"] == source.state["nativeSelectedVerses"] else { return }
            let position = capturePosition && !reader.compareMode ? positionReader.capture(nil) : nil
            if let position {
                app.saveScripturePosition(tabId: tabId, edition: sourceEdition, position: position, expectedEpoch: positionEpoch)
            }
            let atEnd = fromPull && delta < 0
            chapterStepArrival = reader.compareMode ? ChapterStepArrival(chapter: target, atEnd: atEnd) : nil
            // A rapid follow-up may still display the preceding chapter. Never photograph it for the next visit.
            func changeChapter() {
                mutate(capturePreview: capturePosition) {
                    $0.bookId = target.book; $0.chapter = target.chapter; $0.verse = nil; $0.endVerse = nil
                }
            }
            #if os(iOS)
            chapterSwipe.withHistorySource(frame, for: app.navigationGestureVisit, position: position, perform: changeChapter)
            #else
            changeChapter()
            #endif
            if !reader.compareMode {
                app.requestScriptureOpening(in: tabId, to: target, atEnd: atEnd)
                applyPassageSelection(state, restoringReader: true)
            }
            #if os(iOS)
            if !fromPull && !feedbackOnCommit {
                chapterSwipe.arrival = ChapterSwipeArrival(visit: app.navigationGestureVisit, time: CACurrentMediaTime())
            }
            if !fromPull && feedbackOnCommit { readerNavigationFeedback() }
            #endif
        }
        #if os(iOS)
        // A warm flick already has both the destination and its rendered rows.
        // Commit before another touch can arrive and while the outgoing image
        // still belongs to this chapter. Cold loads retain the visit checks below.
        if !feedbackOnCommit, !reader.compareMode, let neighbors = chapterNeighbors,
           neighbors.source == sourceEdition, let target = neighbors.destination(delta),
           app.readerChapterCache[target] != nil {
            arrive(target)
            return
        }
        #endif
        chapterStepTask = Task {
            let neighbors: AdjacentChapters
            if let chapterNeighbors, chapterNeighbors.source == sourceEdition {
                neighbors = chapterNeighbors
            } else {
                neighbors = await app.adjacentChapters(to: sourceEdition)
            }
            guard let target = neighbors.destination(delta) else { return }
            // Keep the outgoing passage visible until the replacement is ready.
            if !reader.compareMode { _ = await app.readerChapter(target) }
            arrive(target)
        }
    }

    #if os(iOS)
    private func finishVerseSheet(_ action: @escaping () -> Void) {
        guard tappedVerse != nil, app.activeTab?.tabType == .bible,
              afterVerseSheet.enqueue(from: tabId, visit: app.navigationGestureVisit, action: action) else { return }
        tappedVerse = nil
    }

    private func verseSheetShortcut(_ title: String, icon: String, page: VerseSheetPage) -> some View {
        Button {
            verseSheetDetent = .large
            verseSheetPath.append(page)
        } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
    }

    private func verseHighlightSwatches(_ verse: ChapterVerseRow, _ state: BibleState) -> some View {
        let marks = highlights[verse.verseNum] ?? []
        let current = marks.last { $0.startChar == nil && $0.startWord == nil }?.color
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 0)], spacing: 4) {
            ForEach(highlightColors, id: \.self) { color in
                Button {
                    app.highlightVerses([verse], color: color, textID: state.translation) { copy(verse, state) }
                } label: {
                    Circle()
                        .fill(Color.highlight(color).opacity(0.72))
                        .frame(width: 26, height: 26)
                        .overlay {
                            if current == color {
                                Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.black)
                            }
                        }
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.interactivePlain)
                .accessibilityLabel("\(color.capitalized) highlight")
                .accessibilityAddTraits(current == color ? .isSelected : [])
            }
            Button {
                app.removeVerseHighlights([verse], textID: state.translation)
            } label: {
                Image(systemName: "eraser")
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.interactivePlain)
            .disabled(marks.isEmpty)
            .accessibilityLabel("Remove highlights")
        }
    }

    /// The iPhone verse sheet's actions below the highlight palette.
    @ViewBuilder func verseActions(_ v: ChapterVerseRow, _ st: BibleState,
                                    perform: @escaping (@escaping () -> Void) -> Void = { $0() }) -> some View {
        let label = v.readerReferenceLabel(textId: st.translation)
        ShareLink(item: verseWithReference(v, st)) {
            Label("Share Verse…", systemImage: "square.and.arrow.up")
        }
        Button("Copy Reference", systemImage: "number") {
            perform { Clipboard.copy(VerseClipboard.reference(label, textId: st.translation)) }
        }
        Button("Tag Verse…") {
            perform {
                tagging = ([TagRange(bookId: v.bookId, chapter: Double(v.chapter), spans: [(Double(v.verseNum), Double(v.verseNum))])], label, "verses")
            }
        }
        Button("Tag Chapter…") {
            perform {
                tagging = ([TagRange(bookId: v.bookId, chapter: Double(v.chapter), whole: true)], Reference.readerChapterLabel(v.bookId, v.chapter, textId: st.translation), "chapter")
            }
        }
        Button("Add Note") {
            // Stay in the verse sheet: edit the new note here rather than opening a Notes tab (CC-08).
            if let id = app.newNote(verseRef: "\(v.bookId).\(v.chapter).\(v.verseNum)", textId: st.translation, openEditor: false) {
                verseSheetDetent = .large
                directVerseNoteID = id
                verseSheetPath.append(.noteEditor(id))
            }
        }
        Button("Compare This Verse") { perform { compareVerse(v, in: st) } }
        Button("Open in New Tab") { perform { app.openScripture(bookId: v.bookId, chapter: v.chapter, verse: v.verseNum, textId: st.translation, intent: .newTab) } }
    }
    #endif

    /// A chip's menu: remove the tag group(s) that cover this verse (or chapter).
    @ViewBuilder func removeMenu(_ tag: TagLite, bookId: String, chapter: Int, verse: Int?) -> some View {
        ForEach(tagMembers(tag.id, bookId: bookId, chapter: chapter, verse: verse)) { m in
            Button("Remove “\(m.label)” from #\(tag.name)", role: .destructive) { app.attempt("Couldn’t remove the verse from the tag") { try app.verseTags?.removeMember(m.memberId) } }
        }
        Button("Search #\(tag.name)") { app.openSearch("#\(tag.name)", intent: .currentTab) }
    }

    private func tagMembers(_ id: String, bookId: String, chapter: Int, verse: Int?) -> [TagMemberDetail] {
        let addresses = Set(PassageAliases.annotationChapters(bookId, chapter: chapter, from: "kjva", to: "kjva"))
        func matches(_ bookId: String, _ chapter: Int) -> Bool {
            addresses.contains(PassageAliases.Chapter(bookId: bookId, chapter: chapter))
        }
        return ((try? app.verseTags?.members([id])) ?? []).filter { member in
            if let verse {
                return member.verses.contains { $0.verse == verse && matches($0.bookId, $0.chapter) }
            }
            return member.wholeChapters.contains { matches($0.bookId, $0.chapter) }
        }
    }

    func showLexicon(_ id: String, verse: Int?, from origin: ChapterEdition? = nil, newTab: Bool = false) {
        guard let tab = app.activeTab, tab.id == tabId, tab.tabType == .bible, !id.isEmpty else { return }
        let reader = BibleState(tab.state)
        let source = ChapterEdition(reader)
        guard !reader.compareMode, origin == nil || origin == source else { return }
        app.recordStudyStrongsLookup(id, from: source, verse: verse)
        if newTab {
            app.openLexicon(id, from: tab, intent: .newTab)
            return
        }
        let selected = verse.map { selection.contains($0) ? selection.sorted() : [$0] } ?? []
        #if os(macOS)
        if let preview = app.studyPreviewIfNeeded(.lexicon, in: tabId, source: source, verse: verse,
                                                   selected: selected, word: id) {
            separateStudy = preview
            return
        }
        #endif
        app.inspectStrongs(id, in: tabId, textId: source.text, bookId: source.book, chapter: source.chapter,
                           verse: verse, readerSelection: selected)
    }

    func openInspector(_ tab: String, verse: Int? = nil, selectedVerses: [Int] = [], from origin: ChapterEdition? = nil,
                       noteLinks: Bool = false) {
        guard let tool = InspectorTool(rawValue: tab), app.activeTab?.id == tabId else { return }
        let reader = state
        let source = ChapterEdition(reader)
        guard !reader.compareMode, origin == nil || origin == source else { return }
        #if os(macOS)
        if let preview = app.studyPreviewIfNeeded(tool, in: tabId, source: source, verse: verse, selected: selectedVerses) {
            if noteLinks { preview.referenceSource = "notes" }
            separateStudy = preview
            return
        }
        #endif
        if noteLinks {
            crossRefSource = "notes"
            app.studyPaneState(for: tabId).visit.references.source = "notes"
        }
        app.showPassageStudy(tool, in: tabId, source: source, verse: verse, selected: selectedVerses)
    }

    private var hideKJVASuppliedWords: Bool {
        hiddenAnnotations.contains(AnnotationFilters.kjvaSuppliedWords)
    }

    private func copyRangeLabel(_ state: BibleState, first: Int, last: Int) -> String {
        ResolvedPassage(textId: state.translation, bookId: state.bookId, chapter: state.chapter,
                        verse: first, endVerse: last).label
    }

    private func verseWithReference(_ verse: ChapterVerseRow, _ state: BibleState) -> String {
        let clipboard = app.verseClipboard(textId: state.translation, hiddenAnnotations: hiddenAnnotations)
        return clipboard.passage(verse.readerReferenceLabel(textId: state.translation), rows: [verse])
    }

    func copy(_ verse: ChapterVerseRow, _ state: BibleState) {
        Clipboard.copy(verseWithReference(verse, state))
    }
}

let highlightColors = ["yellow", "red", "green", "blue", "purple"]

/// Native menus flatten template symbols to monochrome on iPhone. Supply an
/// original-colour symbol so the swatch remains visible alongside its name.
struct HighlightColorMenuLabel: View {
    let color: String
    var selected = false

    var body: some View {
        Label {
            Text(color.capitalized)
        } icon: {
            #if os(iOS)
            if let image = UIImage(systemName: selected ? "checkmark.circle.fill" : "circle.fill")?
                .withTintColor(UIColor(Color.highlight(color)), renderingMode: .alwaysOriginal) {
                Image(uiImage: image)
            }
            #else
            Image(systemName: selected ? "checkmark.circle.fill" : "circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.highlight(color))
            #endif
        }
    }
}

extension Color {
    static func highlight(_ name: String) -> Color {
        switch name {
        case "red": return .red
        case "green": return .green
        case "blue": return .blue
        case "purple": return .purple
        case "orange": return .orange
        // Existing notes can carry the additional color names from the web editor.
        case "amber": return Color(red: 251 / 255, green: 191 / 255, blue: 36 / 255)
        case "rose": return Color(red: 251 / 255, green: 113 / 255, blue: 133 / 255)
        case "pink": return Color(red: 244 / 255, green: 114 / 255, blue: 182 / 255)
        case "violet": return Color(red: 167 / 255, green: 139 / 255, blue: 250 / 255)
        case "indigo": return Color(red: 129 / 255, green: 140 / 255, blue: 248 / 255)
        case "sky": return Color(red: 56 / 255, green: 189 / 255, blue: 248 / 255)
        case "cyan": return Color(red: 34 / 255, green: 211 / 255, blue: 238 / 255)
        case "teal": return Color(red: 45 / 255, green: 212 / 255, blue: 191 / 255)
        case "lime": return Color(red: 163 / 255, green: 230 / 255, blue: 53 / 255)
        default: return .yellow
        }
    }
}

private func displayedHighlightRanges(_ highlights: [Highlight], words: [String], original: String) -> [ReaderVerse.Mark] {
    var offset = 0
    let originalWords = original.components(separatedBy: " ")
    let bounds = originalWords.map { word in
        let start = offset
        offset += word.utf16.count + 1
        return start..<(offset - 1)
    }
    let shown = words.joined(separator: " ")
    return highlights.compactMap { highlight in
        let start: Int
        let end: Int
        if let startChar = highlight.startChar, let endChar = highlight.endChar {
            start = startChar
            end = endChar
        } else {
            guard let startWord = highlight.startWord, bounds.indices.contains(startWord) else { return nil }
            let endWord = min(highlight.endWord ?? startWord, bounds.count - 1)
            guard endWord >= startWord else { return nil }
            start = bounds[startWord].lowerBound
            end = bounds[endWord].upperBound
        }
        let mapped = OffsetMap.originalToDisplay(display: shown, original: original, offsets: [start, end])
        guard mapped[0] < mapped[1] else { return nil }
        return .init(start: mapped[0], end: mapped[1], color: highlight.color)
    }
}

struct VerseRowView: View {
    let row: ChapterVerseRow
    let textId: String
    let showStrongs: Bool
    var highlights: [Highlight] = []
    var fontSize: Double = 16
    var lineSpacing: CGFloat = 5
    var replacer = true
    var rules: [WordReplacerRule] = []
    var family = "system"
    var hideSuppliedWords = false
    var originalText: String?
    @AppStorage("showRedLetters") private var showRedLetters = true

    var body: some View {
        let text = attributed
        Group {
            #if os(macOS)
            if text.runs.contains(where: { $0.link != nil }) {
                ReferenceLinkText(text: text)
            } else {
                Text(text).textSelection(.enabled)
            }
            #else
            Text(text).textSelection(.enabled)
            #endif
        }
            .font(ScriptureFont.font(family, size: fontSize))
            .lineSpacing(lineSpacing)
            .padding(.vertical, 2)
    }

    private func markedText(_ shown: String, wholeTint: Color?) -> AttributedString {
        var text = AttributedString(shown)
        text.backgroundColor = wholeTint
        let words = shown.components(separatedBy: " ")
        for mark in displayedHighlightRanges(highlights, words: words, original: originalText ?? row.text) {
            guard let range = Range(NSRange(location: mark.start, length: mark.end - mark.start), in: shown),
                  let lower = AttributedString.Index(range.lowerBound, within: text),
                  let upper = AttributedString.Index(range.upperBound, within: text) else { continue }
            text[lower..<upper].backgroundColor = Color.highlight(mark.color).opacity(0.35)
        }
        return text
    }

    var attributed: AttributedString {
        var out = AttributedString()
        if let title = row.title, !title.isEmpty {
            var t = AttributedString(title.replacingOccurrences(of: "\n", with: " ") + "\n")
            t.font = ScriptureFont.font(family, size: fontSize * 0.92).italic()
            t.foregroundColor = .secondary
            out = t + out
        }
        let wholeTint = highlights.last { $0.startChar == nil && $0.startWord == nil }.map { Color.highlight($0.color).opacity(0.22) }
        guard let tagged = row.textTagged, !tagged.isEmpty, textId == "kjva" || textId == "lxx" else {
            let shown = VerseDisplay.text(row.text, tagged: nil, textId: textId, replacerEnabled: replacer, rules: rules)
            return out + markedText(shown, wholeTint: wholeTint)
        }
        let rendered = VerseDisplay.renderTokens(row.text, tagged: tagged, textId: textId, replacerEnabled: replacer, rules: rules,
                                                 hideSuppliedWords: hideSuppliedWords)
        let words: [(String, Bool, Bool, [String])] = rendered.map { t in
            let nums: [String] = { switch t.strongs { case .none: return []; case .one(let s): return [s]; case .many(let a): return a } }()
            return (t.word, t.isItalic, t.isRedLetter, nums)
        }
        let ranges = displayedHighlightRanges(highlights, words: words.map(\.0), original: originalText ?? row.text)
        var pos = 0
        for (i, w) in words.enumerated() {
            if i > 0 {
                var space = AttributedString(" ")
                space.backgroundColor = ranges.last { $0.start <= pos && pos < $0.end }.map { Color.highlight($0.color).opacity(0.35) } ?? wholeTint
                out += space
                pos += 1
            }
            let units = Array(w.0.utf16)
            var k = 0
            while k < units.count {
                let p = pos + k
                let hit = ranges.last { $0.start <= p && p < $0.end }
                var j = k + 1
                while j < units.count, (ranges.last { $0.start <= pos + j && pos + j < $0.end })?.color == hit?.color { j += 1 }
                var a = AttributedString(String(decoding: units[k..<j], as: UTF16.self))
                if w.1 { a.font = ScriptureFont.font(family, size: fontSize).italic() }
                if w.2 && showRedLetters { a.foregroundColor = .red }
                a.backgroundColor = hit.map { Color.highlight($0.color).opacity(0.35) } ?? wholeTint
                out += a
                k = j
            }
            pos += units.count
            if showStrongs && !w.3.isEmpty {
                for n in w.3 {
                    let id = n.trimmingCharacters(in: CharacterSet(charactersIn: "()"))
                    var chip = AttributedString("\u{202F}" + id)
                    chip.font = .system(.caption2, design: .rounded)
                    chip.foregroundColor = .secondary
                    chip.baselineOffset = 6
                    chip.link = URL(string: "strongs:\(id)")
                    out += chip
                }
            }
        }
        return out
    }
}

extension View {
    /// Liquid Glass capsule on current systems.
    func glassEffectCompat(interactive: Bool = false, backingOpacity: Double = 0) -> some View {
        modifier(ReaderGlassCapsule(interactive: interactive, backingOpacity: backingOpacity))
    }

    /// Shield just the control. Verse text can scroll behind the spaces between
    /// buttons, including in Compare and when Find is open over a selection.
    func readerControlGlass() -> some View {
        #if os(iOS)
        glassEffectCompat(interactive: true, backingOpacity: ReaderFloatingControls.readerBackingOpacity)
        #else
        glassEffectCompat(interactive: true)
        #endif
    }

    /// macOS: the passage pill and text button already say where the reader is, so the window title is kept for the
    /// Window menu / Mission Control but not drawn in the toolbar (as in the existing app's toolbar).
    @ViewBuilder func navigationSubtitleCompat(_ s: String) -> some View {
        #if os(macOS)
        self.navigationSubtitle(s).toolbar(removing: .title)
        #else
        self
        #endif
    }
}

#if os(iOS)
@MainActor func readerNavigationFeedback() {
    guard UserLibrary.defaults.object(forKey: "berean.haptics.enabled") as? Bool ?? true else { return }
    UISelectionFeedbackGenerator().selectionChanged()
}
#endif

enum Clipboard {
    static func copy(_ s: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string)
        #else
        UIPasteboard.general.string = s
        #endif
    }
}

extension ScriptureView {
    func readerVerses(_ st: BibleState) -> [ReaderVerse] {
        let rules = app.wordReplacerEnabled ? app.wordReplacerRules : []
        let hidden = hiddenAnnotations
        let hideSuppliedWords = hidden.contains(AnnotationFilters.kjvaSuppliedWords)
        // Resolve the active chapter once, not once per annotation per verse.
        guard let chapter = app.readerPresentation(ChapterEdition(st)) else { return [] }
        return chapter.rows.map { original in
            let v = original.hidingTextAnnotations(hidden, textId: st.translation)
            var words: [ReaderVerse.Word]
            if let tagged = v.textTagged, !tagged.isEmpty, st.translation == "kjva" || st.translation == "lxx" {
                words = VerseDisplay.renderTokens(v.text, tagged: tagged, textId: st.translation, replacerEnabled: app.wordReplacerEnabled, rules: rules,
                                                  hideSuppliedWords: hideSuppliedWords).map { t in
                    let nums: [String] = { switch t.strongs { case .none: return []; case .one(let s): return [s]; case .many(let a): return a } }()
                    return .init(text: t.word, italic: t.isItalic, red: t.isRedLetter, strongs: nums)
                }
            } else {
                let plain = VerseDisplay.text(v.text, tagged: nil, textId: st.translation, replacerEnabled: app.wordReplacerEnabled, rules: rules)
                words = plain.split(separator: " ", omittingEmptySubsequences: false).map { .init(text: String($0), italic: false, red: false, strongs: []) }
            }
            let marks = displayedHighlightRanges(chapter.highlights[v.verseNum] ?? [], words: words.map(\.text), original: original.text)
            // Mac only, as the original (the iPhone reader uses body taps for verse selection).
            #if os(macOS)
            let idiomsOn = app.idiomHighlightEnabled
            #else
            let idiomsOn = false
            #endif
            let idiomSpans: [ReaderVerse.IdiomSpan] = idiomsOn
                ? app.idiomMatcher.matches(in: words.map(\.text).joined(separator: " ")).map {
                    .init(start: $0.range.location, end: NSMaxRange($0.range), id: $0.idiomId, meaning: $0.meaning) }
                : []
            let whole = chapter.highlights[v.verseNum]?.last { $0.startChar == nil && $0.startWord == nil }
            var rendered = ReaderVerse(verse: v.verseNum, title: v.title, words: words, marks: marks, tint: whole?.color, noteCount: chapter.attachments[v.verseNum]?.count ?? 0,
                                       tags: (chapter.verseTags[v.verseNum] ?? []).map { ($0.name, $0.color, $0.colorSlot) })
            rendered.idioms = idiomSpans
            rendered.displayVerse = v.displayVerseNum
            rendered.displayVerseEnd = v.displayVerseEndNum
            rendered.numberBeforeTitle = st.bookId == "PSA"
            if v.verseNum > 0, let links = chapter.verseCitations[v.verseNum], !links.isEmpty {
                rendered.citationCount = links.count
                #if os(macOS)
                rendered.citationPreview = links.prefix(4).map { link in
                    let passage = ResolvedPassage(textId: link.textId, bookId: link.bookId, chapter: link.chapter,
                                                  verse: link.verse, endVerse: link.endVerse)
                    let title = link.noteTitle.isEmpty ? "Untitled" : link.noteTitle
                    return "\(passage.label) · \(title)"
                }.joined(separator: "\n")
                #endif
            }
            rendered.mentionCount = chapter.indirectMentions[v.verseNum]?.count ?? 0
            return rendered
        }
    }

    #if os(iOS)
    static let readerBarSpacing: CGFloat = 10

    /// Share the passage row with Compare, so all of its controls use one gap
    /// instead of splitting the translations menu into a separate bar region.
    private func iosPassageControls(_ st: BibleState) -> some View {
        HStack(spacing: Self.readerBarSpacing) {
            sourceNoteButton(st)
            strongsBarButton(st)
            // Compare columns each own their passage picker and chapter arrows.
            if !st.compareMode {
                HStack(spacing: 2) { passageControls(st) }
                    .frame(maxWidth: 240)
                    .buttonStyle(.interactivePlain)
                    .padding(.horizontal, 8)
                    .readerControlGlass()
                    // Tucked away while reading downward (fades and lifts; the nav bar keeps its height so text never jumps).
                    .opacity(app.readerChromeHidden ? 0 : 1)
                    .offset(y: app.readerChromeHidden ? -12 : 0)
                    .allowsHitTesting(!app.readerChromeHidden)
                    .accessibilityHidden(app.readerChromeHidden)
                    .popover(isPresented: numberingInfoPresented, arrowEdge: .top) {
                        numberingInfoPanel.presentationCompactAdaptation(.popover)
                    }
                    .sheet(isPresented: $pickerShown) {
                        NavigationStack {
                            picker(st, compact: true)
                                .navigationTitle("Go to")
                                .navigationBarTitleDisplayMode(.inline)
                                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { pickerShown = false } } }
                        }
                        .presentationDetents([.large])
                    }
            }
        }
    }

    @ViewBuilder func strongsBarButton(_ st: BibleState) -> some View {
        if app.readerHasStrongs(in: strongsEditions) {
            let looking = currentWordSession(st) != nil
            Button {
                setStrongCodes(!st.showStrongs && !looking, in: st)
            } label: {
                Image(systemName: looking ? "text.magnifyingglass" : "number")
                    .foregroundStyle(st.showStrongs || looking ? Color.accentColor : Color.primary)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.interactivePlain)
            .readerControlGlass()
            .contextMenu { wordLookupMenu(st) }
            .opacity(app.readerChromeHidden ? 0 : 1)
            .offset(y: app.readerChromeHidden ? -12 : 0)
            .allowsHitTesting(!app.readerChromeHidden)
            .accessibilityHidden(app.readerChromeHidden)
            .accessibilityLabel(looking ? "End Word Lookup" : st.showStrongs ? "Hide Strong's Numbers" : "Show Strong's Numbers")
            .accessibilityAddTraits(st.showStrongs || looking ? .isSelected : [])
            .accessibilityHint(st.compareMode || looking ? "" : "Touch and hold to look up a word without showing all codes.")
            .help(looking ? "End word lookup" : "Show or hide Strong's numbers in the Scripture text")
        }
    }

    @ViewBuilder func trailingBarButtons(_ st: BibleState) -> some View {
        if !st.compareMode {
            Group {
                Button {
                    app.setReaderCompareMode(true, in: tabId)
                } label: {
                    Image(systemName: "rectangle.split.2x1")
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.interactivePlain)
                .readerControlGlass()
                .opacity(app.readerChromeHidden ? 0 : 1)
                .offset(y: app.readerChromeHidden ? -12 : 0)
                .allowsHitTesting(!app.readerChromeHidden)
                .accessibilityHidden(app.readerChromeHidden)
                .accessibilityLabel("Compare texts")
            }
        }
        if !st.compareMode, let target = editionAvailability?.counterpart(of: ChapterEdition(st)) {
            Group {
                let isLxx = ChapterMap.isLxx(st.translation)
                Button {
                    flipEdition(st, to: target)
                } label: {
                    Group {
                        if isLxx {
                            Text("LXX").font(.caption.weight(.semibold))
                        } else {
                            Image(systemName: "arrow.left.arrow.right")
                        }
                    }
                        .foregroundStyle(isLxx ? Color.accentColor : Color.primary)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.interactivePlain)
                .readerControlGlass()
                .opacity(app.readerChromeHidden ? 0 : 1)
                .offset(y: app.readerChromeHidden ? -12 : 0)
                .allowsHitTesting(!app.readerChromeHidden)
                .accessibilityHidden(app.readerChromeHidden)
                .accessibilityLabel("Switch to \(textInfo(target.text).name)")
                .accessibilityAddTraits(isLxx ? .isSelected : [])
            }
        }
    }
    #endif

    /// Reading theme page colour (original themePreset), nothing for Default.
    @ViewBuilder var readingThemeBackground: some View {
        if let theme = app.activeReaderTheme {
            ReaderTheme.color(theme.palette(dark: colorScheme == .dark).bg)
        }
    }

    func readerStyle(_ st: BibleState) -> ReaderStyle {
        ReaderStyle(fontSize: app.fontSize, lineSpacing: app.lineSpacing, family: app.scriptureFontFamily,
                    showStrongs: st.showStrongs, showVerseNumbers: showVerseNumbers, redLetters: showRedLetters, width: scriptureWidth,
                    themeText: app.activeReaderTheme?.palette(dark: colorScheme == .dark).text,
                    themeAccent: app.activeReaderTheme?.palette(dark: colorScheme == .dark).accent)
    }

    /// Partial highlight: shown-word offsets → offsets into the stored verse text (OffsetMap), saved as a character highlight.
    func highlightRange(_ verse: Int, _ a: Int, _ b: Int, _ color: String, _ st: BibleState, _ rv: [ReaderVerse]) {
        guard let row = verses.first(where: { $0.verseNum == verse }), let shown = rv.first(where: { $0.verse == verse })?.displayText else { return }
        let o = OffsetMap.displayToOriginal(display: shown, original: row.text, offsets: [a, b])
        guard o.count == 2, o[1] > o[0] else { return }
        guard let highlights = app.highlights else { return }
        app.attempt("Couldn’t highlight the selection") {
            let change = try highlights.readerToggle(bookId: row.bookId, chapter: row.chapter, verse: verse,
                                               color: color, textId: st.translation, startChar: o[0], endChar: o[1])
            guard app.autoCopyOnHighlight else { return }
            switch change {
            case .created, .updated: copy(row, st)
            case .removed: break
            }
        }
    }

}

extension ScriptureView {
    private func chapterFindBar(availableWidth: CGFloat) -> some View {
        let compact = availableWidth < 270
        let stacked = availableWidth < 180
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            HStack(spacing: 6) {
                if !compact {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                }
                TextField(compact ? "Find" : "Find in Chapter", text: $chapterFindQuery)
                    .accessibilityLabel("Find in Chapter")
                    .textFieldStyle(.plain)
                    .focused($chapterFindFocused)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    #endif
                    .onAppear { if !chapterFindAutomatic { chapterFindFocused = true } }
                    .onSubmit { updateChapterFind(step: 1) }
                    .frame(minWidth: 0, maxWidth: .infinity)
            }
            HStack(spacing: 2) {
                if !chapterFindQuery.isEmpty {
                    let count = chapterFindResult.total
                    let status = count == 0 ? "No matches" : "\(chapterFindResult.current) of \(count)"
                    Text(compact ? "\(chapterFindResult.current)/\(count)" : status)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize()
                        .accessibilityLabel(status)
                }
                chapterFindButton("Previous Match", symbol: "chevron.up") { updateChapterFind(step: -1) }
                    .disabled(chapterFindResult.total == 0)
                chapterFindButton("Next Match", symbol: "chevron.down") { updateChapterFind(step: 1) }
                    .disabled(chapterFindResult.total == 0)
                chapterFindButton("Close Find", symbol: "xmark", action: closeChapterFind)
            }
        }
        .padding(.leading, compact ? 8 : 12)
        .padding(.trailing, 5)
        .padding(.vertical, 4)
        .readerControlGlass()
        .frame(width: max(0, min(390, availableWidth)))
        .onChange(of: chapterFindFocused) { _, focused in
            if focused, chapterFindAutomatic { chapterFindActivity = UUID() }
        }
        .onChange(of: chapterFindQuery) { updateChapterFind() }
        #if os(macOS)
        .onExitCommand(perform: closeChapterFind)
        #else
        .onKeyPress(.escape) { closeChapterFind(); return .handled }
        #endif
        .task(id: chapterFindActivity) {
            guard chapterFindAutomatic else { return }
            do { try await Task.sleep(for: .seconds(6)) } catch { return }
            guard !Task.isCancelled, chapterFindAutomatic else { return }
            closeChapterFind()
        }
    }

    private func chapterFindButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                #if os(iOS)
                .frame(width: 44, height: 44)
                #else
                .frame(width: 28, height: 26)
                #endif
                .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .help(title)
    }

    private func updateChapterFind(step: Int = 0) {
        chapterFindResult = positionReader.find(chapterFindQuery, step)
        chapterFindActivity = UUID()
    }

    private func closeChapterFind() {
        chapterFindVisible = false
        chapterFindFocused = false
        chapterFindAutomatic = false
        chapterFindQuery = ""
        chapterFindResult = positionReader.find("", 0)
    }

}

#if os(macOS)
import AppKit

extension ScriptureView {
    private func handleChapterFindKey(_ event: NSEvent, editing: Bool) -> Bool {
        guard app.activeTab?.id == tabId, !app.commandPaletteShown, !pickerShown,
              !displayOptionsShown, numberingExplanation == nil, versePopover == nil,
              shownEditionSelectionNotice == nil else { return false }
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers?.lowercased()
        if event.keyCode == 53, !editing, wordSession != nil {
            wordSession = nil
            return true
        }
        if mods == [.command], key == "f", !editing || chapterFindFocused {
            chapterFindAutomatic = false
            chapterFindVisible = true
            chapterFindFocused = true
            return true
        }
        if key == "g", mods == [.command] || mods == [.command, .shift], chapterFindVisible,
           !editing || chapterFindFocused {
            updateChapterFind(step: mods.contains(.shift) ? -1 : 1)
            return true
        }
        if chapterFindVisible, event.keyCode == 53, !editing || chapterFindFocused {
            closeChapterFind()
            return true
        }
        if chapterFindVisible, !editing, mods.isEmpty {
            if event.keyCode == 51 {
                if !chapterFindQuery.isEmpty { chapterFindQuery.removeLast() }
                return true
            }
            if event.keyCode == 36 || event.keyCode == 76 {
                updateChapterFind(step: 1)
                return true
            }
        }
        guard !editing, mods.subtracting([.shift, .capsLock]).isEmpty,
              let text = event.characters, !text.isEmpty,
              text.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) && !(0xF700...0xF8FF).contains($0.value) }),
              chapterFindVisible || !text.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        if !chapterFindVisible {
            chapterFindAutomatic = true
            chapterFindVisible = true
            chapterFindQuery = text
            updateChapterFind()
        } else {
            chapterFindQuery += text
        }
        return true
    }

    /// Resolve the passages actually written in the attached verse note. Load
    /// lazily for the hover card rather than querying every marker while reading.
    @MainActor private func studyPreviewItems(_ verse: Int) async -> [ReaderStudyPreview] {
        guard let source = presentation else { return [] }
        let edition = ChapterEdition(state)
        let revision = app.notesRevision
        let attached = source.attachments[verse] ?? []
        let mentioned = source.indirectMentions[verse] ?? []
        let links = Array((source.verseCitations[verse] ?? []).prefix(3))
        let replaceWords = app.wordReplacerEnabled
        var previews: [ReaderStudyPreview] = []
        for (index, link) in links.enumerated() {
            guard !Task.isCancelled else { return [] }
            // Both typed citations and reverse links now arrive as stored rows,
            // so the hover preview and the inspector open the same passage.
            let passage = ResolvedPassage(textId: link.textId, bookId: link.bookId, chapter: link.chapter,
                                          verse: link.verse, endVerse: link.endVerse)
            let reference = passage.label + (link.textId == "lxx" ? " LXX" : "")
            let raw = await app.bible.queryReaderChapter(link.bookId, link.chapter, textId: link.textId)
            guard !Task.isCancelled else { return [] }
            let prepared = PsalmSuperscription.apply(raw, textId: link.textId, bookId: link.bookId, chapter: link.chapter)
            let rows: [ChapterVerseRow]
            if let first = link.verse, first > 0 {
                let last = max(first, link.endVerse ?? first)
                rows = prepared.filter { first <= $0.verseNum && $0.verseNum <= last }
            } else {
                rows = Array(prepared.prefix(3))
            }
            let text = rows.map { row in
                let title = row.title.map { $0.replacingOccurrences(of: "\n", with: " ") + " " } ?? ""
                let body = VerseDisplay.text(row.text, tagged: row.textTagged, textId: link.textId,
                    replacerEnabled: replaceWords, rules: app.wordReplacerRules)
                return (rows.count > 1 ? row.readerVerseLabel + " " : "") + title + body
            }.joined(separator: "\n")
            previews.append(ReaderStudyPreview(id: "\(link.noteID)|\(index)|\(reference)", reference: reference,
                noteTitle: link.noteTitle.isEmpty ? "Untitled" : link.noteTitle,
                text: text.isEmpty ? "Passage unavailable" : text))
        }
        // An indirect mention is useful study material too. Previously its
        // marker showed only a count, leaving the hover card apparently empty.
        // Read attached/mention notes lazily, keep linked passages first, and
        // avoid repeating the source note already identified by a passage card.
        var seen = Set(links.map(\.noteID))
        for id in attached {
            guard previews.count < 3, !Task.isCancelled else { break }
            guard seen.insert(id).inserted, let note = try? await app.studyNoteReader?.preview(id) else { continue }
            previews.append(ReaderStudyPreview(id: "note|\(note.id)", reference: "Attached note",
                noteTitle: note.title.isEmpty ? "Untitled" : note.title,
                text: note.source, isNoteExcerpt: true))
        }
        for mention in mentioned {
            guard previews.count < 3, !Task.isCancelled else { break }
            guard seen.insert(mention.id).inserted,
                  let note = try? await app.studyNoteReader?.preview(mention) else { continue }
            previews.append(ReaderStudyPreview(id: "note|\(note.id)", reference: "Mentioned in",
                noteTitle: note.title, text: "", isNoteExcerpt: true, citationExcerpt: note.excerpt?.formatted))
        }
        guard !Task.isCancelled, app.notesRevision == revision, ChapterEdition(state) == edition else { return [] }
        return previews
    }

    /// The continuous TextKit reader (cross-verse selection, clickable verse numbers / Strong's / tags).
    func macReader(_ st: BibleState, actionClearance: CGFloat, titleBarClearance: CGFloat) -> some View {
        let rv = readerVerses(st)
        let edition = ChapterEdition(st)
        let positionEpoch = app.scripturePositionEpoch(for: tabId, edition: edition)
        let presenterScrollVisit = app.navigationGestureVisit
        let header = ChapterMap.readerNumberingSummary(st.bookId, st.chapter, textId: st.translation).map { [$0] } ?? []
        let reader = ChapterTextView(
            passageId: "\(st.translation)|\(st.bookId)|\(st.chapter)",
            header: header,
            headerDetail: ChapterMap.readerNumberingNote(st.bookId, st.chapter, textId: st.translation),
            chapterTags: chapterTags.map { ($0.name, $0.color, $0.colorSlot) }, verses: rv,
            chapterStudy: chapterStudy,
            style: readerStyle(st),
            selectedVerses: selection,
            selectionFocus: selectedVerse, scrollTarget: scrollTarget,
            actionClearance: actionClearance,
            animateOutline: !reduceMotion && scenePhase == .active,
            scrollRevision: scrollRevision,
            titleBarClearance: titleBarClearance,
            positionReader: positionReader,
            onFindRefresh: { query, current, total in
                if chapterFindVisible, chapterFindQuery == query, isCurrentMacPassage(st) {
                    chapterFindResult = (current, total)
                }
            },
            onFindKey: handleChapterFindKey,
            canRestoreOnMount: chapterStepArrival == nil && app.scriptureEditionSources[tabId] == nil,
            restorePosition: { restoreReaderPosition(st) },
            historyRestore: historyRestore(for: st),
            isHistoryRestoreCurrent: { isHistoryRestoreCurrent($0, for: st) },
            finishHistoryRestore: finishHistoryRestore,
            savePosition: { app.saveScripturePosition(tabId: tabId, edition: edition, position: $0, expectedEpoch: positionEpoch) },
            positionEpoch: positionEpoch,
            isPositionCurrent: { app.scripturePositionEpoch(for: tabId, edition: edition) == positionEpoch },
            onPresenterViewport: app.presenterOpen && app.activeTab?.id == tabId ? { position in
                guard app.presenterOpen, let tab = app.activeTab, tab.id == tabId, tab.tabType == .bible else { return }
                let current = BibleState(tab.state)
                let edition = ChapterEdition(st)
                guard !current.compareMode, ChapterEdition(current) == edition else { return }
                let next = AppModel.PresenterAnchor(tabId: tabId, edition: edition, position: position)
                if app.presenterAnchor != next { app.presenterAnchor = next }
            } : nil,
            onPresenterTextSelection: app.presenterOpen && app.activeTab?.id == tabId ? { ranges in
                guard app.presenterOpen, app.navigationGestureVisit == presenterScrollVisit,
                      let tab = app.activeTab, tab.id == tabId, tab.tabType == .bible,
                      !BibleState(tab.state).compareMode, ChapterEdition(BibleState(tab.state)) == edition else { return }
                let next = ranges.isEmpty ? nil : AppModel.PresenterTextSelection(tabID: tabId, edition: edition,
                    ranges: ranges, generation: presenterScrollVisit.generation)
                if app.presenterTextSelection != next { app.presenterTextSelection = next }
            } : nil,
            presenterScrollVisit: presenterScrollVisit,
            onPresenterScroll: { input in
                guard app.navigationGestureVisit == presenterScrollVisit else { return false }
                return app.scrollPresenter(from: tabId, edition: ChapterEdition(st), input: input)
            },
            selectedVerseCopyText: { plain in selectionText(st, plain: plain) },
            rangeCopyText: { numbers, plain in
                let rows = verses.filter { numbers.contains($0.verseNum) }
                guard let first = rows.first, let last = rows.last else { return nil }
                let clipboard = app.verseClipboard(textId: st.translation, hiddenAnnotations: hiddenAnnotations)
                if plain { return rows.map(clipboard.body).joined(separator: " ") }
                return clipboard.passage(copyRangeLabel(st, first: first.verseNum, last: last.verseNum), rows: rows)
            },
            verseMenu: { verseNSMenu($0, st) },
            tagMenu: { name, v in tagNSMenu(name, verse: v, st) },
            strongsTooltips: st.showStrongs ? strongsTooltips : [:],
            onStudyPreview: studyPreviewItems,
            wordAction: wordAction(st),
            onStrongs: { id, verse in showLexicon(id, verse: verse, from: ChapterEdition(st)) },
            onOpenStrongsTab: { id, verse in showLexicon(id, verse: verse, from: ChapterEdition(st), newTab: true) },
            onIdiom: { app.openNote($0) },
            onNewIdiom: { app.idiomDraft = ($0, "") },
            onNotes: { openInspector("notes", verse: $0, from: ChapterEdition(st)) },
            onChapterNotes: openChapterStudy,
            onNumberingInfo: { numberingExplanation = ChapterMap.readerNumberingNote(st.bookId, st.chapter, textId: st.translation) },
            onCitations: { verse in
                openInspector("crossrefs", verse: verse, from: ChapterEdition(st), noteLinks: true)
            },
            onVerseClick: { v, shift in
                guard isCurrentMacPassage(st) else { return }
                verseClick(v, shift: shift)
            },
            onCopySelectedVerses: {
                if isCurrentMacPassage(st) { confirmSelectionCopy(.verses) }
            },
            canPullChapter: { isCurrentMacPassage(st) && pullDestination($0, from: st) != nil },
            onChapterPull: { pull in
                guard isCurrentMacPassage(st) else { return }
                withAnimation(.easeOut(duration: 0.15)) { chapterPull = pull }
            },
            onChapterPullCommit: { delta in
                if isCurrentMacPassage(st) { step(delta, via: .pull) }
            },
            onHighlightRange: { verse, a, b, color in highlightRange(verse, a, b, color, st, rv) },
            onSearchSelection: { app.openSearch($0, returningTo: tabId) },
            onBookSearch: { app.openBookSearch($0, bookId: st.bookId, textId: st.translation, returningTo: tabId) },
            bookName: Reference.bookName(st.bookId),
            onLexiconSearch: { app.openLexiconSearch($0, intent: .currentTab) })
        return ScripturePresenterCoverageReader(reader: reader, tabId: tabId, edition: ChapterEdition(st))
            .task(id: strongsIDs(in: rv, enabled: st.showStrongs)) {
                let ids = strongsIDs(in: rv, enabled: st.showStrongs)
                var next: [String: String] = [:]
                for id in ids.sorted() {
                    guard !Task.isCancelled else { return }
                    if let cached = strongsTooltips[id] {
                        next[id] = cached
                    } else if let entry = await app.lexicon.entry(id) {
                        let word = [entry.lemma, entry.transliteration].filter { !$0.isEmpty }.joined(separator: " · ")
                        next[id] = [id, word, entry.gloss].filter { !$0.isEmpty }.joined(separator: "\n")
                    }
                }
                guard !Task.isCancelled else { return }
                strongsTooltips = next
            }
            // Derived selection changes mirror highlights without replacing a matching focus request.
            .onChange(of: selection, initial: true) {
                let mirror = app.presenterSelection
                if mirror?.tabId != tabId || mirror?.edition != ChapterEdition(st) || mirror?.verses != selection {
                    publishPresenterSelection(requestsFocus: false)
                }
            }
            .onChange(of: app.presenterOpen) { publishPresenterSelection(requestsFocus: false) }

    }

    private func strongsIDs(in verses: [ReaderVerse], enabled: Bool) -> Set<String> {
        guard enabled else { return [] }
        return Set(verses.flatMap { verse in
            verse.words.flatMap { word in
                word.strongs.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "()")) }
            }
        })
    }

    func verseNSMenu(_ n: Int, _ st: BibleState) -> NSMenu {
        let m = NSMenu()
        guard let v = verses.first(where: { $0.verseNum == n }) else { return m }
        let label = v.readerReferenceLabel(textId: st.translation)
        let header = NSMenuItem(title: label, action: nil, keyEquivalent: ""); header.isEnabled = false
        m.addItem(header)
        if selection.count > 1, selection.contains(n) {
            m.addItem(ClosureMenuItem("Copy \(selectionLabel(st))", image: "doc.on.doc") { copySelection(st, plain: false) })
            m.addItem(ClosureMenuItem("Copy Selection Reference", image: "number") { Clipboard.copy(selectionReference(st)) })
            m.addItem(ClosureMenuItem("Tag \(selectionLabel(st))…", image: "tag") { tagging = (selectionRanges(st), selectionLabel(st), "verses") })
            m.addItem(.separator())
        }
        m.addItem(ClosureMenuItem(selection.contains(n) ? "Deselect Verse" : "Select Verse", image: "checkmark.circle") { verseClick(n, shift: false) })
        m.addItem(ClosureMenuItem("Copy Verse", image: "doc.on.doc") { copy(v, st) })
        m.addItem(ClosureMenuItem("Copy Reference", image: "number") { Clipboard.copy(VerseClipboard.reference(label, textId: st.translation)) })
        let hl = NSMenuItem(title: "Highlight", action: nil, keyEquivalent: ""); hl.image = NSImage(systemSymbolName: "highlighter", accessibilityDescription: nil)
        let sub = NSMenu()
        for color in highlightColors {
            sub.addItem(ClosureMenuItem(color.capitalized) {
                app.highlightVerses([v], color: color, textID: st.translation) { copy(v, st) }
            })
        }
        sub.addItem(.separator())
        sub.addItem(ClosureMenuItem("Remove Highlights") { app.removeVerseHighlights([v], textID: st.translation) })
        hl.submenu = sub; m.addItem(hl)
        m.addItem(ClosureMenuItem("Tag Verse…", image: "tag") {
            tagging = ([TagRange(bookId: v.bookId, chapter: Double(v.chapter), spans: [(Double(v.verseNum), Double(v.verseNum))])], label, "verses")
        })
        m.addItem(ClosureMenuItem("Tag Chapter…") {
            tagging = ([TagRange(bookId: v.bookId, chapter: Double(v.chapter), whole: true)], Reference.readerChapterLabel(v.bookId, v.chapter, textId: st.translation), "chapter")
        })
        m.addItem(.separator())
        m.addItem(ClosureMenuItem("Add Note", image: "square.and.pencil") { app.newNote(verseRef: "\(v.bookId).\(v.chapter).\(v.verseNum)", textId: st.translation) })
        m.addItem(ClosureMenuItem("Verse Notes") { openInspector("notes", verse: v.verseNum, from: ChapterEdition(st)) })
        m.addItem(ClosureMenuItem("Cross References", image: "arrow.triangle.branch") { openInspector("crossrefs", verse: v.verseNum, from: ChapterEdition(st)) })
        m.addItem(.separator())
        m.addItem(ClosureMenuItem("Compare This Verse", image: "rectangle.split.2x1") { compareVerse(v, in: st) })
        m.addItem(ClosureMenuItem("Open in New Tab") { app.openScripture(bookId: v.bookId, chapter: v.chapter, verse: v.verseNum, textId: st.translation, intent: .newTab) })
        return m
    }

    func tagNSMenu(_ name: String, verse: Int?, _ st: BibleState) -> NSMenu {
        let m = NSMenu()
        if let tag = (try? app.verseTags?.list())?.first(where: { $0.name == name }) {
            let members = tagMembers(tag.id, bookId: st.bookId, chapter: st.chapter, verse: verse)
            for mem in members { m.addItem(ClosureMenuItem("Remove “\(mem.label)” from #\(name)") { app.attempt("Couldn’t remove the verse from the tag") { try app.verseTags?.removeMember(mem.memberId) } }) }
        }
        m.addItem(ClosureMenuItem("Search #\(name)", image: "magnifyingglass") { app.openSearch("#\(name)", intent: .currentTab) })
        return m
    }
}
#endif


private extension View {
    @ViewBuilder func verseActionHelp(_ title: String) -> some View {
        #if os(macOS)
        help(title)
        #else
        self
        #endif
    }
}

private struct ReaderGlassCapsule: ViewModifier {
    let interactive: Bool
    let backingOpacity: Double
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif

    @ViewBuilder func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(opaqueBackground, in: .capsule)
                .overlay {
                    Capsule().strokeBorder(.primary.opacity(0.18))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
        } else if backingOpacity > 0 {
            glassSurface(content.background(opaqueBackground.opacity(backingOpacity), in: .capsule))
        } else {
            glassSurface(content)
        }
    }

    private var opaqueBackground: Color {
        #if os(iOS)
        Color(uiColor: .systemBackground)
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }

    @ViewBuilder private func glassSurface(_ content: some View) -> some View {
        #if os(iOS)
        if verticalSizeClass == .compact {
            content.background(.regularMaterial, in: .capsule)
        } else if #available(iOS 26, *) {
            content.glassEffect(.regular.interactive(interactive), in: .capsule)
        } else {
            content.background(.regularMaterial, in: .capsule)
        }
        #else
        if #available(macOS 26, *) {
            content.glassEffect(.regular.interactive(interactive), in: .capsule)
        } else {
            content.background(.regularMaterial, in: .capsule)
        }
        #endif
    }
}

enum ReaderFloatingControls {
    #if os(macOS)
    static let actionSpacing: CGFloat = 4
    static let surfaceHorizontalPadding: CGFloat = 8
    static let actionWidth: CGFloat = 38
    static let actionHeight: CGFloat = 32
    static let actionSymbolSize: CGFloat = 15
    #else
    static let actionSpacing: CGFloat = 9
    static let surfaceHorizontalPadding: CGFloat = 9
    static let actionWidth: CGFloat = 44
    static let actionHeight: CGFloat = 44
    static let actionSymbolSize: CGFloat = 18
    // The same local backing keeps red-letter text out of the title, selection bar and dock.
    static let readerBackingOpacity = 0.72
    static let dockButtonHeight: CGFloat = 44
    static let dockSurfacePadding: CGFloat = 3
    static let dockOuterPadding: CGFloat = 4
    static var readerDockHeight: CGFloat { dockButtonHeight + 2 * (dockSurfacePadding + dockOuterPadding) }
    #endif

    static let surfacePadding: CGFloat = 3
    #if os(iOS)
    static let bottomPadding: CGFloat = dockOuterPadding
    #else
    static let bottomPadding: CGFloat = 8
    #endif
    static let outlinePadding: CGFloat = 3
    static let outlineRadius: CGFloat = 9
    static let outlineOpacity: CGFloat = 0.75
    static let fillOpacity: CGFloat = 0.06
    static let readingGap: CGFloat = outlinePadding + 5
    static var selectionHeight: CGFloat { actionHeight + 2 * surfacePadding + bottomPadding }
}

#if os(macOS)
private struct VerseActionPopover<Actions: View>: View {
    let title: String
    let symbol: String
    let selection: Set<Int>
    @Binding var presented: Bool
    @ViewBuilder let actions: (@escaping () -> Void) -> Actions

    var body: some View {
        Button(title, systemImage: symbol) { presented.toggle() }
            .buttonStyle(VerseActionButtonStyle())
            .popover(isPresented: $presented, arrowEdge: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    actions { presented = false }
                }
                .padding(10)
                .onExitCommand { presented = false }
            }
            .onChange(of: selection) { presented = false }
            .onDisappear { presented = false }
    }
}
#endif

/// Drives the outline only while a reader with selected verses is on screen.
@MainActor final class ReaderOutlineMotion {
    private var timer: Timer?
    private(set) var phase: CGFloat = 0

    func update(active: Bool, redraw: @escaping @MainActor () -> Void) {
        guard active else {
            timer?.invalidate()
            timer = nil
            if phase != 0 {
                phase = 0
                redraw()
            }
            return
        }
        guard timer == nil else { return }
        let started = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 1.0 / 20, repeats: true) { [weak self] timer in
            let active = MainActor.assumeIsolated {
                guard let self else { return false }
                let travel = (ProcessInfo.processInfo.systemUptime - started) * 3
                self.phase = -travel.truncatingRemainder(dividingBy: 7)
                redraw()
                return true
            }
            if !active { timer.invalidate() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
}

struct ScriptureScrollTarget: Equatable {
    let verse: Int
    let lastSelectedVerse: Int?
    let revision: UUID?
}

struct VerseActionMenuChrome: ViewModifier {
    func body(content: Content) -> some View {
        content
            .menuStyle(.borderlessButton).clickableCursor()
            .menuIndicator(.hidden)
            #if os(macOS)
            .buttonStyle(.plain)
            #endif
    }
}

struct VerseActionButtonStyle: ButtonStyle {
    var width = ReaderFloatingControls.actionWidth

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(VerseActionControlAppearance(width: width))
            .opacity(configuration.isPressed ? 0.55 : 1)
    }
}

struct VerseActionControlAppearance: ViewModifier {
    var width = ReaderFloatingControls.actionWidth
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .labelStyle(.iconOnly)
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(.primary)
            .font(.system(size: ReaderFloatingControls.actionSymbolSize, weight: .medium))
            .frame(width: width, height: ReaderFloatingControls.actionHeight)
            .contentShape(.rect)
            #if os(macOS)
            .background {
                Capsule()
                    .fill(.primary.opacity(isEnabled && hovering ? 0.08 : 0))
                    .padding(2)
            }
            .onHover { hovering = $0 }
            .clickableCursor()
            #else
            .hoverEffect(.highlight, isEnabled: isEnabled)
            #endif
    }
}

func consecutiveVerseRuns(_ verses: Set<Int>) -> [ClosedRange<Int>] {
    var runs: [ClosedRange<Int>] = []
    for verse in verses.sorted() {
        if let last = runs.last, last.upperBound == verse - 1 {
            runs[runs.count - 1] = last.lowerBound...verse
        } else {
            runs.append(verse...verse)
        }
    }
    return runs
}

// A missing actual row’s layout range breaks the outline; a gap in stored IDs does not.
// A rendered blank verse can bridge a run,
// but it should not extend the frame past the first or last visible line.
func selectedVerseRanges(_ selection: Set<Int>, in ranges: [Int: NSRange], orderedVerses: [Int]? = nil) -> [NSRange] {
    let available = Set(selection.filter { ranges[$0] != nil })
    let runs = orderedVerses.map { readerSelectionRuns(available, in: $0, available: Set(ranges.keys)) }
        ?? consecutiveVerseRuns(available).map { Array($0) }
    return runs.compactMap { run in
        let visible = run.compactMap { verse -> NSRange? in
            guard let range = ranges[verse], range.length > 1 else { return nil }
            return NSRange(location: range.location, length: range.length - 1)
        }
        guard let first = visible.first, let last = visible.last else { return nil }
        return NSUnionRange(first, last)
    }
}

/// Try the selected run first, then the newly selected endpoint if the run cannot fit.
func selectionRevealRanges(_ selection: Set<Int>, previous: Set<Int>, focus: Int? = nil, in ranges: [Int: NSRange], orderedVerses: [Int]? = nil) -> [NSRange] {
    let visible = Set(selection.filter { (ranges[$0]?.length ?? 0) > 1 })
    let additions = visible.subtracting(previous)
    guard let first = additions.min(), let last = additions.max() else { return [] }
    let endpoint = focus.flatMap { additions.contains($0) ? $0 : nil }
        ?? (first < (previous.min() ?? first) ? first : last)
    guard let focused = ranges[endpoint] else { return [] }
    // Reveal exactly the run we paint, including selected blank rows in its middle.
    // The native line measurement helpers consume paragraph ranges and remove one newline.
    let runs = selectedVerseRanges(selection, in: ranges, orderedVerses: orderedVerses)
    guard var run = runs.first(where: { NSLocationInRange(focused.location, $0) }) else { return [focused] }
    run.length += 1
    return run == focused ? [focused] : [run, focused]
}

/// Feedback for controls whose layout already supplies the visible button shape.
struct InteractivePlainButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(isEnabled ? (configuration.isPressed ? 0.65 : 1) : 0.45)
            #if os(macOS)
            .clickableCursor()
            #else
            .hoverEffect(.highlight, isEnabled: isEnabled)
            #endif
    }
}

extension ButtonStyle where Self == InteractivePlainButtonStyle {
    static var interactivePlain: Self { Self() }
}

extension View {
    /// Compatibility for existing control call sites: AppKit/SwiftUI owns the
    /// cursor. Never impose a link cursor on buttons, containers or whitespace.
    /// Actual inline links and native text/dividers retain their local policy.
    func clickableCursor(_ enabled: Bool = true) -> some View { self }
}

struct VerseActionsMenu<Actions: View>: View {
    let label: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        Menu(content: actions) {
            Image(systemName: "ellipsis")
                .foregroundStyle(.primary)
                .modifier(VerseActionControlAppearance(width: ReaderFloatingControls.actionHeight))
        }
        .modifier(VerseActionMenuChrome())
        .fixedSize()
        .accessibilityLabel(label)
        .help("Verse actions")
    }
}

#if os(iOS)
private extension View {
    @ViewBuilder
    func readerClearTopEdge() -> some View {
        if #available(iOS 26.0, *) {
            self.scrollEdgeEffectHidden(true, for: .top)
        } else {
            self
        }
    }
}

private extension ToolbarContent {
    /// The reader supplies its own fading glass; a system platter would stay
    /// visible as an empty circle after the controls tuck away.
    @ToolbarContentBuilder
    func readerOwnGlassBackground() -> some ToolbarContent {
        if #available(iOS 26.0, *) {
            self.sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
    }
}
#endif

/// A separate body evaluation keeps the adaptive native menus off the reader's
/// already deep SwiftUI construction stack. In Debug on a physical iPhone,
/// eagerly constructing every menu candidate here can exhaust its main stack.
private struct DeferredVerseActionContent: View {
    let content: () -> AnyView

    var body: some View { content() }
}

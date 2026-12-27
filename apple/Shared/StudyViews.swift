import SwiftUI
import BereanCore
import BereanBible
import BereanText
import BereanReference
import BereanNotes

private struct LexiconEntryGuide: View {
    let close: () -> Void

    private static let fields: [(title: String, description: String)] = [
        ("Strong’s number", "Identifies a dictionary entry. H denotes Hebrew or Aramaic and G denotes Greek."),
        ("Original word", "The dictionary headword in the original script. Hebrew reads right to left."),
        ("Transliteration and pronunciation", "The headword written in Latin letters, followed by a pronunciation guide when available."),
        ("Gloss", "A short English summary. Compare the definition and verse context for the range of meanings."),
        ("Definition", "A fuller explanation of the word’s meanings and uses."),
        ("Derivation", "The word’s origin or root. Select a linked Strong’s number to read that entry."),
        ("BDB Notes and Extended", "Additional dictionary material. BDB stands for Brown–Driver–Briggs, a Hebrew lexicon. An occurrence count in these notes refers to usage, separate from the entry number."),
        ("Derived Terms", "Related dictionary entries. Select one to explore its meaning and usage."),
        ("Occurrences", "Highlighted words carry this Strong’s number in the displayed edition. The same entry can have several English renderings. Some grammatical particles have no marked English word."),
        ("Group by Word", "Each passage appears once, under its first matching word. The word filter counts every passage containing each form, including passages with more than one form.")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("How to Read a Lexicon Entry")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done", action: close)
                    .keyboardShortcut(.cancelAction)
            }
            .padding()
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(Self.fields, id: \.title) { field in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(field.title).font(.subheadline.weight(.semibold))
                                .accessibilityAddTraits(.isHeader)
                            Text(field.description).foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
        }
        #if os(macOS)
        .frame(width: 380, height: 450)
        #endif
    }
}

/// A lexicon entry with definition, related words and occurrences (Lexicon tab and study inspector).
struct LexiconEntryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var app
    let strongsId: String
    let tabId: String
    var compact = false
    var compactBack: (returnsToVerses: Bool, action: () -> Void)?
    private let performDestination: ((@escaping () -> Void) -> Void)?
    private let inspectorKey: JSString?
    private let inspectorEdition: ChapterEdition?
    @State private var entry: LexiconEntry?
    @State private var related: [LexiconRelated] = []
    @State private var loadedRelatedNotes: [Note] = []
    @State private var relatedNotesEntry = ""
    @State private var relatedNotesExpanded = false
    @State private var relatedNotesFailed = false
    @State private var relatedNotesRevision: Int?
    @State private var occurrences: [LexiconOccurrence] = []
    @State private var occurrencesTruncated = false
    @State private var occurrenceIndex = LexiconOccurrenceIndex.empty
    @State private var adjacent: (previous: String?, next: String?) = (nil, nil)
    @State private var loaded = false
    @State private var occurrencesLoading = false
    @State private var loadedCore: LexiconEntrySnapshot?
    @State private var previewsRenderingKey: String?
    @State private var occurrenceLoadFailed = false
    @State private var entryLoadRevision = UUID()
    @State private var scrollPosition = ScrollPosition()
    @State private var restoredScrollEntry: String?
    @State private var didRestoreScroll = false
    @State private var restoredWithChangedWordReplacement = false
    @State private var showsOccurrenceFilters = false
    @State private var occurrenceFilterList: OccurrenceFilterList?
    @FocusState private var occurrenceFilterSearchFocused: Bool
    @State private var occurrenceFilterQuery = ""
    private enum OccurrenceFilterList { case books, words }

    @State private var occurrenceEdition: String?
    @State private var occurrenceBook: String?
    @State private var visibleOccurrences = 40
    /// ⌘F find inside the entry (original LexiconPanel find bar); highlights matches in the entry's prose.
    @State private var findShown = false
    @State private var showsEntryGuide = false
    @State private var findSection = 0
    @State private var pendingFindOccurrence: OccurrenceKey?
    private enum FindSection: Hashable {
        case headword, gloss, definition, derivation, extended
        case related(String), occurrence(OccurrenceKey)
    }
    private struct FindRequest: Equatable {
        let number: String
        let query: String
        let rendering: String?
        let filter: LexiconOccurrenceIndex.Filter
        let count: Int
    }
    private struct FindResult {
        let request: FindRequest
        let sections: [FindSection]
        let destinations: Set<FindSection>
        let count: Int
    }
    @State private var findResult: FindResult?
    @State private var findQuery = ""
    @FocusState private var findFocused: Bool
    @State private var selectedRenderings: Set<String> = []
    @State private var sortByMatches = false
    @State private var groupByWording = false
    @ScaledMetric(relativeTo: .callout) private var occurrenceCharacterWidth: CGFloat = 7

    struct WarmKey: Hashable {
        let strongsID: String
        let quickLimit: Int?

        init(_ number: String, compact: Bool) {
            strongsID = JSText.upper(JSText.trim(number))
            quickLimit = compact ? 60 : nil
        }
    }

    struct WarmSnapshot {
        let core: LexiconEntrySnapshot
        let renderingKey: String
        let index: LexiconOccurrenceIndex
    }

    @MainActor init(strongsId: String, tabId: String, model: AppModel, compact: Bool = false,
                    inspectorKey: JSString? = nil, inspectorEdition: ChapterEdition? = nil,
                    performDestination: ((@escaping () -> Void) -> Void)? = nil,
                    compactBack: (returnsToVerses: Bool, action: () -> Void)? = nil) {
        self.strongsId = strongsId
        self.tabId = tabId
        self.compact = compact
        self.performDestination = performDestination
        self.inspectorKey = inspectorKey
        self.inspectorEdition = inspectorEdition
        self.compactBack = compactBack
        let key = WarmKey(strongsId, compact: compact)
        let savedOptions = model.lexiconOccurrenceOptions[tabId]?[strongsId]
        let savedOffset = model.lexiconScrollOffsets[tabId]?[strongsId]
        let changedRendering = savedOptions.map { $0.wordReplacerKey != model.wordReplacerKey } == true
            || (savedOffset != nil && model.lexiconScrollRenderingKeys[tabId]?[strongsId] != model.wordReplacerKey)
        _restoredWithChangedWordReplacement = State(initialValue: changedRendering)
        let cachedNotes = model.cachedNotesCitingStrongs(strongsId)
        if let notes = cachedNotes {
            _loadedRelatedNotes = State(initialValue: notes)
            _relatedNotesEntry = State(initialValue: strongsId)
            _relatedNotesRevision = State(initialValue: model.notesRevision)
        }
        if let snapshot = model.lexiconEntrySnapshots[key] {
            _entry = State(initialValue: snapshot.core.entry)
            _related = State(initialValue: snapshot.core.related)
            _adjacent = State(initialValue: (snapshot.core.previous, snapshot.core.next))
            _occurrences = State(initialValue: snapshot.core.occurrences)
            _occurrencesTruncated = State(initialValue: snapshot.core.truncated)
            _loaded = State(initialValue: true)
            _loadedCore = State(initialValue: snapshot.core)
            let ready = snapshot.renderingKey == model.wordReplacerKey
            _occurrenceIndex = State(initialValue: ready ? snapshot.index : .empty)
            _previewsRenderingKey = State(initialValue: ready ? snapshot.renderingKey : nil)
            _occurrencesLoading = State(initialValue: !ready)
            if !compact, ready, !changedRendering, cachedNotes != nil, model.lexiconOccurrenceReturns[tabId]?[strongsId] == nil,
               let offset = savedOffset {
                var position = ScrollPosition()
                position.scrollTo(y: offset)
                _scrollPosition = State(initialValue: position)
            }
        }
        if !compact, let options = model.lexiconOccurrenceOptions[tabId]?[strongsId] {
            let changed = changedRendering
            _occurrenceEdition = State(initialValue: options.edition)
            _occurrenceBook = State(initialValue: options.book)
            _selectedRenderings = State(initialValue: changed ? [] : options.renderings)
            _sortByMatches = State(initialValue: options.sortByMatches)
            _groupByWording = State(initialValue: options.groupByWording)
            _visibleOccurrences = State(initialValue: changed ? 40 : options.pageLimit)
            _restoredWithChangedWordReplacement = State(initialValue: changed)
        }
    }

    private var relatedNotes: [Note] {
        relatedNotesEntry == strongsId && relatedNotesRevision == app.notesRevision ? loadedRelatedNotes : []
    }
    private var relatedNotesError: Bool {
        relatedNotesEntry == strongsId && relatedNotesRevision == app.notesRevision && relatedNotesFailed
    }

    private var warmKey: WarmKey { WarmKey(strongsId, compact: compact) }
    private var occurrencesReady: Bool {
        hasPreparedOccurrences && previewsRenderingKey == app.wordReplacerKey && occurrenceIndex.filter == occurrenceFilter
    }
    private var hasPreparedOccurrences: Bool {
        !occurrenceLoadFailed && loadedCore != nil && previewsRenderingKey != nil
    }
    private var restorationReady: Bool {
        occurrencesReady && relatedNotesEntry == strongsId && relatedNotesRevision == app.notesRevision
    }

    private var ownsEntry: Bool {
        guard let tab = app.activeTab, tab.id == tabId else { return false }
        if compact {
            guard tab.tabType == .bible, let inspectorKey, let inspectorEdition,
                  ChapterEdition(BibleState(tab.state)) == inspectorEdition,
                  let number = tab.state[inspectorKey]?.stringValue?.string else { return false }
            return WarmKey(number, compact: true) == warmKey
        }
        return tab.tabType == .lexicon
            && WarmKey(tab.state["strongsNum"]?.stringValue?.string ?? "", compact: false) == warmKey
    }

    struct OccurrenceOptions: Equatable {
        let pageLimit: Int
        let edition: String?
        let book: String?
        let renderings: Set<String>
        let sortByMatches: Bool
        let wordReplacerEnabled: Bool
        let wordReplacerKey: String
        var groupByWording = false
    }

    private var occurrenceOptions: OccurrenceOptions {
        OccurrenceOptions(pageLimit: visibleOccurrences, edition: occurrenceEdition,
                          book: occurrenceBook, renderings: selectedRenderings, sortByMatches: sortByMatches,
                          wordReplacerEnabled: app.wordReplacerEnabled, wordReplacerKey: app.wordReplacerKey, groupByWording: groupByWording)
    }

    private var occurrenceFilter: LexiconOccurrenceIndex.Filter {
        .init(edition: occurrenceEdition, book: occurrenceBook, words: selectedRenderings,
              mostMatches: sortByMatches, grouped: groupByWording)
    }

    private var pendingFilter: LexiconOccurrenceIndex.Filter? {
        guard !occurrencesLoading, hasPreparedOccurrences, previewsRenderingKey == app.wordReplacerKey,
              occurrenceIndex.filter != occurrenceFilter else { return nil }
        return occurrenceFilter
    }

    private var showingFirstPage: Bool {
        hasPreparedOccurrences && occurrenceIndex.previews.count < occurrences.count
    }

    /// The reader's word replacer (e.g. LORD → Yehovah) applied to lexicon prose, as the original does.
    private func replaced(_ text: String) -> String {
        // Lexicon prose sometimes starts with a stray space (" to procreate…").
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return app.wordReplacerEnabled ? WordReplacer.apply(text, rules: app.wordReplacerRules) : text
    }

    /// Gloss shown for an entry; Strong's "unrepresented in English" (H853) gets the original's plain explanation.
    private func displayGloss(_ e: LexiconEntry) -> String {
        if e.gloss.lowercased().contains("unrepresented in english") {
            return replaced("Untranslated particle (\(e.strongsNum)) — marks the definite direct object in Hebrew; has no English equivalent and is not rendered in translation")
        }
        return replaced(e.gloss)
    }

    /// BDB notes with grammatical abbreviations expanded (italic, accent) — original LexiconPanel BdbNotesText.
    /// Case- and diacritic-insensitive find highlights.
    private func markFind(_ text: AttributedString) -> AttributedString {
        let q = findQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard findShown, q.count >= 2 else { return text }
        var out = text
        var start = out.startIndex
        while start < out.endIndex, let r = out[start...].range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) {
            out[r].backgroundColor = Color.yellow.opacity(0.45)
            start = r.upperBound
        }
        return out
    }

    private var findRequest: FindRequest? {
        let query = findQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard findShown, query.count >= 2, entry?.strongsNum == warmKey.strongsID else { return nil }
        return FindRequest(number: strongsId, query: query, rendering: previewsRenderingKey,
                           filter: occurrenceIndex.filter, count: occurrenceIndex.previews.count)
    }

    private func entryMatches(_ e: LexiconEntry, query: String) -> (sections: [FindSection], count: Int) {
        let pronunciation = [e.transliteration, e.pronunciation].filter { !$0.isEmpty }.joined(separator: " · ")
        let extended = e.strongsNum.hasPrefix("H") ? BdbNotes.tokens(replaced(e.extendedDef)).map { token in
            switch token {
            case .text(let text), .number(let text), .abbr(let text, _): text
            }
        }.joined() : replaced(e.extendedDef)
        var fields: [(FindSection, String)] = [
            (.headword, e.lemma), (.headword, pronunciation), (.gloss, displayGloss(e)),
            (.definition, replaced(e.definition)), (.derivation, replaced(e.derivation)), (.extended, extended)
        ]
        for row in related {
            fields += [row.strongsNum, row.lemma, row.gloss].map { (.related(row.strongsNum), $0) }
        }
        var sections: [FindSection] = []
        var count = 0
        for (section, text) in fields {
            var start = text.startIndex
            while start < text.endIndex,
                  let match = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive],
                                         range: start..<text.endIndex), match.upperBound > start {
                count += 1
                if sections.last != section { sections.append(section) }
                start = match.upperBound
            }
        }
        return (sections, count)
    }

    private func moveFind(_ direction: Int, in sections: [FindSection], rows: [Int], proxy: ScrollViewProxy) {
        guard !sections.isEmpty else { return }
        findSection = (min(findSection, sections.count - 1) + direction + sections.count) % sections.count
        scrollToFind(sections[findSection], rows: rows, proxy: proxy)
    }

    private func scrollToFind(_ section: FindSection, rows: [Int], proxy: ScrollViewProxy) {
        pendingFindOccurrence = nil
        if case .occurrence(let key) = section {
            guard let index = rows.firstIndex(where: { OccurrenceKey(occurrences[$0]) == key }) else { return }
            if index >= visibleOccurrences {
                visibleOccurrences = min(rows.count, (index / 40 + 1) * 40)
                pendingFindOccurrence = key
            } else {
                proxy.scrollTo(key, anchor: .top)
            }
        } else {
            proxy.scrollTo(section, anchor: .top)
        }
    }

    /// Definition / derivation text with Strong's cross-references as links (⌘-click opens a new tab on the Mac).
    private func linkedText(_ text: String, lang: Character) -> some View {
        var out = AttributedString()
        for token in StrongsRefTokens.tokens(text, lang: lang) {
            switch token {
            case .text(let t): out += AttributedString(t)
            case .ref(let id):
                var a = AttributedString(id)
                a.link = URL(string: "berean-lexicon:\(id)")
                a.font = .body.monospaced()
                a.foregroundColor = .accentColor
                out += a
            }
        }
        let marked = markFind(out)
        return Group {
            #if os(macOS)
            if marked.runs.contains(where: { $0.link != nil }) {
                ReferenceLinkText(text: marked)
            } else {
                Text(marked).textSelection(.enabled)
            }
            #else
            Text(marked).textSelection(.enabled)
            #endif
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Context menu for a Strong's number (original StrongsContextMenu.tsx).
    @ViewBuilder private func strongsMenu(_ id: String, gloss: String) -> some View {
        Button("Open", systemImage: "character.book.closed") { app.navigateLexicon(id, in: tabId) }
        Button("Open in New Tab", systemImage: "plus.square.on.square") {
            openDestination { app.openLexicon(id, from: app.findTab(tabId), intent: .newTab) }

        }
        Divider()
        Button("Copy \(id)", systemImage: "doc.on.doc") { copyToPasteboard(id) }
        Button("Copy Reference", systemImage: "number") { copyToPasteboard("Strong's \(id)") }
        if !gloss.isEmpty { Button("Copy \(id) with Gloss", systemImage: "doc.on.doc") { copyToPasteboard("Strong's \(id) — \(gloss)") } }
    }

    /// Short form for Copy with Gloss.
    private func entrySummary(_ e: LexiconEntry) -> String {
        let translit = e.transliteration.isEmpty ? "" : " (\(e.transliteration))"
        let gloss = displayGloss(e)
        return "\(e.strongsNum) \(e.lemma)\(translit)" + (gloss.isEmpty ? "" : " — \(gloss)")
    }

    private func copyToPasteboard(_ s: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string)
        #else
        UIPasteboard.general.string = s
        #endif
    }

    private var lexiconLinkAction: OpenURLAction {
        OpenURLAction { url in
            guard url.scheme == "berean-lexicon", let id = StrongsId.normalize(url.absoluteString.replacingOccurrences(of: "berean-lexicon:", with: "")) else { return .systemAction }
            #if os(macOS)
            if NSEvent.modifierFlags.contains(.command) { app.openLexicon(id, intent: .newTab); return .handled }
            #endif
            app.navigateLexicon(id, in: tabId)
            return .handled
        }
    }

    var body: some View {
        // Capture the indexed source as a pair. Lazy row closures may outlive
        // the render pass while another entry or replacement set is installed.
        let source = occurrences
        let arrangement = occurrenceIndex
        let occurrenceMatches = arrangement.rows
        let visibleRows = occurrenceMatches.prefix(visibleOccurrences)
        let request = findRequest
        let matches = findResult?.request == request ? findResult : nil
        let sections = matches?.sections ?? []
        let matchingDestinations = matches?.destinations ?? []
        ScrollViewReader { proxy in
            GeometryReader { viewport in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let e = entry, e.strongsNum == warmKey.strongsID {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(markFind(AttributedString(e.lemma))).font(.system(size: compact ? 28 : 36, weight: .regular, design: .serif))
                            Text(markFind(AttributedString([e.transliteration, e.pronunciation].filter { !$0.isEmpty }.joined(separator: " · ")))).foregroundStyle(.secondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .id(FindSection.headword)
                        .contextMenu {
                            copyEntryButton(e)
                            Button("Copy \(e.strongsNum)", systemImage: "number") { copyToPasteboard(e.strongsNum) }
                            Button("Copy \(e.strongsNum) with Gloss", systemImage: "doc.on.doc") { copyToPasteboard(entrySummary(e)) }
                            Button("Copy \(e.lemma)", systemImage: "character") { copyToPasteboard(e.lemma) }
                        }
                        if !e.gloss.isEmpty { linkedText(displayGloss(e), lang: e.strongsNum.first ?? "H").font(.headline).environment(\.openURL, lexiconLinkAction).id(FindSection.gloss) }
                        if !e.definition.isEmpty { section("Definition") { linkedText(replaced(e.definition), lang: e.strongsNum.first ?? "H").environment(\.openURL, lexiconLinkAction) }.id(FindSection.definition) }
                        if !e.derivation.isEmpty { section("Derivation") { linkedText(replaced(e.derivation), lang: e.strongsNum.first ?? "H").environment(\.openURL, lexiconLinkAction) }.id(FindSection.derivation) }
                        if !e.extendedDef.isEmpty, !compact {
                            if e.strongsNum.hasPrefix("H") {
                                section("BDB Notes") { BdbSelectableText(text: replaced(e.extendedDef), findQuery: findShown ? findQuery : "").frame(maxWidth: .infinity, alignment: .leading) }.id(FindSection.extended)
                            } else {
                                section("Extended") { Text(markFind(AttributedString(replaced(e.extendedDef)))).textSelection(.enabled) }.id(FindSection.extended)
                            }
                        }
                        if relatedNotesEntry == strongsId, !relatedNotes.isEmpty || relatedNotesError {
                            DisclosureGroup(isExpanded: $relatedNotesExpanded) {
                                if relatedNotesError {
                                    Text("Notes could not be loaded. Reopen this entry to try again.")
                                        .font(.callout).foregroundStyle(.secondary)
                                } else {
                                    ForEach(relatedNotes) { note in
                                        Button {
                                            openDestination { app.openNote(note.id, fromList: tabId) }
                                        } label: {
                                            NoteRowView(note: note)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .padding(.vertical, 4)
                                                .contentShape(.rect)
                                        }
                                        .buttonStyle(OptionButtonStyle())
                                        .contextMenu {
                                            Button("Open in New Tab", systemImage: "plus.square.on.square") {
                                                openDestination { app.openNote(note.id, newTab: true, fromList: tabId, intent: .newTab) }
                                            }
                                        }
                                    }
                                }
                            } label: {
                                Label(relatedNotesError ? "My Notes" : "My Notes (\(relatedNotes.count))", systemImage: "note.text")
                                    .font(.headline)
                            }
                        }
                        if !related.isEmpty {
                            section("Derived Terms") {
                                ForEach(related, id: \.strongsNum) { r in
                                    Button { app.navigateLexicon(r.strongsNum, in: tabId) } label: {
                                        derivedTermLabel(r, expanded: matchingDestinations.contains(.related(r.strongsNum)))
                                            .frame(minHeight: entryControlHeight)
                                            .contentShape(.rect)
                                    }.buttonStyle(OptionButtonStyle())
                                    .contextMenu { strongsMenu(r.strongsNum, gloss: r.gloss) }
                                    .id(FindSection.related(r.strongsNum))
                                }
                            }
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Occurrences")
                                .font(.headline)
                                .accessibilityAddTraits(.isHeader)
                                .id("occurrences-heading")
                            if occurrenceLoadFailed {
                                Text("Occurrences couldn’t be loaded.").foregroundStyle(.secondary)
                                Button("Try Again", systemImage: "arrow.clockwise") { entryLoadRevision = UUID() }
                            } else if !hasPreparedOccurrences {
                                ProgressView().accessibilityLabel("Loading occurrences")
                            } else if occurrences.isEmpty {
                                Text("No occurrences found").foregroundStyle(.secondary)
                            } else {
                                let forms = arrangement.forms
                                occurrenceSummary(showingFirstPage ? source.count : occurrenceMatches.count,
                                                  words: arrangement.orderedWords)
                                if occurrencesTruncated {
                                    Text("This preview shows a sample. Open the full entry to see all occurrences.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                FlowLayout(spacing: 6) {
                                    occurrenceFilters(books: arrangement.books, forms: forms, canSort: arrangement.scopedCount > 1 || sortByMatches)
                                        .disabled(showingFirstPage)
                                    Button("Search Scripture", systemImage: "magnifyingglass") {
                                        openDestination { app.openSearch(e.strongsNum, reuseTab: true, returningTo: tabId) }
                                    }
                                    .buttonStyle(OptionButtonStyle())
                                    .accessibilityHint("Search all texts for \(e.strongsNum)")
                                    .help("Search Scripture for \(e.strongsNum)")
                                    if compact {
                                        Button("Open Full Lexicon", systemImage: "arrow.up.right.square", action: openFullLexicon)
                                        .buttonStyle(OptionButtonStyle())
                                    }
                                }
                                if hasOccurrenceFilters { activeOccurrenceOptions }
                                if occurrenceMatches.isEmpty {
                                    Text(occurrencesTruncated
                                         ? "No loaded occurrences match these filters."
                                         : "No occurrences match these filters.")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                    if hasOccurrenceFilters {
                                        Button("Reset Filters", systemImage: "arrow.counterclockwise", action: resetOccurrenceFilters)
                                            .buttonStyle(OptionButtonStyle())
                                    }
                                }
                            }
                            LazyVStack(alignment: .leading, spacing: 8) {
                                ForEach(visibleRows, id: \.self) { index in
                                    let o = source[index]
                                    let key = OccurrenceKey(o)
                                    let preview = arrangement.previews[index]
                                    VStack(alignment: .leading, spacing: 4) {
                                        if let heading = arrangement.headings[index] {
                                            occurrenceGroupHeading(heading)
                                        }
                                        occurrenceRow(o, preview: preview, key: key, width: viewport.size.width - 46,
                                                      expanded: matchingDestinations.contains(.occurrence(key)))
                                    }
                                    .id(key)
                                }
                            }
                            FlowLayout(spacing: 8) {
                                if occurrenceMatches.count > visibleOccurrences {
                                    Button("Show More", systemImage: "chevron.down") {
                                        visibleOccurrences = min(visibleOccurrences + 40, occurrenceMatches.count)
                                    }
                                    .help("Show the next page of occurrences")
                                    Button(occurrencesTruncated ? "Show All Loaded" : "Show All \(occurrenceMatches.count.formatted())") {
                                        visibleOccurrences = occurrenceMatches.count
                                    }
                                }
                                if visibleRows.count > 40 {
                                    Button("Show Fewer", systemImage: "chevron.up") {
                                        visibleOccurrences = 40
                                        proxy.scrollTo("occurrences-heading", anchor: .top)
                                    }
                                }
                            }
                            .buttonStyle(OptionButtonStyle())
                        }
                    } else if occurrenceLoadFailed {
                        ContentUnavailableView {
                            Label("Couldn’t Load Entry", systemImage: "character.book.closed")
                        } actions: {
                            Button("Try Again") { entryLoadRevision = UUID() }
                        }
                    } else if loaded && entry == nil {
                        ContentUnavailableView("No entry for \(strongsId)", systemImage: "character.book.closed")
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .frame(width: max(1, viewport.size.width - 32), alignment: .leading)
                .padding(16)
            }
            .scrollPosition($scrollPosition)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                max(0, geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, offset in
                guard !compact, occurrencesReady, ownsEntry,
                      entry?.strongsNum == warmKey.strongsID,
                      restoredScrollEntry == strongsId else { return }
                app.lexiconScrollOffsets[tabId, default: [:]][strongsId] = offset
                app.lexiconScrollRenderingKeys[tabId, default: [:]][strongsId] = app.wordReplacerKey
            }
            .task(id: restorationReady) {
                guard !compact, restorationReady, ownsEntry,
                      entry?.strongsNum == warmKey.strongsID else { return }
                synchronizeOccurrenceOptions()
                guard !didRestoreScroll || app.lexiconOccurrenceReturns[tabId]?[strongsId] != nil else { return }
                var options = occurrenceOptions
                let pendingReturn = app.lexiconOccurrenceReturns[tabId]?[strongsId]
                var placed = false
                defer {
                    if (placed || occurrenceOptions != options), !Task.isCancelled, ownsEntry, restorationReady {
                        restoredScrollEntry = strongsId
                        didRestoreScroll = true
                        if !placed, let pendingReturn, app.lexiconOccurrenceReturns[tabId]?[strongsId] == pendingReturn {
                            app.lexiconOccurrenceReturns[tabId]?.removeValue(forKey: strongsId)
                        }
                    }
                }
                if let key = pendingReturn,
                   let index = occurrenceMatches.firstIndex(where: { OccurrenceKey(source[$0]) == key }) {
                    let requiredLimit = (index / 40 + 1) * 40
                    visibleOccurrences = max(visibleOccurrences, requiredLimit)
                    options = occurrenceOptions
                    await Task.yield()
                    guard !Task.isCancelled, ownsEntry, restorationReady, occurrenceOptions == options,
                          app.lexiconOccurrenceReturns[tabId]?[strongsId] == key else { return }
                    proxy.scrollTo(key, anchor: .center)
                    app.lexiconOccurrenceReturns[tabId]?.removeValue(forKey: strongsId)
                    // Discard the older browsing offset after an explicit return.
                    app.lexiconScrollOffsets[tabId]?.removeValue(forKey: strongsId)
                } else if !restoredWithChangedWordReplacement,
                          let offset = app.lexiconScrollOffsets[tabId]?[strongsId] {
                    await Task.yield()
                    guard !Task.isCancelled, ownsEntry, restorationReady, occurrenceOptions == options else { return }
                    scrollPosition.scrollTo(y: offset)
                } else {
                    scrollPosition.scrollTo(edge: .top)
                }
                if let pendingReturn, !Task.isCancelled, ownsEntry,
                   app.lexiconOccurrenceReturns[tabId]?[strongsId] == pendingReturn {
                    // The matching occurrence may have been filtered out while away.
                    app.lexiconOccurrenceReturns[tabId]?.removeValue(forKey: strongsId)
                }
                placed = true
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if compact {
                    compactEntryHeader
                } else if findShown {
                    HStack(spacing: 8) {
                        TextField("Find in Entry", text: $findQuery).textFieldStyle(.plain).focused($findFocused)
                            .onSubmit { moveFind(1, in: sections, rows: occurrenceMatches, proxy: proxy) }
                            .onKeyPress(.escape) { findShown = false; findQuery = ""; return .handled }
                        if request != nil, matches == nil {
                            ProgressView().controlSize(.small).accessibilityLabel("Finding matches")
                        } else if let matches {
                            Text(sections.count > 1
                                 ? "\(min(findSection + 1, sections.count))/\(sections.count) results"
                                 : matches.count == 1 ? "1 match" : "\(matches.count) matches")
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        Button("Previous Matching Section", systemImage: "chevron.up") {
                            moveFind(-1, in: sections, rows: occurrenceMatches, proxy: proxy)
                        }
                            .disabled(sections.count < 2)
                        Button("Next Matching Section", systemImage: "chevron.down") {
                            moveFind(1, in: sections, rows: occurrenceMatches, proxy: proxy)
                        }
                            .disabled(sections.count < 2)
                        Button("Close Find", systemImage: "xmark") { findShown = false; findQuery = "" }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.interactivePlain)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .glassEffectCompat(interactive: true)
                    .padding(.horizontal, 16).padding(.vertical, 6)
                }
            }
            .task(id: request) {
                guard let request, let entry else { findResult = nil; return }
                let prose = entryMatches(entry, query: request.query)
                let names = Dictionary(uniqueKeysWithValues: availableTexts.map { ($0.id, $0.short) })
                guard let passages = try? await arrangement.find(request.query, in: source, editions: names, label: { row in
                    ResolvedPassage(textId: row.textId, bookId: row.bookId, chapter: row.chapter, verse: row.verseNum).label
                }), !Task.isCancelled, findRequest == request else { return }
                let found = prose.sections + passages.rows.map { FindSection.occurrence(OccurrenceKey(source[$0])) }
                findResult = FindResult(request: request, sections: found, destinations: Set(found),
                                        count: prose.count + passages.count)
            }
            .onChange(of: sections) { _, updated in
                findSection = 0
                if let first = updated.first {
                    scrollToFind(first, rows: occurrenceMatches, proxy: proxy)
                } else {
                    pendingFindOccurrence = nil
                }
            }
            .task(id: pendingFindOccurrence) {
                guard let key = pendingFindOccurrence, matchingDestinations.contains(.occurrence(key)),
                      visibleRows.contains(where: { OccurrenceKey(source[$0]) == key }) else { return }
                await Task.yield()
                guard !Task.isCancelled, pendingFindOccurrence == key else { return }
                proxy.scrollTo(key, anchor: .top)
                pendingFindOccurrence = nil
            }
            }
        }
        .toolbar {
            // Full Lexicon tab: previous / next entry and search live in the window toolbar (top right).
            if !compact {
                ToolbarItemGroup(placement: .primaryAction) {
                    toolbarAdjacentButton(adjacent.previous, title: "Previous Entry", symbol: "chevron.backward")
                    toolbarAdjacentButton(adjacent.next, title: "Next Entry", symbol: "chevron.forward")
                }
                #if os(macOS)
                if #available(macOS 26.0, *) { ToolbarSpacer(.fixed, placement: .primaryAction) }
                #endif
                ToolbarItemGroup(placement: .primaryAction) {
                    #if os(iOS)
                    Menu {
                        entryTools
                    } label: {
                        Label("Entry Tools", systemImage: "ellipsis.circle")
                    }
                    .menuIndicator(.hidden)
                    #else
                    entryTools
                    #endif
                    entryGuideButton
                        .clickableCursor()
                }
            }
        }
        .id(strongsId)
        .task(id: pendingFilter) {
            guard ownsEntry, let filter = pendingFilter, let key = previewsRenderingKey else { return }
            guard let updated = try? await occurrenceIndex.filtered(occurrences, by: filter),
                  !Task.isCancelled, ownsEntry, pendingFilter == filter, previewsRenderingKey == key else { return }
            occurrenceIndex = updated
        }
        .task(id: "\(strongsId)|\(app.wordReplacerKey)") {
            let key = app.wordReplacerKey
            guard ownsEntry, !occurrencesLoading, let core = loadedCore,
                  previewsRenderingKey != key else { return }
            var filter = occurrenceFilter
            filter.words = []
            guard let updated = try? await LexiconOccurrenceIndex.prepare(core, filter: filter,
                replacerEnabled: app.wordReplacerEnabled, rules: app.wordReplacerRules),
                !Task.isCancelled, ownsEntry, !occurrencesLoading, app.wordReplacerKey == key else { return }
            // Commit a complete replacement together; keep the old rows and
            // current page mounted while the new snippets are prepared.
            if previewsRenderingKey != key { selectedRenderings = [] }
            occurrenceIndex = updated
            previewsRenderingKey = key
            app.retainLexiconEntry(WarmSnapshot(core: core, renderingKey: key, index: updated), for: warmKey)
        }
        .onChange(of: occurrenceOptions) { _, _ in synchronizeOccurrenceOptions() }
        .task(id: "notes|\(strongsId)|\(app.notesRevision)") {
            guard ownsEntry else { return }
            let revision = app.notesRevision
            if relatedNotesEntry == strongsId, relatedNotesRevision == revision { return }
            if relatedNotesEntry != strongsId { relatedNotesExpanded = false }
            loadedRelatedNotes = []
            relatedNotesEntry = strongsId
            relatedNotesRevision = nil
            relatedNotesFailed = false
            do {
                let notes = try await app.notesCitingStrongs(strongsId)
                guard !Task.isCancelled, ownsEntry, app.notesRevision == revision else { return }
                loadedRelatedNotes = notes
                relatedNotesRevision = revision
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, ownsEntry, app.notesRevision == revision else { return }
                relatedNotesFailed = true
                relatedNotesRevision = revision
            }
        }
        .task(id: entryLoadRevision) {
            guard ownsEntry else { return }
            occurrenceLoadFailed = false
            // A still-mounted view may outlive a background cache purge. Keep
            // its completed list even when the entry exceeds the cache budget.
            if let core = loadedCore, core.entry.strongsNum == warmKey.strongsID,
               previewsRenderingKey == app.wordReplacerKey, occurrenceIndex.previews.count == core.occurrences.count,
               app.lexiconEntrySnapshots[warmKey] == nil {
                occurrencesLoading = false
                return
            }
            if let snapshot = app.lexiconEntrySnapshots[warmKey], snapshot.renderingKey == app.wordReplacerKey {
                installCore(snapshot.core)
                occurrenceIndex = snapshot.index
                previewsRenderingKey = snapshot.renderingKey
                occurrencesLoading = false
                app.retainLexiconEntry(snapshot, for: warmKey)
                return
            }
            occurrencesLoading = true
            do {
                let core: LexiconEntrySnapshot
                if let existing = loadedCore ?? app.lexiconEntrySnapshots[warmKey]?.core {
                    core = existing
                } else {
                    // Cold entries still show their definition while occurrences load.
                    if entry == nil {
                        let first = await app.lexicon.entry(strongsId)
                        guard !Task.isCancelled, ownsEntry else { return }
                        entry = first
                        loaded = first != nil
                    }
                    guard let fetched = try await app.lexicon.loadTaggedEntrySnapshot(strongsId, quickLimit: warmKey.quickLimit) else {
                        guard !Task.isCancelled, ownsEntry else { return }
                        loaded = true
                        occurrencesLoading = false
                        return
                    }
                    core = fetched
                }
                guard !Task.isCancelled, ownsEntry else { return }
                var key: String
                var updated: LexiconOccurrenceIndex
                repeat {
                    key = app.wordReplacerKey
                    let enabled = app.wordReplacerEnabled
                    let rules = app.wordReplacerRules
                    let filter = occurrenceFilter
                    var prefix: [OccurrencePreview] = []
                    if LexiconOccurrenceIndex.canShowFirstPage(total: core.occurrences.count, filter: filter, limit: visibleOccurrences) {
                        let first = try await LexiconOccurrenceIndex.prepare(core, filter: filter, replacerEnabled: enabled,
                                                                           rules: rules, firstPageOnly: true)
                        guard !Task.isCancelled, ownsEntry else { return }
                        let target = app.lexiconOccurrenceReturns[tabId]?[strongsId]
                        if app.wordReplacerKey == key,
                           target == nil || first.rows.contains(where: { OccurrenceKey(core.occurrences[$0]) == target }) {
                            installCore(core)
                            occurrenceIndex = first
                            previewsRenderingKey = key
                        }
                        prefix = first.previews
                    }
                    updated = try await LexiconOccurrenceIndex.prepare(core, filter: filter, replacerEnabled: enabled,
                                                                       rules: rules, preparedPrefix: prefix)
                    guard !Task.isCancelled, ownsEntry else { return }
                } while app.wordReplacerKey != key
                installCore(core)
                occurrenceIndex = updated
                previewsRenderingKey = key
                occurrencesLoading = false
                app.retainLexiconEntry(WarmSnapshot(core: core, renderingKey: key, index: updated), for: warmKey)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, ownsEntry else { return }
                occurrenceLoadFailed = true
                occurrencesLoading = false
                loaded = true
            }
        }
    }

    private func synchronizeOccurrenceOptions() {
        guard !compact, occurrencesReady, ownsEntry else { return }
        let options = occurrenceOptions
        let previous = app.lexiconOccurrenceOptions[tabId]?[strongsId]
        let filtersChanged = previous.map {
            $0.edition != options.edition || $0.book != options.book || $0.renderings != options.renderings
                || $0.sortByMatches != options.sortByMatches || $0.groupByWording != options.groupByWording
                || $0.wordReplacerKey != options.wordReplacerKey
        } ?? false
        let staleOffset = app.lexiconScrollOffsets[tabId]?[strongsId] != nil
            && app.lexiconScrollRenderingKeys[tabId]?[strongsId] != options.wordReplacerKey
        if filtersChanged || staleOffset {
            app.lexiconScrollOffsets[tabId]?.removeValue(forKey: strongsId)
            app.lexiconScrollRenderingKeys[tabId]?.removeValue(forKey: strongsId)
        }
        app.lexiconOccurrenceOptions[tabId, default: [:]][strongsId] = options
    }

    private func installCore(_ core: LexiconEntrySnapshot) {
        loadedCore = core
        entry = core.entry
        related = core.related
        adjacent = (core.previous, core.next)
        occurrences = core.occurrences
        occurrencesTruncated = core.truncated
        loaded = true
    }

    private func derivedTermLabel(_ term: LexiconRelated, expanded: Bool) -> some View {
        let number = Text(markFind(AttributedString(term.strongsNum))).monospaced().foregroundStyle(Color.accentColor)
        let lemma = Text(markFind(AttributedString(term.lemma)))
        let gloss = Text(markFind(AttributedString(term.gloss))).foregroundStyle(.secondary)
        return HStack(alignment: compact ? .firstTextBaseline : .center, spacing: 8) {
            if compact {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        number.fixedSize()
                        lemma.fixedSize(horizontal: false, vertical: true)
                    }
                    if !term.gloss.isEmpty {
                        gloss.font(.callout).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                number
                lemma
                gloss.lineLimit(expanded ? nil : 1)
                Spacer(minLength: 0)
            }
            Image(systemName: "chevron.forward")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }

    private func occurrenceRow(_ occurrence: LexiconOccurrence, preview: OccurrencePreview,
                               key: OccurrenceKey, width: CGFloat, expanded: Bool) -> some View {
        let passage = ResolvedPassage(textId: occurrence.textId, bookId: occurrence.bookId,
                                      chapter: occurrence.chapter, verse: occurrence.verseNum)
        let verse = SharedScriptureVerse(passage: passage, text: occurrence.text, tagged: occurrence.textTagged,
                                         bible: app.bible, clipboard: app.verseClipboard(textId: passage.textId))
        return Button {
            openOccurrence(passage, key: key)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(markFind(AttributedString(passage.label))).font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                    Text(markFind(AttributedString(textInfo(passage.textId).short)))
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                Text(markFind(highlighted(preview, width: width, expanded: expanded))).font(.callout).foregroundStyle(.secondary)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: entryControlHeight, alignment: .leading)
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(OptionButtonStyle())
        .contextMenu {
            Button("Open Verse", systemImage: "book") { openOccurrence(passage, key: key) }
            Button("Open in New Tab", systemImage: "plus.square") { openOccurrence(passage, key: key, newTab: true, intent: .newTab) }
            Divider()
            if !preview.text.isEmpty {
                Button("Copy Verse", systemImage: "doc.on.doc") {
                    Task {
                        Clipboard.copy(await verse.formattedText())
                        AccessibilityNotification.Announcement("Verse copied").post()
                    }
                }
            }
            Button("Copy Reference", systemImage: "number") {
                Clipboard.copy(verse.reference)
                AccessibilityNotification.Announcement("Reference copied").post()
            }
        }
    }

    private func openOccurrence(_ passage: ResolvedPassage, key: OccurrenceKey, newTab: Bool = false,
                                intent: TabOpeningIntent = .automatic) {
        if !compact { app.lexiconOccurrenceReturns[tabId, default: [:]][strongsId] = key }
        openDestination { app.visitScripture(passage, reuseTab: !newTab, returningTo: tabId, intent: intent) }
    }

    // Wait for the phone inspector to leave before replacing its owner tab.
    // Moving the reader first can strand an empty sheet over the destination.
    private func openDestination(_ action: @escaping () -> Void) {
        #if os(iOS)
        if let performDestination { performDestination(action); return }
        if compact { dismiss() }
        #endif
        action()
    }

    private var hasOccurrenceFilters: Bool {
        occurrenceEdition != nil || occurrenceBook != nil || !selectedRenderings.isEmpty || sortByMatches
    }

    private func openFullLexicon() {
        let transfer = hasOccurrenceFilters || groupByWording
            ? OccurrenceOptions(pageLimit: 40, edition: occurrenceEdition, book: occurrenceBook,
                                renderings: selectedRenderings, sortByMatches: sortByMatches,
                                wordReplacerEnabled: app.wordReplacerEnabled, wordReplacerKey: app.wordReplacerKey, groupByWording: groupByWording)
            : nil
        openDestination { showFullLexicon(transfer) }
    }

    private func showFullLexicon(_ transfer: OccurrenceOptions?) {
        app.openLexicon(strongsId, reuseTab: true)
        guard let transfer, let destination = app.activeTab,
              destination.tabType == .lexicon,
              destination.state["strongsNum"]?.stringValue?.string == strongsId else { return }
        if app.lexiconOccurrenceOptions[destination.id]?[strongsId] != transfer {
            app.lexiconScrollOffsets[destination.id]?.removeValue(forKey: strongsId)
            app.lexiconOccurrenceOptions[destination.id, default: [:]][strongsId] = transfer
        }
    }

    private func resetOccurrenceFilters() {
        occurrenceEdition = nil
        occurrenceBook = nil
        selectedRenderings = []
        sortByMatches = false
        visibleOccurrences = 40
        occurrenceFilterList = nil
        occurrenceFilterQuery = ""
    }

    private var activeOccurrenceOptions: some View {
        FlowLayout(spacing: 6) {
            if let occurrenceEdition {
                occurrenceOptionChip(textInfo(occurrenceEdition).short, kind: "edition") { self.occurrenceEdition = nil }
            }
            if let occurrenceBook {
                occurrenceOptionChip(Reference.bookName(occurrenceBook), kind: "book") { self.occurrenceBook = nil }
            }
            if !selectedRenderings.isEmpty {
                let title = selectedRenderings.count == 1
                    ? selectedRenderings.first ?? ""
                    : "\(selectedRenderings.count) tagged words"
                occurrenceOptionChip(title, kind: "tagged words") { selectedRenderings = [] }
            }
            if sortByMatches {
                occurrenceOptionChip("Most Matches", kind: "sort") { sortByMatches = false }
            }
        }
    }

    private func occurrenceOptionChip(_ title: String, kind: String, clear: @escaping () -> Void) -> some View {
        Button {
            clear()
            visibleOccurrences = 40
        } label: {
            HStack(spacing: 5) {
                Text(title).lineLimit(1)
                Image(systemName: "xmark").font(.caption2.weight(.semibold))
            }
            .font(.caption)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(.quaternary, in: .capsule)
            .frame(minHeight: entryControlHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .accessibilityLabel("Clear \(kind): \(title)")
        .help("Clear \(kind)")
    }

    private func occurrenceSummary(_ count: Int, words: [String]) -> some View {
        let ordered = selectedRenderings.isEmpty ? words : words.filter { selectedRenderings.contains($0) }
        let examples = ordered.prefix(2).map { "“\($0)”" }.joined(separator: ", ")
        let more = ordered.count > 2 ? " +\(ordered.count - 2)" : ""
        let counter = Text(occurrenceCountLabel(count)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
        return VStack(alignment: .leading, spacing: 4) {
            if ordered.count > 1 || groupByWording || showingFirstPage {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { counter; groupingButton }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 4) { counter; groupingButton }
                }
            } else {
                counter
            }
            if count > 0 {
                if showingFirstPage {
                    Text("Counting marked words…")
                        .font(.callout).foregroundStyle(.secondary)
                } else if ordered.isEmpty {
                    Text("No visible word is marked for \(strongsId) in these passages.")
                        .font(.caption).foregroundStyle(.secondary)
                } else if groupByWording {
                    Text("Each passage appears under its first matching word.")
                        .font(.caption).foregroundStyle(.secondary)
                } else if selectedRenderings.isEmpty {
                    Text("Tagged \(strongsId) · \(examples)\(more)")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("Words tagged \(strongsId) include \(examples)")
                }
            }
        }
    }

    private var groupingButton: some View {
        Button {
            groupByWording.toggle()
            visibleOccurrences = 40
        } label: {
            Label(groupByWording ? "Grouped by Word" : "Group by Word",
                  systemImage: groupByWording ? "checkmark" : "rectangle.3.group")
        }
        .buttonStyle(OptionButtonStyle(active: groupByWording))
        .disabled(showingFirstPage)
        .accessibilityAddTraits(groupByWording ? .isSelected : [])
        .help(groupByWording ? "Return to a single list" : "Group passages by the first matching word")
    }

    private func occurrenceGroupHeading(_ heading: OccurrencePreview.Heading) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(heading.wording ?? "No marked word").font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(heading.count.formatted()).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Rectangle().fill(.quaternary).frame(height: 1).accessibilityHidden(true)
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func occurrenceCountLabel(_ matches: Int) -> String {
        let total = occurrences.count.formatted()
        if occurrencesTruncated {
            return matches == occurrences.count ? "\(total) passages in preview" : "\(matches.formatted()) of \(total) preview passages"
        }
        if matches == occurrences.count { return matches == 1 ? "1 passage" : "\(total) passages" }
        return "\(matches.formatted()) of \(total) passages"
    }

    private func occurrenceFilters(books: [String: Int], forms: [String: Int], canSort: Bool) -> some View {
        Button("Filters", systemImage: hasOccurrenceFilters ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle") {
            occurrenceFilterList = nil
            occurrenceFilterQuery = ""
            showsOccurrenceFilters = true
        }
        .buttonStyle(OptionButtonStyle(active: hasOccurrenceFilters || showsOccurrenceFilters))
        .accessibilityHint(hasOccurrenceFilters ? "Occurrence filters are active" : "Filter and sort occurrences")
        .popover(isPresented: $showsOccurrenceFilters, arrowEdge: .bottom) {
            #if os(macOS)
            occurrenceFilterPanel(books: books, forms: forms, canSort: canSort)
                .padding(16)
                .frame(width: 320)
            #else
            ScrollView {
                occurrenceFilterPanel(books: books, forms: forms, canSort: canSort)
                    .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .presentationCompactAdaptation(.sheet)
            #endif
        }
    }

    private func occurrenceFilterPanel(books: [String: Int], forms: [String: Int], canSort: Bool) -> some View {
        let editions = occurrenceIndex.editions
        let bookOptions = Set(books.keys).union(occurrenceBook.map { [$0] } ?? [])
        let wordOptions = Set(forms.keys).union(selectedRenderings)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Occurrence Filters").font(.headline)
                Spacer()
                Button("Done") { showsOccurrenceFilters = false }
                    .buttonStyle(OptionButtonStyle())
            }
            Text("Narrow results").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            if editions.count > 1 {
                Picker("Edition", selection: $occurrenceEdition) {
                    Text("All Editions").tag(nil as String?)
                    ForEach(editions, id: \.self) { edition in
                        Text(textInfo(edition).short).tag(Optional(edition))
                    }
                }
                .pickerStyle(.menu).clickableCursor().optionHover()
            }
            if !bookOptions.isEmpty {
                occurrenceFilterDisclosure(.books, title: "Book", value: occurrenceBook.map { Reference.bookName($0) } ?? "All Books") {
                    occurrenceChoiceButton("All Books", selected: occurrenceBook == nil) {
                        occurrenceBook = nil
                        occurrenceFilterList = nil
                    }
                    let matching = bookOptions.filter { matchesOccurrenceFilter(Reference.bookName($0)) }
                        .sorted { (Reference.bookOrder($0), $0) < (Reference.bookOrder($1), $1) }
                    if matching.isEmpty { occurrenceFilterEmpty("No matching books") }
                    ForEach(matching, id: \.self) { book in
                        occurrenceChoiceButton(Reference.bookName(book), count: books[book] ?? 0,
                                               selected: occurrenceBook == book) {
                            occurrenceBook = book
                            occurrenceFilterList = nil
                        }
                    }
                }
            }
            if !wordOptions.isEmpty {
                occurrenceFilterDisclosure(.words, title: "Tagged Words",
                                           value: selectedRenderings.isEmpty ? "Any" : "\(selectedRenderings.count) selected") {
                    if !selectedRenderings.isEmpty {
                        Button("Clear Selected Words", systemImage: "xmark") { selectedRenderings.removeAll() }
                            .buttonStyle(OptionButtonStyle())
                    }
                    let ordered = wordOptions.filter(matchesOccurrenceFilter).sorted {
                        (-(forms[$0] ?? 0), $0) < (-(forms[$1] ?? 0), $1)
                    }
                    if ordered.isEmpty { occurrenceFilterEmpty("No matching tagged words") }
                    ForEach(ordered, id: \.self) { word in
                        occurrenceChoiceButton(word, count: forms[word] ?? 0, selected: selectedRenderings.contains(word)) {
                            if selectedRenderings.contains(word) { selectedRenderings.remove(word) }
                            else { selectedRenderings.insert(word) }
                        }
                    }
                }
            }
            if canSort {
                Divider()
                Picker("Order", selection: $sortByMatches) {
                    Text(compact ? "Default Order" : "Scripture Order").tag(false)
                    Text("Most Matches").tag(true)
                }
                .pickerStyle(.menu).clickableCursor().optionHover()
            }
            if hasOccurrenceFilters {
                Button("Reset Filters", action: resetOccurrenceFilters)
                    .buttonStyle(OptionButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: occurrenceEdition) { visibleOccurrences = 40 }
        .onChange(of: occurrenceBook) { visibleOccurrences = 40 }
        .onChange(of: selectedRenderings) { visibleOccurrences = 40 }
        .onChange(of: sortByMatches) { visibleOccurrences = 40 }
    }

    private func occurrenceFilterDisclosure<Choices: View>(_ list: OccurrenceFilterList, title: String, value: String,
                                                            @ViewBuilder choices: () -> Choices) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                occurrenceFilterList = occurrenceFilterList == list ? nil : list
                occurrenceFilterQuery = ""
            } label: {
                HStack {
                    Text(title)
                    Spacer()
                    Text(value).foregroundStyle(.secondary).lineLimit(1)
                    Image(systemName: occurrenceFilterList == list ? "chevron.up" : "chevron.down")
                        .font(.caption)
                }
            }
            .buttonStyle(OptionButtonStyle(active: occurrenceFilterList == list))
            if occurrenceFilterList == list {
                HStack(spacing: 4) {
                    TextField(list == .books ? "Find a book" : "Find a translated word", text: $occurrenceFilterQuery)
                        .textFieldStyle(.roundedBorder)
                        .focused($occurrenceFilterSearchFocused)
                        #if os(macOS)
                        .onAppear { occurrenceFilterSearchFocused = true }
                        #endif
                    if !occurrenceFilterQuery.isEmpty {
                        Button("Clear filter search", systemImage: "xmark.circle.fill") { occurrenceFilterQuery = "" }
                            .labelStyle(.iconOnly)
                            .buttonStyle(OptionButtonStyle())
                    }
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) { choices() }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 144)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(list == .books ? "Books" : "Translated Words")
            }
        }
    }

    private func matchesOccurrenceFilter(_ value: String) -> Bool {
        let query = occurrenceFilterQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty || value.localizedStandardContains(query)
    }

    private func occurrenceFilterEmpty(_ title: String) -> some View {
        Text(title)
            .font(.callout)
            .foregroundStyle(.secondary)
            .padding(8)
    }

    private func occurrenceChoice(_ title: String, count: Int? = nil, selected: Bool) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 4)
            if let count {
                Text(count, format: .number).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Image(systemName: "checkmark").opacity(selected ? 1 : 0).accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private func occurrenceChoiceButton(_ title: String, count: Int? = nil, selected: Bool,
                                        action: @escaping () -> Void) -> some View {
        Button(action: action) { occurrenceChoice(title, count: count, selected: selected) }
            .buttonStyle(OptionButtonStyle(active: selected))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(count.map { $0 == 1 ? "1 passage" : "\($0) passages" } ?? "")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var entryTools: some View {
        Button("Find in Entry", systemImage: "text.magnifyingglass") {
            findShown = true
            findFocused = true
        }
        .keyboardShortcut("f")
        .clickableCursor()
        .help("Find in this entry (⌘F)")
        Button("Search Lexicon", systemImage: "magnifyingglass") { app.openLexiconSearch() }
            .clickableCursor()
            .help("Search the Lexicon")
        if let entry, entry.strongsNum == warmKey.strongsID {
            copyEntryButton(entry)
                .clickableCursor()
        }
    }

    private func copyEntryButton(_ entry: LexiconEntry) -> some View {
        Button {
            copyToPasteboard(entry.dictionaryCopyText)
        } label: {
            Label("Copy Strong’s Number and Definition", systemImage: "doc.on.doc")
                .frame(minWidth: compact ? entryControlHeight : nil, minHeight: compact ? entryControlHeight : nil)
                .contentShape(.rect)
        }
        .help("Copy Strong’s number and definition")
    }

    private var entryGuideButton: some View {
        Button { showsEntryGuide = true } label: {
            Label("How to Read a Lexicon Entry", systemImage: "info.circle")
                .labelStyle(.iconOnly)
                .font(.body)
                .frame(width: entryControlHeight, height: entryControlHeight)
                .contentShape(.rect)
                .optionHover()
                .popover(isPresented: $showsEntryGuide, content: entryGuide)
        }
        .help("How to read a lexicon entry")
    }

    private func entryGuide() -> some View {
        LexiconEntryGuide { showsEntryGuide = false }
    }

    private var compactEntryHeader: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                compactHeaderRow(showsBackTitle: true)
                compactHeaderRow(showsBackTitle: false)
                VStack(alignment: .leading, spacing: 0) {
                    compactEntryHeading(showsBackTitle: false)
                    compactEntryActions
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            Divider()
        }
        #if os(macOS)
        .background(.bar)
        #endif
    }

    private func compactHeaderRow(showsBackTitle: Bool) -> some View {
        HStack(spacing: 4) {
            compactEntryHeading(showsBackTitle: showsBackTitle)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 4)
            compactEntryActions.fixedSize(horizontal: true, vertical: false)
        }
    }

    private func compactEntryHeading(showsBackTitle: Bool) -> some View {
        HStack(spacing: 6) {
            if let compactBack {
                let accessibilityLabel = compactBack.returnsToVerses ? "Back to Selected Verses" : "Back to Previous Entry"
                Button(action: compactBack.action) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.backward")
                        if showsBackTitle { Text(compactBack.returnsToVerses ? "Verses" : "Back") }
                    }
                    .font(.callout.weight(.semibold))
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, showsBackTitle ? 6 : 0)
                    .frame(minWidth: entryControlHeight, minHeight: entryControlHeight)
                    .contentShape(.rect)
                    .optionHover()
                }
                .foregroundStyle(Color.accentColor)
                .buttonStyle(.interactivePlain)
                .accessibilityLabel(accessibilityLabel)
                .help(accessibilityLabel)
            }
            Text(warmKey.strongsID)
                .font(.title3.monospaced().weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.8)
                .accessibilityLabel("Strong’s \(warmKey.strongsID)")
        }
    }

    private var compactEntryActions: some View {
        HStack(spacing: 2) {
            if let entry, entry.strongsNum == warmKey.strongsID {
                copyEntryButton(entry)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.interactivePlain)
                    .optionHover()
            }
            entryGuideButton.buttonStyle(.interactivePlain)
            entryNavigation
        }
    }

    private var entryNavigation: some View {
        HStack(spacing: 2) {
            adjacentButton(adjacent.previous, title: "Previous Entry", symbol: "chevron.backward")
            adjacentButton(adjacent.next, title: "Next Entry", symbol: "chevron.forward")
        }
    }

    private var entryControlHeight: CGFloat {
        #if os(iOS)
        44
        #else
        32
        #endif
    }

    private func toolbarAdjacentButton(_ destination: String?, title: String, symbol: String) -> some View {
        Button(title, systemImage: symbol) { if let destination { app.navigateLexicon(destination, in: tabId) } }
            .disabled(destination == nil)
            .clickableCursor(destination != nil)
            .help(destination.map { "\(title), \($0)" } ?? title)
    }

    private func adjacentButton(_ destination: String?, title: String, symbol: String) -> some View {
        Button {
            if let destination { app.navigateLexicon(destination, in: tabId) }
        } label: {
            Image(systemName: symbol)
                .frame(width: entryControlHeight, height: entryControlHeight)
                .contentShape(.rect)
                .optionHover()
        }
        .buttonStyle(.interactivePlain)
        .disabled(destination == nil)
        .accessibilityLabel(destination.map { "\(title), \($0)" } ?? title)
        .help(destination.map { "\(title), \($0)" } ?? title)
    }

    struct OccurrenceKey: Hashable, Sendable {
        let text: String
        let book: String
        let chapter: Int
        let verse: Int

        init(_ occurrence: LexiconOccurrence) {
            text = occurrence.textId
            book = occurrence.bookId
            chapter = occurrence.chapter
            verse = occurrence.verseNum
        }
    }

    typealias OccurrencePreview = LexiconOccurrenceDisplay

    private func highlighted(_ preview: OccurrencePreview, width: CGFloat, expanded: Bool) -> AttributedString {
        let spans = preview.matching(selectedRenderings)
        let context = Int(max(22, min(120, width / occurrenceCharacterWidth)))
        let words = preview.words
        let windows = preview.windows(for: spans, context: context, expanded: expanded, in: words)
        let marked = Set(spans.flatMap(\.range))
        var out = AttributedString()
        for window in windows {
            if !out.characters.isEmpty { out += AttributedString(" ") }
            if window.lowerBound > 0 { out += AttributedString("… ") }
            for index in window {
                if index > window.lowerBound { out += AttributedString(" ") }
                let word = words[index]
                let core = OccurrencePreview.core(word)
                guard marked.contains(index), !core.isEmpty else {
                    out += AttributedString(String(word))
                    continue
                }
                out += AttributedString(String(word[..<core.startIndex]))
                var emphasis = AttributedString(String(core))
                emphasis.font = .callout.bold()
                emphasis.foregroundColor = .primary
                emphasis.backgroundColor = Color.accentColor.opacity(0.17)
                out += emphasis
                out += AttributedString(String(word[core.endIndex...]))
            }
        }
        if let last = windows.last, last.upperBound < words.count { out += AttributedString(" …") }
        return out
    }

    @ViewBuilder func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).textCase(.uppercase).foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)   // VoiceOver heading rotor jumps between entry sections
            content()
        }
    }
}

/// Cross references for a verse: Classic (votes) or TSKe (grouped by heading), switchable as in the existing app.
/// The passage and source note have separate buttons. Inline styles never
/// introduce additional tap targets or expose the underlying link destination.
extension StudyCitationExcerpt {
    var formatted: AttributedString {
        var result = AttributedString()
        for part in parts {
            var text = AttributedString(part.text)
            var intent: InlinePresentationIntent = []
            for mark in part.marks {
                switch mark {
                case .bold: intent.insert(.stronglyEmphasized)
                case .italic: intent.insert(.emphasized)
                case .code: intent.insert(.code)
                case .strike: intent.insert(.strikethrough)
                case .underline: text.underlineStyle = .single
                case .highlight(let color):
                    text.backgroundColor = Color.highlight(color ?? "yellow").opacity(0.3)
                    text.foregroundColor = .primary
                case .link, .passage: text.foregroundColor = .primary
                }
            }
            if !intent.isEmpty { text.inlinePresentationIntent = intent }
            result += text
        }
        return result
    }
}

/// The sheet and the inspector can settle at a different size from their
/// first layout. Give the scroll view a stable row identity to keep visible
/// until the user takes over. Only restore when mounting a new result set.
private struct ReferenceReturnPosition: ViewModifier {
    let target: ReferenceDisclosure.Destination?
    @State private var position = ScrollPosition(idType: ReferenceDisclosure.Destination.self)

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onAppear {
                guard let target else { return }
                switch target {
                case .verse:
                    // The group can be taller than the viewport.
                    position.scrollTo(id: target, anchor: .top)
                case .link, .mention:
                    position.scrollTo(id: target, anchor: .center)
                }
            }
    }
}

struct CrossRefsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let bookId: String, chapter: Int, verse: Int?, textId: String
    var selectedVerses: [Int] = []
    let sourceTabID: String
    var performDestination: ((@escaping () -> Void) -> Void)?
    var ordinaryOpeningIntent: TabOpeningIntent = .automatic
    /// A temporary study preview has its own source. Switching it must not
    /// change the inspector underneath or the next ordinary lookup.
    var previewSource: String?
    @AppStorage("crossrefSource") private var preferredSource = "tske"
    private var source: String {
        get { disclosure.source ?? previewSource ?? preferredSource }
        nonmutating set {
            disclosure.source = newValue
            if previewSource == nil { preferredSource = newValue }
        }
    }
    @State private var loadedReference: String?
    @State private var groups: [ReferenceGroup] = []
    var studyState: StudyPaneState?
    @State private var localDisclosure = ReferenceDisclosure()
    @State private var retry = 0

    private var disclosure: ReferenceDisclosure {
        get { studyState?.visit.references ?? localDisclosure }
        nonmutating set {
            if let studyState { studyState.visit.references = newValue }
            else { localDisclosure = newValue }
        }
    }
    private var sectionKey: String { "\(selectionKey)|\(showingChapter)|\(source)" }
    private var sourceName: String { source == "notes" ? "My Notes" : source == "classic" ? "Classic" : "TSKe" }
    private var passageTitle: String {
        let label = ResolvedPassage(textId: textId, bookId: bookId, chapter: chapter,
                                    verse: scopedVerse, verseGroups: consecutiveVerseRuns(Set(scopedSelection))).label
        return textId == "lxx" ? label + " LXX" : label
    }
    @State private var failed = false
    @State private var indirectNotes: [StudyNoteConnections.Source] = []

    private var selectionKey: String {
        "\(textId)|\(bookId)|\(chapter)|\(verse.map(String.init) ?? "chapter")|\(selectedVerses)"
    }

    private var hasVerseScope: Bool { verse != nil || !selectedVerses.isEmpty }
    private var showingChapter: Bool { !hasVerseScope || disclosure.chapterScope == selectionKey }
    private var scopedVerse: Int? { showingChapter ? nil : verse }
    private var scopedSelection: [Int] { showingChapter ? [] : selectedVerses }
    private var usesVerseGroups: Bool { showingChapter || scopedSelection.count > 1 }

    private struct ReferenceGroup {
        let verse: Int
        let heading: String?
        let rows: [ReferenceRow]
        var unavailable = false
    }

    private struct ReferenceRow {
        let book: String
        let chapter: Int
        let verse: Int
        let end: Int?
        let text: String
        let detail: String?
        var textId = "kjva"
        var note: StudyNoteConnections.Connection?

        init(_ connection: StudyNoteConnections.Connection) {
            let link = connection.destination
            (book, chapter, verse, end, text) = (link.bookId, link.chapter, link.verse ?? 0, link.endVerse, "")
            textId = link.textId
            detail = nil
            note = connection
        }

        init(_ ref: CrossRef) {
            (book, chapter, verse, end, text) = (ref.bookId, ref.chapter, ref.verse, ref.endVerse, ref.text)
            detail = ref.votes > 0 ? String(ref.votes) : nil
        }

        init(_ ref: TskeRef) {
            (book, chapter, verse, end, text) = (ref.bookId, ref.chapter, ref.verse, ref.endVerse, ref.text)
            detail = ref.context
        }
    }

    var body: some View {
        let reference = "\(sectionKey)|\(source == "notes" ? app.notesRevision : 0)|\(retry)"
        let byVerse = usesVerseGroups ? Dictionary(grouping: groups, by: \.verse) : [:]
        let expandable = Set(byVerse.compactMap { number, groups in
            groups.contains { !$0.rows.isEmpty } ? number : nil
        })
        let first = ReferenceDisclosure.previewVerse(available: expandable, focus: scopedVerse, wholeChapter: showingChapter)
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text(passageTitle)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2).truncationMode(.middle)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if hasVerseScope {
                    let label = showingChapter ? "Show selected verses" : "Show whole chapter"
                    Button {
                        disclosure.chapterScope = showingChapter ? nil : selectionKey
                    } label: {
                        Label(label, systemImage: showingChapter ? "list.number" : "list.bullet")
                            .labelStyle(.iconOnly)
                            .frame(minWidth: controlHeight, minHeight: controlHeight)
                            .contentShape(.rect)
                            .optionHover()
                    }
                    .buttonStyle(.interactivePlain)
                    .help(label)
                }
                Menu {
                    Button { source = "tske" } label: {
                        Label("TSKe", systemImage: source == "tske" ? "checkmark" : "book")
                    }
                    Button { source = "classic" } label: {
                        Label("Classic", systemImage: source == "classic" ? "checkmark" : "book")
                    }
                    Button { source = "notes" } label: {
                        Label("My Notes", systemImage: source == "notes" ? "checkmark" : "note.text")
                    }
                } label: {
                    Label(sourceName, systemImage: "line.3.horizontal.decrease")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 8)
                        .frame(minHeight: controlHeight)
                        .contentShape(.rect)
                }
                .menuStyle(.borderlessButton).clickableCursor()
                .fixedSize()
                .optionHover()
                .menuIndicator(.hidden)
                #if os(iOS)
                .hoverEffect(.highlight)
                #endif
            }
            .padding(.horizontal, 12)
            if loadedReference != reference {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if failed {
                ContentUnavailableView {
                    Label("Couldn’t load \(sourceName)", systemImage: "exclamationmark.circle")
                } actions: {
                    Button("Retry") { retry &+= 1 }
                }
            } else if groups.isEmpty && indirectNotes.isEmpty {
                ContentUnavailableView {
                    Label(source == "notes" ? "No linked notes" : "No cross references", systemImage: "arrow.triangle.branch")
                } description: {
                    Text(source == "notes"
                         ? "Passages you mention in a note for \(passageTitle) will appear here."
                         : "\(sourceName) has no entries for \(passageTitle). Try another source.")
                } actions: {
                    Button(source == "notes" ? "Show TSKe" : "Check My Notes") {
                        source = source == "notes" ? "tske" : "notes"
                    }
                }
            } else {
                if expandable.count > 1 {
                    verseGroupControls(expandable, first: first, groups: byVerse)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if usesVerseGroups {
                            ForEach(byVerse.keys.sorted(), id: \.self) { number in
                                // One lazy child per verse. Nested sections each start
                                // at row zero. Flattening them into the outer stack can
                                // put the first open verse's links under another heading.
                                VStack(alignment: .leading, spacing: 0) {
                                    verseSection(number, groups: byVerse[number] ?? [], first: first)
                                }
                                .id(ReferenceDisclosure.Destination.verse(number))
                            }
                        } else {
                            groupedReferenceRows(groups)
                        }
                        if !indirectNotes.isEmpty {
                            referenceHeading("Notes Mentioning This Passage")
                            ForEach(indirectNotes) { note in
                                Button {
                                    openSourceNote(note.id)
                                } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Label {
                                            Text(notePreviewExcerpt(note.title, limit: 120, singleLine: true))
                                                .font(.body.weight(.medium)).lineLimit(2)
                                        } icon: {
                                            Image(systemName: "note.text").foregroundStyle(.secondary)
                                        }
                                        if let excerpt = note.excerpt {
                                            Text(excerpt.formatted)
                                                .font(.callout).foregroundStyle(.primary.opacity(0.80))
                                                .multilineTextAlignment(.leading).lineLimit(3)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                    .padding(.vertical, 4)
                                    .frame(maxWidth: .infinity, minHeight: controlHeight, alignment: .leading)
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.interactivePlain)
                                .id(ReferenceDisclosure.Destination.mention(note.id))
                                Divider()
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                    .scrollTargetLayout()
                }
                .modifier(ReferenceReturnPosition(target: disclosure.destination(in: sectionKey)))
                .id(reference)
            }
        }
        .task(id: reference) { await load(reference) }
        .onChange(of: selectionKey) { _, key in
            // A new visit may already have restored its own chapter scope.
            if let scope = disclosure.chapterScope, scope != key { disclosure.chapterScope = nil }
        }
    }

    private var controlHeight: CGFloat {
        #if os(macOS)
        32
        #else
        44
        #endif
    }

    private func verseGroupControls(_ expandable: Set<Int>, first: Int?, groups: [Int: [ReferenceGroup]]) -> some View {
        let allExpanded = expandable.allSatisfy { verse in
            let count = groups[verse]?.reduce(0) { $0 + $1.rows.count } ?? 0
            return disclosure.mode(for: verse, scope: sectionKey, first: first, count: count) == .open
        }
        let title = allExpanded ? "Collapse All" : "Expand All"
        return HStack {
            Text("By Verse")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Button {
                disclosure.set(!allExpanded, verses: expandable, scope: sectionKey)
            } label: {
                Text(title)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 8)
                    .frame(minHeight: controlHeight)
                    .contentShape(.rect)
            }
            .buttonStyle(.interactivePlain)
            .optionHover()
            .help(allExpanded ? "Collapse all verse groups" : "Expand all verse groups")
        }
        .padding(.horizontal, 12)
    }

    @ViewBuilder private func verseSection(_ number: Int, groups: [ReferenceGroup], first: Int?) -> some View {
        let count = groups.reduce(0) { $0 + $1.rows.count }
        let displayed = PsalmSuperscription.readerVerseLabel(number, bookId: bookId, chapter: chapter, textId: textId)
        if count == 0 {
            LabeledContent("Verse \(displayed)",
                           value: groups.contains(where: \.unavailable) ? "Unavailable" : "No cross references")
        } else {
            let mode = disclosure.mode(for: number, scope: sectionKey, first: first, count: count)
            let expanded = mode != .closed
            Button {
                disclosure.set(!expanded, verses: [number], scope: sectionKey)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12)
                    Text(number == 0 ? "Chapter" : "Verse \(displayed)").font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                    Text(count, format: .number)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: controlHeight)
                .contentShape(.rect)
                .optionHover()
            }
            .buttonStyle(.interactivePlain)
            .accessibilityValue(mode == .preview ? "Preview" : (expanded ? "Expanded" : "Collapsed"))
            .accessibilityHint(count == 1 ? "Contains 1 cross reference" : "Contains \(count) cross references")
            if mode == .open {
                groupedReferenceRows(groups)
            } else if mode == .preview {
                // Keep the next group close. Only build rows for the first two
                // references until the reader asks for the whole collection.
                let preview = ReferenceDisclosure.previewGroups(groups, count: { $0.rows.count })
                groupedReferenceRows(preview.map { group, limit in
                    ReferenceGroup(verse: group.verse, heading: group.heading, rows: Array(group.rows.prefix(limit)))
                })
                Button {
                    disclosure.set(true, verses: [number], scope: sectionKey)
                } label: {
                    HStack {
                        Text("See all \(count) references").font(.callout.weight(.medium))
                        Spacer()
                        Image(systemName: "chevron.down").font(.caption)
                    }
                    .frame(minHeight: controlHeight)
                    .contentShape(.rect)
                    .optionHover()
                }
                .buttonStyle(.interactivePlain)
                .foregroundStyle(Color.accentColor)
                .accessibilityLabel("See all \(count) references for verse \(displayed)")
            }
        }
    }

    private func groupedReferenceRows(_ groups: [ReferenceGroup]) -> some View {
        ForEach(Array(groups.enumerated()), id: \.offset) { index, group in
            if let heading = group.heading {
                referenceHeading(heading)
            }
            referenceRows(group.rows, verse: group.verse, section: index)
        }
    }

    private func referenceHeading(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.primary.opacity(0.72))
            .padding(.top, 12)
            .padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func referenceRows(_ rows: [ReferenceRow], verse: Int, section: Int) -> some View {
        if source == "notes" {
            let notes = StudyNoteConnections.Group.grouping(rows.compactMap(\.note))
            ForEach(Array(notes.enumerated()), id: \.offset) { index, group in
                let link = ReferenceDisclosure.Link(verse: verse, section: section, row: index, noteID: group.source.id)
                personalReferences(group, from: link)
                    .padding(.bottom, 6)
                    .id(ReferenceDisclosure.Destination.link(link))
                Divider()
            }
        } else {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                let link = ReferenceDisclosure.Link(verse: verse, section: section, row: index, noteID: nil)
                refRow(row, from: link)
                    .padding(.vertical, 6)
                    .id(ReferenceDisclosure.Destination.link(link))
                Divider()
            }
        }
    }

    private func personalReferences(_ group: StudyNoteConnections.Group, from link: ReferenceDisclosure.Link) -> some View {
        let origin = group.source
        let title = notePreviewExcerpt(origin.title, limit: 120, singleLine: true)
        let passages = group.destinations.map {
            ResolvedPassage(textId: $0.textId, bookId: $0.bookId, chapter: $0.chapter,
                            verse: $0.verse, endVerse: $0.endVerse)
        }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Button { openSourceNote(origin.id, from: link) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "note.text").foregroundStyle(.secondary)
                        Text(title).font(.body.weight(.semibold)).lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Image(systemName: "chevron.forward").font(.caption2.weight(.medium))
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity, minHeight: controlHeight, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.interactivePlain)
                .accessibilityLabel("Open source note, \(String(title.characters))")
                .help("Open source note")
                VerseActionsMenu(label: "Passage actions for \(String(title.characters))") {
                    if let first = passages.first, passages.count == 1 {
                        referenceActions(first, from: link, sourceNote: origin.id)
                    } else {
                        ForEach(Array(passages.enumerated()), id: \.offset) { _, passage in
                            Menu(referenceLabel(passage)) { referenceActions(passage, from: link, sourceNote: nil) }
                        }
                        Divider()
                        Button("Open Source Note", systemImage: "note.text") { openSourceNote(origin.id, from: link) }
                    }
                }
            }
            if let excerpt = origin.excerpt {
                CrossReferencePreview(text: excerpt.formatted, range: nil)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { passageLinks(passages, from: link, noteID: origin.id) }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 0) { passageLinks(passages, from: link, noteID: origin.id) }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func referenceLabel(_ passage: ResolvedPassage) -> String {
        passage.textId == "kjva" ? passage.label : editionMarkedReference(passage.label, textId: passage.textId)
    }

    private func passageLinks(_ passages: [ResolvedPassage], from link: ReferenceDisclosure.Link, noteID: String) -> some View {
        ForEach(Array(passages.enumerated()), id: \.offset) { _, passage in
            Button { openReference(passage, from: link) } label: {
                Text(referenceLabel(passage))
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color.accentColor.opacity(0.10), in: .capsule)
                    .frame(minHeight: controlHeight)
                    .contentShape(.rect)
            }
            .buttonStyle(.interactivePlain)
            .accessibilityHint("Open this passage")
            .contextMenu { referenceActions(passage, from: link, sourceNote: noteID) }
        }
    }

    private func load(_ reference: String) async {
        let result: (groups: [ReferenceGroup], error: Bool)
        let targets = scopedSelection.isEmpty ? scopedVerse.map { [$0] } ?? [] : scopedSelection
        let classic = source == "classic"
        var indirect: [StudyNoteConnections.Source] = []
        if source == "notes" {
            let passage = StudyNotePassage(book: bookId, chapter: chapter, text: textId, selected: Set(targets))
            if let data = try? await app.studyNoteReader?.connections(in: passage) {
                guard !Task.isCancelled else { return }
                indirect = data.mentions
                result = (data.byVerse.keys.sorted().map { number in
                    ReferenceGroup(verse: number, heading: nil, rows: (data.byVerse[number] ?? []).map(ReferenceRow.init))
                }, false)
            } else {
                result = ([], true)
            }
        } else if !targets.isEmpty {
            var selectedGroups: [ReferenceGroup] = []
            var hadError = false
            for selected in targets {
                guard !Task.isCancelled else { return }
                let groupsForVerse: [ReferenceGroup]
                let unavailable: Bool
                if classic {
                    let data = await app.crossrefs.forReaderVerse(bookId, chapter, selected, textId: textId)
                    groupsForVerse = data.refs.isEmpty ? [] : [
                        ReferenceGroup(verse: selected, heading: nil, rows: data.refs.map(ReferenceRow.init))
                    ]
                    unavailable = data.error
                } else {
                    let data = await app.crossrefs.tskeForReaderVerse(bookId, chapter, selected, textId: textId)
                    groupsForVerse = tskeGroups(data.groups, verse: selected)
                    unavailable = data.error
                }
                if targets.count > 1, groupsForVerse.isEmpty {
                    selectedGroups.append(ReferenceGroup(verse: selected, heading: nil, rows: [], unavailable: unavailable))
                } else {
                    selectedGroups += groupsForVerse
                }
                hadError = hadError || unavailable
            }
            result = (selectedGroups, targets.count == 1 && hadError)
        } else if classic {
            let reader = await app.readerChapter(.init(book: bookId, chapter: chapter, text: textId))
            guard !Task.isCancelled else { return }
            let data = await app.crossrefs.forReaderChapter(bookId, chapter, verseNumbers: reader.rows.map(\.verseNum), textId: textId)
            result = (data.verseRefs.map { ReferenceGroup(verse: $0.verseNum, heading: nil, rows: $0.refs.map(ReferenceRow.init)) }, data.error)
        } else {
            let reader = await app.readerChapter(.init(book: bookId, chapter: chapter, text: textId))
            guard !Task.isCancelled else { return }
            let data = await app.crossrefs.tskeForReaderChapter(bookId, chapter, verseNumbers: reader.rows.map(\.verseNum), textId: textId)
            result = (data.verseRefs.flatMap { tskeGroups($0.groups, verse: $0.verseNum) }, data.error)
        }
        guard !Task.isCancelled else { return }
        groups = result.groups
        indirectNotes = indirect
        failed = result.error
        loadedReference = reference
    }

    private func tskeGroups(_ groups: [TskeGroup], verse: Int) -> [ReferenceGroup] {
        groups.filter { !$0.refs.isEmpty }.map {
            ReferenceGroup(verse: verse, heading: $0.isReciprocal ? "Referenced by" : $0.heading, rows: $0.refs.map(ReferenceRow.init))
        }
    }

    private func refRow(_ row: ReferenceRow, from link: ReferenceDisclosure.Link) -> some View {
        let passage = ResolvedPassage(textId: row.textId, bookId: row.book, chapter: row.chapter,
                                      verse: row.verse > 0 ? row.verse : nil, endVerse: row.end)
        let preview = AttributedString(VerseDisplay.text(
            row.text, tagged: nil, textId: passage.textId, replacerEnabled: app.wordReplacerEnabled, rules: app.wordReplacerRules
        ))
        return HStack(alignment: .top, spacing: 4) {
            VStack(alignment: .leading, spacing: 4) {
                Button {
                    openReference(passage, from: link)
                } label: {
                    HStack {
                        Text(referenceLabel(passage))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                        Spacer(minLength: 4)
                        if let detail = row.detail {
                            Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.interactivePlain)
                let range = row.verse > 0 && (row.end ?? row.verse) > row.verse ? passage : nil
                if !preview.characters.isEmpty || range != nil {
                    CrossReferencePreview(text: preview, range: range)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contextMenu { referenceActions(passage, from: link, sourceNote: nil) }
            VerseActionsMenu(label: "Actions for \(passage.label), \(textInfo(passage.textId).short)") {
                referenceActions(passage, from: link, sourceNote: nil)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func openReference(_ passage: ResolvedPassage, from link: ReferenceDisclosure.Link, newTab: Bool = false,
                               intent: TabOpeningIntent? = nil) {
        remember(link.returnPoint(grouped: usesVerseGroups))
        openDestination {
            app.recordStudyCrossReference(passage, sourceBook: bookId, chapter: chapter,
                                          edition: textId, verse: link.verse > 0 ? link.verse : nil)
            app.visitScripture(passage, reuseTab: !newTab, returningTo: sourceTabID, intent: intent ?? ordinaryOpeningIntent)
        }
    }

    private func remember(_ destination: ReferenceDisclosure.Destination) {
        var saved = disclosure
        saved.source = source
        saved.mark(destination, scope: sectionKey)
        disclosure = saved
    }

    private func openSourceNote(_ id: String, from link: ReferenceDisclosure.Link? = nil) {
        remember(link?.returnPoint(grouped: usesVerseGroups) ?? .mention(id))
        openDestination { app.openNote(id, fromList: sourceTabID, intent: ordinaryOpeningIntent) }
    }

    private func openDestination(_ action: @escaping () -> Void) {
        if let performDestination {
            performDestination(action)
            return
        }
        #if os(iOS)
        dismiss()
        #endif
        action()
    }

    @ViewBuilder private func referenceActions(_ passage: ResolvedPassage, from link: ReferenceDisclosure.Link, sourceNote: String?) -> some View {
        Button("Open", systemImage: "arrow.up.right") {
            openReference(passage, from: link)
        }
        let clipboard = app.verseClipboard(textId: passage.textId)
        Button("Copy", systemImage: "doc.on.doc") {
            Task {
                var copied = clipboard.reference(passage.label)
                if passage.textId == "lxx", let first = passage.verse {
                    let raw = await app.bible.queryReaderChapter(passage.bookId, passage.chapter, textId: passage.textId)
                    let rows = clipboard.readerRows(raw, bookId: passage.bookId, chapter: passage.chapter,
                                                    from: first, through: passage.endVerse ?? first)
                    copied = clipboard.passage(passage.label, rows: rows)
                }
                Clipboard.copy(copied)
                AccessibilityNotification.Announcement("Reference copied").post()
            }
        }
        if let sourceNote {
            Button("Open Source Note", systemImage: "note.text") { openSourceNote(sourceNote, from: link) }
        }
        Button("Open in New Tab", systemImage: "plus.square") {
            openReference(passage, from: link, newTab: true, intent: .newTab)
        }
    }
}

private struct CrossReferencePreview: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let text: AttributedString
    let range: ResolvedPassage?
    @State private var expanded = false
    @State private var rangeRows: [ChapterVerseRow]?
    @State private var collapsedHeight: CGFloat = 0
    @State private var fullHeight: CGFloat = 0

    private func preview(_ text: AttributedString) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.primary.opacity(0.80))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var displayedText: AttributedString {
        guard expanded, let range, let rangeRows, !rangeRows.isEmpty else { return text }
        return AttributedString(rangeRows.map {
            VerseDisplay.text($0.text, tagged: nil, textId: range.textId,
                              replacerEnabled: app.wordReplacerEnabled, rules: app.wordReplacerRules)
        }.joined(separator: " "))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            preview(displayedText)
                .lineLimit(expanded ? nil : 3)
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    preview(text).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { collapsedHeight = $0 }
                        .hidden().accessibilityHidden(true)
                }
                .background {
                    preview(text).lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { fullHeight = $0 }
                        .hidden().accessibilityHidden(true)
                }
            if expanded, range != nil, rangeRows == nil {
                ProgressView().controlSize(.small).accessibilityLabel("Loading verses")
            }
            if range != nil || expanded || fullHeight > collapsedHeight + 1 {
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { expanded.toggle() }
                } label: {
                    Label(expanded ? "Show Less" : "Show More", systemImage: expanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                        .padding(.vertical, 5)
                        .contentShape(.rect)
                }
                .buttonStyle(.interactivePlain)
                .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            }
        }
        .task(id: expanded) {
            guard expanded, rangeRows == nil,
                  let range, let start = range.verse, let end = range.endVerse, end > start else { return }
            let rows = await app.bible.queryReaderChapter(range.bookId, range.chapter, textId: range.textId)
            guard !Task.isCancelled else { return }
            rangeRows = rows.filter { (start...end).contains($0.verseNum) }
        }
    }
}

/// Full-text Scripture search results (Search tab), grouped by book; a result opens Scripture.
struct SearchResultsView: View {
    @Environment(AppModel.self) private var app
    let tabId: String
    var query: String { app.findTab(tabId)?.state["query"]?.stringValue?.string ?? "" }

    var body: some View {
        if query.hasPrefix("#"), query.count > 1 {
            TagResultsView(tabID: tabId, tagName: String(query.dropFirst()).trimmingCharacters(in: .whitespaces))
                .id(query)
                .navigationTitle(query)
        } else { ScriptureSearchView(tabId: tabId) }
    }

}

extension VerseSearchRow: @retroactive Hashable {
    public func hash(into h: inout Hasher) { h.combine(bookId); h.combine(chapter); h.combine(verseNum) }
}


/// "#name" search: every verse and chapter tagged with that tag, grouped by tag member, with the verse text.
struct TagResultsView: View {
    @Environment(AppModel.self) private var app
    let tabID: String
    let tagName: String
    @State private var failed = false
    @State private var retry = 0
    @State private var loadedTagName: String?
    @State private var tag: VerseTagSummary?
    @State private var members: [TagMemberDetail] = []
    @State private var texts: [String: String] = [:]

    var body: some View {
        let edition = app.defaultText
        let visit = app.navigationGestureVisit
        List {
            if failed {
                ReaderAnnotationWarning(unavailable: ["Tagged passages"]) { retry += 1 }
            }
            if loadedTagName != tagName {
                if !failed { ProgressView() }
            } else if let tag {
                Section {
                    HStack { TagChip(name: tag.name, color: tag.color, slot: tag.colorSlot); Spacer()
                        Text("\(tag.verseCount) verse\(tag.verseCount == 1 ? "" : "s") · \(tag.chapterCount) chapter\(tag.chapterCount == 1 ? "" : "s")").foregroundStyle(.secondary) }
                    Text(textInfo(edition).name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(members) { m in
                    Section(m.label) {
                        ForEach(Array(m.wholeChapters.enumerated()), id: \.offset) { _, c in
                            Button {
                                guard visit.tabID == tabID, app.navigationGestureVisit == visit else { return }
                                app.openScripture(bookId: c.bookId, chapter: c.chapter, textId: edition, intent: .currentTab)
                            } label: {
                                Label(Reference.readerChapterLabel(c.bookId, c.chapter, textId: edition), systemImage: "book")
                                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                            }.buttonStyle(.interactivePlain)
                        }
                        ForEach(Array(m.verses.enumerated()), id: \.offset) { _, v in
                            Button {
                                guard visit.tabID == tabID, app.navigationGestureVisit == visit else { return }
                                app.openScripture(bookId: v.bookId, chapter: v.chapter, verse: v.verse,
                                                  textId: edition, intent: .currentTab)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ResolvedPassage(textId: edition, bookId: v.bookId, chapter: v.chapter, verse: v.verse).label).font(.headline)
                                    Text(texts["\(v.bookId).\(v.chapter).\(v.verse)"] ?? "").foregroundStyle(.secondary).lineLimit(3)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                            }.buttonStyle(.interactivePlain)
                        }
                    }
                }
            } else if !failed {
                ContentUnavailableView("No tag named #\(tagName)", systemImage: "tag", description: Text("Tag verses from the verse menu (Tag Verse…)."))
            }
        }
        #if os(iOS)
        .toolbar {
            if visit.tabID == tabID, app.canGoBack {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Back", systemImage: "chevron.backward") {
                        guard app.navigationGestureVisit == visit else { return }
                        app.goBack()
                    }
                    .labelStyle(.iconOnly)
                }
            }
        }
        #endif
        .task(id: "\(tagName)|\(app.tagsRevision)|\(app.defaultText)|\(app.wordReplacerKey)|\(retry)") {
            guard !Task.isCancelled else { return }
            let replaceWords = app.wordReplacerEnabled
            guard let service = app.verseTags else { failed = true; return }
            do {
                let match = try service.list().first { $0.name.caseInsensitiveCompare(tagName) == .orderedSame }
                let result = try match.map { try service.members([$0.id]) } ?? []
                tag = match
                members = result
                loadedTagName = tagName
                failed = false
            } catch {
                failed = true
                return
            }
            texts = [:]
            let refs = members.flatMap { $0.verses.map { ($0.bookId, $0.chapter, $0.verse) } }
            let rows = await app.bible.queryReaderVerses(refs.map { (bookId: $0.0, chapter: $0.1, verse: $0.2) }, textId: edition)
            guard !Task.isCancelled else { return }
            texts = Dictionary(rows.map { ($0.key, VerseDisplay.text($0.value.text, tagged: nil, textId: edition, replacerEnabled: replaceWords, rules: app.wordReplacerRules)) }, uniquingKeysWith: { a, _ in a })
        }
    }
}

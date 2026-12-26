import SwiftUI
import BereanCore
import BereanBible
import BereanText
import BereanReference
import BereanNotes
import BereanWorkspace

private struct SearchHighlightVisit: Equatable {
    let context: String
    let revision: Int
    let retry: Int
}

@MainActor @Observable
private final class SearchHighlightCache {
    private(set) var failedVisit: SearchHighlightVisit?
    @ObservationIgnored private var visit: SearchHighlightVisit?
    @ObservationIgnored private var chapters: [ChapterEdition: [Int: [Highlight]]] = [:]
    @ObservationIgnored private var chapterOrder: [ChapterEdition] = []
    @ObservationIgnored private var failedChapters: Set<ChapterEdition> = []

    func marks(_ hit: ScriptureHit, visit: SearchHighlightVisit, service: HighlightsService?) -> [Highlight]? {
        if self.visit != visit {
            chapterOrder.removeAll(keepingCapacity: true)
            chapters.removeAll(keepingCapacity: true)
            failedChapters.removeAll(keepingCapacity: true)
            failedVisit = nil
            self.visit = visit
        }
        let key = ChapterEdition(book: hit.bookId, chapter: hit.chapter, text: hit.textId)
        if let cached = chapters[key] { return cached[hit.verseNum] ?? [] }
        guard !failedChapters.contains(key) else { return nil }
        guard let loaded = try? service?.readerChapter(hit.bookId, hit.chapter, textId: hit.textId) else {
            failedChapters.insert(key)
            if failedVisit == nil { failedVisit = visit }
            return nil
        }
        if chapterOrder.count >= 96 { chapters.removeValue(forKey: chapterOrder.removeFirst()) }
        chapterOrder.append(key)
        chapters[key] = loaded
        return loaded[hit.verseNum] ?? []
    }
}

private func wholeVerseColor(in marks: [Highlight]) -> String? {
    marks.last { $0.startChar == nil && $0.startWord == nil }?.color
}

private struct SearchResultHighlights<Content: View>: View {
    @Environment(AppModel.self) private var app
    let hit: ScriptureHit
    let cache: SearchHighlightCache
    let visit: SearchHighlightVisit
    @ViewBuilder let content: ([Highlight]) -> Content
    private struct Request: Equatable {
        let visit: SearchHighlightVisit
        let hit: ScriptureHit
    }
    @State private var lastRead: (hit: ScriptureHit, marks: [Highlight])?

    var body: some View {
        content(lastRead?.hit == hit ? lastRead?.marks ?? [] : [])
            .task(id: Request(visit: visit, hit: hit)) {
                guard !Task.isCancelled, app.highlightsRevision == visit.revision else { return }
                if let marks = cache.marks(hit, visit: visit, service: app.highlights) {
                    lastRead = (hit, marks)
                }
            }
    }
}

private struct TaggedSearchResult {
    let passage: ResolvedPassage

    var id: String {
        "\(passage.textId)|\(passage.bookId)|\(passage.chapter)|\(passage.verse.map(String.init) ?? "chapter")"
    }
}

private struct TaggedSearchResultRow: View {
    @Environment(AppModel.self) private var app
    let passage: ResolvedPassage
    let open: () -> Void
    @State private var preview: String?

    var body: some View {
        let replaceWords = app.wordReplacerEnabled
        Button(action: open) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: passage.verse == nil ? "book" : "text.quote")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(passage.label).font(.subheadline.weight(.semibold))
                    Text(textInfo(passage.textId).name).font(.caption).foregroundStyle(.secondary)
                    if let preview {
                        Text(preview).font(.callout).foregroundStyle(.secondary).lineLimit(3)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
        .buttonStyle(SearchResultButtonStyle())
        .task(id: app.wordReplacerKey) {
            guard let verse = passage.verse else { return }
            let row = await app.bible.queryReaderVerse(passage.bookId, passage.chapter, verse, textId: passage.textId)
            guard !Task.isCancelled else { return }
            preview = row.map {
                VerseDisplay.text($0.text, tagged: $0.textTagged, textId: passage.textId,
                                  replacerEnabled: replaceWords, rules: app.wordReplacerRules)
            }
        }
    }
}

private struct SearchResultScrollRestoration: ViewModifier {
    @Environment(AppModel.self) private var app
    @State private var position: ScrollPosition
    @State private var restored: Scope?
    @State private var atTop = true
    let tabId: String
    let context: ScriptureSearchScrollContext?
    let containsRow: (String) -> Bool

    @MainActor
    init(model: AppModel, tabId: String, context: ScriptureSearchScrollContext?, containsRow: @escaping (String) -> Bool) {
        self.tabId = tabId
        self.context = context
        self.containsRow = containsRow
        // Start a newly mounted result list at its validated destination. The
        // task below still handles history changes in an already mounted list.
        var initial = ScrollPosition(idType: String.self, edge: .top)
        if let context, model.isCurrentSearchViewport(tabId: tabId, context: context) {
            if let pending = model.searchResultAnchors[tabId]?[context], containsRow(pending) {
                initial = ScrollPosition(id: pending, anchor: .center)
            } else if let saved = model.searchViewportAnchor(tabId: tabId, context: context),
                      let row = saved.row, containsRow(row) {
                initial = ScrollPosition(id: row, anchor: saved.alignment == .center ? .center : .top)
            }
        }
        _position = State(initialValue: initial)
    }

    private struct Scope: Equatable {
        let context: ScriptureSearchScrollContext
        let historyRevision: UUID?
    }

    func body(content: Content) -> some View {
        let revision = app.searchHistoryRevision
        let scope = context.map { Scope(context: $0, historyRevision: revision?.tabID == tabId ? revision?.revision : nil) }
        content
            .scrollPosition($position, anchor: .top)
            .task(id: scope) {
                restored = nil
                guard let scope else { return }
                await Task.yield()
                let current = app.searchHistoryRevision
                guard !Task.isCancelled, app.isCurrentSearchViewport(tabId: tabId, context: scope.context),
                      scope.historyRevision == (current?.tabID == tabId ? current?.revision : nil) else { return }
                let context = scope.context
                let pending = app.searchResultAnchors[tabId]?[context]
                if let pending, !containsRow(pending) {
                    app.searchResultAnchors[tabId]?.removeValue(forKey: context)
                }
                let saved = app.searchViewportAnchor(tabId: tabId, context: context)
                let row: String?
                let alignment: SearchViewportAlignment
                if let pending, containsRow(pending) {
                    row = pending
                    alignment = .center
                } else if let saved, let savedRow = saved.row, containsRow(savedRow) {
                    row = savedRow
                    alignment = saved.alignment
                } else {
                    row = nil
                    alignment = .top
                }
                if let row {
                    position.scrollTo(id: row, anchor: alignment == .center ? .center : .top)
                } else {
                    position.scrollTo(edge: .top)
                }
                app.rememberSearchViewport(tabId: tabId, context: context, row: row, alignment: alignment, persist: false)
                restored = scope
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top <= 1
            } action: { _, reachedTop in
                atTop = reachedTop
                if reachedTop, position.isPositionedByUser {
                    capture(nil, atTop: true, in: scope, persist: false)
                }
            }
            .onChange(of: position.viewID(type: String.self)) { _, row in
                guard position.isPositionedByUser else { return }
                capture(row, atTop: atTop, in: scope, persist: false)
            }
            .onScrollPhaseChange { old, new in
                guard new == .idle, old == .interacting || old == .decelerating || position.isPositionedByUser else { return }
                capture(position.viewID(type: String.self), atTop: atTop, in: scope, persist: true)
            }
    }

    private func capture(_ row: String?, atTop: Bool, in scope: Scope?, persist: Bool) {
        let current = app.searchHistoryRevision
        guard let scope, restored == scope, atTop || row.map(containsRow) == true,
              scope.historyRevision == (current?.tabID == tabId ? current?.revision : nil) else { return }
        let context = scope.context
        if app.rememberSearchViewport(tabId: tabId, context: context, row: atTop ? nil : row, persist: persist) {
            app.searchResultAnchors[tabId]?.removeValue(forKey: context)
        }
    }
}

struct ScriptureSearchRequest: Hashable {
    let query: String
    let texts: [String]
    let mode: WordMode
    let books: [String]
    let testament: String
    let chapter: ScriptureChapterScope?
    let replacer: Bool
    let rules: [WordReplacerRule]
    let tagIDs: [String]
    let matchAllTags: Bool
    let tagRevision: Int?
    let tagMembershipReady: Bool
}

struct ScriptureSearchChapterValidationInput: Hashable {
    let chapter: ScriptureChapterScope
    let filters: ScriptureChapterScope.Filters
}

private struct ScriptureTagSelection: Hashable {
    let ids: [String]
    let all: Bool
}

struct ScriptureSearchScrollContext: Hashable {
    let request: ScriptureSearchRequest
    let testament: String
    let edition: String?
    let sort: String
    let grouping: String
    let configuration: String
    let persistenceKey: String
}

/// The Search tab: one field, an obvious scope (All Texts by default — every installed text), readable results.
/// The result toolbar explains the match mode. Options adds tags, ordering and display preferences.
/// Search state lives in the tab (query, scope, options) so it survives navigation and relaunch.
struct ScriptureSearchView: View {
    @Environment(AppModel.self) private var app
    let tabId: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var keyboardResult: String?
    @State private var editedField: String?
    private var field: String {
        get { editedField ?? query }
        nonmutating set {
            if newValue != field { keyboardResult = nil }
            editedField = newValue
        }
    }
    /// Verses of context shown around each result (original Compact / ±1 / ±2 modes); a local display preference.
    @AppStorage("searchResultContext") private var resultContext = 0
    /// Queries that read as a verse reference show that verse's cross references (original search "auto" mode);
    /// this per-view override switches back to a word search for the same text.
    @State private var wordsInsteadOf: String?
    /// Collapsed result groups (original collapsedGroups). Device-local scene state per tab, so a
    /// result round trip that remounts this view keeps them; it holds one query + options
    /// fingerprint only ("fingerprint\ntitle\ntitle…"), so another search never inherits it.
    @SceneStorage private var collapsedStore: String

    init(tabId: String) {
        self.tabId = tabId
        _collapsedStore = SceneStorage(wrappedValue: "", "berean.search.collapsedGroups." + tabId)
    }

    private func collapsedTitles(for key: String) -> Set<String> {
        let lines = collapsedStore.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard lines.count > 1, lines[0] == key else { return [] }
        return Set(lines.dropFirst())
    }

    /// The verse a reference-shaped query names, when cross-reference mode applies.
    private var crossRefTarget: ResolvedPassage? {
        guard wordsInsteadOf != query, !displayQuery.quoted,
              let p = app.resolveSearchPassage(query, in: scope, preferring: currentText),
              p.verse != nil, p.verseGroups.count <= 1 else { return nil }
        return p
    }
    @State private var highlightCache = SearchHighlightCache()
    @State private var highlightRetry = 0
    @State private var contextChapterCache = ScriptureSearchChapterCache()
    @State private var snippetCache = ScriptureSearchSnippetCache()
    @State private var localResult = ScriptureSearchResult(hits: [], truncatedTexts: [])
    private var result: ScriptureSearchResult {
        localCompletedRequest == request ? localResult
            : app.scriptureSearchResults[request] ?? ScriptureSearchResult(hits: [], truncatedTexts: [])
    }
    @State private var showOptions = false
    @State private var showScope = false
    @FocusState private var fieldFocused: Bool

    @State private var localCompletedRequest: ScriptureSearchRequest?
    private var completedRequest: ScriptureSearchRequest? {
        localCompletedRequest == request || app.scriptureSearchResults[request] != nil ? request : nil
    }
    @State private var chapterValidation: ChapterValidation?

    private typealias ChapterValidationInput = ScriptureSearchChapterValidationInput

    private struct ChapterValidation {
        let input: ChapterValidationInput
        let available: Bool
    }

    private enum ChapterStatus: Equatable { case ready, checking, unavailable }

    @State private var verseTags: [VerseTagSummary] = []
    private struct TagRead: Equatable {
        let ids: [String]
        let revision: Int
    }
    private var tagRead: TagRead { TagRead(ids: tagSelection.ids, revision: app.tagsRevision) }
    @State private var loadedTags: TagRead?
    @State private var failedTags: TagRead?
    @State private var tagIndex = VerseTagSearchIndex()

    private var tagSelection: ScriptureTagSelection {
        ScriptureTagSelection(
            ids: state["tagFilter"]?.stringValue?.string.split(separator: ",").map(String.init) ?? [],
            all: state["tagFilterAll"]?.boolValue == true
        )
    }

    private func refreshTags() {
        let read = tagRead
        do {
            guard let tags = app.verseTags else {
                failedTags = read
                return
            }
            let summaries = try tags.list()
            let index = try tags.searchIndex(for: read.ids)
            verseTags = summaries
            tagIndex = index
            loadedTags = read
            failedTags = nil
        } catch {
            // Do not publish a failed read as a successful empty membership.
            failedTags = read
        }
    }

    private var tagMembershipReady: Bool {
        tagSelection.ids.isEmpty || (loadedTags == tagRead && failedTags != tagRead)
    }

    private var request: ScriptureSearchRequest {
        let filter = tagSelection
        return ScriptureSearchRequest(query: query, texts: targets, mode: mode, books: bookFilter, testament: testament, chapter: chapterScope,
                                     replacer: app.wordReplacerEnabled, rules: app.wordReplacerRules, tagIDs: filter.ids, matchAllTags: filter.all,
                                     tagRevision: filter.ids.isEmpty ? nil : app.tagsRevision,
                                     tagMembershipReady: tagMembershipReady)
    }

    // MARK: tab state

    var state: JSObject { app.findTab(tabId)?.state ?? JSObject() }
    var query: String { state["query"]?.stringValue?.string ?? "" }
    /// nil = All Texts; otherwise the chosen text ids.
    var scope: [String]? { state["scopeTexts"]?.arrayValue?.compactMap { $0.stringValue?.string } }
    var mode: WordMode { WordMode(rawValue: state["wordMode"]?.stringValue?.string ?? "all") ?? .all }
    private var displayQuery: ScriptureDisplayQuery { ScriptureDisplayQuery(query, mode: mode) }
    var testament: String { state["testament"]?.stringValue?.string ?? "all" }
    /// bookOrder | bookOrderReverse | relevance | relevanceLast. The direction lives in the same
    /// native-only field (the original's Sort By + direction pair) so the existing viewport
    /// fingerprint, history snapshot and Reset Options already tell every order apart.
    var sort: String { state["sort"]?.stringValue?.string ?? "bookOrder" }
    /// Scripture (canonical) order rather than the search's relevance order.
    private var sortsByBook: Bool { sort == "bookOrder" || sort == "bookOrderReverse" }
    /// Genesis→Revelation reversed, or best match last.
    private var sortReversed: Bool { sort == "bookOrderReverse" || sort == "relevanceLast" }
    var grouping: String { state["grouping"]?.stringValue?.string ?? "text" }     // text | book | none
    var bookFilter: [String] { state["bookIds"]?.arrayValue?.compactMap { $0.stringValue?.string } ?? [] }

    private var savedChapter: ScriptureChapterScope.Saved { .init(state[ScriptureChapterScope.stateKey]) }

    private var chapterScope: ScriptureChapterScope? {
        guard case .chapter(let chapter) = savedChapter else { return nil }
        return chapter
    }

    private var focusText: String? { state["nativeSearchFocusText"]?.stringValue?.string }

    private var chapterFilters: ScriptureChapterScope.Filters {
        .init(texts: targets, books: bookFilter, testament: testament, focus: focusText)
    }

    private var chapterValidationInput: ChapterValidationInput? {
        chapterScope.map { ChapterValidationInput(chapter: $0, filters: chapterFilters) }
    }

    private var chapterStatus: ChapterStatus {
        switch savedChapter {
        case .absent: return .ready
        case .malformed: return .unavailable
        case .chapter:
            if let input = chapterValidationInput, let available = app.searchChapterAvailability[input] {
                return available ? .ready : .unavailable
            }
            guard let checked = chapterValidation, checked.input == chapterValidationInput else { return .checking }
            return checked.available ? .ready : .unavailable
        }
    }

    private func checkChapter(_ input: ChapterValidationInput?) async {
        guard let input else { return }
        if let available = app.searchChapterAvailability[input] {
            chapterValidation = ChapterValidation(input: input, available: available)
            return
        }
        let available = await input.chapter.isAvailable(in: input.filters, bible: app.bible)
        guard !Task.isCancelled, chapterValidationInput == input else { return }
        if app.searchChapterAvailability.count >= 128, let old = app.searchChapterAvailability.keys.first {
            app.searchChapterAvailability.removeValue(forKey: old)
        }
        app.searchChapterAvailability[input] = available
        chapterValidation = ChapterValidation(input: input, available: available)
    }

    func set(_ key: String, _ v: JSValue?) {
        // Capture derived scope before taking exclusive inout access to the tab.
        let previousChapter = savedChapter
        app.update(tabId, recordHistory: false) { tab in
            tab.state[key] = v
            if case .chapter(let previousChapter) = previousChapter {
                let incompatible = (key == "scopeTexts" && v?.arrayValue != [.string(JSString(previousChapter.textId))])
                    || (key == "bookIds" && v?.arrayValue != [.string(JSString(previousChapter.bookId))])
                    || key == "testament"
                if incompatible { tab.state.remove(JSString(ScriptureChapterScope.stateKey)) }
            } else if previousChapter == .malformed, ["scopeTexts", "bookIds", "testament"].contains(key) {
                tab.state.remove(JSString(ScriptureChapterScope.stateKey))
            }
            if key == "scopeTexts" { tab.state.remove("nativeSearchFocusText") }
        }
    }

    var targets: [String] { scope ?? availableTexts.map(\.id) }
    private var searchCatalog: [CatalogBook] { app.searchBookCatalog(for: targets) }

    var scopeLabel: String { textScopeLabel(compact: false) }

    private func textScopeLabel(compact: Bool) -> String {
        guard let s = scope else { return "All Texts" }
        if s.count == 1 {
            let info = textInfo(s[0])
            return compact ? info.short : info.name
        }
        if Set(s) == Set(availableTexts.filter { $0.section == "Bible" }.map(\.id)) {
            return compact ? "Bible Texts" : "Bible (KJVA + LXX)"
        }
        if Set(s) == Set(availableTexts.filter { $0.section != "Bible" }.map(\.id)) { return "Other Writings" }
        return "\(s.count) Texts"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            searchContent.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        #if os(macOS)
        .onChange(of: fieldFocused) { if !fieldFocused { keyboardResult = nil } }
        .onChange(of: scrollContext) { keyboardResult = nil }
        .onChange(of: collapsedStore) { keyboardResult = nil }
        .navigationTitle(query.isEmpty ? "Search" : "Search: \(query)")
        #endif
        #if os(iOS)
        .navigationTitle("Search")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if app.activeTab?.id == tabId, app.canGoBack {
                ToolbarItem(placement: .topBarLeading) {
                    let visit = app.navigationGestureVisit
                    Button("Back", systemImage: "chevron.backward") {
                        guard app.activeTab?.id == tabId, app.navigationGestureVisit == visit else { return }
                        app.goBack()
                    }
                    .labelStyle(.iconOnly)
                    .accessibilityLabel("Back to Previous Page")
                }
            }
        }
        .sheet(isPresented: $showScope) {
            scopePicker
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showOptions) {
            NavigationStack {
                ScrollView {
                    options.frame(maxWidth: 520, alignment: .leading)
                        .padding(20)
                        .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
                .navigationTitle("Search Options")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { showOptions = false } }
                }
            }
            .presentationDetents([.large])
        }
        #endif
        .onAppear { if query.isEmpty, app.activeTab?.id == tabId { fieldFocused = true } }
        .onChange(of: query) { _, newQuery in field = newQuery }
        .task(id: chapterValidationInput) { [chapterValidationInput] in await checkChapter(chapterValidationInput) }
        .task(id: activeSearchRequest) { [activeSearchRequest] in
            if let activeSearchRequest { await runSearch(activeSearchRequest) }
        }
        .task(id: tagRead) {
            guard !Task.isCancelled else { return }
            refreshTags()
        }
    }

    private var activeSearchRequest: ScriptureSearchRequest? { chapterStatus == .ready && tagMembershipReady ? request : nil }

    @ViewBuilder private var searchContent: some View {
        switch chapterStatus {
        case .checking:
            ProgressView("Checking Saved Chapter…").padding()
        case .unavailable:
            ContentUnavailableView {
                Label("Saved Chapter Unavailable", systemImage: "book")
            } description: {
                Text("Choose a different chapter or clear the saved chapter filter.")
            } actions: {
                Button("Clear Chapter", action: clearChapter)
            }
        case .ready:
            if let target = crossRefTarget { crossRefMode(target) }
            else if !tagMembershipReady {
                if failedTags == tagRead {
                    ContentUnavailableView {
                        Label("Couldn’t Load Verse Tags", systemImage: "tag")
                    } description: {
                        Text("Your search and filters are still here.")
                    } actions: {
                        Button("Retry", action: refreshTags)
                        Button("Clear Tags") { setTagIDs([]) }
                    }
                } else {
                    ProgressView("Loading Verse Tags…").padding()
                }
            }
            else if query.utf16.count < 2, !tagSelection.ids.isEmpty { taggedResults }
            else if query.isEmpty { historyView }
            else if query.utf16.count < 2 {
                Label("Enter at least two characters to search.", systemImage: "magnifyingglass")
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            else { resultsView }
        }
    }

    private func clearChapter() { set(ScriptureChapterScope.stateKey, nil) }

    // MARK: header — field, scope, options

    private var headerControlSize: CGFloat {
        #if os(iOS)
        44
        #else
        32
        #endif
    }

    var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Words, “exact phrase”, or Strong's number", text: Binding(get: { field }, set: { field = $0 }))
                    .textFieldStyle(.plain)
                    .focused($fieldFocused)
                    #if os(macOS)
                    .onKeyPress(.return) {
                        guard keyboardResult != nil, field == query else { return .ignored }
                        submit()
                        return .handled
                    }
                    .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { key in
                        guard key.modifiers.intersection([.shift, .command, .option, .control]).isEmpty,
                              moveResult(by: key.key == .downArrow ? 1 : -1) else { return .ignored }
                        return .handled
                    }
                    .accessibilityHint("Use Up and Down to choose a result, then Return to open it.")
                    #endif
                    .onSubmit(submit)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    #endif
                    .frame(minWidth: 64)
                if !field.isEmpty || !query.isEmpty {
                    Button(action: clearQuery) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .frame(minWidth: headerControlSize, minHeight: headerControlSize)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.interactivePlain)
                    .optionHover()
                    .accessibilityLabel("Clear search")
                }
                Divider().frame(height: 20).padding(.horizontal, 2)
                scopeMenu
                searchOptionsButton
            }
            .padding(.leading, 10).padding(.trailing, 4).padding(.vertical, 3)
            .frame(minHeight: headerControlSize + 6)
            #if os(iOS)
            .glassEffectCompat(interactive: true)
            #else
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
            #endif
            if chapterScope != nil || testamentFilterName != nil || !bookFilter.isEmpty || !tagSelection.ids.isEmpty {
                FlowLayout(spacing: 6) { activeSearchFilters }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    private var searchOptionsButton: some View {
        Button {
            #if os(iOS)
            fieldFocused = false
            #endif
            showOptions.toggle()
        } label: {
            Image(systemName: hasActiveOptions ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                .foregroundStyle(hasActiveOptions ? Color.accentColor : Color.primary)
                .frame(width: headerControlSize, height: headerControlSize)
                .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .optionHover(active: showOptions || hasActiveOptions)
        .accessibilityLabel("Search Options")
        .accessibilityHint(hasActiveOptions ? "Filters are active" : "Match, tags, and result order")
        .help(hasActiveOptions ? "Search options · filters active" : "Search options")
        #if os(macOS)
        .popover(isPresented: $showOptions, arrowEdge: .bottom) {
            ScrollView { options.frame(maxWidth: .infinity, alignment: .leading).padding(16) }
                .frame(width: 380, height: 500)
        }
        #endif
    }

    @ViewBuilder private var activeSearchFilters: some View {
        if chapterScope == nil, let name = testamentFilterName {
            searchFilterChip(name, kind: "testament", symbol: "book.closed") { set("testament", nil) }
        }
        if chapterScope == nil, !bookFilter.isEmpty {
            let title = bookFilter.count == 1 ? Reference.bookName(bookFilter[0]) : "\(bookFilter.count) books"
            searchFilterChip(title, kind: "books", symbol: "books.vertical") { set("bookIds", nil) }
        }
        if let chapterScope {
            searchFilterChip(chapterLabel(chapterScope), kind: "chapter", symbol: "book", clear: clearChapter)
        }
        let selection = tagSelection
        if !selection.ids.isEmpty {
            let count = selection.ids.count
            let name = verseTags.first { count == 1 && $0.id == selection.ids.first }?.name
            let title = name ?? (count == 1 ? "1 tag" : "\(selection.all ? "All" : "Any of") \(count) tags")
            searchFilterChip(title, kind: "verse tags", symbol: "tag") { setTagIDs([]) }
        }
    }

    private var testamentFilterName: String? {
        switch testament {
        case "OT": "Old Testament"
        case "NT": "New Testament"
        case "Apocrypha": "Apocrypha"
        case "Pseudepigrapha": "Other writings"
        case "all": nil
        default: testament
        }
    }

    private func searchFilterChip(_ title: String, kind: String, symbol: String, clear: @escaping () -> Void) -> some View {
        Button(action: clear) {
            HStack(spacing: 6) {
                Label(title, systemImage: symbol).lineLimit(1)
                Image(systemName: "xmark").font(.caption2.weight(.semibold))
            }
            .font(.caption.weight(.medium))
            .padding(.horizontal, 9).padding(.vertical, 5)
            .frame(maxWidth: 180)
            .background(.quaternary, in: .capsule)
        }
        .buttonStyle(OptionButtonStyle())
        .accessibilityLabel("Clear \(kind) filter")
        .accessibilityValue(title)
        .help("Clear \(kind) filter")
    }

    var hasActiveOptions: Bool {
        mode != .all || !tagSelection.ids.isEmpty
            || sort != "bookOrder" || grouping != "text" || resultContext != 0
    }

    private var hasNarrowedScope: Bool {
        scope != nil || !bookFilter.isEmpty || savedChapter != .absent || testament != "all" || focusText != nil
    }

    private var scopeAccessibilityValue: String {
        if chapterStatus == .unavailable { return "Saved chapter unavailable" }
        if let chapterScope { return "\(scopeLabel), \(chapterLabel(chapterScope))" }
        var limits = [scopeLabel]
        if let group = testamentFilterName { limits.append(group) }
        if bookFilter.count == 1 {
            limits.append(Reference.bookName(bookFilter[0]))
        } else if !bookFilter.isEmpty {
            limits.append("\(bookFilter.count) books")
        }
        if let focusText { limits.append("Showing \(textInfo(focusText).name) results") }
        return limits.joined(separator: ", ")
    }

    var scopeMenu: some View {
        Button {
            fieldFocused = false
            showScope.toggle()
        } label: {
            #if os(iOS)
            Text(textScopeLabel(compact: true))
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(hasNarrowedScope ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.07),
                            in: .capsule)
                .frame(minWidth: headerControlSize, minHeight: headerControlSize)
                .frame(maxWidth: 100)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(hasNarrowedScope ? Color.accentColor : Color.primary)
                .contentShape(.rect)
            #else
            Label(scopeLabel, systemImage: "books.vertical")
                .foregroundStyle(hasNarrowedScope ? Color.accentColor : Color.primary)
                .lineLimit(1)
                .frame(maxWidth: 150)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 8)
                .frame(height: headerControlSize)
                .contentShape(.rect)
            #endif
        }
        .buttonStyle(.interactivePlain)
        #if os(macOS)
        .optionHover(active: showScope || hasNarrowedScope)
        #else
        .hoverEffect(.highlight)
        #endif
        .accessibilityLabel("Search in")
        .accessibilityValue(scopeAccessibilityValue)
        .help("Choose texts, books or a chapter")
        #if os(macOS)
        .popover(isPresented: $showScope, arrowEdge: .bottom) {
            scopePicker
        }
        #endif
    }

    private func chapterLabel(_ chapter: ScriptureChapterScope) -> String {
        let name = searchCatalog.first { $0.textId == chapter.textId && $0.book.id == chapter.bookId }
            .map { PassagePicker.pickerBookName($0.book, in: $0.textId) }
            ?? Reference.bookName(chapter.bookId)
        if chapter.chapter == 0 { return "\(name) · Prologue" }
        if Reference.isHermasBook(chapter.bookId) {
            return Reference.readerChapterLabel(chapter.bookId, chapter.chapter, textId: chapter.textId)
        }
        return "\(name) \(Reference.displayChapterString(chapter.bookId, chapter.chapter))"
    }

    private var scopeResultSummary: String? {
        guard chapterStatus == .ready, crossRefTarget == nil, query.utf16.count >= 2 else { return nil }
        guard !searchPending else { return "Searching…" }
        let count = focusText.map { id in testamentFiltered.lazy.filter { $0.textId == id }.count } ?? testamentFiltered.count
        return limitedEditions.isEmpty ? "\(count.formatted()) result\(count == 1 ? "" : "s")" : "\(count.formatted()) loaded"
    }

    private func clearSearchScope() {
        app.update(tabId, recordHistory: false) { tab in
            for key in ["scopeTexts", "bookIds", "testament", ScriptureChapterScope.stateKey, "nativeSearchFocusText"] {
                tab.state.remove(JSString(key))
            }
        }
    }

    private var scopePicker: some View {
        ScriptureSearchScopePicker(texts: targets, books: bookFilter, testament: testament, chapter: chapterScope,
            chapterTitle: chapterScope.map(chapterLabel), focusedText: focusText, resultSummary: scopeResultSummary,
            onTexts: setScope,
            onBooks: { setSearchBooks($0, clearGroup: false) },
            onBookChoice: toggleSearchBook,
            onBookGroup: setSearchBookGroup,
            onRemoveBookGroup: { set("testament", nil) },
            onClearFocus: { set("nativeSearchFocusText", nil) },
            onChapter: { chapter in
                app.update(tabId, recordHistory: false) { tab in
                    tab.state[ScriptureChapterScope.stateKey] = chapter?.value
                    if let chapter {
                        tab.state["scopeTexts"] = .array([.string(JSString(chapter.textId))])
                        tab.state["bookIds"] = .array([.string(JSString(chapter.bookId))])
                        tab.state.remove("testament")
                        tab.state.remove("nativeSearchFocusText")
                    }
                }
            },
            onReset: clearSearchScope)
    }

    private func toggleSearchBook(_ id: String) {
        let current = bookFilter
        let next = current.contains(id) ? current.filter { $0 != id } : current + [id]
        setSearchBooks(next, clearGroup: true)
    }

    private func setSearchBooks(_ books: [String], clearGroup: Bool) {
        let previousChapter = savedChapter
        app.update(tabId, recordHistory: false) { tab in
            tab.state["bookIds"] = books.isEmpty ? nil : .array(books.map { .string(JSString($0)) })
            if clearGroup { tab.state.remove("testament") }
            tab.state.remove("nativeSearchFocusText")
            if case .chapter(let chapter) = previousChapter, books == [chapter.bookId] { return }
            if previousChapter != .absent {
                tab.state.remove(JSString(ScriptureChapterScope.stateKey))
            }
        }
    }

    private func setSearchBookGroup(_ group: String?) {
        app.update(tabId, recordHistory: false) { tab in
            tab.state["testament"] = group.map { .string(JSString($0)) }
            tab.state.remove("bookIds")
            tab.state.remove(JSString(ScriptureChapterScope.stateKey))
            tab.state.remove("nativeSearchFocusText")
        }
    }

    @ViewBuilder func check(_ on: Bool, _ title: String) -> some View { if on { Label(title, systemImage: "checkmark") } else { Text(title) } }

    func setScope(_ ids: [String]) {
        set("scopeTexts", Set(ids) == Set(availableTexts.map(\.id)) ? nil : .array(ids.map { .string(JSString($0)) }))
    }

    var currentText: String? {
        app.orderedTabs.first { $0.tabType == .bible }.map { BibleState($0.state).translation }
    }

    var options: some View {
        VStack(alignment: .leading, spacing: 16) {
            optionsGroup("Matching", symbol: "text.magnifyingglass") {
                if displayQuery.strongsResidualWords != nil {
                    Text("Strong’s numbers must all occur in the verse. Additional words match anywhere in it.")
                } else if displayQuery.quoted {
                    Text("Quotation marks search for an exact phrase. Remove them to choose a different match mode.")
                } else {
                    Picker("Match", selection: matchBinding) { matchChoices(includeAnyWord: true) }
                        .modifier(SearchOptionsPickerStyle(title: "Match"))
                    Text(mode == .phrase ? "Find these words together and in order."
                         : "Matches word beginnings. Searching for “faith” also finds “faithful”.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            optionsGroup("Verse Tags", symbol: "tag") {
            if failedTags == tagRead {
                HStack {
                    Text("Tags unavailable").foregroundStyle(.secondary)
                    Button("Retry", action: refreshTags)
                }
            }
            Menu {
                ForEach(failedTags == tagRead ? [] : verseTags) { tag in
                    Button {
                        var ids = tagSelection.ids
                        if ids.contains(tag.id) { ids.removeAll { $0 == tag.id } } else { ids.append(tag.id) }
                        setTagIDs(ids)
                    } label: {
                        check(tagSelection.ids.contains(tag.id), tag.name)
                    }
                }
                if !tagSelection.ids.isEmpty {
                    Button("Clear Tags") { setTagIDs([]) }
                }
            } label: {
                let selected = verseTags.filter { tagSelection.ids.contains($0.id) }
                Label(selected.isEmpty ? "Choose Tags" : selected.map(\.name).joined(separator: ", "), systemImage: "tag")
                    .lineLimit(1)
            }
            .disabled((verseTags.isEmpty || loadedTags != tagRead || failedTags == tagRead) && tagSelection.ids.isEmpty)
            .clickableCursor().optionHover()
            if tagSelection.ids.count > 1 {
                Picker("Match Tags", selection: Binding(get: { tagSelection.all }, set: { set("tagFilterAll", $0 ? .bool(true) : nil) })) {
                    Text("Any selected tag").tag(false)
                    Text("All selected tags").tag(true)
                }.modifier(SearchOptionsPickerStyle(title: "Match Tags"))
            }
            }
            optionsGroup("Results", symbol: "list.bullet") {
            Picker("Order", selection: Binding(get: { sort }, set: { set("sort", .string(JSString($0))) })) {
                Text("Genesis → Revelation").tag("bookOrder"); Text("Revelation → Genesis").tag("bookOrderReverse")
                Text("Best match first").tag("relevance"); Text("Best match last").tag("relevanceLast")
            }.modifier(SearchOptionsPickerStyle(title: "Order"))
            Picker("Group by", selection: Binding(get: { grouping }, set: { set("grouping", .string(JSString($0))) })) {
                Text("By text").tag("text"); Text("By book").tag("book"); Text("No groups").tag("none")
            }.modifier(SearchOptionsPickerStyle(title: "Group by"))
            Picker("Context", selection: $resultContext) {
                Text("Compact").tag(0); Text("Full verse").tag(-1)
                Text("±1 verse").tag(1); Text("±2 verses").tag(2)
            }.modifier(SearchOptionsPickerStyle(title: "Context"))
            }
            if hasActiveOptions {
                Button("Reset Options", action: resetOptions)
                    .buttonStyle(OptionButtonStyle())
            }
        }
    }

    private func optionsGroup<Content: View>(_ title: String, symbol: String,
                                            @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 10, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.quaternary.opacity(0.45), in: .rect(cornerRadius: 10))
        }
    }

    private func setTagIDs(_ ids: [String]) {
        app.update(tabId, recordHistory: false) { tab in
            tab.state["tagFilter"] = ids.isEmpty ? nil : .string(JSString(ids.joined(separator: ",")))
            if ids.isEmpty { tab.state.remove("tagFilterAll") }
        }
    }

    private func resetOptions() {
        app.update(tabId, recordHistory: false) { tab in
            for key in ["wordMode", "tagFilter", "tagFilterAll", "sort", "grouping"] {
                tab.state.remove(JSString(key))
            }
        }
        resultContext = 0
    }

    private var taggedResults: some View {
        let filter = tagSelection
        let editions = chapterFilters.candidateTexts(for: chapterScope)
        let preferredEditions = editions.contains(app.defaultText)
            ? [app.defaultText] + editions.filter { $0 != app.defaultText } : editions
        let allowedBooks = Set(bookFilter)
        let availableBooks = Dictionary(grouping: searchCatalog.filter {
            testament == "all" || $0.book.testament == testament
        }, by: \.textId).mapValues { Set($0.map(\.book.id)) }
        let rows = tagIndex.locations(tagIds: filter.ids, requireAll: filter.all)
        let passages: [ResolvedPassage] = rows.compactMap { location in
            guard let edition = preferredEditions.first(where: { edition in
                let address = PassageAliases.resolve(location.bookId, chapter: location.chapter, textId: edition)
                return (allowedBooks.isEmpty || allowedBooks.contains(address.bookId))
                    && (chapterScope?.contains(textId: edition, bookId: address.bookId, chapter: address.chapter) ?? true)
                    && availableBooks[edition]?.contains(address.bookId) == true
            }) else { return nil }
            let address = PassageAliases.resolve(location.bookId, chapter: location.chapter, textId: edition)
            return ResolvedPassage(textId: edition, bookId: address.bookId, chapter: address.chapter, verse: location.verse)
        }
        let rowsToShow = passages.map { TaggedSearchResult(passage: $0) }
        let context = app.activeTab?.id == tabId && request.tagMembershipReady && !rowsToShow.isEmpty
            ? scrollContext : nil
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if rowsToShow.isEmpty {
                    if let conflict = chapterFilters.conflict(in: searchCatalog) {
                        scopeRecovery(conflict)
                    } else {
                        ContentUnavailableView("No tagged passages", systemImage: "tag")
                    }
                }
                ForEach(rowsToShow, id: \.id) { result in
                    TaggedSearchResultRow(passage: result.passage) {
                        rememberResultReturn(result.id)
                        app.visitScripture(result.passage, returningTo: tabId, intent: .currentTab)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 6)
                    .overlay(alignment: .bottom) { Divider().padding(.leading, 16) }
                    .id(result.id)
                }
            }
            .scrollTargetLayout()
        }
        .modifier(SearchResultScrollRestoration(model: app, tabId: tabId, context: context,
                                                containsRow: { id in rowsToShow.contains { $0.id == id } }))
        .id(request.tagMembershipReady ? scrollContext : nil)
    }

    // MARK: running

    #if os(macOS)
    // Keyboard traversal follows the same grouped order as the result list.
    // An edited field must submit its new text, never open a stale selection.
    private var keyboardHits: [ScriptureHit] {
        guard fieldFocused, field == query, query.utf16.count >= 2,
              chapterStatus == .ready, !searchPending, crossRefTarget == nil else { return [] }
        let ordered = groups
        let hidden = shownCollapsed(ordered, scrollContext)
        return ordered.filter { !hidden.contains($0.title) }.flatMap(\.hits)
    }

    private func moveResult(by delta: Int) -> Bool {
        let hits = keyboardHits
        guard !hits.isEmpty else { return false }
        let current = keyboardResult.flatMap { id in hits.firstIndex { resultID($0) == id } } ?? -1
        let next = min(hits.count - 1, current + delta)
        guard next >= 0 else { keyboardResult = nil; return current >= 0 }
        keyboardResult = resultID(hits[next])
        return true
    }
    #endif

    func submit() {
        #if os(macOS)
        if let id = keyboardResult, let hit = keyboardHits.first(where: { resultID($0) == id }) {
            keyboardResult = nil
            openResult(hit, passage: ResolvedPassage(textId: hit.textId, bookId: hit.bookId, chapter: hit.chapter, verse: hit.verseNum))
            return
        }
        #endif
        let q = field.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            clearQuery()
            return
        }
        // A chapter reference in the search field goes to the passage, as everywhere else. A single-verse reference
        // stays here and shows that verse's cross references (the original Search tab's auto cross-reference mode),
        // with an Open button for the passage itself.
        if !q.hasPrefix("\""), !q.hasPrefix("“"), StrongsId.normalize(q) == nil,
           let passage = app.resolveSearchPassage(q, in: scope, preferring: currentText),
           passage.verse == nil || passage.verseGroups.count > 1 {
            app.visitScripture(passage, returningTo: tabId, intent: .currentTab)
            return
        }
        let qualified = app.editionQualifiedQuery(q)
        let historyQuery: String
        if qualified == nil, let scope, scope.count == 1, let edition = scope.first {
            historyQuery = "\(edition): \(q)"
        } else {
            historyQuery = q
        }
        let historyBook = (qualified != nil || scope?.count == 1) && bookFilter.count == 1 ? bookFilter.first : nil
        if let qualified { field = qualified.query }
        commitQuery(qualified?.query ?? q, edition: qualified?.text)
        app.recordScriptureSearch(historyQuery, bookId: historyBook, tabState: app.findTab(tabId)?.state)
    }

    private func clearQuery() {
        field = ""
        fieldFocused = true
        if !query.isEmpty { commitQuery("") }
    }

    private func commitQuery(_ q: String, edition: String? = nil) {
        app.update(tabId) { tab in
            tab.state["query"] = .string(JSString(q))
            tab.state.remove("nativeSearchFocusText")
            if let edition {
                tab.state["scopeTexts"] = .array([.string(JSString(edition))])
                switch ScriptureChapterScope.Saved(tab.state[ScriptureChapterScope.stateKey]) {
                case .malformed:
                    tab.state.remove(JSString(ScriptureChapterScope.stateKey))
                case .chapter(let chapter) where chapter.textId != edition:
                    tab.state.remove(JSString(ScriptureChapterScope.stateKey))
                    // The previous chapter's book was chosen as part of that
                    // chapter scope, and may not exist in this explicit edition.
                    tab.state.remove("bookIds")
                default: break
                }
            }
            tab.title = q.isEmpty ? "Search" : "Search: \(q)"
        }
    }

    private func runSearch(_ request: ScriptureSearchRequest) async {
        guard isCurrentSearch(request) else { return }
        if let cached = app.scriptureSearchResults[request] {
            localResult = cached
            localCompletedRequest = request
            return
        }
        let q = request.query
        guard q.utf16.count >= 2 else {
            finishSearch(ScriptureSearchResult(hits: [], truncatedTexts: []), for: request)
            return
        }
        guard request.tagMembershipReady else { return }
        let passageFilter: ScriptureSearch.PassageFilter?
        if request.tagIDs.isEmpty {
            passageFilter = nil
        } else {
            let index = tagIndex
            passageFilter = { book, chapter, verse in
                index.matches(bookId: book, chapter: chapter, verse: verse, tagIds: request.tagIDs, requireAll: request.matchAllTags)
            }
        }
        let targetTexts = Set(request.texts)
        let books = Set(request.books)
        if let strongs = await ScriptureSearch.strongs(q, lexicon: app.lexicon, chapterScope: request.chapter) {
            guard isCurrentSearch(request) else { return }
            let hits = strongs.filter {
                targetTexts.contains($0.textId) && (books.isEmpty || books.contains($0.bookId))
                    && (passageFilter?($0.bookId, $0.chapter, $0.verseNum) ?? true)
            }
            finishSearch(ScriptureSearchResult(hits: hits, truncatedTexts: []), for: request)
            return
        }
        let parsed = ScriptureDisplayQuery(q, mode: request.mode)
        guard isCurrentSearch(request) else { return }
        let found = await ScriptureSearch.run(parsed.text, in: request.texts, mode: parsed.mode, bookIds: request.books.isEmpty ? nil : request.books,
                                              testament: request.testament == "all" ? nil : request.testament,
                                              replacer: request.replacer, rules: request.rules, bible: app.bible, lexicon: app.lexicon, chapterScope: request.chapter, matching: passageFilter)
        guard isCurrentSearch(request) else { return }
        finishSearch(found, for: request)
    }

    private func finishSearch(_ value: ScriptureSearchResult, for request: ScriptureSearchRequest) {
        guard isCurrentSearch(request) else { return }
        localResult = value
        localCompletedRequest = request
        guard request.query.utf16.count >= 2, request.tagMembershipReady, value.hits.count <= AppModel.warmRowBudget else { return }
        app.scriptureSearchResults.removeValue(forKey: request)
        // Bound both key count and retained rows; broad searches must not grow memory indefinitely.
        while app.scriptureSearchResults.count >= 8
            || app.scriptureSearchResults.values.reduce(0, { $0 + $1.hits.count }) + value.hits.count > AppModel.warmRowBudget {
            guard let old = app.scriptureSearchResults.keys.first else { break }
            app.scriptureSearchResults.removeValue(forKey: old)
        }
        app.scriptureSearchResults[request] = value
    }

    private func isCurrentSearch(_ request: ScriptureSearchRequest) -> Bool {
        !Task.isCancelled && activeSearchRequest == request
    }

    // MARK: results

    var testamentFiltered: [ScriptureHit] {
        guard completedRequest == request else { return [] }
        let section = testament
        guard section != "all" else { return result.hits }
        let ids = Set(searchCatalog.filter { $0.book.testament == section }.map { "\($0.textId)|\($0.book.id)" })
        return result.hits.filter { ids.contains("\($0.textId)|\($0.bookId)") }
    }

    var shown: [ScriptureHit] {
        var hits = testamentFiltered
        if let f = focusText { hits = hits.filter { $0.textId == f } }
        if sortsByBook {
            let textOrder = Dictionary(uniqueKeysWithValues: availableTexts.enumerated().map { ($1.id, $0) })
            hits.sort { (textOrder[$0.textId] ?? 99, Reference.bookOrder($0.bookId), $0.chapter, $0.verseNum) < (textOrder[$1.textId] ?? 99, Reference.bookOrder($1.bookId), $1.chapter, $1.verseNum) }
        }
        return hits
    }

    var counts: [(String, Int)] {
        var c: [String: Int] = [:]
        for h in testamentFiltered { c[h.textId, default: 0] += 1 }
        return availableTexts.compactMap { t in c[t.id].map { (t.id, $0) } }
    }

    private var limitedEditions: Set<String> {
        guard !searchPending else { return [] }
        guard let focusText else { return result.truncatedTexts }
        return result.truncatedTexts.intersection([focusText])
    }

    private var matchBinding: Binding<WordMode> {
        Binding(get: { mode }, set: { set("wordMode", .string(JSString($0.rawValue))) })
    }

    // A one-token FTS phrase is an exact word. This sends the constraint
    // to the engine before its row limit instead of filtering a partial page.
    @ViewBuilder private func matchChoices(includeAnyWord: Bool) -> some View {
        let single = displayQuery.isSingleWord
        Text(single ? "Prefix" : "All words").tag(WordMode.all)
        if includeAnyWord || !single || mode == .any { Text("Any word").tag(WordMode.any) }
        Text(single ? "Whole word" : "Exact phrase").tag(WordMode.phrase)
    }

    private var matchTitle: String { displayQuery.matchTitle }

    @ViewBuilder private var matchMenu: some View {
        if displayQuery.quoted || displayQuery.strongsResidualWords != nil {
            Text(matchTitle)
                .frame(minHeight: headerControlSize)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Matching \(matchTitle)")
        } else {
            Menu {
                Picker("Match", selection: matchBinding) { matchChoices(includeAnyWord: false) }
                    .pickerStyle(.inline)
                if mode != .phrase {
                    Text("Includes word beginnings, like “faith” in “faithful”.")
                }
            } label: {
                resultMenuLabel(matchTitle)
            }
            .accessibilityLabel("Match mode")
            .accessibilityValue(matchTitle)
            .optionHover().clickableCursor()
            .help("Match all prefixes, any prefix, or an exact phrase")
        }
    }

    private func resultMenuLabel(_ title: String) -> some View {
        HStack(spacing: 4) {
            Text(title).lineLimit(1)
            Image(systemName: "chevron.down").imageScale(.small).accessibilityHidden(true)
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, 5)
        .frame(minHeight: headerControlSize)
        .contentShape(.rect)
    }

    private func editionMenu(_ entries: [(String, Int)]) -> some View {
        let title = focusText.map { textInfo($0).short } ?? "\(entries.count) texts"
        return Menu {
            Button { set("nativeSearchFocusText", nil) } label: { check(focusText == nil, "All matching texts") }
            Divider()
            ForEach(entries, id: \.0) { id, n in
                let partial = result.truncatedTexts.contains(id)
                Button { set("nativeSearchFocusText", .string(JSString(id))) } label: {
                    check(focusText == id, "\(textInfo(id).name) · \(n.formatted())\(partial ? "+" : "")")
                }
            }
        } label: {
            resultMenuLabel(title)
                .foregroundStyle(focusText != nil ? Color.accentColor : Color.primary)
        }
        .accessibilityLabel("Filter results by text")
        .accessibilityValue(focusText.map { textInfo($0).name } ?? title)
        .optionHover(active: focusText != nil).clickableCursor()
        .help("Show results from one or all matching texts")
    }

    private func jumpMenu(_ groups: [Group], proxy: ScrollViewProxy, context: ScriptureSearchScrollContext) -> some View {
        Menu {
            ForEach(groups, id: \.title) { group in
                Button("\(group.title) · \(group.hits.count.formatted())") {
                    guard app.isCurrentSearchViewport(tabId: tabId, context: context) else { return }
                    let id = "group:" + group.title
                    app.searchResultAnchors[tabId]?.removeValue(forKey: context)
                    app.rememberSearchViewport(tabId: tabId, context: context, row: id, persist: true)
                    withAnimation(reduceMotion ? nil : .snappy) { proxy.scrollTo(id, anchor: .top) }
                }
            }
        } label: {
            Label("Jump to", systemImage: "list.bullet.indent")
                #if os(iOS)
                .labelStyle(.iconOnly)
                #endif
                .frame(minWidth: headerControlSize, minHeight: headerControlSize)
                .contentShape(.rect)
        }
        .accessibilityLabel(grouping == "book" ? "Jump to book" : "Jump to text")
        .optionHover().clickableCursor()
        .help("Jump to a \(grouping == "book" ? "book" : "text") in these results")
    }

    @ViewBuilder private func summaryRow(_ groups: [Group], proxy: ScrollViewProxy, context: ScriptureSearchScrollContext) -> some View {
        let entries = counts
        let total = groups.reduce(0) { $0 + $1.hits.count }
        let count = searchPending ? "Searching…" : limitedEditions.isEmpty
            ? "\(total.formatted()) result\(total == 1 ? "" : "s")" : "\(total.formatted()) loaded"
        // Allow controls to wrap in narrow panes and at large text sizes. A
        // long ribbon of edition chips used to scroll past the trailing edge.
        FlowLayout(spacing: 5) {
            Text(count)
                .font(.subheadline.weight(.semibold)).monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(minHeight: headerControlSize)
                .padding(.trailing, 5)
            // AppKit sizes a borderless menu independently of its SwiftUI label.
            // Give the menu itself the same line box as the count in each wrap.
            matchMenu.frame(minHeight: headerControlSize)
            if entries.count > 1 || focusText != nil {
                editionMenu(entries).frame(minHeight: headerControlSize)
            }
            if grouping != "none", groups.count > 3 {
                jumpMenu(groups, proxy: proxy, context: context).frame(minHeight: headerControlSize)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 2)
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
    }

    // Pending belongs to this exact request. A previous task's loading flag
    // must not hide a completed cached request or detach its scroll context.
    private var searchPending: Bool { completedRequest != request || !tagMembershipReady }

    @ViewBuilder private func crossRefMode(_ target: ResolvedPassage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label("Cross references for \(target.label)", systemImage: "arrow.triangle.branch")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Search Words Instead") { wordsInsteadOf = query }
                    .buttonStyle(.borderless).clickableCursor()
                Button("Open \(target.label)") { app.visitScripture(target, reuseTab: false, returningTo: tabId, intent: .currentTab) }
                    .buttonStyle(.borderless).clickableCursor()
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            Divider()
            CrossRefsView(bookId: target.bookId, chapter: target.chapter, verse: target.verse, textId: target.textId,
                          sourceTabID: tabId, ordinaryOpeningIntent: .currentTab)
        }
    }

    private func scopeRecovery(_ conflict: ScriptureScopeConflict) -> some View {
        let group = testamentFilterName ?? "Book Group"
        let source = focusText.map { textInfo($0).name } ?? scopeLabel
        return ContentUnavailableView {
            Label("Filters Don’t Match", systemImage: "line.3.horizontal.decrease.circle")
        } description: {
            switch conflict {
            case .edition: Text("The edition filter excludes the selected books or texts.")
            case .group: Text("There are no \(group) books in \(source).")
            case .books: Text("None of the selected books are in the current texts or book group.")
            }
        } actions: {
            switch conflict {
            case .edition: Button("Clear Edition Filter") { set("nativeSearchFocusText", nil) }
            case .group: Button("Remove \(group) Filter") { set("testament", nil) }
            case .books: Button("Clear Book Filter") { set("bookIds", nil) }
            }
        }
    }

    private var resultsView: some View {
        let groups = self.groups
        let context = scrollContext
        return ScrollViewReader { proxy in
            VStack(spacing: 0) {
                summaryRow(groups, proxy: proxy, context: context)
                Divider()
                resultsList(groups, proxy: proxy, scrollContext: context)
            }
        }
        .id(searchPending ? nil : context)
    }

    private var emptySearchResults: some View {
        ContentUnavailableView {
            Label("No results", systemImage: "magnifyingglass")
        } description: {
            if !limitedEditions.isEmpty {
                Text("No matches in the loaded results. Narrow the search to check for more.")
            } else if let focusText {
                Text("Nothing in \(textInfo(focusText).name) matches \(ScriptureDisplayQuery.label(query)) with the current filters.")
            } else if testament != "all" || !bookFilter.isEmpty || !tagSelection.ids.isEmpty {
                Text("Nothing matches \(ScriptureDisplayQuery.label(query)) with the current filters.")
            } else {
                Text(scope == nil ? "Nothing in any text matches \(ScriptureDisplayQuery.label(query))." : "Nothing in \(scopeLabel) matches \(ScriptureDisplayQuery.label(query)).")
            }
        } actions: {
            if focusText != nil { Button("Clear Edition Filter") { set("nativeSearchFocusText", nil) } }
            if hasNarrowedScope { Button("Reset Search Scope", action: clearSearchScope) }
            if hasActiveOptions { Button("Reset Options", action: resetOptions) }
        }
    }

    @ViewBuilder private func resultsList(_ groups: [Group], proxy: ScrollViewProxy, scrollContext: ScriptureSearchScrollContext) -> some View {
        if !searchPending && groups.allSatisfy({ $0.hits.isEmpty }) {
            if let conflict = chapterFilters.conflict(in: searchCatalog) {
                scopeRecovery(conflict)
            } else {
                emptySearchResults
            }
        } else {
            let context = app.activeTab?.id == tabId && !searchPending ? scrollContext : nil
            let collapsed = shownCollapsed(groups, scrollContext)
            let matches = ScriptureMatchDisplay(query: displayQuery, replacerEnabled: app.wordReplacerEnabled,
                                                rules: app.wordReplacerRules)
            // One stable child per row lets the lazy stack estimate and reuse rows without
            // recursively expanding every group's variable-sized subtree during scrolling.
            let rows: [ResultListRow] = groups.flatMap { group in
                let header: [ResultListRow] = grouping == "none" ? [] : [.header(group, collapsed: collapsed.contains(group.title))]
                return header + (collapsed.contains(group.title) ? [] : group.hits.map(ResultListRow.hit))
            }
            let rowIDs = Set(rows.map(\.id))
            let visit = SearchHighlightVisit(context: scrollContext.persistenceKey,
                                             revision: app.highlightsRevision, retry: highlightRetry)
            if highlightCache.failedVisit == visit {
                ReaderAnnotationWarning(unavailable: ["Highlights"]) { highlightRetry += 1 }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !limitedEditions.isEmpty {
                        Label("Result limit reached in \(limitedEditions.map { textInfo($0).short }.sorted().joined(separator: ", ")). Narrow the search with more words, a phrase, or a book filter.",
                              systemImage: "info.circle")
                            .font(.caption).foregroundStyle(.secondary)
                            .padding(.horizontal, 16).padding(.vertical, 8)
                    }
                    ForEach(rows) { item in
                        switch item {
                        case .header(let group, let collapsed):
                            groupHeader(group, collapsed: collapsed, context: scrollContext)
                                .id(item.id)
                        case .hit(let hit):
                            row(hit, matches: matches, visit: visit)
                                .padding(.horizontal, 16).padding(.vertical, 6)
                                .overlay(alignment: .bottom) { Divider().padding(.leading, 16) }
                                .id(item.id)
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollDismissesKeyboard(.interactively)
            #if os(macOS)
            .onChange(of: keyboardResult) { _, id in
                if let id, rowIDs.contains(id) { proxy.scrollTo(id) }
            }
            #endif
            .modifier(SearchResultScrollRestoration(model: app, tabId: tabId, context: context, containsRow: rowIDs.contains))
        }
    }

    struct Group { var title: String; var hits: [ScriptureHit] }

    private enum ResultListRow: Identifiable {
        case header(Group, collapsed: Bool)
        case hit(ScriptureHit)

        var id: String {
            switch self {
            case .header(let group, _): "group:" + group.title
            case .hit(let hit): "\(hit.textId)|\(hit.bookId)|\(hit.chapter)|\(hit.verseNum)"
            }
        }
    }


    /// The collapsed groups to draw. A group holding the row a result return is coming back to
    /// stays open, so restoration lands on that verse rather than an unrelated row.
    private func shownCollapsed(_ groups: [Group], _ context: ScriptureSearchScrollContext) -> Set<String> {
        var set = collapsedTitles(for: context.persistenceKey)
        guard grouping != "none", !set.isEmpty else { return [] }
        if let pending = app.searchResultAnchors[tabId]?[context],
           let owner = groups.first(where: { $0.hits.contains { resultID($0) == pending } }) {
            set.remove(owner.title)
        }
        return set
    }

    /// Whole-row disclosure header (original group header button): title, count, chevron.
    private func groupHeader(_ group: Group, collapsed: Bool, context: ScriptureSearchScrollContext) -> some View {
        Button { toggleGroup(group, context: context) } label: {
            HStack(spacing: 6) {
                Text(group.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                Text(group.hits.count.formatted()).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(collapsed ? -90 : 0))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
            #if os(iOS)
            .frame(minHeight: 44)
            #endif
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain).clickableCursor()
        .optionHover()
        .help(collapsed ? "Show \(group.title)" : "Hide \(group.title)")
        .accessibilityLabel("\(group.title), \(group.hits.count) result\(group.hits.count == 1 ? "" : "s")")
        .accessibilityValue(collapsed ? "Collapsed" : "Expanded")
        .accessibilityAddTraits(.isHeader)
    }

    private func toggleGroup(_ group: Group, context: ScriptureSearchScrollContext) {
        let key = context.persistenceKey
        var set = collapsedTitles(for: key)
        if set.contains(group.title) {
            set.remove(group.title)
        } else {
            set.insert(group.title)
            let rows = Set(group.hits.map(resultID))
            // Collapsing deliberately ends a pending result return into this group …
            if let pending = app.searchResultAnchors[tabId]?[context], rows.contains(pending) {
                app.searchResultAnchors[tabId]?.removeValue(forKey: context)
            }
            // … and a saved position inside it falls back to the group's own header.
            if let saved = app.searchViewportAnchor(tabId: tabId, context: context)?.row, rows.contains(saved) {
                app.rememberSearchViewport(tabId: tabId, context: context, row: "group:" + group.title, persist: true)
            }
        }
        withAnimation(reduceMotion ? nil : .snappy) { collapsedStore = set.isEmpty ? "" : ([key] + set.sorted()).joined(separator: "\n") }
    }

    var groups: [Group] {
        let forward = forwardGroups
        // Like the original, the reverse direction flips the group order and then each group's
        // verses, so a book that occurs in several editions keeps its mirrored position.
        return sortReversed ? forward.reversed().map { Group(title: $0.title, hits: $0.hits.reversed()) } : forward
    }

    private var forwardGroups: [Group] {
        let hits = shown
        switch grouping {
        case "book":
            var order: [String] = [], map: [String: [ScriptureHit]] = [:]
            for h in hits { let k = Reference.bookName(h.bookId); if map[k] == nil { order.append(k) }; map[k, default: []].append(h) }
            return order.map { Group(title: $0, hits: map[$0]!) }
        case "none": return [Group(title: "", hits: hits)]
        default:
            var order: [String] = [], map: [String: [ScriptureHit]] = [:]
            for h in hits { if map[h.textId] == nil { order.append(h.textId) }; map[h.textId, default: []].append(h) }
            return order.map { Group(title: textInfo($0).name, hits: map[$0]!) }
        }
    }

    private var scrollContext: ScriptureSearchScrollContext {
        let request = request
        let configuration = SearchViewports.configuration(in: state)
        let identity: JSValue = [
            "native-search-results-v1", .string(JSString(configuration)),
            .array(request.texts.map { .string(JSString($0)) }),
            .string(JSString(request.mode.rawValue)),
            .array(request.books.map { .string(JSString($0)) }),
            .array(request.tagIDs.map { .string(JSString($0)) }), .bool(request.matchAllTags),
            .number(Double(resultContext)), .string(JSString(app.defaultText)),
            request.replacer ? app.wordReplacerRuleSet.stored : .bool(false),
        ]
        return ScriptureSearchScrollContext(request: request, testament: testament, edition: focusText,
                                            sort: sort, grouping: grouping, configuration: configuration,
                                            persistenceKey: SearchViewports.fingerprint(identity))
    }

    private func resultID(_ hit: ScriptureHit) -> String {
        "\(hit.textId)|\(hit.bookId)|\(hit.chapter)|\(hit.verseNum)"
    }

    private func rememberResultReturn(_ row: String) {
        let context = scrollContext
        if app.searchResultAnchors[tabId]?[context] == nil,
           let saved = app.searchResultAnchors[tabId], saved.count >= SearchViewports.capacity,
           let expired = saved.keys.first {
            app.searchResultAnchors[tabId]?.removeValue(forKey: expired)
        }
        app.searchResultAnchors[tabId, default: [:]][context] = row
        app.rememberSearchViewport(tabId: tabId, context: context, row: row, alignment: .center, persist: true)
    }

    private func openResult(_ hit: ScriptureHit, passage: ResolvedPassage, reuseTab: Bool = false,
                            intent: TabOpeningIntent = .currentTab) {
        rememberResultReturn(resultID(hit))
        app.visitScripture(passage, reuseTab: reuseTab, returningTo: tabId, intent: intent)
    }

    private func row(_ h: ScriptureHit, matches: ScriptureMatchDisplay, visit: SearchHighlightVisit) -> some View {
        let passage = ResolvedPassage(textId: h.textId, bookId: h.bookId, chapter: h.chapter, verse: h.verseNum)
        let edition = textInfo(h.textId)
        #if os(macOS)
        let keyboardFocus = keyboardResult == resultID(h)
        #endif
        return SearchResultHighlights(hit: h, cache: highlightCache, visit: visit) { marks in
            HStack(alignment: .top, spacing: 8) {
                Button {
                    openResult(h, passage: passage)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(passage.label)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                            if scope?.count != 1 && focusText == nil {
                                Text(edition.short).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                                    .padding(.horizontal, 5).padding(.vertical, 1).background(Color.secondary.opacity(0.12), in: .capsule)
                            }
                            if !marks.isEmpty {
                                let color = wholeVerseColor(in: marks)
                                Image(systemName: "highlighter")
                                    .font(.caption)
                                    .foregroundStyle(color.map(Color.highlight) ?? .secondary)
                                    .accessibilityLabel("Highlighted")
                            }
                            Spacer()
                        }
                        if resultContext > 0 {
                            SearchResultContext(hit: h, span: resultContext, edge: .before, cache: contextChapterCache)
                        }
                        SearchResultVerse(hit: h, fullVerse: resultContext != 0, cache: contextChapterCache) { segment in
                            highlighted(segment, matches: matches)
                        }
                        if resultContext > 0 {
                            SearchResultContext(hit: h, span: resultContext, edge: .after, cache: contextChapterCache)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                }
                .buttonStyle(SearchResultButtonStyle())
                #if os(macOS)
                .background(keyboardFocus ? Color.accentColor.opacity(0.10) : .clear,
                            in: .rect(cornerRadius: 7))
                .overlay {
                    if keyboardFocus {
                        RoundedRectangle(cornerRadius: 7)
                            .strokeBorder(Color.accentColor, lineWidth: 2)
                            .allowsHitTesting(false)
                    }
                }
                .accessibilityAddTraits(keyboardFocus ? .isSelected : [])
                #endif
                .contextMenu {
                    resultActions(h, passage: passage, marks: marks)
                }
            }
        }
    }

    @ViewBuilder private func resultActions(_ hit: ScriptureHit, passage: ResolvedPassage, marks: [Highlight]) -> some View {
        let verse = SharedScriptureVerse(passage: passage, text: hit.text, tagged: hit.textTagged,
                                         bible: app.bible, clipboard: app.verseClipboard(textId: hit.textId))
        Button("Open Verse", systemImage: "book") { openResult(hit, passage: passage) }
        Button("Open in New Tab", systemImage: "plus.square") { openResult(hit, passage: passage, reuseTab: false, intent: .newTab) }
        Button("Copy Verse", systemImage: "doc.on.doc") {
            Task {
                Clipboard.copy(await verse.formattedText())
                AccessibilityNotification.Announcement("Verse copied").post()
            }
        }
        Button("Copy Reference", systemImage: "number") {
            Clipboard.copy(verse.reference)
            AccessibilityNotification.Announcement("Reference copied").post()
        }
        // Original ResultActionSheet: share the verse and start a note on it without leaving the results.
        ShareLink(item: verse, preview: SharePreview(verse.reference)) { Label("Share Verse…", systemImage: "square.and.arrow.up") }
        Divider()
        Button("Add Note", systemImage: "square.and.pencil") {
            _ = app.newNote(verseRef: "\(hit.bookId).\(hit.chapter).\(hit.verseNum)", textId: hit.textId)
        }
        if let highlights = app.highlights {
            Menu("Highlight", systemImage: "highlighter") {
                let current = wholeVerseColor(in: marks)
                ForEach(highlightColors, id: \.self) { color in
                    Button {
                        app.attempt("Couldn’t highlight the verse") {
                            try highlights.readerSetVerseColor(bookId: hit.bookId, chapter: hit.chapter, verse: hit.verseNum,
                                                         color: color, textId: hit.textId)
                        }
                    } label: { HighlightColorMenuLabel(color: color, selected: current == color) }
                }
                Divider()
                Button("Remove Highlights", systemImage: "eraser") {
                    app.attempt("Couldn’t remove the verse highlights") {
                        try highlights.readerRemove(bookId: hit.bookId, chapter: hit.chapter, verse: hit.verseNum, textId: hit.textId)
                    }
                }
                .disabled(marks.isEmpty)
            }
        }
    }

    /// Strong's matches use rendered token offsets. Plain words and phrases
    /// use ranges from the same displayed string, never the raw verse.
    private func highlighted(_ hit: ScriptureHit, matches: ScriptureMatchDisplay) -> AttributedString {
        let snippet = snippetCache.snippet(for: hit, replacerEnabled: app.wordReplacerEnabled, rules: app.wordReplacerRules,
                                           windowed: resultContext == 0 && !matches.isPhrase)
        let s = snippet.text
        var a = AttributedString(s)
        let ranges = matches.ranges(in: snippet)
        for range in ranges { mark(range, in: &a) }
        if resultContext == 0, matches.isPhrase || snippet.matchWordIndices.isEmpty,
           let start = ScriptureMatchDisplay.compactStart(in: s, matches: ranges),
           let index = AttributedString.Index(start, within: a) {
            return AttributedString("… ") + AttributedString(a[index...])
        }
        return a
    }

    private func mark(_ range: Range<String.Index>, in text: inout AttributedString) {
        guard let start = AttributedString.Index(range.lowerBound, within: text),
              let end = AttributedString.Index(range.upperBound, within: text) else { return }
        text[start..<end].backgroundColor = Color.yellow.opacity(0.35)
        text[start..<end].foregroundColor = .primary
    }

    // MARK: history

    var historyView: some View {
        List {
            let recent = SearchHistory.all
            if recent.isEmpty {
                Text("Type words, an exact phrase in quotes, or a Strong's number (H430, G5485). Searches cover every text unless you choose otherwise.")
                    .foregroundStyle(.secondary)
            } else {
                Section("Recent searches") {
                    ForEach(recent, id: \.self) { q in
                        Button { field = q; submit() } label: {
                            Label(q, systemImage: "clock.arrow.circlepath")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(SearchResultButtonStyle())
                    }
                    Button("Clear Recent Searches", role: .destructive) { SearchHistory.clear(); field = field + "" }
                }
            }
        }
    }
}

/// Recent search queries (per device, newest first) — the existing app's `recentSearchQueries` idea.
@MainActor enum SearchHistory {
    static let key = "nativeRecentSearches"
    static var all: [String] { UserLibrary.defaults.stringArray(forKey: key) ?? [] }
    static func record(_ q: String) {
        var list = all.filter { $0.caseInsensitiveCompare(q) != .orderedSame }
        list.insert(q, at: 0)
        UserLibrary.defaults.set(Array(list.prefix(30)), forKey: key)
    }
    static func clear() { UserLibrary.defaults.removeObject(forKey: key) }
}

/// A separately stored Psalm heading and its opening body are one reader verse.
/// Keep each raw record separate while painting matches, so Strong's offsets stay valid.
private struct SearchResultVerse: View {
    private struct Request: Hashable {
        let bibleIdentity: ObjectIdentifier
        let hit: ScriptureHit
    }

    private struct Preview {
        let request: Request
        let segments: [ScriptureSearchOpening.Segment]?
    }

    @Environment(AppModel.self) private var app
    let hit: ScriptureHit
    let fullVerse: Bool
    let cache: ScriptureSearchChapterCache
    let highlighted: (ScriptureHit) -> AttributedString
    @State private var preview: Preview?

    var body: some View {
        let bible = app.bible
        let request = Request(bibleIdentity: ObjectIdentifier(bible), hit: hit)
        let segments = preview?.request == request ? preview?.segments : nil
        if ScriptureSearchOpening.requiresChapter(for: hit) {
            Group {
                if let segments {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(segments) { segment in
                            if segment.isTitle {
                                Text(highlighted(segment.hit))
                                    .font(.footnote).italic().foregroundStyle(.secondary)
                                    // A late match in a long heading must remain visible.
                                    .lineLimit(fullVerse || segment.id == hit.verseNum ? nil : 2)
                            } else {
                                verseText(segment.hit)
                            }
                        }
                    }
                } else {
                    verseText(hit)
                }
            }
            .task(id: request) {
                guard !Task.isCancelled else { return }
                preview = nil
                let chapter = await cache.rows(in: bible, textId: hit.textId, bookId: hit.bookId, chapter: hit.chapter)
                guard !Task.isCancelled, app.bible === bible else { return }
                // These are raw segments. The current closure paints query/settings/theme
                // changes live; it never reuses a preformatted string from this task.
                preview = Preview(request: request, segments: ScriptureSearchOpening.segments(in: chapter, around: hit))
            }
        } else {
            verseText(hit)
        }
    }

    private func verseText(_ segment: ScriptureHit) -> some View {
        Text(highlighted(segment)).font(.body).foregroundStyle(.primary)
            .lineSpacing(2)
            .lineLimit(fullVerse ? nil : 4)
    }
}

/// Neighbouring verses shown dimmed around a search result.
private struct SearchResultContext: View {
    private struct Request: Hashable {
        let bibleIdentity: ObjectIdentifier
        let hit: ScriptureHit
        let span: Int
        let edge: ScriptureSearchContext.Edge
        let replacerEnabled: Bool
        let rules: [WordReplacerRule]
    }

    private struct Preview {
        let request: Request
        let lines: [ScriptureSearchContext.Line]
    }

    @Environment(AppModel.self) private var app
    let hit: ScriptureHit
    let span: Int
    let edge: ScriptureSearchContext.Edge
    let cache: ScriptureSearchChapterCache
    @State private var preview: Preview?

    var body: some View {
        let bible = app.bible
        let request = Request(bibleIdentity: ObjectIdentifier(bible), hit: hit, span: span, edge: edge,
                              replacerEnabled: app.wordReplacerEnabled, rules: app.wordReplacerRules)
        let lines = preview?.request == request ? preview?.lines ?? [] : []
        VStack(alignment: .leading, spacing: 2) {
            ForEach(lines) { line in
                let prefix = Text(line.label).font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
                Text("\(prefix) \(line.text)")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .task(id: request) {
            guard !Task.isCancelled else { return }
            preview = Preview(request: request, lines: [])
            let hit = request.hit
            let chapter = await cache.rows(in: bible, textId: hit.textId, bookId: hit.bookId, chapter: hit.chapter)
            guard !Task.isCancelled, preview?.request == request,
                  app.bible === bible,
                  app.wordReplacerEnabled == request.replacerEnabled,
                  app.wordReplacerRules == request.rules else { return }
            let lines = ScriptureSearchContext.lines(in: chapter, around: hit, span: request.span, edge: request.edge,
                                                     replacerEnabled: request.replacerEnabled, rules: request.rules)
            guard !Task.isCancelled else { return }
            preview = Preview(request: request, lines: lines)
        }
    }
}

/// Menus keep the full choice labels available in the iPhone sheet at large text sizes.
private struct SearchOptionsPickerStyle: ViewModifier {
    let title: String

    func body(content: Content) -> some View {
        #if os(iOS)
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            content.pickerStyle(.menu)
                .labelsHidden()
                .frame(minHeight: 44, alignment: .leading)
        }
        #else
        HStack(spacing: 8) {
            Text(title)
                .frame(width: 80, alignment: .trailing)
                .accessibilityHidden(true)
            content.pickerStyle(.menu)
                .labelsHidden()
                .accessibilityLabel(title)
                .clickableCursor()
                .optionHover()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        #endif
    }
}

extension EnvironmentValues {
    /// In a Mac split the inactive document is still being read. Preserve
    /// reading contrast without enabling its links, editor or commands.
    @Entry var isSecondaryStudyPane = false
}

struct SearchResultButtonStyle: ButtonStyle {
    @Environment(\.isSecondaryStudyPane) private var readingPane
    @Environment(\.isEnabled) private var enabled
    #if os(macOS)
    @State private var hovered = false
    #endif

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7)
        configuration.label
            .opacity(enabled || readingPane ? 1 : 0.45)
            .background(Color.primary.opacity(backgroundOpacity(pressed: configuration.isPressed)), in: shape)
            .contentShape(.interaction, .rect)
            #if os(macOS)
            .onHover { hovered = $0 }
            #else
            .contentShape(.hoverEffect, shape)
            .hoverEffect(.highlight, isEnabled: enabled)
            #endif
    }

    private func backgroundOpacity(pressed: Bool) -> Double {
        guard enabled else { return 0 }
        if pressed { return 0.15 }
        #if os(macOS)
        if hovered { return 0.09 }
        #endif
        return 0
    }
}

struct OptionButtonStyle: ButtonStyle {
    var active = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            #if os(iOS)
            .frame(minHeight: 44)
            #endif
            .opacity(enabled ? (configuration.isPressed ? 0.65 : 1) : 0.45)
            .optionHover(active: active)
            #if os(macOS)
            .clickableCursor()
            #endif
    }
}

/// Visible pointer feedback for otherwise plain option controls.
private struct OptionHover: ViewModifier {
    let active: Bool
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false

    func body(content: Content) -> some View {
        content
            .background(Color.primary.opacity((active ? 0.10 : 0) + (enabled && hovered ? 0.14 : 0)),
                        in: .rect(cornerRadius: 7))
            .contentShape(.rect)
            #if os(macOS)
            .onHover { hovered = $0 }
            #else
            .hoverEffect(.highlight, isEnabled: enabled)
            #endif
    }
}

extension View {
    func optionHover(active: Bool = false) -> some View {
        modifier(OptionHover(active: active))
    }
}

/// One place to choose the search's extent. Browsing a chapter is a draft until
/// a chapter is clicked; it must not silently change a multi-text search.
private struct ScriptureSearchScopePicker: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    private var bookLayout = BookPickerColumns()
    let texts: [String]
    let books: [String]
    let testament: String
    let chapter: ScriptureChapterScope?
    let chapterTitle: String?
    let focusedText: String?
    let resultSummary: String?
    let onTexts: ([String]) -> Void
    let onBooks: ([String]) -> Void
    let onBookChoice: (String) -> Void
    let onBookGroup: (String?) -> Void
    let onRemoveBookGroup: () -> Void
    let onClearFocus: () -> Void
    let onChapter: (ScriptureChapterScope?) -> Void
    let onReset: () -> Void

    private enum Page: String, CaseIterable { case texts = "Texts", books = "Books", chapter = "Chapter" }
    @State private var page: Page
    @State private var find = ""
    @State private var draftText: String
    @State private var draftBook: String
    @State private var chapters: [Int] = []
    @State private var loadedChapterKey: String?
    @State private var showingSelectedBooks = false
    @FocusState private var finding: Bool
    @ScaledMetric(relativeTo: .caption) private var selectionStripHeight: CGFloat = 36
    @ScaledMetric(relativeTo: .subheadline) private var bookGroupMinimumWidth: CGFloat = 92
    #if os(iOS)
    @ScaledMetric(relativeTo: .body) private var scopeFindTextHeight: CGFloat = 24
    private let scopeFindBottomGap: CGFloat = 8
    #endif

    init(texts: [String], books: [String], testament: String, chapter: ScriptureChapterScope?, chapterTitle: String?, focusedText: String?, resultSummary: String?,
         onTexts: @escaping ([String]) -> Void, onBooks: @escaping ([String]) -> Void,
         onBookChoice: @escaping (String) -> Void, onBookGroup: @escaping (String?) -> Void,
         onRemoveBookGroup: @escaping () -> Void, onClearFocus: @escaping () -> Void,
         onChapter: @escaping (ScriptureChapterScope?) -> Void,
         onReset: @escaping () -> Void) {
        self.texts = texts
        self.books = books
        self.testament = testament
        self.chapter = chapter
        self.chapterTitle = chapterTitle
        self.focusedText = focusedText
        self.resultSummary = resultSummary
        self.onTexts = onTexts
        self.onBooks = onBooks
        self.onBookChoice = onBookChoice
        self.onBookGroup = onBookGroup
        self.onRemoveBookGroup = onRemoveBookGroup
        self.onClearFocus = onClearFocus
        self.onChapter = onChapter
        self.onReset = onReset
        _page = State(initialValue: chapter != nil ? .chapter : (!books.isEmpty || testament != "all" ? .books : .texts))
        _draftText = State(initialValue: chapter?.textId ?? texts.first ?? availableTexts.first?.id ?? "")
        _draftBook = State(initialValue: chapter?.bookId ?? (books.count == 1 ? books[0] : ""))
    }

    private var filters: ScriptureChapterScope.Filters {
        .init(texts: texts, books: books, testament: testament, focus: focusedText)
    }
    private var availableBooks: [CatalogBook] { app.searchBookCatalog(for: texts) }
    private var catalog: [CatalogBook] {
        let selected = Set(texts)
        return availableBooks.filter { selected.contains($0.textId) }
    }
    private var query: String { find.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var chapterBooks: [CatalogBook] { availableBooks.filter { $0.textId == draftText } }
    private var chapterBook: CatalogBook? {
        if chapterBooks.count == 1 { return chapterBooks.first }
        return chapterBooks.first { $0.book.id == draftBook }
    }
    private var chapterKey: String { draftText + "|" + (chapterBook?.book.id ?? "") }
    private var showsFind: Bool { page != .chapter || chapterBook == nil }

    private var pageInstruction: String {
        switch page {
        case .texts:
            if chapter != nil || !books.isEmpty { return "Choosing a group replaces your book or chapter filter." }
            if isAllTexts { return "Choose a text or book group to narrow the results." }
            if texts.count == 1 { return "Choose more texts or clear the selected text to include all." }
            return "Select texts to add or remove them."
        case .books:
            return showingSelectedBooks ? "Select a book to remove it." : "Choose a group or individual books. Each replaces the other."
        case .chapter:
            guard let book = chapterBook else { return "Choose a book, then a chapter." }
            if chapter?.textId == book.textId && chapter?.bookId == book.book.id {
                return "Select the chapter again to search the whole book."
            }
            return "Choose a chapter to search in \(textInfo(book.textId).short)."
        }
    }
    private var rowHeight: CGFloat {
        #if os(iOS)
        44
        #else
        32
        #endif
    }
    private func uniqueBooks(_ entries: [CatalogBook]) -> [CatalogBook] {
        var seen = Set<String>()
        return entries.filter { seen.insert($0.book.id).inserted }
    }
    private var exactBookAlias: String? {
        let text = query
        return Reference.isExactBookToken(text) ? Reference.resolveBookToken(text) : nil
    }

    private func matches(_ entry: CatalogBook, query: String, alias: String?) -> Bool {
        query.isEmpty || entry.book.name.localizedStandardContains(query)
            || entry.book.shortName.localizedStandardContains(query)
            || entry.book.id.localizedStandardContains(query)
            || entry.book.id == alias
            || PassagePicker.pickerBookName(entry.book, in: entry.textId).localizedStandardContains(query)
    }
    private func title(_ code: String) -> String {
        switch code.uppercased() {
        case "OT": "Old Testament"
        case "NT": "New Testament"
        case "APOCRYPHA": "Apocrypha"
        case "PSEUDEPIGRAPHA": "Other writings"
        default: code
        }
    }

    private var scopeListIdentity: String {
        let filter = query.isEmpty ? "browse" : "find|\(query)"
        guard page == .books else { return page.rawValue + "|" + filter }
        return showingSelectedBooks ? "selected-books|" + filter : "books|" + testament + "|" + filter
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Search in").font(.headline).accessibilityAddTraits(.isHeader)
                    if let resultSummary {
                        Text(resultSummary).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Reset", action: resetScope)
                    .buttonStyle(OptionButtonStyle())
                    .disabled(!hasAppliedScope)
                    .accessibilityLabel("Reset search scope to all texts and books")
                #if os(iOS)
                Button("Done") { dismiss() }
                    .fontWeight(.semibold)
                    .buttonStyle(OptionButtonStyle())
                #endif
            }
            Picker("Choose scope", selection: $page) {
                ForEach(Page.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            selectedScope
            scopeGuidance
            #if os(macOS)
            if showsFind { desktopScopeFind }
            #endif
            GeometryReader { geometry in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        switch page {
                        case .texts: textChoices(width: geometry.size.width)
                        case .books: bookChoices(columns: bookLayout.items(for: geometry.size.width), width: geometry.size.width)
                        case .chapter: chapterChoices(bookColumns: bookLayout.items(for: geometry.size.width))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                #if os(iOS)
                .contentMargins(.bottom, showsFind ? scopeFindDockHeight + scopeFindBottomGap + 12 : 0, for: .scrollContent)
                #endif
                .scrollDismissesKeyboard(.interactively)
                .id(scopeListIdentity)
            }
            #if os(iOS)
            .overlay(alignment: .bottom) { if showsFind { floatingScopeFind } }
            #endif
            #if os(macOS)
            Divider()
            scopeSummary
            #endif
        }
        #if os(iOS)
        // Keep the list viewport at the sheet's bottom, like PassagePicker.
        // Only its scroll content needs clearance for the floating Find field.
        .padding(.horizontal, 16)
        .padding(.top, 16)
        #else
        .padding(16)
        .frame(width: 620, height: desktopHeight)
        #endif
        .onChange(of: page) { _, _ in find = ""; finding = false }
        .onChange(of: books.isEmpty) { _, isEmpty in
            guard isEmpty, showingSelectedBooks else { return }
            showingSelectedBooks = false
            find = ""
            finding = false
        }
        .onChange(of: filters, initial: true) { _, _ in updateChapterStart() }
        .onChange(of: app.bookCatalog.isEmpty) { _, empty in
            if !empty { updateChapterStart() }
        }
        .onChange(of: showsFind) { _, visible in
            if !visible { find = ""; finding = false }
        }
        .task(id: chapterKey) {
            guard let book = chapterBook?.book.id else { return }
            let key = chapterKey, text = draftText
            let found = await app.bible.chapterNumbers(book, textId: text)
            guard !Task.isCancelled, key == chapterKey else { return }
            chapters = found
            loadedChapterKey = key
        }
    }

    #if os(macOS)
    /// Nine columns fit across the 588 pt content area. Keep the header
    /// steady while the asynchronous chapter list replaces the book count.
    private var desktopHeight: CGFloat {
        guard page == .chapter, let book = chapterBook else { return 660 }
        let count = loadedChapterKey == chapterKey ? chapters.count : book.book.chaptersCount
        let rows = CGFloat((max(1, count) + 8) / 9)
        return min(660, max(338, 252 + 44 * rows))
    }
    #endif

    @ViewBuilder private var scopeGuidance: some View {
        if page != .chapter, let issue = filters.conflict(in: availableBooks) {
            let group = title(testament)
            HStack(spacing: 8) {
                Image(systemName: "line.3.horizontal.decrease.circle").foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                switch issue {
                case .edition:
                    Text("The results filter excludes these books.")
                    Spacer(minLength: 0)
                    Button("All Editions", action: onClearFocus)
                case .group:
                    Text("No \(group) books in the selected texts.")
                    Spacer(minLength: 0)
                    Button("Remove Filter", action: onRemoveBookGroup)
                        .accessibilityLabel("Remove \(group) filter")
                case .books:
                    Text("The selected books are outside these texts or this book group.")
                    Spacer(minLength: 0)
                    Button("Clear Books") { onBooks([]) }
                }
            }
            .font(.callout)
            .buttonStyle(OptionButtonStyle())
            .padding(.horizontal, 8)
            .background(.quaternary, in: .rect(cornerRadius: 10))
        } else {
            Text(pageInstruction)
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func updateChapterStart() {
        let start = filters.chapterStart(in: availableBooks, preferring: draftText, chapter: chapter)
        if start.text != draftText || start.book != draftBook {
            draftText = start.text
            draftBook = start.book
            if page == .chapter { find = ""; finding = false }
        }
    }

    private var scopeFindPrompt: String {
        if page == .texts { return "Find a text" }
        if page == .books && showingSelectedBooks { return "Find a selected book" }
        return "Find a book"
    }

    private var scopeFindField: some View {
        TextField(scopeFindPrompt, text: $find)
            .textFieldStyle(.plain)
            .focused($finding)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            .submitLabel(.done)
            .onSubmit { finding = false }
            #endif
    }

    #if os(iOS)
    private var scopeFindDockHeight: CGFloat { max(48, scopeFindTextHeight + 12) }

    private var floatingScopeFind: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                scopeFindField
                if !find.isEmpty {
                    Button { find = "" } label: {
                        Label("Clear scope search", systemImage: "xmark.circle.fill")
                            .labelStyle(.iconOnly)
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.interactivePlain)
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, find.isEmpty ? 14 : 4)
            .frame(minHeight: scopeFindDockHeight)
            .glassEffectCompat(interactive: true)

            if finding {
                Button { finding = false } label: {
                    Label("Dismiss keyboard", systemImage: "keyboard.chevron.compact.down")
                        .labelStyle(.iconOnly)
                        .frame(width: 44, height: 44)
                        .contentShape(.circle)
                }
                .buttonStyle(.interactivePlain)
                .glassEffectCompat(interactive: true)
            }
        }
        .padding(.bottom, scopeFindBottomGap)
    }
    #else
    private var desktopScopeFind: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            scopeFindField
            if !find.isEmpty {
                Button { find = "" } label: {
                    Label("Clear scope search", systemImage: "xmark.circle.fill")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.interactivePlain)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(Color.secondary.opacity(0.08), in: .capsule)
    }
    #endif

    private func resetScope() {
        find = ""
        finding = false
        showingSelectedBooks = false
        page = .texts
        draftText = availableTexts.first?.id ?? ""
        draftBook = ""
        onReset()
    }

    private func choice(_ label: String, selected: Bool, detail: String? = nil, action: @escaping () -> Void) -> some View {
        Button {
            finding = false
            action()
        } label: {
            HStack(spacing: 8) {
                Text(label).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
                Image(systemName: "checkmark").font(.caption.weight(.semibold))
                    .opacity(selected ? 1 : 0).accessibilityHidden(true)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(minHeight: rowHeight)
            .background(selected ? Color.accentColor.opacity(0.06) : Color.secondary.opacity(0.04),
                        in: .rect(cornerRadius: 7))
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(selected ? Color.accentColor.opacity(0.3) : Color.secondary.opacity(0.12)) }
            .contentShape(.rect(cornerRadius: 7))
        }
        .buttonStyle(SearchResultButtonStyle())
        .clickableCursor()
        .accessibilityValue(selected ? "Selected" : "Not selected")
    }

    private func bookChoice(_ entry: CatalogBook, selected: Bool, action: @escaping () -> Void) -> some View {
        #if os(iOS)
        PassagePicker.bookTile(entry.book, in: entry.textId, selected: selected) {
            finding = false
            action()
        }
        .accessibilityValue(selected ? "Selected" : "Not selected")
        #else
        choice(PassagePicker.pickerBookName(entry.book, in: entry.textId), selected: selected, action: action)
            .accessibilityLabel(entry.book.name)
        #endif
    }

    private var isAllTexts: Bool { Set(texts) == Set(availableTexts.map(\.id)) }
    private var hasAppliedScope: Bool {
        !isAllTexts || !books.isEmpty || testament != "all" || chapter != nil || focusedText != nil
    }

    private var booksSummary: String {
        let count = uniqueIDs(books).count
        if count == 0 { return testament == "all" ? "All books" : title(testament) }
        let summary = "\(count) selected book\(count == 1 ? "" : "s")"
        return testament == "all" ? summary : "\(summary) · \(title(testament)) limit"
    }

    private func uniqueIDs(_ ids: [String]) -> [String] {
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }
    }

    private func selectedBookName(_ id: String) -> String {
        let entry = catalog.first { $0.book.id == id } ?? availableBooks.first { $0.book.id == id }
        return entry.map { PassagePicker.pickerBookName($0.book, in: $0.textId) } ?? Reference.bookName(id)
    }

    @ViewBuilder private var selectedScope: some View {
        if hasAppliedScope {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    #if os(iOS)
                    if let chapterTitle {
                        removalChip(chapterTitle, label: "Remove chapter filter, \(chapterTitle)") { onChapter(nil) }
                    }
                    #endif
                    if let focusedText {
                        let info = textInfo(focusedText)
                        removalChip("Results: \(info.short)", label: "Remove \(info.name) results filter", action: onClearFocus)
                    }
                    if page != .books { selectedTextChips }
                    selectedBookChips
                    if page == .books { selectedTextChips }
                }
            }
            .id(page)
            .scrollIndicators(.hidden)
            .frame(height: max(rowHeight, selectionStripHeight))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Selected search scope")
        }
    }

    @ViewBuilder private var selectedTextChips: some View {
        if !isAllTexts {
            ForEach(uniqueIDs(texts), id: \.self) { id in
                let info = textInfo(id)
                removalChip(info.short, label: "Remove text \(info.name)") { removeText(id) }
            }
        }
    }

    @ViewBuilder private var selectedBookChips: some View {
        if testament != "all" {
            removalChip(title(testament), label: "Remove \(title(testament)) limit", action: onRemoveBookGroup)
        }
        ForEach(uniqueIDs(books), id: \.self) { id in
            let name = selectedBookName(id)
            removalChip(name, label: "Remove book \(name)") { onBooks(books.filter { $0 != id }) }
        }
    }

    private func removalChip(_ title: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            finding = false
            action()
        } label: {
            HStack(spacing: 6) {
                Text(title)
                Image(systemName: "xmark").imageScale(.small).accessibilityHidden(true)
            }
            .font(.caption.weight(.medium))
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(.quaternary, in: .capsule)
            .frame(minHeight: max(rowHeight, selectionStripHeight))
            .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .optionHover()
        .accessibilityLabel(label)
        .help(label)
    }

    private var scopeSummary: some View {
        HStack(alignment: .firstTextBaseline) {
            if let chapter, let chapterTitle {
                Text("\(textInfo(chapter.textId).short) · \(chapterTitle)")
                Spacer(minLength: 8)
                Button { finding = false; onChapter(nil) } label: {
                    Text("Any chapter").frame(minHeight: rowHeight)
                }
                .buttonStyle(OptionButtonStyle())
            } else {
                Text("\(isAllTexts ? "All texts" : "\(texts.count) text\(texts.count == 1 ? "" : "s")") · \(booksSummary)")
                Spacer(minLength: 0)
            }
        }
        .font(.caption).foregroundStyle(.secondary)
    }

    private func removeText(_ id: String) {
        let remaining = texts.filter { $0 != id }
        onTexts(remaining.isEmpty ? availableTexts.map(\.id) : remaining)
    }

    private func toggleText(_ id: String) {
        if isAllTexts {
            onTexts([id])
        } else if texts.contains(id) {
            removeText(id)
        } else {
            let listed = availableTexts.map(\.id)
            onTexts(listed.filter { $0 == id || texts.contains($0) } + texts.filter { !listed.contains($0) })
        }
    }

    private func preset(_ title: String, ids: [String], all: Bool = false) -> some View {
        let selected = all ? isAllTexts : Set(texts) == Set(ids)
        return Button {
            finding = false
            onTexts(ids)
        } label: {
            Text(title).font(.subheadline.weight(selected ? .semibold : .regular))
                .lineLimit(2).frame(maxWidth: .infinity, minHeight: rowHeight - 8)
        }
        .buttonStyle(OptionButtonStyle(active: selected))
        .accessibilityLabel("Select \(title)")
        .accessibilityValue(selected ? "Selected" : "Not selected")
    }

    private func textChoices(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if query.isEmpty {
                LazyVGrid(columns: groupColumns(width: width, count: 3), spacing: 6) {
                    preset("All Texts", ids: availableTexts.map(\.id), all: true)
                    preset("Bible Texts", ids: availableTexts.filter { $0.section == "Bible" }.map(\.id))
                    preset("Other Writings", ids: availableTexts.filter { $0.section != "Bible" }.map(\.id))
                }
                // Reach the three common sections without discovering a second
                // picker first. Keep the user's edition selection, like Books.
                let available = Set(catalog.map(\.book.testament))
                let groups = Self.standardBookGroups.filter(available.contains)
                if !groups.isEmpty {
                    LazyVGrid(columns: groupColumns(width: width, count: groups.count), spacing: 6) {
                        ForEach(groups, id: \.self) { group in
                            bookGroupButton(title(group), group: group)
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Book groups in selected texts")
                }
            }
            let matching = filters.textChoices.filter {
                query.isEmpty || $0.name.localizedStandardContains(query) || $0.short.localizedStandardContains(query)
                    || $0.id.localizedStandardContains(query)
            }
            if matching.isEmpty { Text("No matching texts").foregroundStyle(.secondary) }
            ForEach(["Bible", "Other writings"], id: \.self) { section in
                let entries = matching.filter { section == "Bible" ? $0.section == "Bible" : $0.section != "Bible" }
                if !entries.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(section).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                            .padding(.horizontal, 4).accessibilityAddTraits(.isHeader)
                        LazyVGrid(columns: textColumns(width: width), spacing: 8) {
                            ForEach(entries) { text in
                                choice(text.name, selected: !isAllTexts && texts.contains(text.id)) {
                                    toggleText(text.id)
                                }
                                .accessibilityValue(isAllTexts ? "Included in all texts" : texts.contains(text.id) ? "Selected" : "Not selected")
                            }
                        }
                    }
                }
            }
        }
    }

    private func textColumns(width: CGFloat) -> [GridItem] {
        #if os(macOS)
        Array(repeating: GridItem(.flexible(), spacing: 8), count: width >= 420 ? 2 : 1)
        #else
        [GridItem(.flexible())]
        #endif
    }

    private static let standardBookGroups = ["OT", "Apocrypha", "NT"]

    private func orderedBookGroups(in entries: [CatalogBook]) -> [String] {
        let present = uniqueIDs(entries.map(\.book.testament))
        let order = Self.standardBookGroups.map { $0.uppercased() }
        return order.flatMap { code in present.filter { $0.uppercased() == code } }
            + present.filter { !order.contains($0.uppercased()) }
    }

    // Avoid a half-empty row on a wide Mac, and let larger type reduce
    // the column count instead of clipping long labels on a narrow phone.
    private func groupColumns(width: CGFloat, count: Int) -> [GridItem] {
        let fit = (width + 6) / (bookGroupMinimumWidth + 6)
        let number = fit.isFinite ? Int(min(CGFloat(count), max(1, fit))) : count
        return Array(repeating: GridItem(.flexible(minimum: 0), spacing: 6), count: number)
    }

    private func bookGroupControls(width: CGFloat) -> some View {
        let groups = orderedBookGroups(in: catalog)
        return LazyVGrid(columns: groupColumns(width: width, count: groups.count + 1), spacing: 6) {
            bookGroupButton("All Books", group: nil)
            ForEach(groups, id: \.self) { group in
                bookGroupButton(title(group), group: group)
            }
        }
    }

    private func bookGroupButton(_ label: String, group: String?) -> some View {
        let active = testament == (group ?? "all") && books.isEmpty && chapter == nil
        return bookControl(label, active: active) {
            showingSelectedBooks = false
            find = ""
            if active, group != nil { onRemoveBookGroup() }
            else if !active { onBookGroup(group) }
        }
        .accessibilityHint(active && group != nil ? "Remove this group limit" : "Replaces selected books and chapter, keeping the chosen texts")
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func bookControl(_ label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            finding = false
            action()
        } label: {
            Text(label)
                .font(.subheadline.weight(active ? .semibold : .regular))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: rowHeight - 8)
        }
        .buttonStyle(OptionButtonStyle(active: active))
        .background(active ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.06), in: .rect(cornerRadius: 7))
    }

    private func scopeAction(_ label: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            finding = false
            action()
        } label: {
            Text(label).frame(minHeight: rowHeight)
        }
        .buttonStyle(OptionButtonStyle(active: active))
    }

    private var unavailableBookIDs: Set<String> {
        guard !app.bookCatalog.isEmpty else { return [] }
        let usable = Set(catalog.filter { testament == "all" || $0.book.testament == testament }.map(\.book.id))
        return Set(books).subtracting(usable)
    }

    @ViewBuilder private var unavailableBooks: some View {
        let unavailable = unavailableBookIDs
        if !unavailable.isEmpty, filters.conflict(in: availableBooks) == nil {
            VStack(alignment: .leading, spacing: 4) {
                Text(testament == "all" ? "Some selected books are outside the selected texts."
                     : "Some selected books are outside the selected texts or book group.")
                    .font(.caption).foregroundStyle(.secondary)
                scopeAction("Remove Unavailable Books") { onBooks(books.filter { !unavailable.contains($0) }) }
            }
        }
    }

    private func selectedBookChoices(columns: [GridItem]) -> some View {
        let selected = uniqueIDs(books)
        let unavailable = unavailableBookIDs
        let text = query, alias = exactBookAlias
        let filtered = selected.filter { id in
            text.isEmpty || id == alias || id.localizedStandardContains(text) || selectedBookName(id).localizedStandardContains(text)
                || availableBooks.contains { $0.book.id == id && matches($0, query: text, alias: alias) }
        }
        return VStack(alignment: .leading, spacing: 8) {
            if selected.isEmpty { Text("No books selected").foregroundStyle(.secondary) }
            else if filtered.isEmpty { Text("No selected books match").foregroundStyle(.secondary) }
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(filtered, id: \.self) { id in
                    let name = selectedBookName(id)
                    choice(name, selected: true) { onBooks(books.filter { $0 != id }) }
                        .accessibilityLabel("Remove book \(name)")
                        .accessibilityValue(unavailable.contains(id) ? "Outside current scope" : "Selected")
                }
            }
        }
    }

    private func bookChoices(columns: [GridItem], width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            let count = uniqueIDs(books).count
            if count > 0 {
                scopeAction(showingSelectedBooks ? "Browse Books" : "Review Selected Books (\(count))") {
                    showingSelectedBooks.toggle()
                    find = ""
                }
            }
            unavailableBooks
            if showingSelectedBooks {
                selectedBookChoices(columns: columns)
            } else {
                bookGroupControls(width: width)
                let text = query, alias = exactBookAlias
                let group = text.isEmpty && testament != "all" ? testament : nil
                let entries = uniqueBooks(catalog.filter {
                    (group == nil || $0.book.testament == group) && matches($0, query: text, alias: alias)
                })
                if entries.isEmpty {
                    Text(group == nil ? "No matching books in these texts" : "No books in this group for the selected texts")
                        .foregroundStyle(.secondary)
                }
                groupedBookChoices(entries, columns: columns, selected: Set(books)) { onBookChoice($0.book.id) }
            }
        }
    }

    private func groupedBookChoices(_ entries: [CatalogBook], columns: [GridItem], selected: Set<String> = [],
                                    onSelect: @escaping (CatalogBook) -> Void) -> some View {
        let groups = orderedBookGroups(in: entries)
        return ForEach(groups, id: \.self) { group in
            if groups.count > 1 {
                Text(title(group)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
            }
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(entries.filter { $0.book.testament == group }) { entry in
                    bookChoice(entry, selected: selected.contains(entry.book.id)) { onSelect(entry) }
                }
            }
        }
    }

    private var chapterEdition: some View {
        Picker("Chapter edition", selection: Binding(get: { draftText }, set: { text in
            guard draftText != text else { return }
            draftText = text
            if !chapterBooks.contains(where: { $0.book.id == draftBook }) { draftBook = "" }
            find = ""
            finding = false
        })) {
            ForEach(filters.textChoices) { Text($0.name).tag($0.id) }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .accessibilityValue(filters.textChoices.first(where: { $0.id == draftText })?.name ?? draftText)
        .optionHover()
    }

    @ViewBuilder private func chapterBookLabel(_ entry: CatalogBook) -> some View {
        let name = PassagePicker.pickerBookName(entry.book, in: entry.textId)
        if chapterBooks.count > 1 {
            Button {
                draftBook = ""
                find = ""
                finding = false
            } label: {
                Label(name, systemImage: "chevron.backward")
                    .font(.headline).lineLimit(2)
            }
            .buttonStyle(OptionButtonStyle())
            .background(.quaternary, in: .rect(cornerRadius: 8))
            .accessibilityLabel("Change book, \(name)")
            .help("Choose a different book")
        } else {
            Text(name).font(.headline)
        }
    }

    private func chapterChoices(bookColumns: [GridItem]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let book = chapterBook {
                let bookID = book.book.id
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        chapterBookLabel(book).fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 0)
                        chapterEdition.fixedSize(horizontal: true, vertical: false)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        chapterBookLabel(book)
                        chapterEdition
                    }
                }
                if loadedChapterKey != chapterKey {
                    ProgressView().frame(maxWidth: .infinity)
                } else if chapters.isEmpty {
                    Text("No chapters available.").foregroundStyle(.secondary)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 6)], spacing: 6) {
                        ForEach(chapters, id: \.self) { number in
                            let label = number == 0 ? "Prologue" : Reference.displayChapterString(bookID, number)
                            let selected = chapter?.contains(textId: book.textId, bookId: bookID, chapter: number) == true
                            Button {
                                finding = false
                                onChapter(selected ? nil : ScriptureChapterScope(textId: book.textId, bookId: bookID, chapter: number))
                            } label: {
                                Text(label)
                                    .font(.body.weight(selected ? .semibold : .regular).monospacedDigit())
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, minHeight: rowHeight - 4)
                            }
                            .buttonStyle(OptionButtonStyle())
                            .background(selected ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.07),
                                        in: .rect(cornerRadius: 8))
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            .accessibilityLabel(number == 0 ? "Prologue" : "Chapter \(label)")
                            .accessibilityValue(selected ? "Selected" : "Not selected")
                        }
                    }
                }
            } else {
                chapterEdition
                let text = query, alias = exactBookAlias
                let filtered = chapterBooks.filter { matches($0, query: text, alias: alias) }
                if filtered.isEmpty { Text("No matching books").foregroundStyle(.secondary) }
                groupedBookChoices(filtered, columns: bookColumns) { draftBook = $0.book.id; find = "" }
            }
        }
    }
}

import SwiftUI
import BereanBible
import BereanText
import BereanWorkspace
import BereanCore

struct LexiconSearchCacheKey: Hashable {
    let query: String
    let lang: String

    init(query: String, lang: String) {
        self.query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        self.lang = lang
    }
}

/// Lexicon search / browse — port of the SearchView in src/components/lexicon/LexiconPanel.tsx. Matches Strong's
/// number, lemma, transliteration and definitions (`LexiconService.search`), filtered to Hebrew, Greek or both.
/// Shown in a Lexicon tab that has no entry yet. The live query is cached per tab;
/// settled edits use the original searchQuery/searchLang state fields for reopening.
struct LexiconSearchView: View {
    @Environment(AppModel.self) private var app
    #if os(iOS)
    @Environment(\.iosBrowserSearchDock) private var browserSearchDock
    private var dockMetrics = IOSBrowserSearchDockMetrics()
    #endif
    let tabId: String
    @State private var query: String
    @State private var lang: String
    typealias ScrollContext = LexiconSearchCacheKey
    private struct Response {
        let context: ScrollContext
        let entries: [LexiconEntry]
        let generation = UUID()
    }
    @State private var response: Response?
    @State private var searchTask: Task<Void, Never>?
    @State private var handledSearchRequest: UUID?
    @State private var scrollPosition = ScrollPosition(idType: String.self)
    @State private var scrollOffset: CGFloat = 0
    @State private var restoredScrollContext: ScrollContext?
    @State private var restoredResponseID: UUID?
    @State private var restorationCancelled = false
    @FocusState private var focused: Bool

    @MainActor init(tab: BereanWorkspace.Tab, model: AppModel) {
        tabId = tab.id
        let initial = model.lexiconSearches[tab.id]
        let initialQuery = initial?.query ?? tab.state["searchQuery"]?.stringValue?.string ?? ""
        let initialLanguage = initial?.lang ?? tab.state["searchLang"]?.stringValue?.string ?? "all"
        _query = State(initialValue: initialQuery)
        _lang = State(initialValue: initialLanguage)
        _handledSearchRequest = State(initialValue: model.lexiconSearchRequest.flatMap {
            $0.tabID == tab.id ? $0.nonce : nil
        })

        let context = ScrollContext(query: initialQuery, lang: initialLanguage)
        if !context.query.isEmpty, let entries = model.lexiconSearchEntries[context] {
            _response = State(initialValue: Response(context: context, entries: entries))
            var position = ScrollPosition(idType: String.self)
            position.scrollTo(y: Self.savedOffset(for: context, in: tab, model: model))
            _scrollPosition = State(initialValue: position)
        }
    }

    private var trimmed: String { context.query }
    private var context: ScrollContext { ScrollContext(query: query, lang: lang) }
    private var results: [LexiconEntry] { response?.context == context ? response?.entries ?? [] : [] }

    #if os(iOS)
    private var floatingSearchDock: IOSBrowserSearchDockContext? {
        guard let dock = browserSearchDock, dock.tabID == tabId, dock.destination == .lexicon,
              ownsSearch(context) else { return nil }
        return dock
    }
    #endif

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                #if os(iOS)
                if floatingSearchDock == nil { inlineField }
                #else
                queryField
                #endif
                Picker("Language", selection: $lang) {
                    Text("All").tag("all"); Text("Hebrew").tag("H"); Text("Greek").tag("G")
                }
                .pickerStyle(.segmented).labelsHidden().clickableCursor()
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            Divider()
            if trimmed.isEmpty {
                ContentUnavailableView("Search the Lexicon", systemImage: "character.book.closed",
                                       description: Text("Try H7225, G26, “agape”, “shalom” or “covenant”."))
                    .frame(maxHeight: .infinity)
            } else if response?.context == context, results.isEmpty {
                ContentUnavailableView.search(text: trimmed).frame(maxHeight: .infinity)
            } else if response?.context == context {
                resultList
            } else {
                ProgressView("Searching…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        #if os(iOS)
        .overlay(alignment: .bottom) {
            if let dock = floatingSearchDock {
                IOSBrowserSearchDock(context: dock, metrics: dockMetrics, focused: focused,
                                     onClear: query.isEmpty ? nil : { query = "" }, onDismissKeyboard: { focused = false }) {
                    queryField
                } trailing: {
                    EmptyView()
                }
            }
        }
        #endif
        .navigationTitle("Lexicon")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onChange(of: context) { _, requested in startSearch(requested) }
        .onAppear {
            #if os(macOS)
            if app.activeTab?.id == tabId { focused = true }
            #endif
            startSearch(context)
        }
        .onDisappear { searchTask?.cancel(); searchTask = nil }
        .onChange(of: app.lexiconSearchRequest) { _, request in
            guard let request, request.tabID == tabId, request == app.lexiconSearchRequest else { return }
            handledSearchRequest = request.nonce
            let requested = ScrollContext(query: request.query, lang: request.lang)
            query = request.query
            lang = request.lang
            if let response, response.context == requested {
                // A same-query request may restore history or explicitly restart at the top.
                self.response = Response(context: requested, entries: response.entries)
            }
        }
    }

    private func startSearch(_ requested: ScrollContext) {
        if !ownsSearch(requested) {
            // A passive pane may have a cold cache. Hydrate only its local
            // response without mutating history, focus or the saved query.
            guard !requested.query.isEmpty, response?.context != requested,
                  isPassive(requested) else { return }
            searchTask?.cancel()
            searchTask = Task { @MainActor in
                let found = await app.lexicon.search(requested.query, lang: requested.lang)
                guard !Task.isCancelled, isPassive(requested) else { return }
                let seen = Set(found.map(\.strongsNum))
                let folded = await app.lexicon.searchFoldedTransliteration(requested.query, lang: requested.lang)
                guard !Task.isCancelled, isPassive(requested) else { return }
                response = Response(context: requested, entries: folded.filter { !seen.contains($0.strongsNum) } + found)
            }
            return
        }
        // An explicit navigation request owns the field before its onChange
        // hydration runs. A queued local edit must not replace that newer intent.
        if let pending = app.lexiconSearchRequest, pending.tabID == tabId,
           pending.nonce != handledSearchRequest { return }
        searchTask?.cancel()
        searchTask = nil
        app.lexiconSearches[tabId] = (requested.query, requested.lang)

        if !requested.query.isEmpty {
            if response?.context == requested {
                persistSearch(requested)
                return
            }
            if let entries = app.lexiconSearchEntries[requested] {
                persistSearch(requested)
                response = Response(context: requested, entries: entries)
                return
            }
        }

        searchTask = Task { @MainActor in
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            guard !Task.isCancelled, ownsLiveSearch(requested) else { return }
            persistSearch(requested)
            guard !requested.query.isEmpty else { response = nil; return }
            let found = await app.lexicon.search(requested.query, lang: requested.lang)
            guard !Task.isCancelled, ownsLiveSearch(requested) else { return }
            let seen = Set(found.map(\.strongsNum))
            let folded = await app.lexicon.searchFoldedTransliteration(requested.query, lang: requested.lang).filter { !seen.contains($0.strongsNum) }
            guard !Task.isCancelled, ownsLiveSearch(requested) else { return }
            let entries = folded + found
            if app.lexiconSearchEntries[requested] == nil, app.lexiconSearchEntries.count >= 32,
               let expired = app.lexiconSearchEntries.keys.first {
                app.lexiconSearchEntries.removeValue(forKey: expired)
            }
            app.lexiconSearchEntries[requested] = entries
            response = Response(context: requested, entries: entries)
        }
    }

    private func isPassive(_ requested: ScrollContext) -> Bool {
        guard context == requested, app.activeTab?.id != tabId, let tab = app.findTab(tabId),
              tab.tabType == .lexicon, tab.state["strongsNum"]?.stringValue?.string.isEmpty != false else { return false }
        if let live = app.lexiconSearches[tabId] {
            return ScrollContext(query: live.query, lang: live.lang) == requested
        }
        return Self.savedContext(tab) == requested
    }

    private func ownsSearch(_ requested: ScrollContext) -> Bool {
        guard context == requested, let tab = app.activeTab, tab.id == tabId, tab.tabType == .lexicon else { return false }
        return tab.state["strongsNum"]?.stringValue?.string.isEmpty != false
    }

    private func ownsLiveSearch(_ requested: ScrollContext) -> Bool {
        // History and explicit search update the model before the field observes them.
        guard ownsSearch(requested), let live = app.lexiconSearches[tabId] else { return false }
        return ScrollContext(query: live.query, lang: live.lang) == requested
    }

    private func persistSearch(_ requested: ScrollContext) {
        guard let tab = app.findTab(tabId),
              tab.state["searchQuery"]?.stringValue?.string != requested.query
                || tab.state["searchLang"]?.stringValue?.string != requested.lang else { return }
        app.update(tabId, recordHistory: false) {
            let previous = Self.savedContext($0)
            $0.state["searchQuery"] = .string(JSString(requested.query))
            $0.state["searchLang"] = .string(JSString(requested.lang))
            if previous != requested { $0.state["searchScrollTop"] = .number(0) }
        }
    }

    private var resultList: some View {
        let requested = context
        let generation = response?.generation
        return ScrollView {
            // Search is bounded (30 entries per language plus folded matches).
            // Measure these rows eagerly: lazy height estimates shifted restored
            // offsets when changing between language result sets.
            VStack(spacing: 0) {
                ForEach(results, id: \.strongsNum) { e in
                    Button { open(e.strongsNum, for: requested) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(e.strongsNum).font(.body.monospaced()).foregroundStyle(Color.accentColor).frame(minWidth: 64, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 8) {
                                    Text(e.lemma).font(.system(.title3, design: .serif))
                                    Text(e.transliteration).foregroundStyle(.secondary)
                                }
                                if !e.gloss.isEmpty { Text(e.gloss).font(.callout).foregroundStyle(.secondary).lineLimit(2) }
                            }
                            Spacer(minLength: 0)
                            if e.occurrences > 0 { Text("\(e.occurrences)×").font(.caption).foregroundStyle(.tertiary).monospacedDigit() }
                        }
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                    }
                    .buttonStyle(SearchResultButtonStyle())
                    .id(e.strongsNum)
                    .contextMenu {
                        Button("Open in New Tab", systemImage: "plus.square.on.square") {
                            open(e.strongsNum, for: requested, inNewTab: true)
                        }
                    }
                    Divider().padding(.leading, 84)
                }
            }
            .frame(maxWidth: 760)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .scrollTargetLayout()
        }
        #if os(iOS)
        .contentMargins(.bottom, floatingSearchDock == nil ? nil : dockMetrics.clearance, for: .scrollContent)
        .scrollDismissesKeyboard(floatingSearchDock == nil ? .automatic : .interactively)
        #endif
        .scrollPosition($scrollPosition)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, offset in
            guard context == requested, let tab = app.activeTab, tab.id == tabId, tab.tabType == .lexicon,
                  tab.state["strongsNum"]?.stringValue?.string.isEmpty != false else { return }
            scrollOffset = max(0, offset)
            if restoredScrollContext == requested, restoredResponseID == generation {
                app.lexiconSearchPositions[tabId, default: [:]][requested] = scrollOffset
            }
        }
        .onScrollPhaseChange { _, phase in
            if phase == .interacting || phase == .tracking {
                restorationCancelled = true
                restoredScrollContext = requested
                restoredResponseID = generation
            }
            if phase == .idle { savePosition(for: requested) }
        }
        .task(id: response?.generation) {
            restoredScrollContext = nil
            restoredResponseID = nil
            restorationCancelled = false
            guard let tab = app.findTab(tabId) else { return }
            let target = Self.savedOffset(for: requested, in: tab, model: app)
            await Task.yield()
            guard !Task.isCancelled, context == requested, !restorationCancelled else { return }
            scrollPosition.scrollTo(y: target)
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled, context == requested else { return }
            restoredScrollContext = requested
            restoredResponseID = generation
            savePosition(for: requested)
        }
        .onDisappear { savePosition(for: requested) }
    }

    private static func savedContext(_ tab: BereanWorkspace.Tab) -> ScrollContext {
        ScrollContext(query: tab.state["searchQuery"]?.stringValue?.string ?? "",
                      lang: tab.state["searchLang"]?.stringValue?.string ?? "all")
    }

    @MainActor private static func savedOffset(for context: ScrollContext, in tab: BereanWorkspace.Tab, model: AppModel) -> CGFloat {
        let fallback = Self.savedContext(tab) == context ? tab.state["searchScrollTop"]?.numberValue ?? 0 : 0
        return max(0, model.lexiconSearchPositions[tab.id]?[context] ?? CGFloat(fallback))
    }

    private func savePosition(for requested: ScrollContext) {
        // SwiftUI can deliver onDisappear after close or workspace removal.
        // A disappearing view must not recreate a deleted tab's history.
        guard restoredScrollContext == requested, restoredResponseID == response?.generation,
              let tab = app.findTab(tabId) else { return }
        app.lexiconSearchPositions[tabId, default: [:]][requested] = scrollOffset
        guard tab.tabType == .lexicon,
              tab.state["strongsNum"]?.stringValue?.string.isEmpty != false,
              Self.savedContext(tab) == requested else { return }
        if tab.state["searchScrollTop"]?.numberValue != Double(scrollOffset) {
            app.update(tabId, recordHistory: false) { $0.state["searchScrollTop"] = .number(Double(scrollOffset)) }
        }
    }

    private func open(_ id: String, for requested: ScrollContext, inNewTab: Bool = false) {
        guard ownsLiveSearch(requested), results.contains(where: { $0.strongsNum == id }) else { return }
        if inNewTab {
            app.openLexicon(id, intent: .newTab)
        } else {
            savePosition(for: requested)
            app.navigateLexicon(id, in: tabId)
        }
    }

    @ViewBuilder private var queryField: some View {
        #if os(iOS)
        TextField("Strong's number, word or meaning", text: $query)
            .textFieldStyle(.plain)
            .submitLabel(.search)
            .textInputAutocapitalization(.never)
            .focused($focused)
            .onSubmit(openFirstResult)
            .autocorrectionDisabled()
        #else
        TextField("Strong's number, Hebrew or Greek word, or English meaning", text: $query)
            .textFieldStyle(.roundedBorder)
            .focused($focused)
            .onSubmit(openFirstResult)
            .autocorrectionDisabled()
        #endif
    }

    private func openFirstResult() {
        if let first = results.first { open(first.strongsNum, for: context) }
    }

    #if os(iOS)
    private var inlineField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            queryField
            if !query.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { query = ""; focused = true }
                    .labelStyle(.iconOnly).foregroundStyle(.secondary)
                    .frame(minWidth: 44, minHeight: 44)
            }
        }
        .padding(.leading, 12).frame(minHeight: 44)
        .background(.fill.tertiary, in: .capsule)
    }
    #endif
}

/// A Lexicon tab: the search view until an entry is chosen, then the entry (its toolbar has ‹ › and Search).
struct LexiconTabHost: View {
    @Environment(AppModel.self) private var app
    let tab: BereanWorkspace.Tab

    var body: some View {
        let sid = tab.state["strongsNum"]?.stringValue?.string ?? ""
        if sid.isEmpty {
            LexiconSearchView(tab: tab, model: app).id(tab.id)
        } else {
            LexiconEntryView(strongsId: sid, tabId: tab.id, model: app).id(tab.id + "|entry|" + sid)
                .navigationTitle(tab.title)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
        }
    }
}

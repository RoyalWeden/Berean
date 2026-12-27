import SwiftUI
import BereanBible
import BereanReference
import BereanWorkspace
import BereanNotes

/// Display names, symbols and colours for Spaces and tab types (shared by the Mac and iPhone shells).
extension SpaceId {
    var title: String { ["scripture": "Scripture", "notes": "Notes", "lexicon": "Lexicon", "youtube": "YouTube", "search": "Search"][rawValue]! }
    var symbol: String { ["scripture": "book", "notes": "note.text", "lexicon": "character.book.closed", "youtube": "play.rectangle", "search": "magnifyingglass"][rawValue]! }
}

// A tab can change document type without moving out of its original Space.
// Keep the legacy container for persistence and Space filters, never as its type.
extension TabType {
    var navigationTitle: String {
        switch self {
        case .bible: "Scripture"
        case .note: "Notes"
        case .lexicon: "Lexicon"
        case .youtube: "YouTube"
        case .search: "Search"
        case .pdf: "PDF"
        case .tags: "Tags"
        case .history: "History"
        case .settings: "Settings"
        case .calendar: "Calendar"
        }
    }
}

extension BereanWorkspace.Tab {
    var documentKind: String { tabType?.navigationTitle ?? (type.isEmpty ? "Unknown" : type) }

    var symbol: String {
        switch tabType {
        case .bible: return "book"
        case .note: return "note.text"
        case .lexicon: return "character.book.closed"
        case .youtube: return "play.rectangle"
        case .search: return "magnifyingglass"
        case .pdf: return "doc.richtext"
        case .tags: return "tag"
        case .history: return "clock"
        case .settings: return "gearshape"
        case .calendar: return "calendar"
        case .none: return "questionmark.square"
        }
    }
}

extension BereanWorkspace.Tab {
    /// Type colours from the existing sidebar (Scripture blue, notes orange, lexicon green, YouTube red).
    var tint: Color {
        switch tabType {
        case .bible: return .blue
        case .note: return .orange
        case .lexicon: return .green
        case .youtube: return .red
        case .search: return .indigo
        default: return .secondary
        }
    }
}


extension BereanWorkspace.Tab {
    var navigationLabel: String {
        let label = navigationLabelSource
        return hasNoteDocumentTitle ? noteNavigationTitle(label) : label
    }

    private var navigationLabelSource: String {
        let fallback = title.isEmpty ? "Untitled" : title
        // Daily note tabs read as their long date; the stored tab title ("Daily — YYYY-MM-DD") is unchanged.
        if tabType == .note, title.hasPrefix("Daily — ") || title.hasPrefix("Journal — "),
           let key = NotesService.dailyDateKey(title), let long = NotesService.dailyDisplayTitle(key) {
            // Compact for tab rows: "Sabbath, Nov 14, 2026".
            let parts = long.split(separator: " ")   // ["Sabbath,", "November", "14,", "2026"]
            guard parts.count == 4 else { return long }
            return "\(parts[0]) \(parts[1].prefix(3)) \(parts[2]) \(parts[3])"
        }
        let generic = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if tabType == .search, let query = studyLocation,
           ["", "search", "search:", "one search", "untitled"].contains(generic) { return "Search: " + query }
        if tabType == .lexicon, let target = studyLocation,
           ["", "lexicon", "one lexicon", "untitled"].contains(generic) { return target }
        if tabType == .note, state["noteId"]?.stringValue == nil, let folder = studyLocation { return folder }
        guard tabType == .bible else { return fallback }
        let reader = BibleState(state)
        guard let verse = reader.verse else {
            if ["", "untitled", "one bible", "bible", "scripture", "new tab"].contains(generic) {
                return studyLocation ?? fallback
            }
            return fallback
        }
        let groups = reader.compareMode ? [] : consecutiveVerseRuns(ResolvedPassage.savedVerses(in: state, reader: reader))
        return ResolvedPassage(textId: reader.translation, bookId: reader.bookId,
                               chapter: reader.chapter, verse: verse, endVerse: reader.endVerse, verseGroups: groups).label
    }

    var scriptureEditionLabel: String? {
        guard tabType == .bible else { return nil }
        let reader = BibleState(state)
        return textInfo(reader.translation).short
    }

    var navigationDetail: String {
        guard let edition = scriptureEditionLabel else { return documentKind }
        let detail = "\(documentKind) · \(edition)"
        return BibleState(state).compareMode ? detail + " · Compare" : detail
    }

    var navigationSearchText: String {
        let edition = tabType == .bible ? textInfo(BibleState(state).translation).name : ""
        return "\(title) \(navigationLabel) \(navigationDetail) \(edition) \(studyLocation ?? "")"
            .replacingOccurrences(of: "–", with: "-")
    }

    func shelfViewportVerse(in edition: ChapterEdition, liveVerse: Int? = nil) -> Int? {
        liveVerse ?? ReaderViewports.position(in: state, chapter: edition.key)?.verse
    }

    /// Keep the selection in the title. A separate, quieter hint identifies
    /// where this copy was last read, even if two tabs select the same words.
    /// Never use a different edition, a Compare column or a chapter opening.
    func shelfReadingPlace() -> ShelfReadingPlace? {
        guard tabType == .bible, state[ReaderViewports.field] != nil else { return nil }
        let reader = BibleState(state)
        guard !reader.compareMode else { return nil }
        let edition = ChapterEdition(reader)
        guard let position = ReaderViewports.position(in: state, chapter: edition.key),
              position.offset > 1, let verse = position.verse, verse > 0 else { return nil }
        let number = PsalmSuperscription.readerVerseLabel(verse, bookId: edition.book,
                                                          chapter: edition.chapter, textId: edition.text)
        if let selected = reader.verse {
            let groups = ResolvedPassage.savedVerses(in: state, reader: reader)
            if groups.contains(verse) || (selected <= verse && verse <= (reader.endVerse ?? selected)) { return nil }
        }
        let address = ResolvedPassage(textId: edition.text, bookId: edition.book, chapter: edition.chapter, verse: verse).label
        guard address != navigationLabel else { return nil }
        return ShelfReadingPlace(verse: verse, number: number, address: address, hasSelection: reader.verse != nil)
    }

    func matchesShelfSearch(_ terms: [Substring], liveVerse: Int? = nil, metadata: String? = nil) -> Bool {
        guard !terms.isEmpty else { return true }
        let text = metadata ?? navigationSearchText
        if terms.allSatisfy({ text.localizedStandardContains(String($0)) }) { return true }
        guard tabType == .bible else { return false }
        let reader = BibleState(state)
        let edition = ChapterEdition(reader)
        guard !reader.compareMode, let verse = shelfViewportVerse(in: edition, liveVerse: liveVerse) else { return false }

        let numbers = PsalmSuperscription.readerVerseNumbers(verse, bookId: edition.book, chapter: edition.chapter,
                                                              textId: edition.text)
        let addresses = PassageAliases.annotationChapters(edition.book, chapter: edition.chapter,
                                                         from: edition.text, to: edition.text)
        let hermas = HermasText(textId: edition.text)
        let context = "\(navigationDetail) \(textInfo(edition.text).name)"
        // Keep each viewport address separate from imported titles and other
        // aliases so their words and numbers cannot describe a different book.
        return addresses.contains { address in
            let first = Reference.bookChapterVerseLabel(address.bookId, chapter: address.chapter,
                                                       verse: numbers.lowerBound, hermas: hermas)
            var text = "\(first) \(context)"
            if numbers.lowerBound != numbers.upperBound {
                let last = Reference.bookChapterVerseLabel(address.bookId, chapter: address.chapter,
                                                          verse: numbers.upperBound, hermas: hermas)
                text = "\(first)-\(numbers.upperBound) \(last) \(context)"
            }
            return terms.allSatisfy { text.localizedStandardContains(String($0)) }
        }
    }
}

struct ShelfReadingPlace: Equatable {
    let verse: Int
    let number: String
    let address: String
    let hasSelection: Bool

    var shortLabel: String { hasSelection ? "at v. \(number)" : "v. \(number)" }
    var detail: String { "Last read at \(address)" }
}

struct TabSearchField: View {
    let prompt: String
    @Binding var query: String
    var autofocus = false
    @FocusState private var searchFocused: Bool

    var body: some View {
        Section {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField(prompt, text: $query)
                    .autocorrectionDisabled()
                    .focused($searchFocused)
                    .onAppear { if autofocus { searchFocused = true } }
                    #if os(iOS)
                    .submitLabel(.search)
                    #endif
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.interactivePlain)
                    .accessibilityLabel("Clear search")
                }
            }
        }
    }
}

struct WorkspaceTabsPage: View {
    @Environment(AppModel.self) private var app
    let workspace: WorkspaceItem
    let onOpen: () -> Void
    @State private var query = ""
    @State private var order: WorkspaceTabOrder.Mode = .manual
    #if os(iOS)
    private var dockMetrics = IOSBrowserSearchDockMetrics()
    #endif

    init(workspace: WorkspaceItem, onOpen: @escaping () -> Void) {
        self.workspace = workspace
        self.onOpen = onOpen
    }

    var body: some View {
        let terms = query.replacingOccurrences(of: "–", with: "-").split(whereSeparator: \.isWhitespace)
        let session = app.sessions.first { WorkspaceItem.Kind.live($0.id) == workspace.kind }
        let tabs = session.map { app.orderedTabs(in: $0) } ?? []
        let indices = AppModel.sameTitleTabIndices(tabs)
        let copyNumber = terms.count >= 2 && terms[terms.count - 2].lowercased() == "tab"
            ? terms.last.flatMap { Int($0) }
            : nil
        let titleTerms = copyNumber == nil ? terms : Array(terms.dropLast(2))
        let matches = tabs.filter { tab in
            guard copyNumber == nil || indices[tab.id] == copyNumber else { return false }
            return app.matchesOpenTab(tab, terms: titleTerms)
        }
        let recentIDs = session.map { app.recentTabIDs(in: $0.id) } ?? []
        let groups = WorkspaceTabOrder(tabs: matches, recentIDs: recentIDs)
        let canBrowseRecent = terms.isEmpty && !groups.recent.isEmpty
        let showRecent = canBrowseRecent && order == .recent
        let submit = {
            guard let session, !terms.isEmpty, matches.count == 1, let tab = matches.first else { return }
            open(tab, in: session.id)
        }
        List {
            if let session, !tabs.isEmpty {
                #if !os(iOS)
                TabSearchField(prompt: "Search tabs in this workspace", query: $query, autofocus: true)
                    .onSubmit(submit)
                #endif
                if matches.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
                if canBrowseRecent {
                    Picker("Show tabs", selection: $order) {
                        Text("All Tabs").tag(WorkspaceTabOrder.Mode.manual)
                        Text("Recent").tag(WorkspaceTabOrder.Mode.recent)
                    }
                    .pickerStyle(.segmented)
                }
                if !groups.pinned.isEmpty {
                    Section("Pinned") { rows(groups.pinned, sessionID: session.id, indices: indices) }
                }
                if !groups.regular.isEmpty {
                    Section(showRecent ? "Recently Used" : "Open Tabs") {
                        rows(showRecent ? groups.recent : groups.regular, sessionID: session.id, indices: indices)
                    }
                }
            } else {
                ContentUnavailableView("No Open Tabs", systemImage: "rectangle.on.rectangle")
            }
        }
        #if os(iOS)
        .contentMargins(.bottom, tabs.isEmpty ? nil : dockMetrics.clearance, for: .scrollContent)
        .overlay(alignment: .bottom) {
            if !tabs.isEmpty {
                IOSModalSearchDock(prompt: "Search tabs in this workspace", query: $query, metrics: dockMetrics, onSubmit: submit)
            }
        }
        .navigationTitle(workspace.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        #else
        .listStyle(.plain)
        #endif
    }

    private func rows(_ tabs: [BereanWorkspace.Tab], sessionID: String, indices: [String: Int]) -> some View {
        ForEach(tabs) { tab in
            Button { open(tab, in: sessionID) } label: {
                HStack(spacing: 10) {
                    Image(systemName: tab.symbol).foregroundStyle(tab.tint).frame(width: 22)
                    VStack(alignment: .leading, spacing: 3) {
                        tab.navigationLabelText.foregroundStyle(.primary).lineLimit(2)
                        let position = indices[tab.id].map { "Tab \($0)" }
                        let location = tab.shelfReadingPlace()?.detail
                            ?? tab.studyLocation.flatMap { tab.navigationLabel.contains($0) ? nil : $0 }
                        Text([tab.navigationDetail, location, position].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    if app.currentSessionId == sessionID && app.activeTab?.id == tab.id {
                        Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityLabel("Current tab")
                    }
                }
                .frame(minHeight: 40)
                .contentShape(.rect)
            }
            .buttonStyle(.interactivePlain)
        }
    }

    private func open(_ tab: BereanWorkspace.Tab, in sessionID: String) {
        if app.openWorkspaceTab(.init(workspaceID: sessionID, workspaceName: workspace.displayName, tab: tab)) {
            onOpen()
        }
    }
}

/// Keep workspace previews out of the per-row view builder. SwiftUI may
/// construct the context menu of every visible row before anyone presses it.
struct TabMoveMenu: View {
    @Environment(AppModel.self) private var app
    let source: String
    let tabID: String

    var body: some View {
        if app.sessions.count > 1 && source == app.currentSessionId {
            Menu("Move to Workspace", systemImage: "square.stack") {
                Destinations(source: source, tabID: tabID)
            }
        }
    }

    private struct Destinations: View {
        @Environment(AppModel.self) private var app
        let source: String
        let tabID: String

        var body: some View {
            ForEach(app.tabMoveDestinations) { workspace in
                Button(workspace.moveMenuLabel) {
                    guard app.currentSessionId == source, app.findTab(tabID) != nil else { return }
                    app.moveTab(tabID, to: workspace)
                }
            }
        }
    }
}

extension BereanWorkspace.Tab {
    var hasNoteDocumentTitle: Bool { tabType == .note && state["noteId"]?.stringValue != nil }

    /// Folder names, search syntax and stored workspace labels stay literal.
    var navigationLabelText: Text {
        hasNoteDocumentTitle ? Text(notePreviewTitle(navigationLabelSource)) : Text(navigationLabelSource)
    }
}

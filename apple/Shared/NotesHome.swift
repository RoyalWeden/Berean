import SwiftUI
import UniformTypeIdentifiers
import BereanCore
import BereanNotes
import BereanReference

/// Mounted Notes panes share a single consistent read. AppModel only holds
/// a weak reference so leaving the last list releases its list snapshot.
final class VisibleNotesSnapshot {
    let revision: Int
    let value: NoteListSnapshot
    // Shared across mounted panes, and paid for only if a browser needs the index.
    fileprivate lazy var home = NotesHomeIndex(notes: value.notes, folders: value.folders)
    init(revision: Int, value: NoteListSnapshot) {
        self.revision = revision
        self.value = value
    }
}

/// The source snapshot contains active notes newest first. Keep the shelf order
/// separate from folder sorting and don't retain a second array of note bodies.
private struct NotesHomeIndex {
    struct Pin: Identifiable {
        let id: String
        let index: Int
    }

    var pins: [Pin] = []
    var continuation: NoteListRow?
    var recent: [NoteListRow] = []
    var counts: [String: Int] = [:]
    let parents: Set<String>

    init(notes: [NoteListRow], folders: [NoteFolder]) {
        parents = Set(folders.compactMap(\.parentId))
        for (index, note) in notes.enumerated() where note.deletedAt == nil {
            counts["all", default: 0] += 1
            if let folder = note.folderId {
                counts[folder, default: 0] += 1
            } else if let key = note.systemFolder {
                counts["sys:" + key, default: 0] += 1
            }

            if note.pinned {
                pins.append(Pin(id: note.id, index: index))
            } else if continuation == nil, Self.canResume(note) {
                continuation = note
            } else if recent.count < 5 {
                recent.append(note)
            }
        }
        pins.sort {
            let lhs = notes[$0.index].updatedAt, rhs = notes[$1.index].updatedAt
            return lhs == rhs ? $0.id < $1.id : lhs > rhs
        }
    }

    private static func canResume(_ note: NoteListRow) -> Bool {
        // A bulk import, finished project or empty editor isn't a writing session.
        guard note.status != "archive", note.status != "complete",
              note.importedAt.map({ note.updatedAt > $0 }) ?? true else { return false }
        return note.hasWriting
    }

    func scrollTarget(for saved: String) -> String {
        if saved == "home:compose", counts["all"] != nil { return firstTarget }
        if saved == "home:recent", recent.isEmpty { return firstTarget }
        guard saved.hasPrefix("note:") else { return saved }
        let id = String(saved.dropFirst("note:".count))
        if continuation?.id == id || recent.contains(where: { $0.id == id }) { return saved }
        if pins.contains(where: { $0.id == id }) { return "home:sticky" }
        return recent.isEmpty ? firstTarget : "home:recent"
    }

    private var firstTarget: String {
        if let continuation { return "note:" + continuation.id }
        return pins.isEmpty ? "home:location:all" : "home:sticky"
    }
}

struct NotesFolderScrollContext: Hashable {
    let location: String?
    let sort: String
    let grouping: String
    let layout: String
    let type: String
    let status: String
}

func noteSearchPreview(_ note: Note, query: String, mode: NotesWordMode = .all) -> AttributedString {
    let terms = NotePreviewWindow.terms(query, phrase: mode == .phrase)
    let preview = QuickNotePreview(note, terms: terms)
    return NoteSearchSnippet(preview, title: note.title, query: query, mode: mode, terms: terms).row
}

func noteSearchPreview(_ hit: QuickNoteHit, query: String) -> AttributedString {
    guard let preview = hit.preview else { return AttributedString() }
    return NoteSearchSnippet(preview, title: hit.title, query: query).row
}

/// Reuse one render for the list and the Mac's wider preview. When the hit
/// is already near the top, let the formatted document speak for itself.
struct NoteSearchSnippet {
    let row: AttributedString
    let context: AttributedString?

    init(_ preview: QuickNotePreview, title: String, query: String, mode: NotesWordMode = .all,
         terms: [String]? = nil) {
        let terms = terms ?? NotePreviewWindow.terms(query, phrase: mode == .phrase)
        // Compare rendered text. Markdown destinations shouldn't win over visible prose.
        var best: (source: String, text: AttributedString)?
        var bestScore = 0
        for window in preview.candidates {
            let rich = notePreviewExcerpt(window, singleLine: true)
            let plain = String(rich.characters)
            // An idiom's headword often repeats the title verbatim.
            if plain.caseInsensitiveCompare(title) == .orderedSame { continue }
            let score = terms.filter { plain.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }.count
            guard score > bestScore else { continue }
            best = (window, rich)
            bestScore = score
            if bestScore == terms.count { break }
        }
        guard let best, let match = noteMatchedText(best.text, query: query, mode: mode, excerpt: true) else {
            row = notePreviewExcerpt(preview.lead, limit: 240, singleLine: true, skippingFirstLineMatching: title)
            context = nil
            return
        }
        row = match
        guard let first = preview.sections.first else { context = nil; return }
        // A later section, alternate name or match beyond the opening paragraph
        // may not even be present in the capped document preview.
        let opening = String(best.text.characters.prefix(220))
        if first.hasPrefix(best.source), terms.contains(where: {
            opening.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }) {
            context = nil
        } else {
            context = noteMatchedText(best.text, query: query, mode: mode, excerpt: true, before: 88, after: 240)
        }
    }
}

/// Notes home (the existing iPhone NotesHomePage, after Apple Notes; also the Mac Notes home):
///   Folders home — All Notes · Berean's system folders (Daily, Verse, e-Sword, BibleGateway) · your folder tree · Trash
///   Folder view  — subfolders · Pinned · Today / Previous 7 Days / Previous 30 Days / months (or by status, folder, type)
/// The location lives in the Notes tab (`listFolderId`: nil = Folders home, "all", "sys:<key>", "trash" or a folder id),
/// so tab history and relaunch restore it. Search combines FTS with the selected folder, type and status.
struct NotesHomeView: View {
    @Environment(AppModel.self) private var app
    #if os(iOS)
    @Environment(\.iosBrowserSearchDock) private var browserSearchDock
    @FocusState private var notesSearchFocused: Bool
    @State private var bulkDockHeight: CGFloat = 0
    private var dockMetrics = IOSBrowserSearchDockMetrics()
    #endif
    let tabId: String
    @State private var visibleSnapshot: VisibleNotesSnapshot?
    private var browseSnapshot: NoteListSnapshot? { visibleSnapshot?.value }
    @State private var browseLoadFailed = false
    @State private var browseRetryRevision = 0
    @State private var localBrowseOptions: BrowseOptions
    @State private var appliedSearchSeed: Int
    @State private var browseVisitRevision = 0
    @State private var localQueryEdit: SearchWork?
    @State private var searchResult: SearchResult?
    @State private var searchRetryRevision = 0
    @AppStorage("notesHomeSort") private var generalSort = "modified"
    @AppStorage("nativeDailyNotesSort") private var dailySort = "entry"
    private var sortsDailyEntries: Bool {
        location == "sys:daily" && !(showsSearchList && browseOptions.searchEverywhere)
    }
    private var sort: String { sortsDailyEntries ? dailySort : generalSort }
    @AppStorage("nativeNotesHomeLayout") private var layout = "list"       // device-local list | gallery | board
    @State private var boardTarget: String?
    @AppStorage("nativeNotesCollapsedSections") private var collapsedSectionsData = Data()
    @AppStorage("nativeNotesExpandedFolders") private var expandedFoldersData = Data()
    @AppStorage("notesHomeGrouping") private var grouping = "none"    // none | status | folder | type
    @State private var renamingFolder: NoteFolder?
    @State private var newFolderParent: String??                      // .some(nil) = new top-level folder
    @State private var deletingFolder: NoteFolder?
    @State private var folderName = ""
    @State private var confirmEmptyTrash = false
    /// A trashed note awaiting "Delete Permanently" confirmation (irreversible, like Empty Trash).
    @State private var pendingPurge: NoteListRow?
    @State private var pendingTrash: [String] = []
    @State private var searchScroll = ScrollPosition(idType: String.self)
    @State private var restoredSearchVisit: ViewportVisit<SearchPosition>?
    @State private var visibleFolderRow: String?
    @ScaledMetric(relativeTo: .body) private var stickyHeight: CGFloat = 92
    @Environment(\.openWindow) private var openStickyWindow
    @State private var creatingSticky = false
    @State private var stickySelection: String?
    @State private var visibleHomeRow: String?
    @State private var restoredHomeVisit: ViewportVisit<NotesFolderScrollContext>?
    @State private var restoredFolderVisit: ViewportVisit<NotesFolderScrollContext>?
    /// Select mode (original Notes home Edit): tap rows to select, then Pin / Move / Trash them together.
    @State private var selecting = false
    @State private var selectedNotes: Set<String> = []
    @State private var choosingNewNotePassage = false
    @State private var choosingDailyDate = false
    @State private var newDailyDate = DailyNotePreferences.today()

    @MainActor init(tabId: String, model: AppModel) {
        self.tabId = tabId
        _localBrowseOptions = State(initialValue: model.notesBrowseOptions[tabId] ?? BrowseOptions())
        _appliedSearchSeed = State(initialValue: model.notesSearchSeed)
    }

    struct BrowseOptions: Hashable {
        var query = ""
        var searchMode = NotesWordMode.all
        var searchEverywhere = false
        var typeFilter = NoteTypeFilter.all
        var statusFilter = "all"
        var dailyDate: Date?
    }

    struct SearchPosition: Hashable {
        let folder: String?
        let options: BrowseOptions
        let sort: String
    }

    private struct ViewportVisit<Context: Hashable>: Hashable {
        let context: Context
        let searchSeed: Int
        let revision: Int
    }

    enum NoteTypeFilter: String, CaseIterable {
        case all = "All Types", scripture = "Scripture", topic = "Topic", daily = "Daily"
        case idiom = "Idiom", youtube = "YouTube", esword = "e-Sword", biblegateway = "BibleGateway"

        func matches(_ note: NoteListRow) -> Bool {
            let scripture = note.verseRef != nil || note.type == "verse"
            let daily = note.type == "daily" || note.type == "journal"
                || (note.type == "general" && (note.title.hasPrefix("Daily — ") || note.title.hasPrefix("Journal — ")))
            switch self {
            case .all: return true
            case .scripture: return scripture
            case .topic: return !scripture && !daily && note.type != "youtube"
            case .daily: return daily
            case .idiom: return note.type == "idiom"
            case .youtube: return note.type == "youtube"
            case .esword: return note.isESword
            case .biblegateway: return note.isBibleGateway
            }
        }
    }

    private struct SearchRequest: Equatable {
        let text: String
        let mode: NotesWordMode
        let revision: Int
        let retryRevision: Int
    }

    private struct BrowseLoad: Equatable {
        let workspaceID: String
        let ownsNotesHome: Bool
        let folderID: String?
        let notesRevision: Int
        let retryRevision: Int
    }

    private struct SearchWork: Equatable {
        let request: SearchRequest
        let seed: Int
        let typingRevision: Int?
    }

    private struct SearchResult {
        let request: SearchRequest
        let ids: Set<String>?
    }

    private var canReadNotesHome: Bool {
        guard let tab = app.findTab(tabId), tab.tabType == .note else { return false }
        return tab.state["noteId"]?.stringValue == nil
    }

    private var ownsNotesHome: Bool {
        guard let tab = app.activeTab, tab.id == tabId, tab.tabType == .note else { return false }
        return tab.state["noteId"]?.stringValue == nil
    }

    #if os(iOS)
    private var notesDock: IOSBrowserSearchDockContext? {
        guard ownsNotesHome, let dock = browserSearchDock, dock.tabID == tabId, dock.destination == .notes else { return nil }
        return dock
    }

    private var notesDockClearance: CGFloat? {
        guard notesDock != nil else { return nil }
        return selecting && location != "trash"
            ? max(dockMetrics.clearance, bulkDockHeight + 12)
            : dockMetrics.clearance
    }

    @ViewBuilder private var floatingNotesDock: some View {
        if let dock = notesDock {
            if location == "trash" {
                IOSBrowserNavigationDock(context: dock, metrics: dockMetrics)
            } else if !selecting {
                let query = browseBinding(\.query, fromQueryField: true)
                IOSBrowserSearchDock(context: dock, metrics: dockMetrics, focused: notesSearchFocused,
                    onClear: query.wrappedValue.isEmpty ? nil : { query.wrappedValue = "" },
                    onDismissKeyboard: { notesSearchFocused = false }) {
                    TextField(notesSearchPrompt, text: query)
                        .textFieldStyle(.plain)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .focused($notesSearchFocused)
                        .submitLabel(.done)
                        .onSubmit { notesSearchFocused = false }
                        .accessibilityIdentifier("notesSearchField")
                } trailing: {
                    searchOptionsMenu(targetSize: 44)
                }
            }
        }
    }

    @ViewBuilder private func floatingBulkBar(_ visible: [NoteListRow], selectable: [NoteListRow]? = nil) -> some View {
        if selecting, notesDock != nil {
            bulkBar(visible, selectable: selectable)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    guard selecting, notesDock != nil else { return }
                    bulkDockHeight = height
                }
        }
    }
    #endif

    private var browseOptions: BrowseOptions {
        // External searches and history replace the model value before SwiftUI delivers onChange.
        if appliedSearchSeed != app.notesSearchSeed { return app.notesBrowseOptions[tabId] ?? BrowseOptions() }
        return localBrowseOptions
    }

    private func setBrowseOptions(_ options: BrowseOptions, fromQueryField: Bool = false) {
        guard ownsNotesHome, options != browseOptions else { return }
        var previous = browseOptions
        previous.dailyDate = options.dailyDate
        let previousRequest = searchRequest
        localBrowseOptions = options
        appliedSearchSeed = app.notesSearchSeed
        app.notesBrowseOptions[tabId] = options
        // Flipping just the calendar page does not change the rows below it.
        // Restoring an old folder scroll anchor here can hide the calendar.
        guard previous != options else { return }
        browseVisitRevision &+= 1
        let request = searchRequest(for: options)
        if request != previousRequest {
            localQueryEdit = fromQueryField && !request.text.isEmpty
                ? SearchWork(request: request, seed: app.notesSearchSeed, typingRevision: browseVisitRevision)
                : nil
        }
    }

    private func browseBinding<Value>(_ keyPath: WritableKeyPath<BrowseOptions, Value>, fromQueryField: Bool = false) -> Binding<Value> {
        let seed = app.notesSearchSeed
        let folder = location
        return Binding(get: { browseOptions[keyPath: keyPath] }, set: { value in
            guard app.notesSearchSeed == seed, location == folder else { return }
            var options = browseOptions
            options[keyPath: keyPath] = value
            setBrowseOptions(options, fromQueryField: fromQueryField)
        })
    }

    var location: String? { app.findTab(tabId)?.state["listFolderId"]?.stringValue?.string }

    func go(_ loc: String?) {
        guard ownsNotesHome else { return }
        if location != loc { browseVisitRevision &+= 1 }
        app.update(tabId) {
            $0.state["listFolderId"] = loc.map { .string(JSString($0)) } ?? .null
            $0.title = Self.title(loc, folders)
        }
    }

    static let system: [(key: String, name: String, symbol: String)] = [
        ("daily", "Daily Notes", "calendar"), ("verse", "Verse Notes", "book"), ("esword", "e-Sword", "square.and.arrow.down"), ("biblegateway", "BibleGateway", "square.and.arrow.down"),
    ]
    static let statuses: [(id: String, label: String, color: Color)] = [
        ("started", "Started", .gray), ("in-progress", "In Progress", .blue), ("complete", "Complete", .green), ("make-video", "Make Video", .purple), ("archive", "Archive", .brown),
    ]

    static func title(_ loc: String?, _ folders: [NoteFolder]) -> String {
        switch loc {
        case nil: return "Notes"
        case "all": return "All Notes"
        case "trash": return "Trash"
        case let l? where l.hasPrefix("sys:"): return system.first { "sys:\($0.key)" == l }?.name ?? "Notes"
        case let l?: return folders.first { $0.id == l }?.name ?? "Folder"
        }
    }

    @ViewBuilder private var browserContents: some View {
        if !loadedNotes {
            if browseLoadFailed {
                ContentUnavailableView {
                    Label("Couldn’t Load Notes", systemImage: "exclamationmark.circle")
                } actions: {
                    Button("Retry", action: retryBrowseLoad)
                }
            } else {
                ProgressView("Loading notes…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        else if location == "trash" { trashList }
        else if showsSearchList { searchList }
        else if location == nil { foldersHome }
        else { folderView }
    }

    private var browseRefreshFailure: some View {
        HStack {
            Label("Couldn’t refresh notes.", systemImage: "exclamationmark.circle")
                .font(.subheadline)
            Spacer()
            Button("Retry", action: retryBrowseLoad)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.quaternary)
    }

    /// Keep the browser and its toolbar as an opaque view boundary. Combining
    /// their branch types with every editor sheet and confirmation exceeds the
    /// type-checking budget on the CI compiler.
    private var browserScaffold: some View {
        VStack(spacing: 0) {
            #if os(iOS)
            if location != "trash", notesDock == nil {
                searchField
                Divider()
            }
            #else
            if location != "trash" {
                searchField
                Divider()
            }
            #endif
            if loadedNotes, browseLoadFailed {
                browseRefreshFailure
            }
            if !app.recoverableNoteDrafts.isEmpty || !app.noteDraftRecoveryIssues.isEmpty {
                Button {
                    app.noteDraftRecoveryShown = true
                } label: {
                    Label(app.recoverableNoteDrafts.isEmpty ? "Review Draft Recovery" : "Recover Unsaved Drafts (\(app.recoverableNoteDrafts.count))",
                          systemImage: "arrow.uturn.backward.circle")
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                }
                .buttonStyle(.interactivePlain)
                .background(.quaternary, in: .rect(cornerRadius: 12))
                .padding(.horizontal, 16).padding(.vertical, 8)
            }
            browserContents
                #if os(macOS)
                // Empty/error content has an intrinsic height. Give the results the
                // remaining pane so it cannot pull the search controls into the center.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                #endif
        }
        #if os(macOS)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        #endif
        #if os(iOS)
        .overlay(alignment: .bottom) { floatingNotesDock }
        #endif
        .onChange(of: location) { _, _ in
            #if os(iOS)
            notesSearchFocused = false
            #endif
            // Selection belongs to the old folder. On the root page there is
            // no Select toggle to leave that mode or operate on those rows.
            selecting = false
            selectedNotes = []
        }
        .navigationTitle(browseTitle)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        #endif
        .toolbar {
            #if os(iOS)
            // Icon-only actions leave space for the native inline folder title.
            if location != nil {
                ToolbarItem(placement: .topBarLeading) {
                    Button { go(parentLocation) } label: { Label("Back", systemImage: "chevron.backward") }
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if location != nil, location != "trash" {
                    Button {
                        notesSearchFocused = false
                        withAnimation(.snappy) { selecting.toggle(); selectedNotes = [] }
                    } label: {
                        Label(selecting ? "Done" : "Select", systemImage: selecting ? "checkmark" : "checkmark.circle")
                            .labelStyle(.iconOnly)
                    }
                }
                // Trash is for restoring or removing; a new note there makes no sense (CC-07 / A15).
                if location != "trash" {
                    Button { newNoteHere() } label: { Label("New Note", systemImage: "square.and.pencil") }
                }
                Menu {
                    Button("Today's Note", systemImage: "sun.max") { openDay(DailyNotePreferences.today()) }
                    Button("Calendar", systemImage: "calendar") { app.openCalendar(intent: .currentTab) }
                    Button("New Folder", systemImage: "folder.badge.plus") { folderName = ""; newFolderParent = .some(isUserFolder ? location : nil) }
                    Button("New Idiom…", systemImage: "character.book.closed") { app.idiomDraft = ("", "") }
                    Button("Export Idioms…", systemImage: "printer") { app.exportIdioms() }
                    Divider()
                    Button("Import Markdown…") { app.importMarkdownFiles() }
                } label: { Label("More", systemImage: "ellipsis") }
            }
            #else
            ToolbarItemGroup {
                if location != nil {
                    Button { go(parentLocation) } label: { Label("Back", systemImage: "chevron.backward") }.help("Back to \(Self.title(parentLocation, folders))")
                }
                // Tap: today's note. Right-click: the calendar — original Notes home "Today".
                Button { openDay(DailyNotePreferences.today()) } label: { Label("Today's Note", systemImage: "calendar") }
                    .contextMenu { Button("Open Calendar", systemImage: "calendar") { app.openCalendar(intent: .currentTab) } }
                    .help("Today's note (right-click for the calendar)")
                Button { folderName = ""; newFolderParent = .some(isUserFolder ? location : nil) } label: { Label("New Folder", systemImage: "folder.badge.plus") }
                    .help("New folder")
                if location != nil, location != "trash" {
                    Button(selecting ? "Done" : "Select") {
                        withAnimation(.snappy) { selecting.toggle(); selectedNotes = [] }
                    }
                    .help(selecting ? "Finish selecting" : "Select notes to pin, move or delete together")
                }
                if location != "trash" {
                    Button { newNoteHere() } label: { Label("New Note", systemImage: "square.and.pencil") }
                        .keyboardShortcut("n", modifiers: [.command, .shift]).help("New note (⇧⌘N)")
                    .contextMenu { Button("New Idiom…", systemImage: "character.book.closed") { app.idiomDraft = ("", "") } }
                }
            }
            #endif
        }
    }

    var body: some View {
        let work = searchWork
        let browseLoad = currentBrowseLoad
        browserScaffold
        #if os(iOS)
        .sheet(isPresented: Binding(get: { app.noteDraftRecoveryShown }, set: { app.noteDraftRecoveryShown = $0 })) {
            NoteDraftRecoveryView().environment(app)
        }
        #endif
        .sheet(isPresented: $choosingNewNotePassage) {
            NavigationStack {
                PassagePicker(textId: app.defaultText, currentBook: "", currentChapter: 0, onPick: { passage in
                    let groups = passage.verseGroups.isEmpty ? passage.verse.map { [$0...(passage.endVerse ?? $0)] } ?? [] : passage.verseGroups
                    let reference = groups.isEmpty ? "\(passage.bookId).\(passage.chapter)" : groups.map {
                        "\(passage.bookId).\(passage.chapter).\($0.lowerBound)" + ($0.upperBound == $0.lowerBound ? "" : "-\($0.upperBound)")
                    }.joined(separator: ",")
                    choosingNewNotePassage = false
                    guard ownsNotesHome, app.mayChangePane() else { return }
                    if let id = app.newNote(verseRef: reference, textId: passage.textId, title: passage.label, openEditor: false) {
                        app.openNote(id, fromList: tabId, intent: .currentTab)
                    }
                }, compact: true, onPreview: { _ in })
                .navigationTitle("New Scripture Note")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { choosingNewNotePassage = false } } }
            }
            #if os(macOS)
            .frame(minWidth: 800, minHeight: 540)
            #endif
        }
        .sheet(isPresented: $choosingDailyDate) {
            NavigationStack {
                VStack(spacing: 16) {
                    DatePicker("Date", selection: $newDailyDate, displayedComponents: .date)
                        .environment(\.calendar, DailyNotePreferences.calendar)
                        .datePickerStyle(.graphical)
                        .frame(maxWidth: 360)
                    Button("Open Daily Note") {
                        choosingDailyDate = false
                        openDay(newDailyDate)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(24)
                .navigationTitle("Choose a Day")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { choosingDailyDate = false } } }
            }
        }
        .onChange(of: app.notesSearchSeed) { _, _ in
            guard ownsNotesHome, appliedSearchSeed != app.notesSearchSeed else { return }
            localBrowseOptions = app.notesBrowseOptions[tabId] ?? BrowseOptions()
            appliedSearchSeed = app.notesSearchSeed
        }
        .task(id: browseLoad) { await load(browseLoad) }
        .task(id: work) { await runSearch(work) }
        .alert("New Folder", isPresented: Binding(get: { newFolderParent != nil }, set: { if !$0 { newFolderParent = nil } })) {
            TextField("Name", text: $folderName)
            Button("Create") {
                guard let parent = newFolderParent else { return }
                newFolderParent = nil
                guard let notes = app.notes else { app.userMessage = "The notes library is unavailable."; return }
                app.attempt("Couldn’t create the folder") {
                    _ = try notes.createFolder(folderName.trimmingCharacters(in: .whitespacesAndNewlines), parentId: parent)
                }
            }
            .disabled(folderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) { newFolderParent = nil }
        }
        .alert("Rename Folder", isPresented: Binding(get: { renamingFolder != nil }, set: { if !$0 { renamingFolder = nil } })) {
            TextField("Name", text: $folderName)
            Button("Rename") {
                guard let folder = renamingFolder else { return }
                renamingFolder = nil
                guard let notes = app.notes else { app.userMessage = "The notes library is unavailable."; return }
                app.attempt("Couldn’t rename the folder") {
                    try notes.renameFolder(folder.id, to: folderName.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
            .disabled(folderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) { renamingFolder = nil }
        }
        .confirmationDialog("Delete “\(deletingFolder?.name ?? "")”?", isPresented: Binding(get: { deletingFolder != nil }, set: { if !$0 { deletingFolder = nil } }), titleVisibility: .visible) {
            Button("Delete Folder, Keep Notes") { deleteSelectedFolder(keepingNotes: true) }
            Button("Delete Folder and Its Notes", role: .destructive) { deleteSelectedFolder(keepingNotes: false) }
        } message: { Text("Kept notes move to the top level. Deleted notes go to Trash, where you can restore them.") }
        .alert(pendingTrash.count == 1 ? "Move Note to Trash?" : "Move \(pendingTrash.count) Notes to Trash?",
               isPresented: Binding(get: { !pendingTrash.isEmpty }, set: { if !$0 { pendingTrash = [] } }),
               presenting: pendingTrash) { ids in
            Button("Move to Trash", role: .destructive) { moveToTrash(ids) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("You can restore notes from Trash.")
        }
        .confirmationDialog("Delete “\(pendingPurge.map { Self.rowTitle($0) } ?? "")” permanently?",
                            isPresented: Binding(get: { pendingPurge != nil }, set: { if !$0 { pendingPurge = nil } }),
                            titleVisibility: .visible) {
            Button("Delete Permanently", role: .destructive) {
                if let n = pendingPurge {
                    app.attempt("Couldn’t delete the note") { _ = try app.notes?.purgeTrashItem(n.id) }
                }
                pendingPurge = nil
            }
        } message: { Text("This can’t be undone.") }
        .confirmationDialog("Empty Trash?", isPresented: $confirmEmptyTrash, titleVisibility: .visible) {
            Button("Delete \(trash.count) Notes Permanently", role: .destructive) { app.attempt("Couldn’t empty Trash") { _ = try app.notes?.emptyTrash() } }
        } message: { Text("This cannot be undone.") }
    }

    var isUserFolder: Bool { if let l = location { return l != "all" && l != "trash" && !l.hasPrefix("sys:") } else { return false } }
    var parentLocation: String? { isUserFolder ? folders.first { $0.id == location }?.parentId : nil }

    private var browseTitle: String {
        loadedNotes ? Self.title(location, folders) : (app.findTab(tabId)?.title ?? Self.title(location, folders))
    }

    private var notes: [NoteListRow] { browseSnapshot?.notes ?? [] }
    private var folders: [NoteFolder] { browseSnapshot?.folders ?? [] }
    private var trash: [NoteListRow] { browseSnapshot?.trash ?? [] }
    private var loadedNotes: Bool { browseSnapshot != nil }

    private var currentBrowseLoad: BrowseLoad {
        BrowseLoad(workspaceID: app.currentSessionId, ownsNotesHome: ownsNotesHome,
                   folderID: location, notesRevision: app.notesRevision, retryRevision: browseRetryRevision)
    }

    private func retryBrowseLoad() {
        browseRetryRevision &+= 1
    }

    private func deleteSelectedFolder(keepingNotes: Bool) {
        let folder = deletingFolder
        deletingFolder = nil
        guard ownsNotesHome, let folder else { return }
        guard let service = app.notes else {
            app.userMessage = "The notes library is unavailable."
            return
        }
        app.attempt("Couldn’t delete the folder") {
            if keepingNotes {
                try service.deleteFolder(folder.id)
            } else {
                try service.deleteFolderDeep(folder.id)
            }
            retryBrowseLoad()
        }
    }

    private func load(_ request: BrowseLoad) async {
        guard !Task.isCancelled, canReadNotesHome, request == currentBrowseLoad else { return }
        do {
            guard app.notes != nil, let reader = app.studyNoteReader else {
                browseLoadFailed = true
                return
            }
            let shared: VisibleNotesSnapshot
            if let current = app.visibleNotesSnapshot, current.revision == request.notesRevision,
               request.retryRevision == 0 {
                shared = current
            } else {
                let value = try await reader.noteList()
                // Another pane may have completed this revision while we waited.
                if let current = app.visibleNotesSnapshot, current.revision == request.notesRevision,
                   request.retryRevision == 0 {
                    shared = current
                } else {
                    shared = VisibleNotesSnapshot(revision: request.notesRevision, value: value)
                }
            }
            guard !Task.isCancelled, canReadNotesHome, request == currentBrowseLoad else { return }
            app.visibleNotesSnapshot = shared
            visibleSnapshot = shared
            browseLoadFailed = false
            if request.ownsNotesHome, shared.value.requiresFolderRecovery(at: request.folderID) {
                browseVisitRevision &+= 1
                app.update(tabId, recordHistory: false) {
                    $0.state["listFolderId"] = .null
                    $0.title = Self.title(nil, shared.value.folders)
                }
            }
        } catch {
            guard !Task.isCancelled, request == currentBrowseLoad else { return }
            browseLoadFailed = true
        }
    }

    private var searchRequest: SearchRequest {
        searchRequest(for: browseOptions)
    }

    private func searchRequest(for options: BrowseOptions) -> SearchRequest {
        SearchRequest(text: options.query.trimmingCharacters(in: .whitespacesAndNewlines), mode: options.searchMode, revision: app.notesRevision, retryRevision: searchRetryRevision)
    }

    private var searchWork: SearchWork {
        let request = searchRequest
        let seed = app.notesSearchSeed
        if let localQueryEdit, localQueryEdit.request == request, localQueryEdit.seed == seed { return localQueryEdit }
        return SearchWork(request: request, seed: seed, typingRevision: nil)
    }

    private func runSearch(_ work: SearchWork) async {
        guard !Task.isCancelled, canReadNotesHome, work == searchWork else { return }
        let request = work.request
        guard !request.text.isEmpty else { searchResult = nil; return }
        if work.typingRevision != nil {
            do { try await Task.sleep(for: .milliseconds(160)) } catch { return }
            guard !Task.isCancelled, canReadNotesHome, work == searchWork else { return }
        }
        let ids = try? await app.studyNoteReader?.matchingNoteIDs(request.text, mode: request.mode)
        // A second query, a revision or a tab change may have won the race.
        guard !Task.isCancelled, canReadNotesHome, work == searchWork else { return }
        searchResult = SearchResult(request: request, ids: ids)
    }

    func newNoteHere() {
        guard ownsNotesHome else { return }
        if location == "sys:verse" { choosingNewNotePassage = true; return }
        if location == "sys:daily" {
            newDailyDate = DailyNotePreferences.today()
            choosingDailyDate = true
            return
        }
        createNote(in: isUserFolder ? location : nil)
    }

    private func createNote(in folderID: String?) {
        guard ownsNotesHome, app.mayChangePane(),
              let id = app.newNote(openEditor: false, folderId: folderID) else { return }
        app.openNote(id, fromList: tabId, intent: .currentTab)
    }

    private func openDay(_ date: Date) {
        guard ownsNotesHome, app.mayChangePane() else { return }
        if location == "sys:daily" {
            var options = browseOptions
            options.dailyDate = DailyNotePreferences.calendar.startOfDay(for: date)
            setBrowseOptions(options)
        }
        app.openDailyNote(DailyNoteDay.dateKey(date), fromCalendar: tabId, intent: .currentTab)
    }

    // MARK: search

    private var hasFilters: Bool { browseOptions.typeFilter != .all || browseOptions.statusFilter != "all" }
    private var hasFolderScope: Bool { location != nil && location != "all" && location != "trash" }
    private var showsSearchList: Bool {
        location != "trash" && (!searchRequest.text.isEmpty || (hasFilters && (location == nil || (hasFolderScope && browseOptions.searchEverywhere))))
    }

    private func passesFilters(_ note: NoteListRow) -> Bool {
        guard browseOptions.typeFilter.matches(note) else { return false }
        switch browseOptions.statusFilter {
        case "all": return true
        case "no-status": return note.status?.isEmpty ?? true
        default: return note.status == browseOptions.statusFilter
        }
    }

    private var notesSearchPrompt: String {
        hasFolderScope && !browseOptions.searchEverywhere ? "Search this folder" : "Search all notes"
    }

    private func searchOptionsMenu(targetSize: CGFloat = 36) -> some View {
        let seed = app.notesSearchSeed
        let folder = location
        let hasActiveOptions = hasFilters || browseOptions.searchMode != .all || (hasFolderScope && browseOptions.searchEverywhere)
        return Menu {
            Section("View") { viewOptions }
            Section("Search and Filters") {
                if hasFolderScope {
                    searchOptionsPicker("Search Scope", value: browseOptions.searchEverywhere ? "All Notes" : "This Folder",
                                        selection: browseBinding(\.searchEverywhere)) {
                        Text("This Folder").tag(false)
                        Text("All Notes").tag(true)
                    }
                }
                searchOptionsPicker("Match", value: matchOptionLabel(browseOptions.searchMode), selection: browseBinding(\.searchMode)) {
                    Text("All Words").tag(NotesWordMode.all)
                    Text("Any Word").tag(NotesWordMode.any)
                    Text("Exact Phrase").tag(NotesWordMode.phrase)
                }
                searchOptionsPicker("Type", value: browseOptions.typeFilter.rawValue, selection: browseBinding(\.typeFilter)) {
                    ForEach(NoteTypeFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                searchOptionsPicker("Status", value: statusOptionLabel, selection: browseBinding(\.statusFilter)) {
                    Text("All Statuses").tag("all")
                    Text("No Status").tag("no-status")
                    ForEach(Self.statuses, id: \.id) { Text($0.label).tag($0.id) }
                }
                if hasFilters || browseOptions.searchMode != .all || browseOptions.searchEverywhere {
                    Button("Reset Search Options") {
                        guard app.notesSearchSeed == seed, location == folder else { return }
                        setBrowseOptions(BrowseOptions(query: browseOptions.query, dailyDate: browseOptions.dailyDate))
                    }
                }
            }
            #if os(macOS)
            Button("Import Markdown…") { app.importMarkdownFiles() }
            #endif
        } label: {
            Image(systemName: hasActiveOptions
                  ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                #if os(iOS)
                .font(.system(size: 19, weight: .medium))
                #endif
                .frame(minWidth: targetSize, minHeight: targetSize)
                #if os(iOS)
                .foregroundStyle(hasActiveOptions ? Color.accentColor : Color.primary)
                #endif
        }
        #if os(macOS)
        .menuStyle(.borderlessButton).clickableCursor()
        #endif
        .menuIndicator(.hidden)
        .accessibilityLabel("Notes Options")
        .help("Sort, group, and filter notes")
    }

    private func matchOptionLabel(_ mode: NotesWordMode) -> String {
        switch mode {
        case .all: "All Words"
        case .any: "Any Word"
        case .phrase: "Exact Phrase"
        }
    }

    private var statusOptionLabel: String {
        switch browseOptions.statusFilter {
        case "all": "All Statuses"
        case "no-status": "No Status"
        case let id: Self.statuses.first { $0.id == id }?.label ?? id
        }
    }

    @ViewBuilder private func searchOptionsPicker<Value: Hashable, Choices: View>(
        _ title: LocalizedStringKey, value: String, selection: Binding<Value>, @ViewBuilder choices: () -> Choices
    ) -> some View {
        #if os(iOS)
        Menu {
            Picker(title, selection: selection, content: choices)
                .pickerStyle(.inline)
                .labelsHidden()
        } label: {
            Text("\(Text(title)): \(value)")
        }
        #else
        Picker(title, selection: selection, content: choices)
        #endif
    }

    var searchField: some View {
        let query = browseBinding(\.query, fromQueryField: true)
        return HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(notesSearchPrompt, text: query)
                .textFieldStyle(.plain)
                .accessibilityIdentifier("notesSearchField")
            if !browseOptions.query.isEmpty {
                Button { query.wrappedValue = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                    .buttonStyle(.interactivePlain).accessibilityLabel("Clear search")
            }
            searchOptionsMenu()
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 9))
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    private var searchPosition: SearchPosition {
        SearchPosition(folder: location, options: browseOptions, sort: sort)
    }

    private var searchViewportVisit: ViewportVisit<SearchPosition>? {
        guard ownsNotesHome, showsSearchList else { return nil }
        let request = searchRequest
        guard request.text.isEmpty || (searchResult?.request == request && searchResult?.ids != nil) else { return nil }
        return ViewportVisit(context: searchPosition, searchSeed: app.notesSearchSeed, revision: browseVisitRevision)
    }

    @ViewBuilder var searchList: some View {
        let request = searchRequest
        if !request.text.isEmpty, searchResult?.request != request {
            ProgressView("Searching notes…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !request.text.isEmpty, searchResult?.ids == nil {
            ContentUnavailableView {
                Label("Couldn’t search notes", systemImage: "magnifyingglass")
            } description: {
                Text("Your search is still here. Try again when the library is available.")
            } actions: {
                Button("Retry") { searchRetryRevision &+= 1 }.buttonStyle(.bordered)
            }
        } else {
            let global = !hasFolderScope || browseOptions.searchEverywhere
            let candidates = global ? notes : here
            let hits = searchResult?.ids ?? []
            let matching = sorted(candidates.filter { passesFilters($0) && (request.text.isEmpty || hits.contains($0.id)) })
            let matchingFolders = request.text.isEmpty || hasFilters ? [] : folders.filter { folder in
                (global || (isUserFolder && folder.parentId == location))
                    && folder.name.localizedCaseInsensitiveContains(request.text)
            }
            if matching.isEmpty && matchingFolders.isEmpty {
                ContentUnavailableView("No matching notes", systemImage: "magnifyingglass")
            } else {
                let position = searchPosition
                let visit = searchViewportVisit
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if !matchingFolders.isEmpty {
                            folderSectionHeading("Folders")
                            ForEach(matchingFolders) { folder in
                                folderRow(folder, depth: 0).padding(.vertical, 6)
                            }
                        }
                        if !matching.isEmpty {
                            folderSectionHeading("\(matching.count) note\(matching.count == 1 ? "" : "s")")
                            noteCollection(matching, searchPosition: position)
                        }
                    }
                    .padding(.horizontal, 16)
                    .scrollTargetLayout()
                }
                #if os(iOS)
                .contentMargins(.bottom, notesDockClearance, for: .scrollContent)
                .scrollDismissesKeyboard(.interactively)
                .overlay(alignment: .bottom) { floatingBulkBar(matching) }
                #endif
                .scrollPosition($searchScroll)
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    max(0, geometry.contentOffset.y + geometry.contentInsets.top)
                } action: { _, offset in
                    guard let visit, searchViewportVisit == visit, restoredSearchVisit == visit else { return }
                    app.notesSearchOffsets[tabId, default: [:]][position] = offset
                }
                .onScrollPhaseChange { old, new in
                    guard old != .idle, new == .idle, old != .animating || searchScroll.isPositionedByUser,
                          let visit, searchViewportVisit == visit, restoredSearchVisit == visit else { return }
                    app.notesSearchReturnRows[tabId]?.removeValue(forKey: position)
                }
                .task(id: visit) {
                    guard let visit, !Task.isCancelled, searchViewportVisit == visit else { return }
                    restoredSearchVisit = nil
                    await Task.yield()
                    guard !Task.isCancelled, searchViewportVisit == visit else { return }
                    let anchor = app.notesSearchReturnRows[tabId]?[position]
                    if let anchor, matching.contains(where: { $0.id == anchor }) {
                        searchScroll.scrollTo(id: anchor, anchor: .center)
                    } else {
                        if anchor != nil { app.notesSearchReturnRows[tabId]?.removeValue(forKey: position) }
                        if let offset = app.notesSearchOffsets[tabId]?[position] {
                            searchScroll.scrollTo(y: offset)
                        } else {
                            searchScroll.scrollTo(edge: .top)
                        }
                    }
                    restoredSearchVisit = visit
                }
                .id(position)
            }
        }
    }

    // MARK: folders home

    func count(_ loc: String) -> Int {
        visibleSnapshot?.home.counts[loc] ?? 0
    }

    private func newStickyNote() {
        guard ownsNotesHome else { return }
        #if os(macOS)
        openStickyWindow.sticky(app)
        #else
        creatingSticky = true
        #endif
    }

    @ViewBuilder private var emptyStickyActions: some View {
        let sticky = Button(action: newStickyNote) {
            Label("New Sticky Note", systemImage: "note.text.badge.plus")
                .frame(minHeight: 44).contentShape(.rect)
        }
        #if os(iOS)
        let today = Button { openDay(DailyNotePreferences.today()) } label: {
            Label("Today’s Note", systemImage: "calendar")
                .frame(minHeight: 44).contentShape(.rect)
        }
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                sticky.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                today.fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: 0) { sticky; today }
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.tint)
        .buttonStyle(.interactivePlain)
        .padding(.horizontal, 6)
        #else
        sticky.buttonStyle(.interactivePlain).foregroundStyle(.tint)
        #endif
    }

    private func stickyHeading(_ count: Int) -> some View {
        HStack(spacing: 8) {
            Label("Sticky Notes", systemImage: "note.text")
                .font(.headline).accessibilityAddTraits(.isHeader)
            Text("\(count)").font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            #if os(iOS)
            Spacer(minLength: 0)
            #endif
            Button(action: newStickyNote) {
                Image(systemName: "plus").font(.body.weight(.medium))
                    .frame(width: 28, height: 28)
                    .background(.tint.opacity(0.12), in: Circle())
                    .frame(width: 44, height: 44).contentShape(.circle)
            }
            .buttonStyle(.interactivePlain)
            .accessibilityLabel("New Sticky Note").help("New Sticky Note")
        }
    }

    /// Reuse existing pin metadata. A sticky can live in any folder and
    /// removing it from the strip never moves or deletes the note.
    private var stickyNotes: some View {
        // Capture the rows together with their indices, including during lazy
        // layout when a newer revision may already have replaced visibleSnapshot.
        let snapshot = visibleSnapshot
        let rows = snapshot?.value.notes ?? []
        let pins = snapshot?.home.pins ?? []
        return VStack(alignment: .leading, spacing: 4) {
            if pins.isEmpty {
                emptyStickyActions
            } else {
                stickyHeading(pins.count)
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 10) {
                        ForEach(pins) { pin in
                            let note = rows[pin.index]
                            Button {
                                #if os(macOS)
                                openStickyWindow.sticky(app, noteID: note.id)
                                #else
                                guard ownsNotesHome, app.mayChangePane() else { return }
                                app.notesFolderPositions[tabId, default: [:]][folderScrollContext] = "home:sticky"
                                app.openNote(note.id, fromList: tabId, intent: .currentTab)
                                #endif
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Self.noteTitle(note).font(.headline).lineLimit(1)
                                    Text(preview(note)).font(.callout).lineLimit(3).foregroundStyle(.secondary)
                                }
                                .frame(width: 194, height: stickyHeight, alignment: .topLeading)
                                .padding(12)
                                .background(.yellow.opacity(0.13), in: .rect(cornerRadius: 12))
                                .contentShape(.rect(cornerRadius: 12))
                            }
                            .buttonStyle(NotesHomeRowButtonStyle())
                            #if os(iOS)
                            .contextMenu { noteMenu(note, searchPosition: nil) } preview: { notePeek(note) }
                            #else
                            .contextMenu { noteMenu(note, searchPosition: nil) }
                            #endif
                            .id(note.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $stickySelection, anchor: .leading)
            }
        }
        .sheet(isPresented: $creatingSticky) {
            StickyEditor { title, text in
                guard ownsNotesHome, let service = app.notes else { return false }
                do {
                    let result = try service.create(.init(type: "general", title: title, content: text), pinned: true)
                    stickySelection = result.note.id
                    creatingSticky = false
                    return true
                } catch { return false }
            }
        }
    }

    @ViewBuilder private var writingSection: some View {
        if let note = visibleSnapshot?.home.continuation {
            noteRow(note, continuation: true)
                #if os(macOS)
                .modifier(NotesHomeGlassSurface())
                #else
                .padding(4)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
                #endif
                .id("note:" + note.id)
        } else if notes.isEmpty {
            Button(action: newNoteHere) {
                Label("Write a Note", systemImage: "square.and.pencil")
                    .font(.headline).foregroundStyle(.tint)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 8).contentShape(.rect)
            }
            .buttonStyle(NotesHomeRowButtonStyle())
            .id("home:compose")
        }
    }

    /// The featured row uses the same formatted excerpt and menu as the list.
    /// Keep the linked passage visible even when it isn't part of the title.
    private func writingLabel(_ note: NoteListRow) -> some View {
        let excerpt = preview(note)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label("Continue Writing", systemImage: "pencil.line")
                    .font(.subheadline.weight(.medium)).foregroundStyle(.tint)
                    .layoutPriority(1)
                Spacer(minLength: 0)
                Text(Self.dateLabel(note.updatedAt)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    .accessibilityLabel("Edited \(Date(timeIntervalSince1970: Double(note.updatedAt) / 1000).formatted())")
            }
            Self.noteTitle(note).font(.title3.weight(.semibold)).lineLimit(2)
            if !excerpt.characters.isEmpty {
                Text(excerpt).font(.body).lineLimit(3).foregroundStyle(.secondary)
            }
            writingContext(note).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func writingContext(_ note: NoteListRow) -> some View {
        if let ref = note.verseRef, !ref.isEmpty {
            let passage = verseLabel(ref, note.textId)
            // The attachment formatter already includes the edition.
            let label = passage == note.displayTitle ? "Verse Notes"
                : passage == note.displayTitle + " LXX" ? "Verse Notes · LXX" : passage
            Label(label, systemImage: "book").lineLimit(2)
        } else if let folder = note.folderId.flatMap({ id in folders.first { $0.id == id } }) {
            Label(folder.name, systemImage: "folder").lineLimit(1)
        } else if let key = note.systemFolder, let system = Self.system.first(where: { $0.key == key }) {
            Label(system.name, systemImage: system.symbol)
        } else if let status = Self.statuses.first(where: { $0.id == note.status }) {
            Label(status.label, systemImage: "circle.dotted")
        }
    }

    @ViewBuilder var foldersHome: some View {
        let visit = folderViewportVisit
        let recent = visibleSnapshot?.home.recent ?? []
        #if os(macOS)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    writingSection
                    stickyNotes.id("home:sticky")
                    let locations = Self.system.filter { count("sys:\($0.key)") > 0 || $0.key == "daily" || $0.key == "verse" }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: locations.count == 2 ? 235 : 205), spacing: 8)], spacing: 6) {
                        locationRow("all", "All Notes", "tray.full", count("all")).id("home:location:all")
                        ForEach(locations, id: \.key) { s in
                            locationRow("sys:\(s.key)", s.name, s.symbol, count("sys:\(s.key)")).id("home:location:sys:\(s.key)")
                        }
                    }
                    .scrollTargetLayout()
                    .modifier(NotesHomeGlassSurface())

                    VStack(alignment: .leading, spacing: 10) {
                        Text("My Folders").font(.headline).accessibilityAddTraits(.isHeader)
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(NoteFolder.rows(folders, expanded: expandedFolders), id: \.0.id) { f, depth in
                                folderRow(f, depth: depth).id("folder:" + f.id)
                            }
                            if folders.isEmpty {
                                Button { folderName = ""; newFolderParent = .some(nil) } label: {
                                    Label("New Folder…", systemImage: "folder.badge.plus")
                                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                        .padding(.horizontal, 8).contentShape(.rect)
                                }
                                .buttonStyle(NotesHomeRowButtonStyle())
                            }
                        }
                        .scrollTargetLayout()
                        .modifier(NotesHomeGlassSurface())
                    }

                    if !recent.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Recently Edited").font(.headline).accessibilityAddTraits(.isHeader).id("home:recent")
                            if layout == "gallery" {
                                noteCollection(recent)
                            } else {
                                VStack(alignment: .leading, spacing: 2) {
                                    ForEach(recent) { noteRow($0).id("note:" + $0.id) }
                                }
                                .scrollTargetLayout()
                                .modifier(NotesHomeGlassSurface())
                            }
                        }
                    }

                    locationRow("trash", "Trash", "trash", trash.count)
                        .id("home:location:trash")
                        .modifier(NotesHomeGlassSurface())
                }
                .frame(maxWidth: 940, alignment: .leading)
                .padding(.horizontal, 20).padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .scrollTargetLayout()
            }
            .scrollPosition(id: $visibleHomeRow, anchor: .top)
            .onScrollPhaseChange { old, new in
                guard old != .idle, new == .idle, let visit, folderViewportVisit == visit,
                      restoredHomeVisit == visit, let visibleHomeRow else { return }
                app.notesFolderPositions[tabId, default: [:]][visit.context] = visibleHomeRow
            }
            .task(id: visit) { await restoreHomeViewport(visit, proxy: proxy) }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        #else
        let folderTree = NoteFolder.rows(folders, expanded: expandedFolders)
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    writingSection
                    stickyNotes.id("home:sticky")
                    VStack(spacing: 0) {
                        locationRow("all", "All Notes", "tray.full", count("all")).id("home:location:all")
                        ForEach(Self.system.filter { count("sys:\($0.key)") > 0 || $0.key == "daily" || $0.key == "verse" }, id: \.key) { s in
                            Divider().padding(.leading, 44)
                            locationRow("sys:\(s.key)", s.name, s.symbol, count("sys:\(s.key)")).id("home:location:sys:\(s.key)")
                        }
                    }
                    .scrollTargetLayout()
                    .padding(4)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))

                    VStack(alignment: .leading, spacing: 8) {
                        Text("My Folders").font(.subheadline).foregroundStyle(.secondary)
                            .padding(.leading, 8).accessibilityAddTraits(.isHeader)
                        VStack(spacing: 0) {
                            ForEach(folderTree, id: \.0.id) { f, depth in
                                folderRow(f, depth: depth).id("folder:" + f.id)
                                if f.id != folderTree.last?.0.id {
                                    Divider().padding(.leading, 44)
                                }
                            }
                            if folders.isEmpty {
                                Button { folderName = ""; newFolderParent = .some(nil) } label: {
                                    Label("New Folder…", systemImage: "folder.badge.plus")
                                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                        .padding(.horizontal, 8).contentShape(.rect)
                                }.buttonStyle(NotesHomeRowButtonStyle()).foregroundStyle(.secondary)
                            }
                        }
                        .scrollTargetLayout()
                        .padding(4)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))
                    }

                    if !recent.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Recently Edited").font(.subheadline).foregroundStyle(.secondary)
                                .padding(.leading, 8).accessibilityAddTraits(.isHeader).id("home:recent")
                            VStack(spacing: 0) {
                                ForEach(recent) { note in
                                    noteRow(note).id("note:" + note.id)
                                    if note.id != recent.last?.id { Divider().padding(.leading, 8) }
                                }
                            }
                            .scrollTargetLayout()
                            .padding(4)
                            .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))
                        }
                    }

                    locationRow("trash", "Trash", "trash", trash.count).id("home:location:trash")
                        .padding(4)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))
                }
                .scrollTargetLayout()
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, notesDock == nil ? 32 : 0)
            }
            .contentMargins(.bottom, notesDockClearance, for: .scrollContent)
            .scrollDismissesKeyboard(.interactively)
            .background(Color(uiColor: .systemGroupedBackground))
            .scrollPosition(id: $visibleHomeRow, anchor: .top)
            .onScrollPhaseChange { old, new in
                guard old != .idle, new == .idle, let visit, folderViewportVisit == visit,
                      restoredHomeVisit == visit, let visibleHomeRow else { return }
                app.notesFolderPositions[tabId, default: [:]][visit.context] = visibleHomeRow
            }
            .task(id: visit) { await restoreHomeViewport(visit, proxy: proxy) }
        }
        #endif
    }

    private func restoreHomeViewport(_ visit: ViewportVisit<NotesFolderScrollContext>?, proxy: ScrollViewProxy) async {
        guard let visit, !Task.isCancelled, folderViewportVisit == visit else { return }
        restoredHomeVisit = nil
        visibleHomeRow = nil
        await Task.yield()
        guard !Task.isCancelled, folderViewportVisit == visit else { return }
        if let saved = app.notesFolderPositions[tabId]?[visit.context], let home = visibleSnapshot?.home {
            proxy.scrollTo(home.scrollTarget(for: saved), anchor: .top)
        }
        restoredHomeVisit = visit
    }

    private func moveNotes(_ ids: [String], to folder: String?) {
        guard ownsNotesHome else { return }
        guard let notes = app.notes else { app.userMessage = "The notes library is unavailable."; return }
        app.attempt("Couldn’t move the notes") {
            try notes.moveNotes(ids, to: folder)
            selectedNotes.subtract(ids)
        }
    }

    private func moveFolder(_ id: String, to parent: String?) {
        guard ownsNotesHome else { return }
        guard let notes = app.notes else { app.userMessage = "The notes library is unavailable."; return }
        app.attempt("Couldn’t move the folder") {
            if try !notes.setFolderParent(id, parent) {
                app.userMessage = "This folder can’t be moved there. Choose another destination."
            }
        }
    }

    private var expandedFolders: Set<String> {
        (try? JSONDecoder().decode(Set<String>.self, from: expandedFoldersData)) ?? []
    }

    private func toggleFolder(_ id: String) {
        var expanded = expandedFolders
        if !expanded.insert(id).inserted { expanded.remove(id) }
        if let data = try? JSONEncoder().encode(expanded) {
            withAnimation(.snappy(duration: 0.18)) { expandedFoldersData = data }
        }
    }

    func locationRow(_ loc: String, _ name: String, _ symbol: String, _ n: Int) -> some View {
        Button {
            if location == nil, browseOptions.query.isEmpty, !hasFilters {
                app.notesFolderPositions[tabId, default: [:]][folderScrollContext] = "home:location:" + loc
            }
            go(loc)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).frame(width: 28, height: 28).foregroundStyle(.tint)
                    .background(.tint.opacity(0.09), in: .rect(cornerRadius: 8))
                Text(name).fontWeight(.medium).frame(maxWidth: .infinity, alignment: .leading)
                Text("\(n)").foregroundStyle(.secondary).monospacedDigit()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .font(.body).multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 8)
            .contentShape(.rect)
        }
        .buttonStyle(NotesHomeRowButtonStyle())
        .accessibilityLabel("\(name), \(n) note\(n == 1 ? "" : "s")")
    }

    func folderRow(_ f: NoteFolder, depth: Int) -> some View {
        let hasChildren = visibleSnapshot?.home.parents.contains(f.id) == true
        let expanded = expandedFolders.contains(f.id)
        return HStack(spacing: 0) {
            if hasChildren {
                Button { toggleFolder(f.id) } label: {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(.interactivePlain)
                .accessibilityLabel("\(expanded ? "Collapse" : "Expand") \(f.name)")
                .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            } else if depth > 0 { Color.clear.frame(width: 44).accessibilityHidden(true) }
        Button {
            guard ownsNotesHome else { return }
            if location == nil, browseOptions.query.isEmpty, !hasFilters {
                app.notesFolderPositions[tabId, default: [:]][folderScrollContext] = "folder:" + f.id
            }
            go(f.id)
            var options = browseOptions
            options.query = ""
            setBrowseOptions(options)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "folder").frame(width: 20).foregroundStyle(.tint)
                Text(f.name).frame(maxWidth: .infinity, alignment: .leading)
                Text("\(count(f.id))").foregroundStyle(.secondary).monospacedDigit()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .font(.body).multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 8)
            .contentShape(.rect)
        }
        .buttonStyle(NotesHomeRowButtonStyle())
        }
        .padding(.leading, CGFloat(depth) * 16)
        .contextMenu {
            Button("New Note Here") { createNote(in: f.id) }
            Button("New Subfolder…") { folderName = ""; newFolderParent = .some(f.id) }
            Button("Rename…") { folderName = f.name; renamingFolder = f }
            Menu("Move to") {
                Button("Top Level") { moveFolder(f.id, to: nil) }.disabled(f.parentId == nil)
                ForEach(NoteFolder.rows(folders, excluding: f.id), id: \.0.id) { o, depth in
                    Button(String(repeating: "  ", count: min(depth, 8)) + o.name) { moveFolder(f.id, to: o.id) }
                        .disabled(f.parentId == o.id)
                }
            }
            Divider()
            Button("Delete…", role: .destructive) { deletingFolder = f }
        }
    }

    // MARK: folder view

    var here: [NoteListRow] {
        switch location {
        case "all": return notes
        case let l? where l.hasPrefix("sys:"): let k = String(l.dropFirst(4)); return notes.filter { $0.folderId == nil && $0.systemFolder == k }
        case let l?: return notes.filter { $0.folderId == l }
        default: return []
        }
    }

    func sorted(_ ns: [NoteListRow]) -> [NoteListRow] {
        switch sort {
        case "entry": return DailyNotePreferences.orderedByDay(ns)
        case "name": return ns.sorted { $0.displayTitle.localizedCaseInsensitiveCompare($1.displayTitle) == .orderedAscending }
        case "created": return ns.sorted { $0.createdAt > $1.createdAt }
        default: return ns.sorted { $0.updatedAt > $1.updatedAt }
        }
    }

    struct NoteSection: Identifiable { var id: String; var title: String; var notes: [NoteListRow] }

    var sections: [NoteSection] {
        let ns = here.filter(passesFilters)
        var out: [NoteSection] = []
        let pinned = sorted(ns.filter(\.pinned))
        if !pinned.isEmpty { out.append(NoteSection(id: "pinned", title: "Pinned", notes: pinned)) }
        let rest = ns.filter { !$0.pinned }
        func bucket(_ key: (NoteListRow) -> (String, String)) {
            var order: [String] = [], map: [String: (String, [NoteListRow])] = [:]
            for n in sorted(rest) { let (id, t) = key(n); if map[id] == nil { order.append(id); map[id] = (t, []) }; map[id]!.1.append(n) }
            out += order.map { NoteSection(id: $0, title: map[$0]!.0, notes: map[$0]!.1) }
        }
        switch grouping {
        case "status": bucket { n in Self.statuses.first { $0.id == n.status }.map { ($0.id, $0.label) } ?? ("none", "No Status") }
        case "folder": bucket { n in n.folderId.flatMap { id in folders.first { $0.id == id } }.map { ($0.id, $0.name) } ?? ("none", "No Folder") }
        case "type": bucket { n in n.systemFolder == "daily" ? ("daily", "Daily") : n.verseRef != nil ? ("verse", "Scripture") : ("topic", "Topic") }
        default:
            if sort == "name" { if !rest.isEmpty { out.append(NoteSection(id: "notes", title: "Notes", notes: sorted(rest))) } }
            else if sort == "entry" { bucket(DailyNotePreferences.monthSection) }
            else { bucket { n in Self.recency(sort == "created" ? n.createdAt : n.updatedAt) } }
        }
        return out
    }

    /// noteRecency.ts `recencySectionOf`.
    static func recency(_ ms: Int64) -> (String, String) {
        let cal = Calendar.current
        let d = Date(timeIntervalSince1970: Double(ms) / 1000)
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: Date())).day ?? 0
        if days <= 0 { return ("today", "Today") }
        if days <= 7 { return ("prev7", "Previous 7 Days") }
        if days <= 30 { return ("prev30", "Previous 30 Days") }
        let sameYear = cal.component(.year, from: d) == cal.component(.year, from: Date())
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate(sameYear ? "MMMM" : "MMMM yyyy")
        let c = cal.dateComponents([.year, .month], from: d)
        return (String(format: "m-%04d-%02d", c.year ?? 0, c.month ?? 0), f.string(from: d))
    }

    private var folderScrollContext: NotesFolderScrollContext {
        NotesFolderScrollContext(location: location, sort: sort, grouping: grouping, layout: layout,
                                 type: browseOptions.typeFilter.rawValue, status: browseOptions.statusFilter)
    }

    private var folderViewportVisit: ViewportVisit<NotesFolderScrollContext>? {
        guard loadedNotes, ownsNotesHome, location != "trash", !showsSearchList else { return nil }
        return ViewportVisit(context: folderScrollContext, searchSeed: app.notesSearchSeed, revision: browseVisitRevision)
    }

    var folderView: some View {
        let context = folderScrollContext
        let visit = folderViewportVisit
        let subs = isUserFolder ? folders.filter { $0.parentId == location } : []
        let visibleSections = sections
        let folderNotes = visibleSections.flatMap(\.notes)
        let statusIDs = Set(Self.statuses.map(\.id))
        let boardNotes = layout == "board" ? folderNotes.filter { $0.status.map(statusIDs.contains) ?? false } : []
        let visibleNotes = layout == "board" ? boardNotes : folderNotes
        let expandedNotes = layout == "board" ? boardNotes
            : visibleSections.filter { !isSectionCollapsed("notes:" + $0.id) }.flatMap(\.notes)
        let visibleCount = visibleNotes.count
        return GeometryReader { geometry in
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Text("\(visibleCount) note\(visibleCount == 1 ? "" : "s")\(subs.isEmpty ? "" : " · \(subs.count) folder\(subs.count == 1 ? "" : "s")")")
                        .font(.callout).foregroundStyle(.secondary)
                        .padding(.vertical, 8)
                    if location == "sys:daily" {
                        DailyNotesMonth(displayedDate: browseBinding(\.dailyDate), noteDates: Set(notes.filter {
                            $0.type == "daily" || $0.type == "journal" || $0.title.hasPrefix("Daily — ") || $0.title.hasPrefix("Journal — ")
                        }
                            .compactMap { NotesService.dailyDateKey($0.title) }), chooseDate: { month in
                                newDailyDate = month
                                choosingDailyDate = true
                            }, openDay: openDay)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if !subs.isEmpty {
                        collapsibleSectionHeading("Folders", id: "subfolders", count: subs.count)
                        if !isSectionCollapsed("subfolders") {
                            ForEach(NoteFolder.rows(folders, under: location, expanded: expandedFolders), id: \.0.id) { folder, depth in
                                folderRow(folder, depth: depth).padding(.vertical, 6).id("folder:" + folder.id)
                            }
                        }
                    }
                    if layout == "board" {
                        if !boardNotes.isEmpty { statusBoard(boardNotes) }
                    } else {
                        ForEach(visibleSections) { section in
                            collapsibleSectionHeading(section.title, id: "notes:" + section.id, count: section.notes.count,
                                                      selectedCount: section.notes.filter { selectedNotes.contains($0.id) }.count)
                            if !isSectionCollapsed("notes:" + section.id) { noteCollection(section.notes) }
                        }
                    }
                    if loadedNotes && layout == "board" && boardNotes.isEmpty && !folderNotes.isEmpty {
                        ContentUnavailableView {
                            Label("No notes with a status", systemImage: "rectangle.split.3x1")
                        } description: {
                            Text("Set a note’s status in List or Gallery to show it on the board.")
                        } actions: {
                            Button("Show List") { layout = "list" }
                        }
                        .frame(maxWidth: .infinity, minHeight: max(220, geometry.size.height - 36))
                    } else if loadedNotes && visibleCount == 0 && hasFilters {
                        ContentUnavailableView("No matching notes", systemImage: "line.3.horizontal.decrease.circle")
                            .frame(maxWidth: .infinity, minHeight: subs.isEmpty ? max(0, geometry.size.height - 36 - (location == "sys:daily" ? 56 : 0)) : 220)
                    } else if loadedNotes && visibleCount == 0 && location == "sys:daily" {
                        Text("Choose a day to start a daily note.")
                            .font(.callout).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
                    } else if loadedNotes && visibleCount == 0 {
                        ContentUnavailableView {
                            Label("No notes here", systemImage: "note.text")
                        } actions: { Button("New Note") { newNoteHere() } }
                        .frame(maxWidth: .infinity, minHeight: subs.isEmpty ? max(0, geometry.size.height - 36 - (location == "sys:daily" ? 56 : 0)) : 220)
                    }
                }
                .padding(.horizontal, 16)
                .scrollTargetLayout()
            }
            #if os(iOS)
            .contentMargins(.bottom, notesDockClearance, for: .scrollContent)
            .scrollDismissesKeyboard(.interactively)
            .overlay(alignment: .bottom) { floatingBulkBar(visibleNotes, selectable: expandedNotes) }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if notesDock == nil, selecting { bulkBar(visibleNotes, selectable: expandedNotes) }
            }
            #else
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if selecting { bulkBar(visibleNotes, selectable: expandedNotes) }
            }
            #endif
            .scrollPosition(id: $visibleFolderRow, anchor: .top)
            .task(id: visit) {
                guard let visit, !Task.isCancelled, folderViewportVisit == visit else { return }
                restoredFolderVisit = nil
                visibleFolderRow = nil
                await Task.yield()
                guard !Task.isCancelled, folderViewportVisit == visit else { return }
                if let saved = app.notesFolderPositions[tabId]?[context] {
                    let collapsedSection = visibleSections.first { section in
                        layout != "board" && isSectionCollapsed("notes:" + section.id) && section.notes.contains { "note:" + $0.id == saved }
                    }
                    let hiddenFolder = isSectionCollapsed("subfolders") && subs.contains { "folder:" + $0.id == saved }
                    let target = collapsedSection.map { sectionAnchor("notes:" + $0.id) }
                        ?? (hiddenFolder ? sectionAnchor("subfolders") : saved)
                    proxy.scrollTo(target, anchor: .top)
                }
                restoredFolderVisit = visit
            }
            .onScrollPhaseChange { old, new in
                guard old != .idle, new == .idle, let visit, folderViewportVisit == visit,
                      restoredFolderVisit == visit, let visibleFolderRow else { return }
                app.notesFolderPositions[tabId, default: [:]][context] = visibleFolderRow
            }
        }
        }
        .id(context)
        .onChange(of: layout) { _, _ in selectedNotes = [] }
        #if os(macOS)
        .background(Color(nsColor: .windowBackgroundColor))
        #endif
    }

    /// Device-local disclosure state, independent for each folder and grouping. Missing keys are expanded.
    private var collapsedSectionKeys: Set<String> {
        (try? JSONDecoder().decode(Set<String>.self, from: collapsedSectionsData)) ?? []
    }

    private func sectionKey(_ id: String) -> String {
        // Encode components so folder IDs cannot collide with grouping or section IDs.
        let data = (try? JSONEncoder().encode([location ?? "", grouping, id])) ?? Data()
        return data.base64EncodedString()
    }

    private func sectionAnchor(_ id: String) -> String { "section:" + id }

    private func isSectionCollapsed(_ id: String) -> Bool {
        collapsedSectionKeys.contains(sectionKey(id))
    }

    private func collapsibleSectionHeading(_ title: String, id: String, count: Int, selectedCount: Int = 0) -> some View {
        let collapsed = isSectionCollapsed(id)
        return Button {
            var keys = collapsedSectionKeys
            let key = sectionKey(id)
            if collapsed { keys.remove(key) } else { keys.insert(key) }
            if let data = try? JSONEncoder().encode(keys) {
                withAnimation(.snappy) { collapsedSectionsData = data }
            }
        } label: {
            HStack(spacing: 6) {
                Text(title).font(.headline).foregroundStyle(.primary)
                Text("\(count)").monospacedDigit()
                Spacer(minLength: 8)
                if selecting && selectedCount > 0 {
                    Text("\(selectedCount) selected").monospacedDigit()
                }
                Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                    .font(.caption2.weight(.semibold))
            }
            .font(.subheadline).foregroundStyle(.secondary)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.interactivePlain)
        .id(sectionAnchor(id))
        .accessibilityLabel("\(title), \(count)\(selectedCount > 0 ? ", \(selectedCount) selected" : "")")
        .accessibilityValue(collapsed ? "Collapsed" : "Expanded")
        .accessibilityHint(collapsed ? "Expand section" : "Collapse section")
        .accessibilityAddTraits(.isHeader)
    }

    private func folderSectionHeading(_ title: String) -> some View {
        Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.top, 10).padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: rows

    private func preview(_ note: NoteListRow) -> AttributedString {
        let lead = NotePreviewWindow.source(note.lead, terms: [])
        return notePreviewExcerpt(lead, limit: 240, skippingFirstLineMatching: note.title)
    }

    private func searchExcerpt(_ row: NoteListRow) -> some View {
        let search = searchRequest
        return ListSearchExcerpt(row: row, request: .init(key: row.key, query: search.text,
                                                         mode: search.mode, revision: search.revision),
                                 reader: app.studyNoteReader)
    }

    static func dateLabel(_ ms: Int64) -> String {
        let d = Date(timeIntervalSince1970: Double(ms) / 1000)
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: Date())).day ?? 0
        if days <= 0 { return d.formatted(date: .omitted, time: .shortened) }
        if days <= 6 { return d.formatted(.dateTime.weekday(.wide)) }
        return d.formatted(date: .numeric, time: .omitted)
    }

    @ViewBuilder private var viewOptions: some View {
        Picker("Layout", selection: $layout) {
            Label("List", systemImage: "list.bullet").tag("list")
            Label("Gallery", systemImage: "square.grid.2x2").tag("gallery")
            Label("Board", systemImage: "rectangle.split.3x1").tag("board")
        }
        .pickerStyle(.menu)
        Picker("Sort", selection: sortsDailyEntries ? $dailySort : $generalSort) {
            if sortsDailyEntries { Text("Entry Date").tag("entry") }
            Text("Date Edited").tag("modified")
            Text("Date Created").tag("created")
            Text("Title").tag("name")
        }
        .pickerStyle(.menu)
        Picker("Group", selection: $grouping) { Text("By Date").tag("none"); Text("By Status").tag("status"); Text("By Folder").tag("folder"); Text("By Type").tag("type") }
            .pickerStyle(.menu)
    }

    /// A daily note reads as its long date ("Sabbath, November 14, 2026"); others use their title.
    static func rowTitle(_ n: Note) -> String {
        noteListTitle(title: n.title, type: n.type, folder: NotesService.systemFolder(n))
    }

    static func rowTitle(_ n: NoteListRow) -> String {
        noteListTitle(title: n.title, type: n.type, folder: n.systemFolder)
    }

    private static func noteTitle(_ note: NoteListRow) -> some View {
        HStack(spacing: 6) {
            if let icon = note.icon { Text(icon).accessibilityHidden(true) }
            Text(notePreviewTitle(rowTitle(note)))
        }
    }

    /// Floating actions for the selected notes.
    func bulkBar(_ visible: [NoteListRow], selectable: [NoteListRow]? = nil) -> some View {
        let selectableIDs = Set((selectable ?? visible).map(\.id))
        let allSelected = !selectableIDs.isEmpty && selectableIDs.isSubset(of: selectedNotes)
        let ids = visible.map(\.id).filter(selectedNotes.contains)
        let allPinned = !ids.isEmpty && visible.filter { selectedNotes.contains($0.id) }.allSatisfy(\.pinned)
        return HStack(spacing: 14) {
            Button(allSelected || (selectableIDs.isEmpty && !ids.isEmpty) ? "Deselect All"
                   : selectableIDs.count == visible.count ? "Select All" : "Select Visible") {
                if allSelected || (selectableIDs.isEmpty && !ids.isEmpty) { selectedNotes = [] }
                else { selectedNotes.formUnion(selectableIDs) }
            }
            .disabled(selectableIDs.isEmpty && ids.isEmpty)
            Text("\(ids.count) selected").font(.callout).foregroundStyle(.secondary).monospacedDigit()
            Spacer(minLength: 8)
            Button(allPinned ? "Unpin" : "Pin", systemImage: allPinned ? "pin.slash" : "pin") {
                app.attempt("Couldn’t change pins") { for id in ids { try app.notes?.setPinned(id, !allPinned) } }
                selectedNotes = []
            }
            .disabled(ids.isEmpty)
            Menu {
                Button("No Folder") { moveNotes(ids, to: nil) }
                ForEach(NoteFolder.rows(folders), id: \.0.id) { f, d in
                    Button(String(repeating: "  ", count: min(d, 8)) + f.name) { moveNotes(ids, to: f.id) }
                }
            } label: { Label("Move", systemImage: "folder") }
            .disabled(ids.isEmpty)
            let chosen = visible.filter { selectedNotes.contains($0.id) }
            let shareTitle = chosen.count == 1 ? chosen.first.map(Self.rowTitle) ?? "Note" : "\(chosen.count) Notes"
            ShareLink(item: SharedListNotes(reader: app.studyNoteReader, keys: chosen.map(\.key), useDailyTitles: true),
                      preview: SharePreview(shareTitle)) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            .disabled(ids.isEmpty)
            Button("Move to Trash", systemImage: "trash", role: .destructive) {
                requestTrash(chosen)
            }
            .disabled(ids.isEmpty)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.interactivePlain)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .glassEffectCompat(interactive: true)
        .padding(.horizontal, 16).padding(.bottom, 10)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var galleryColumns: [GridItem] {
        #if os(macOS)
        [GridItem(.adaptive(minimum: 220), spacing: 14, alignment: .top)]
        #else
        [GridItem(.adaptive(minimum: 150), spacing: 14, alignment: .top)]
        #endif
    }

    /// Original NotesBoardView: a kanban lane per status (canonical order/colours); notes without a
    /// status stay off the board; dropping a card on another lane sets its status.
    private func statusBoard(_ notes: [NoteListRow]) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(Self.statuses, id: \.id) { status in
                    let lane = notes.filter { $0.status == status.id }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Circle().fill(status.color).frame(width: 8, height: 8)
                            Text(status.label).font(.subheadline.weight(.semibold))
                            Text("\(lane.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                        if lane.isEmpty {
                            Text("Drop notes here").font(.caption).foregroundStyle(.tertiary)
                                .frame(maxWidth: .infinity, minHeight: 60)
                                .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 10))
                        }
                        ForEach(lane) { note in
                            Group {
                                if selecting { noteRow(note, gallery: true) }
                                else { noteRow(note, gallery: true).draggable(note.id) }
                            }
                            .id("note:" + note.id)
                        }
                    }
                    .frame(width: Self.boardLaneWidth, alignment: .top)
                    .padding(8)
                    .background(boardTarget == status.id ? Color.accentColor.opacity(0.12) : .clear, in: .rect(cornerRadius: 12))
                    .dropDestination(for: String.self) { ids, _ in
                        guard !selecting, let store = app.notes else { return false }
                        let moving = Set(ids).intersection(notes.lazy.filter { $0.status != status.id }.map(\.id))
                        guard !moving.isEmpty else { return false }
                        var moved = false
                        app.attempt("Couldn’t update the note status") {
                            for id in moving {
                                _ = try store.update(id, .init(status: .some(status.id)))
                                moved = true
                            }
                        }
                        return moved
                    } isTargeted: { boardTarget = $0 ? status.id : (boardTarget == status.id ? nil : boardTarget) }
                }
            }
            .padding(.vertical, 8)
        }
        .scrollTargetLayout()
    }

    #if os(macOS)
    static let boardLaneWidth: CGFloat = 240
    #else
    static let boardLaneWidth: CGFloat = 200
    #endif

    @ViewBuilder private func noteCollection(_ notes: [NoteListRow], searchPosition: SearchPosition? = nil) -> some View {
        if layout == "gallery" {
            LazyVGrid(columns: galleryColumns, alignment: .leading, spacing: 14) {
                ForEach(notes) { note in
                    noteRow(note, searchPosition: searchPosition, gallery: true)
                        .id(searchPosition == nil ? "note:" + note.id : note.id)
                }
            }
            .scrollTargetLayout()
            .padding(.vertical, 8)
        } else {
            ForEach(notes) { note in
                noteRow(note, searchPosition: searchPosition)
                    .padding(.vertical, 8)
                    .overlay(alignment: .bottom) { Divider() }
                    .id(searchPosition == nil ? "note:" + note.id : note.id)
            }
        }
    }

    private func noteCard(_ n: NoteListRow) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 6) {
                Self.noteTitle(n).font(.headline).lineLimit(2)
                Spacer(minLength: 0)
                if selecting {
                    Image(systemName: selectedNotes.contains(n.id) ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selectedNotes.contains(n.id) ? Color.accentColor : Color.secondary)
                        .accessibilityHidden(true)
                } else if n.pinned {
                    Image(systemName: "pin.fill").font(.caption).foregroundStyle(.orange)
                }
            }
            if searchRequest.text.isEmpty {
                MarkdownText(n.lead, maxBlocks: 5, interactive: false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(String(notePreviewExcerpt(n.lead, limit: 400).characters))
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(height: 88, alignment: .topLeading)
                    .clipped()
            } else {
                searchExcerpt(n)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .lineLimit(4).frame(maxWidth: .infinity, alignment: .topLeading)
            }
            Spacer(minLength: 0)
            if let status = Self.statuses.first(where: { $0.id == n.status }) {
                Text(status.label).font(.caption.weight(.medium)).foregroundStyle(status.color)
            }
            if location == "all" || location == nil || !browseOptions.query.isEmpty,
               let folder = n.folderId.flatMap({ id in folders.first { $0.id == id } }) {
                Label(folder.name, systemImage: "folder").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            if sort != "entry" {
                Text(Self.dateLabel(sort == "created" ? n.createdAt : n.updatedAt))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 210, alignment: .topLeading)
        .background(.background, in: .rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(selecting && selectedNotes.contains(n.id) ? Color.accentColor : Color.secondary.opacity(0.2), lineWidth: 1) }
        .contentShape(.rect(cornerRadius: 12))
    }

    #if os(iOS)
    private struct NoteActionIdentity: Hashable {
        let id: String
        let pinned: Bool
        let status: String?
        let folderId: String?
        let updatedAt: Int64

        init(_ note: NoteListRow) {
            id = note.id
            pinned = note.pinned
            status = note.status
            folderId = note.folderId
            updatedAt = note.updatedAt
        }
    }
    #endif

    func noteRow(_ n: NoteListRow, searchPosition: SearchPosition? = nil, gallery: Bool = false, continuation: Bool = false) -> some View {
        Button {
            if selecting {
                withAnimation(.snappy(duration: 0.2)) {
                    if selectedNotes.contains(n.id) { selectedNotes.remove(n.id) } else { selectedNotes.insert(n.id) }
                }
                return
            }
            openNoteFromList(n, searchPosition: searchPosition)
        } label: {
            if continuation {
                writingLabel(n)
            } else if gallery {
                noteCard(n)
            } else {
                HStack(spacing: 12) {
                    if selecting {
                        Image(systemName: selectedNotes.contains(n.id) ? "checkmark.circle.fill" : "circle")
                            .font(.title3).foregroundStyle(selectedNotes.contains(n.id) ? Color.accentColor : Color.secondary)
                            .transition(.move(edge: .leading).combined(with: .opacity))
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            if n.pinned { Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.orange) }
                            Self.noteTitle(n).font(.headline).lineLimit(sort == "entry" ? 2 : 1)
                            Spacer(minLength: 4)
                            if sort != "entry" {
                                Text(Self.dateLabel(sort == "created" ? n.createdAt : n.updatedAt))
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            if let st = Self.statuses.first(where: { $0.id == n.status }) {
                                Text(st.label).font(.caption2.weight(.medium)).foregroundStyle(st.color).padding(.horizontal, 6).padding(.vertical, 1).background(st.color.opacity(0.15), in: .capsule)
                            }
                        }
                        if searchRequest.text.isEmpty {
                            let snippet = preview(n)
                            if !snippet.characters.isEmpty {
                                Text(snippet).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                            }
                        } else {
                            searchExcerpt(n).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                        }
                        if location == "all" || location == nil || !browseOptions.query.isEmpty, let f = n.folderId.flatMap({ id in folders.first { $0.id == id } }) {
                            Label(f.name, systemImage: "folder").font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.horizontal, 8)
                .contentShape(.rect)
            }
        }
        .multilineTextAlignment(.leading)
        .buttonStyle(NotesHomeRowButtonStyle())
        .accessibilityAddTraits(selecting && selectedNotes.contains(n.id) ? .isSelected : [])
        #if os(iOS)
        // Long-press peeks at the note (original NotePeek) above the actions.
        .contextMenu { noteMenu(n, searchPosition: searchPosition) } preview: { notePeek(n) }
        #else
        .contextMenu { noteMenu(n, searchPosition: searchPosition) }
        #endif
        #if os(iOS)
        .swipeActions(edge: .leading) { Button(n.pinned ? "Unpin" : "Pin to Sticky Notes") { app.attempt("Couldn’t change the pin") { try app.notes?.setPinned(n.id, !n.pinned) } }.tint(.orange) }
        .swipeActions(edge: .trailing) { Button("Delete", role: .destructive) { requestTrash([n]) } }
        // UIKit can retain old action closures when it reuses the row. Rebuild the action host
        // when this note changes while leaving the caller's scroll target ID stable.
        .id(NoteActionIdentity(n))
        #endif
    }

    #if os(iOS)
    func notePeek(_ n: NoteListRow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Self.noteTitle(n).font(.headline)
            Text(Self.dateLabel(n.updatedAt)).font(.caption).foregroundStyle(.secondary)
            Divider()
            if !n.hasWriting {
                Text("Empty note")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    ListLongPressPreview(row: n, reader: app.studyNoteReader)
                        .font(.callout)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(16)
        .frame(width: 320, height: 240, alignment: .topLeading)
        // UIKit hosts context-menu previews outside the note list's tree.
        // Carry the model explicitly for asynchronous rich reference cards.
        .environment(app)
    }
    #endif

    private func openNoteFromList(_ note: NoteListRow, searchPosition: SearchPosition?, newTab: Bool = false) {
        guard ownsNotesHome else { return }
        if let searchPosition {
            app.notesSearchReturnRows[tabId, default: [:]][searchPosition] = note.id
        } else {
            app.notesFolderPositions[tabId, default: [:]][folderScrollContext] = "note:" + note.id
        }
        #if os(macOS)
        if note.pinned && !newTab { openStickyWindow.sticky(app, noteID: note.id); return }
        #endif
        guard app.mayChangePane() else { return }
        let search = searchPosition.map { searchRequest(for: $0.options) }
        app.openNote(note.id, newTab: newTab, fromList: tabId, intent: newTab ? .newTab : .currentTab,
                     matching: search?.text, phrase: search?.mode == .phrase)
    }

    @ViewBuilder func noteMenu(_ n: NoteListRow, searchPosition: SearchPosition?) -> some View {
        Button("Open") { openNoteFromList(n, searchPosition: searchPosition) }
        Button("Open in New Tab", systemImage: "plus.square.on.square") {
            openNoteFromList(n, searchPosition: searchPosition, newTab: true)
        }
        Menu {
            ShareLink(item: SharedListNotes(reader: app.studyNoteReader, keys: [n.key]),
                      subject: Text(n.displayTitle), preview: SharePreview(Self.rowTitle(n))) {
                Label("Share…", systemImage: "square.and.arrow.up")
            }
            Button("Print…", systemImage: "printer") {
                guard let source = try? app.notes?.document(n.key) else {
                    app.userMessage = "This note changed or is unavailable. Open it again before printing."
                    return
                }
                let document = NotePresentationDocument(note: source)
                printNote(title: Self.rowTitle(source), body: document.body, preface: document.preface)
            }
            Button("Export as Markdown…", systemImage: "arrow.down.document") { app.exportNote(n.id) }
        } label: {
            Label("Share", systemImage: "square.and.arrow.up")
        }
        Divider()
        Button(n.pinned ? "Unpin" : "Pin to Sticky Notes") { app.attempt("Couldn’t change the pin") { try app.notes?.setPinned(n.id, !n.pinned) } }
        if n.systemFolder == nil || n.folderId != nil {
            Menu("Move to Folder") {
                Button("No Folder") { moveNotes([n.id], to: nil) }.disabled(n.folderId == nil)
                ForEach(NoteFolder.rows(folders), id: \.0.id) { f, d in
                    Button(String(repeating: "  ", count: min(d, 8)) + f.name) { moveNotes([n.id], to: f.id) }
                        .disabled(n.folderId == f.id)
                }
            }
        }
        Menu("Status") {
            Button("None") { _ = try? app.notes?.update(n.id, .init(status: .some(""))) }
            ForEach(Self.statuses, id: \.id) { s in Button(s.label) { _ = try? app.notes?.update(n.id, .init(status: .some(s.id))) } }
        }
        Button("Duplicate") {
            app.attempt("Couldn’t duplicate the note") { _ = try app.notes?.duplicate(n.id) }
        }
        Divider()
        Button("Move to Trash", role: .destructive) { requestTrash([n]) }
    }

    private func requestTrash(_ chosen: [NoteListRow]) {
        guard !chosen.isEmpty else { return }
        let ids = chosen.map(\.id)
        if app.confirmNoteDelete {
            // Clipping can hide an entire image. Keep the exact legacy deletion
            // rule for a real document, even if its leading excerpt is blank.
            guard let service = app.notes else { app.userMessage = "The notes library is unavailable."; return }
            do {
                if try chosen.contains(where: {
                    !JSText.trim(NoteBrowsePreview.source(for: try service.document($0.key))).isEmpty
                }) {
                    pendingTrash = ids
                    return
                }
            } catch {
                app.userMessage = "A note changed or is unavailable. Select it again before moving it to Trash."
                return
            }
        }
        moveToTrash(ids)
    }

    private func moveToTrash(_ ids: [String]) {
        app.attempt("Couldn’t move the notes to Trash") {
            for id in ids {
                try app.notes?.delete(id)
                selectedNotes.remove(id)
            }
        }
    }

    // MARK: trash

    var trashList: some View {
        List {
            if trash.isEmpty { ContentUnavailableView("Trash is empty", systemImage: "trash") }
            else {
                Section {
                    Button("Empty Trash…", role: .destructive) { confirmEmptyTrash = true }
                } footer: { Text("Restored notes go back to their folder, or to the top level if the folder is gone.") }
                ForEach(trash) { n in
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Self.noteTitle(n).font(.body.weight(.semibold))
                            Text("Deleted \(n.deletedAt.map { Self.dateLabel($0) } ?? "")").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        // A visible Restore (swipe and long-press were the only ways before; CC-07 / A15).
                        Button("Restore") { app.attempt("Couldn’t restore the note") { try app.notes?.restore(n.id) } }
                            .buttonStyle(.bordered).controlSize(.small)
                            .accessibilityLabel("Restore \(Self.rowTitle(n))")
                    }
                    .contextMenu {
                        Button("Restore") { app.attempt("Couldn’t restore the note") { try app.notes?.restore(n.id) } }
                        Button("Delete Permanently…", role: .destructive) { pendingPurge = n }
                    }
                    #if os(iOS)
                    .swipeActions(edge: .leading) { Button("Restore") { app.attempt("Couldn’t restore the note") { try app.notes?.restore(n.id) } }.tint(.blue) }
                    .swipeActions(edge: .trailing) { Button("Delete", role: .destructive) { pendingPurge = n } }
                    #endif
                }
            }
        }
        #if os(iOS)
        .contentMargins(.bottom, notesDockClearance, for: .scrollContent)
        #endif
    }
}

/// Fetch the full records only when the system actually requests a share.
/// A clipped preview can never be exported. Preserve the visible row order.
private struct SharedListNotes: Transferable {
    let reader: StudyNoteReader?
    let keys: [NoteListKey]
    var useDailyTitles = false

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .utf8PlainText) { request in
            guard let reader = request.reader else { throw NoteListError.changed }
            let text = try await reader.shareText(request.keys) { note in
                noteReadableShareText(note: note, title: request.useDailyTitles ? noteListTitle(
                    title: note.title, type: note.type, folder: NotesService.systemFolder(note)
                ) : nil)
            }
            return Data(text.utf8)
        }
    }
}

private func noteListTitle(title: String, type: String, folder: String?) -> String {
    if type == "daily" || type == "journal" || folder == "daily",
       let key = NotesService.dailyDateKey(title),
       let long = NotesService.dailyDisplayTitle(key) { return long }
    return title.isEmpty ? "Untitled" : title
}

/// A distant match can be well beyond the list's leading excerpt. Only visible
/// rows ask the read-only service for the same short windows as Go and ⌘K.
private struct ListSearchExcerpt: View {
    struct Request: Equatable {
        let key: NoteListKey
        let query: String
        let mode: NotesWordMode
        let revision: Int
    }

    let row: NoteListRow
    let request: Request
    let reader: StudyNoteReader?
    @State private var result: (request: Request, excerpt: AttributedString)?

    var body: some View {
        let read = request
        let terms = NotePreviewWindow.terms(read.query, phrase: read.mode == .phrase)
        if row.clipped || row.type == "idiom" {
            Group {
                if let result, result.request == read {
                    if !result.excerpt.characters.isEmpty { Text(result.excerpt) }
                } else {
                    Text(" ").accessibilityHidden(true)
                }
            }
            .task(id: read) {
                guard result?.request != read else { return }
                let preview = try? await reader?.searchPreview(read.key, terms: terms)
                guard !Task.isCancelled else { return }
                let excerpt = preview.map {
                    NoteSearchSnippet($0, title: row.title, query: read.query, mode: read.mode, terms: terms).row
                } ?? AttributedString()
                result = (read, excerpt)
            }
        } else {
            let preview = QuickNotePreview(singleSource: row.lead, terms: terms)
            let snippet = NoteSearchSnippet(preview, title: row.title, query: read.query, mode: read.mode, terms: terms).row
            if !snippet.characters.isEmpty { Text(snippet) }
        }
    }
}

#if os(iOS)
private struct ListLongPressPreview: View {
    let row: NoteListRow
    let reader: StudyNoteReader?
    @State private var source: (key: NoteListKey, text: String)?

    var body: some View {
        let text = source?.key == row.key ? source?.text ?? row.lead : row.lead
        RichNotePreview(source: text, textId: row.textId, identity: row.id, maxBlocks: 16)
            .task(id: row.key) {
                guard row.clipped, let text = try? await reader?.previewSource(row.key), !Task.isCancelled else { return }
                source = (row.key, text)
            }
    }
}
#endif

/// Rectangular glass belongs to a group, while rows retain one consistent hover target.
private struct NotesHomeGlassSurface: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        #if os(macOS)
        if #available(macOS 26.0, *) {
            content.padding(10)
                .glassEffect(.regular, in: .rect(cornerRadius: 16))
        } else {
            content.padding(10)
                .background(.regularMaterial, in: .rect(cornerRadius: 16))
        }
        #else
        content
        #endif
    }
}

private struct NotesHomeRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration)
    }

    private struct Row: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isSecondaryStudyPane) private var readingPane
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    #if os(macOS)
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.primary.opacity(configuration.isPressed ? 0.10 : hovering ? 0.055 : 0))
                    #else
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.primary.opacity(configuration.isPressed ? 0.08 : 0))
                    #endif
                }
                #if os(macOS)
                .onHover { hovering = $0 }
                .clickableCursor()
                #else
                .hoverEffect(.highlight, isEnabled: isEnabled)
                #endif
                .opacity(isEnabled || readingPane ? 1 : 0.45)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.12), value: hovering)
        }
    }
}

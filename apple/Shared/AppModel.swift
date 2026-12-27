import SwiftUI
import Foundation
import Observation
import OSLog
import CoreGraphics
import BereanCore
import BereanSQLite
import BereanStore
import BereanWorkspace
import BereanBible
import BereanReference
import BereanNotes
import BereanText
#if os(macOS)
import AppKit
#else
import UIKit
#endif

#if os(macOS)
@MainActor
protocol PresenterScrollReceiving: AnyObject {
    @discardableResult func scrollPresenter(_ input: PresenterRelativeScroll) -> Bool
}

/// A weak, process-only route to the actual audience viewport. No scroll input
/// is stored in tab state or delivered after a queued task/visit change.
@MainActor
struct PresenterScrollRoute {
    let tabID: String
    let edition: ChapterEdition
    weak var receiver: (any PresenterScrollReceiving)?
}
#endif

/// The texts the reader offers — the existing app's TRANSLATIONS list (src/lib/bibleTexts.ts): one KJV entry (KJV +
/// Apocrypha includes the KJV) and one Septuagint (Brenton; `lxx` is served from lxx_brenton.db, electron/db/bible.ts).
/// `kjv` is not listed but still opens for saved tabs and links.
struct TextInfo: Identifiable, Hashable { let id: String; let name: String; let short: String; var section = "Other writings" }
let availableTexts: [TextInfo] = [
    .init(id: "kjva", name: "KJV + Apocrypha", short: "KJVA", section: "Bible"),
    .init(id: "lxx", name: "Septuagint (Brenton)", short: "LXX", section: "Bible"),
    .init(id: "enoch", name: "1 Enoch", short: "1 Enoch"),
    .init(id: "jubilees", name: "Jubilees", short: "Jubilees"),
    .init(id: "apoc_elijah", name: "Apocalypse of Elijah", short: "Apoc. Elijah"),
    .init(id: "recog_clement", name: "Recognitions of Clement", short: "Recog. Clement"),
    .init(id: "hermas", name: "Shepherd of Hermas", short: "Hermas"),
    .init(id: "hermas_taylor", name: "Shepherd of Hermas (Taylor)", short: "Hermas (Taylor)"),
    .init(id: "asc_isaiah", name: "Ascension of Isaiah", short: "Asc. Isaiah"),
    .init(id: "ep_barnabas", name: "Epistle of Barnabas", short: "Ep. Barnabas"),
    .init(id: "t12p", name: "Testaments of the Twelve Patriarchs", short: "T12 Patriarchs"),
    .init(id: "gad", name: "Words of Gad the Seer", short: "Gad the Seer"),
    .init(id: "t_job", name: "Testament of Job", short: "T. Job"),
    .init(id: "1clement", name: "First Epistle of Clement", short: "1 Clement"),
    .init(id: "apoc_abraham", name: "Apocalypse of Abraham", short: "Apoc. Abraham"),
    .init(id: "didache_hoole", name: "Didache", short: "Didache"),
    .init(id: "t_jacob", name: "Testament of Jacob", short: "T. Jacob"),
    .init(id: "2baruch", name: "2 Baruch", short: "2 Baruch"),
]
/// Display info for any text id, including unlisted ones that saved tabs may still use.
func textInfo(_ id: String) -> TextInfo {
    availableTexts.first { $0.id == id } ?? (id == "kjv" ? TextInfo(id: "kjv", name: "KJV", short: "KJV", section: "Bible") : TextInfo(id: id, name: id, short: id))
}

/// Prevents two copies of the app opening the same library (DECISIONS OD-5: no simultaneous database access).
final class SingleInstanceLock {
    private var fd: Int32 = -1
    init?(path: String) {
        fd = open(path, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0, flock(fd, LOCK_EX | LOCK_NB) == 0 else { if fd >= 0 { close(fd) }; return nil }
    }
    deinit { if fd >= 0 { flock(fd, LOCK_UN); close(fd) } }
}

/// The native development library. It lives in this app's own container (bundle id com.berean.native.*),
/// so it can never be a production or Capacitor/Electron Berean Dev database.
enum UserLibrary {
    private static let profile: DevelopmentLibraryProfile? = {
        #if DEBUG && os(macOS)
        guard Bundle.main.bundleIdentifier == "com.berean.native.mac.dev" else { return nil }
        do { return try DevelopmentLibraryProfile.parse(arguments: ProcessInfo.processInfo.arguments) }
        catch { fatalError("Invalid QA profile. Refusing to open another library: \(error)") }
        #else
        return nil
        #endif
    }()

    /// @AppStorage and direct preference access must use the same isolated store.
    @MainActor static let defaults: UserDefaults = {
        guard let profile else { return .standard }
        guard let suite = UserDefaults(suiteName: "com.berean.native.mac.dev." + profile.preferencesSuffix) else {
            fatalError("Could not open isolated QA preferences")
        }
        return suite
    }()

    static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        if let profile { return base.appendingPathComponent(profile.directoryName, isDirectory: true) }
        #if DEBUG && os(macOS)
        // Fixed, container-local scratch library for interactive QA while the regular Dev library is open.
        if ProcessInfo.processInfo.arguments.contains("--qa-library"),
           Bundle.main.bundleIdentifier == "com.berean.native.mac.dev" {
            return base.appendingPathComponent("BereanNativeQA", isDirectory: true)
        }
        #endif
        return base.appendingPathComponent("BereanNative", isDirectory: true)
    }
}

/// Shared, platform-neutral application state: sessions → Spaces → tabs, persisted through the synced
/// `sessions`/`tabs` tables (BereanWorkspace) exactly as the existing apps store them.
@MainActor @Observable
final class AppModel {
    let bible = BibleService(resolvePath: { Corpora.path($0) })
    let lexicon = LexiconService(lexiconPath: { Corpora.path($0 == "H" ? "strongs_hebrew" : "strongs_greek") }, textPath: { Corpora.path($0) })
    let crossrefs = CrossrefsService(dataPath: { Corpora.path($0) })

    /// Shared canonical topology and the sole workspace persistence owner.
    private var workspaceStore = WorkspaceStore()
    var sessions: [Session] {
        get { workspaceStore.sessions }
        set { workspaceStore.sessions = newValue }
        _modify { yield &workspaceStore.sessions }
    }
    /// Share the canonical document index between Mac splits and phone pairs.
    func windowPanes(previous: WindowPanes?) -> WindowPanes? {
        guard let active = activeTab?.id else { return nil }
        return try? workspaceStore.windowPanes(workspace: currentSessionId, active: active, previous: previous)
    }

    /// Process-only visit generation for input leases. Passive viewport saves
    /// never advance it; no schema, sync payload or history format is changed.
    private(set) var navigationGestureGeneration: UInt64 = 0
    private func advanceNavigationGestureGeneration() {
        navigationGestureGeneration &+= 1
        noteEditorPositions.cancelSearch()
    }

    var currentSessionId = "" {
        didSet { if oldValue != currentSessionId { advanceNavigationGestureGeneration() } }
    }
    var activeSpace: SpaceId = .scripture {
        didSet {
            if oldValue != activeSpace { advanceNavigationGestureGeneration() }
            rememberWorkspaceSpace()
        }
    }
    private var workspaceSpaces = UserLibrary.defaults.dictionary(forKey: "nativeWorkspaceSpaces") as? [String: String] ?? [:]

    private func rememberWorkspaceSpace() {
        guard !currentSessionId.isEmpty, activeTab != nil,
              workspaceSpaces[currentSessionId] != activeSpace.rawValue else { return }
        workspaceSpaces[currentSessionId] = activeSpace.rawValue
        UserLibrary.defaults.set(workspaceSpaces, forKey: "nativeWorkspaceSpaces")
    }
    func rememberWorkspaceSpace(_ id: String, space: SpaceId) {
        guard sessions.contains(where: { $0.id == id && !$0.tabs(in: space).isEmpty }) else { return }
        workspaceSpaces[id] = space.rawValue
        UserLibrary.defaults.set(workspaceSpaces, forKey: "nativeWorkspaceSpaces")
    }
    private(set) var recentTabIDs = Array((UserLibrary.defaults.stringArray(forKey: "nativeRecentTabIDs") ?? []).prefix(20))
    private var workspaceRecentTabIDs = UserLibrary.defaults.dictionary(forKey: "nativeWorkspaceRecentTabIDs") as? [String: [String]] ?? [:]

    /// Include the global fallback for older installs. Callers filter against
    /// live tabs so closed and moved items cannot reappear in a preview.
    func recentTabIDs(in workspaceID: String) -> [String] {
        workspaceRecentTabIDs[workspaceID, default: []] + recentTabIDs
    }

    /// Older installs have only the global recent list. Keep its entries until a workspace has
    /// enough locally recorded visits, and ignore references to tabs that have moved or closed.
    var recentCleanupTabIDs: Set<String> {
        let open = Set(orderedTabs.map(\.id))
        let recorded = recentTabIDs(in: currentSessionId)
        var seen = Set<String>()
        return Set(recorded.filter { open.contains($0) && seen.insert($0).inserted }.prefix(5))
    }
    var displayOrders: [String: [String]] {
        get { workspaceStore.displayOrders }
        set { workspaceStore.displayOrders = newValue }
        _modify { yield &workspaceStore.displayOrders }
    }
    var archivedGroups: [ArchivedGroup] {
        get { workspaceStore.archivedGroups }
        set { workspaceStore.archivedGroups = newValue }
        _modify { yield &workspaceStore.archivedGroups }
    }
    @ObservationIgnored var bookCatalogLoad: Task<Void, Never>?
    @ObservationIgnored var books: [String: [BookRow]] = [:]
    var libraryError: String?
    private var workspaceSaveRecovery = WorkspaceSaveRecovery()
    var workspaceSaveFailure: WorkspaceSaveRecovery.Failure? { workspaceSaveRecovery.failure }
    var libraryErrorIsWorkspaceSaveFailure: Bool { workspaceSaveRecovery.ownsLibraryError(libraryError) }

    func dismissWorkspaceSaveNotice(_ shown: WorkspaceSaveRecovery.Failure) {
        libraryError = workspaceSaveRecovery.dismissing(shown, libraryError: libraryError)
    }

    @discardableResult func retryWorkspaceSave(presentError: Bool = false) -> Bool {
        guard workspaceSaveFailure != nil else { return true }
        return saveNow(presentError: presentError)
    }
    var commandPaletteShown = false {
        didSet {
            #if os(macOS)
            if !commandPaletteShown { cancelPaletteKeyboardCapture() }
            #endif
        }
    }
    #if os(macOS)
    var commandPaletteCreatesTab = false
    var commandPaletteActionsRequest = 0
    @ObservationIgnored private var paletteKeyMonitor: Any?
    @ObservationIgnored private weak var paletteKeyWindow: NSWindow?
    private enum PalettePendingInput {
        case key(NSEvent)
        case paste(String)
    }
    @ObservationIgnored private var palettePendingKeys: [PalettePendingInput] = []

    /// Keep fast typing with the location request while its overlay mounts.
    /// Events are replayed through AppKit only after the real query editor owns
    /// focus. No key can fall through into the previous reader or Notes editor.
    private func beginPaletteKeyboardCapture() {
        cancelPaletteKeyboardCapture()
        guard let window = NSApp.keyWindow else { return }
        paletteKeyWindow = window
        window.makeFirstResponder(nil)
        paletteKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let captured = MainActor.assumeIsolated {
                guard let self, self.commandPaletteShown, event.window === self.paletteKeyWindow else { return false }
                if event.modifierFlags.contains(.command) {
                    let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
                    // Location/app commands remain live; text-editing shortcuts
                    // belong to the pending query, including immediate paste.
                    guard ["a", "v", "x", "c", "z"].contains(key) else { return false }
                    if key == "v", let text = NSPasteboard.general.string(forType: .string) {
                        // Paste uses the clipboard at the user's keypress,
                        // even if a clipboard manager changes it before mount.
                        self.palettePendingKeys.append(.paste(text))
                        return true
                    }
                }
                self.palettePendingKeys.append(.key(event))
                return true
            }
            return captured ? nil : event
        }
    }

    private func cancelPaletteKeyboardCapture() {
        if let monitor = paletteKeyMonitor { NSEvent.removeMonitor(monitor) }
        paletteKeyMonitor = nil
        paletteKeyWindow = nil
        palettePendingKeys.removeAll()
    }

    func paletteQueryEditorReady(_ field: NSTextField, request: UUID?) {
        guard commandPaletteShown, commandPaletteLocationRequest?.id == request,
              let window = field.window, window === paletteKeyWindow,
              let editor = field.currentEditor() as? NSTextView, window.firstResponder === editor else { return }
        let keys = palettePendingKeys
        cancelPaletteKeyboardCapture()
        for input in keys {
            guard commandPaletteShown, commandPaletteLocationRequest?.id == request,
                  field.window === window, window.firstResponder === field.currentEditor() else { break }
            switch input {
            case .key(let event): NSApp.sendEvent(event)
            case .paste(let text): editor.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
            }
        }
    }

    struct LocationRequest: Equatable {
        let text: String
        let id = UUID()
    }
    private(set) var commandPaletteLocationRequest: LocationRequest?

    func showLocation() {
        let text: String
        if let tab = activeTab {
            switch tab.tabType {
            case .bible:
                text = tab.navigationLabel
            case .lexicon:
                let entry = tab.state["strongsNum"]?.stringValue?.string ?? ""
                text = entry.isEmpty ? lexiconSearches[tab.id]?.query ?? "" : entry
            case .search:
                text = tab.state["query"]?.stringValue?.string ?? ""
            case .note:
                text = tab.state["noteId"]?.stringValue != nil ? tab.title : notesBrowseOptions[tab.id]?.query ?? ""
            default:
                text = ""
            }
        } else {
            text = ""
        }
        commandPaletteCreatesTab = false
        commandPaletteLocationRequest = LocationRequest(text: text)
        commandPaletteShown = true
        beginPaletteKeyboardCapture()
    }

    func showCommandPalette(newTab: Bool = false) {
        let mountsField = !commandPaletteShown || commandPaletteLocationRequest != nil
        commandPaletteCreatesTab = newTab
        commandPaletteLocationRequest = nil
        commandPaletteShown = true
        if mountsField { beginPaletteKeyboardCapture() }
    }
    #endif
    /// Every book of every text (passage navigator search, reference resolution).
    var bookCatalog: [CatalogBook] = []
    var explicitKJVBooks: [BookRow]?
    /// One-line result shown in an alert after a user action (export/import outcome, errors).
    var userMessage: String?
    /// Bumped on every note write so note lists and verse dots refresh.
    @ObservationIgnored weak var visibleNotesSnapshot: VisibleNotesSnapshot?
    var notesRevision = 0 {
        didSet {
            strongsNotesIndex = nil
            preparedStrongsNotes = nil
            refreshIdiomsIfNeeded()
        }
    }
    var noteDraftRecoveryShown = false
    var noteDraftRecords: [UUID: NoteDraftRecord] = [:]
    var activeNoteDraftIDs: Set<UUID> = []
    var noteDraftScanIssues: [String] = []
    var noteDraftOperationErrors: [UUID: String] = [:]
    var noteDraftRecoveryIssues: [String] { noteDraftScanIssues + noteDraftOperationErrors.values.sorted() }
    @ObservationIgnored var noteDraftStore: NoteDraftRecoveryStore?
    @ObservationIgnored var durableNoteDraftRevisions: [UUID: UUID] = [:]
    @ObservationIgnored var paneDeparture: [UUID: () -> Bool] = [:]
    @ObservationIgnored let noteEditorPositions = NoteEditorPositions()
    func mayChangePane() -> Bool { Array(paneDeparture.values).allSatisfy { $0() } }

    @ObservationIgnored var noteSaveHandlers: [UUID: () -> Bool] = [:]
    @ObservationIgnored private var mountedNoteEditors: [String: Set<UUID>] = [:]
    @ObservationIgnored private var pendingNoteFinalizations: [String: Note] = [:]
    @ObservationIgnored private var strongsNotesIndex: (revision: Int, task: Task<NoteStrongsIndex, Never>)?
    @ObservationIgnored private var preparedStrongsNotes: (revision: Int, index: NoteStrongsIndex)?

    func cachedNotesCitingStrongs(_ number: String) -> [Note]? {
        guard let preparedStrongsNotes, preparedStrongsNotes.revision == notesRevision else { return nil }
        return preparedStrongsNotes.index.notes(citing: number)
    }

    /// One off-main parse per note revision, shared by the full entry and study inspector.
    /// Fetch the SQLite snapshot on the app actor, then keep parsing off the UI actor.
    func notesCitingStrongs(_ number: String) async throws -> [Note] {
        let revision = notesRevision
        let task: Task<NoteStrongsIndex, Never>
        if let cached = strongsNotesIndex, cached.revision == revision {
            task = cached.task
        } else {
            let snapshot = try notes?.all(limit: Int.max) ?? []
            task = Task.detached(priority: .utility) { NoteStrongsIndex(notes: snapshot) }
            strongsNotesIndex = (revision, task)
        }
        let index = await task.value
        try Task.checkCancellation()
        // An edit during parsing must not publish stale note titles or resurrect trashed notes.
        guard notesRevision == revision else { return try await notesCitingStrongs(number) }
        // A pressure purge can detach this task without cancelling live readers.
        if strongsNotesIndex?.task == task { preparedStrongsNotes = (revision, index) }
        return index.notes(citing: number)
    }

    private(set) var notes: NotesService?
    @ObservationIgnored private var cachedStudyReader: StudyNoteReader?
    var studyNoteReader: StudyNoteReader? {
        if let cachedStudyReader { return cachedStudyReader }
        guard let database else { return nil }
        let reader = StudyNoteReader(databasePath: database.connection.path)
        cachedStudyReader = reader
        return reader
    }
    private(set) var highlights: HighlightsService?
    var highlightsRevision = 0
    private(set) var settingsService: SettingsService?
    private(set) var workspaces: WorkspacesService?
    private(set) var verseTags: VerseTagsService?
    private(set) var tagGraph: TagGraphService?
    private(set) var pdfs: PdfService?
    private(set) var chats: ChatsService?
    /// Read-only YouTube transcripts (segments come from data packs / desktop; never fetched here).
    private(set) var transcripts: TranscriptService?
    /// Background transcript search (separate read-only connection).
    private(set) var transcriptSearcher: TranscriptSearcher?
    var chatsRevision = 0
    var chatShown = false   // iPhone sheet
    var pdfsRevision = 0
    var showStudyTools = false
    /// Local, uncommitted passage offers. Only the chosen conversation can insert an offer.
    var studyMessageDraft: StudyMessageDraft?
    var showStudyTrail = false
    /// A trail to open when the Study Trail sheet appears (deep link `trail/<id>`).
    var studyTrailOpenRequest: String?
    /// Mac: ask the main window to open the Berean Chat window (deep link `chat`).
    var chatWindowRequest = 0
    var studyTrailRecording: StudyTrailRecording?
    private(set) var studyTrailService: StudyTrailService?
    private(set) var historyService: HistoryService?
    var historyRevision = 0
    /// Bumped on every verse-tag write so chips and tag lists refresh.
    var tagsRevision = 0
    /// Saved workspaces (newest first), shared with the existing apps' Settings → Layout list.
    var savedWorkspaces: [SavedWorkspace] = []
    /// Reading preferences (settings table keys shared with the existing apps where they exist).
    var fontSize: Double = ScriptureTextSize.standard { didSet { saveSetting("fontSize", .number(fontSize)) } }
    var lineHeight = "comfortable" { didSet { saveSetting("lineHeight", .string(JSString(lineHeight))) } }
    var defaultText = "kjva" { didSet { saveSetting("defaultText", .string(JSString(defaultText))) } }
    var hermasEdition = HermasText.taylor { didSet { saveSetting("hermasTranslation", .string(JSString(hermasEdition.rawValue))) } }
    var wordReplacerEnabled = true { didSet { saveSetting("wordReplacerEnabled", .bool(wordReplacerEnabled)) } }
    /// Original `idiomHighlightEnabled` (default on): underline idiom terms in Scripture.
    var idiomHighlightEnabled = true { didSet { saveSetting("idiomHighlightEnabled", .bool(idiomHighlightEnabled)) } }
    /// Live WebKit pages for open YouTube tabs (kept while the tab exists so playback and PiP survive tab switches).
    @ObservationIgnored var youtubePages: [String: AnyObject] = [:]
    private var youtubePageEpochs: [String: UUID] = [:]
    private var pdfDocumentEpochs: [String: UUID] = [:]
    @ObservationIgnored private var pendingPdfPages: [String: (visit: PdfDocumentVisit, page: Int)] = [:]
    /// ⇧⌘P (original Cmd+Shift+P): toggle Picture in Picture for the active YouTube tab.
    var pipToggleRequest = 0
    private(set) var idioms: [Idiom] = []
    private(set) var idiomMatcher = Idioms.Matcher([])
    private var idiomsRevisionLoaded = -1

    /// Reloads idiom notes when notes changed (cheap: one indexed query).
    func refreshIdiomsIfNeeded() {
        guard idiomsRevisionLoaded != notesRevision, let db = database?.connection else { return }
        idiomsRevisionLoaded = notesRevision
        let next = (try? Idioms.list(db: db)) ?? []
        if next != idioms { idioms = next; idiomMatcher = Idioms.Matcher(next) }
    }
    /// Persisted per-rule switches (`wordReplacerRules`, the original apps' array). Unknown fields survive.
    var wordReplacerRuleSet = WordReplacerRuleSet(stored: nil) {
        didSet { if wordReplacerRuleSet != oldValue { saveSetting("wordReplacerRules", wordReplacerRuleSet.stored) } }
    }
    /// The rules every Scripture surface applies (all of them, with their own `enabled` switches).
    var wordReplacerRules: [WordReplacerRule] { wordReplacerRuleSet.rules }
    /// Changes whenever rendered Scripture text could change — use in task/cache identities.
    var wordReplacerKey: String { wordReplacerEnabled ? "on:" + wordReplacerRuleSet.revisionKey : "off" }
    var theme = "system" { didSet { saveSetting("theme", .string(JSString(theme))) } }
    /// Original `themePreset` (a preset id, "" = Default). Natively: the Scripture page colours.
    var themePreset = "" { didSet { saveSetting("themePreset", .string(JSString(themePreset))) } }
    /// The existing apps' font-family settings ('system' = the platform UI font).
    var notesFontFamily = "system" { didSet { saveSetting("notesFontFamily", .string(JSString(notesFontFamily))) } }
    var scriptureFontFamily = "system" { didSet { saveSetting("scriptureFontFamily", .string(JSString(scriptureFontFamily))) } }
    var noteVerseRefsEnabled = true { didSet { saveSetting("noteVerseRefsEnabled", .bool(noteVerseRefsEnabled)) } }
    var noteLexiconRefsEnabled = true { didSet { saveSetting("noteLexiconRefsEnabled", .bool(noteLexiconRefsEnabled)) } }
    var noteStrongsBlockSuggest = true { didSet { saveSetting("noteStrongsBlockSuggest", .bool(noteStrongsBlockSuggest)) } }
    var noteVerseBlockSuggest = true { didSet { saveSetting("noteVerseBlockSuggest", .bool(noteVerseBlockSuggest)) } }
    var noteScriptureBlock = false { didSet { saveSetting("noteScriptureBlock", .bool(noteScriptureBlock)) } }
    var noteScriptureBlockThreshold = 0.9 {
        didSet {
            let safe = NoteScriptureSelection.threshold(noteScriptureBlockThreshold)
            if safe != noteScriptureBlockThreshold { noteScriptureBlockThreshold = safe }
            saveSetting("noteScriptureBlockThreshold", .number(safe))
        }
    }
    var autoCopyOnHighlight = false { didSet { saveSetting("autoCopyOnHighlight", .bool(autoCopyOnHighlight)) } }
    var confirmNoteDelete = false { didSet { saveSetting("confirmNoteDelete", .bool(confirmNoteDelete)) } }
    var noteSpellCheck = true { didSet { saveSetting("noteSpellCheck", .bool(noteSpellCheck)) } }
    var defaultNoteStatus = "none" { didSet { saveSetting("defaultNoteStatus", .string(JSString(defaultNoteStatus))) } }
    private var loadingSettings = false

    private(set) var database: UserDatabase?
    /// Bumps when Getting Started progress changes.
    var gettingStartedRevision = 0
    var gettingStartedShown = false
    private var lock: SingleInstanceLock?
    private var saveTask: Task<Void, Never>?
    private let workspaceSaveSignposter = OSSignposter(subsystem: "com.berean.native", category: "WorkspacePersistence")
    private let workspaceSaveLogger = Logger(subsystem: "com.berean.native", category: "WorkspacePersistence")

    init() {
        openLibrary(); loadBookCatalog(); evaluateOnboarding(); refreshIdiomsIfNeeded()
        let pressure = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        pressure.setEventHandler { [weak self] in
            Task { @MainActor in self?.releaseInactiveCaches() }
        }
        memoryPressure = pressure
        pressure.resume()
        crashReport = CrashReporter.stored()
        crashReporter = CrashReporter(app: self)
    }

    /// Last crash (MetricKit) not yet dismissed — the original "App recovered from a crash" notice.
    var crashReport: CrashSummary?
    @ObservationIgnored private var crashReporter: CrashReporter?
    @ObservationIgnored private var memoryPressure: DispatchSourceMemoryPressure?
    @ObservationIgnored var visibleReaderEditions: [UUID: Set<ChapterEdition>] = [:]

    // Only derived data. Never discard open editors, pending saves, history,
    // selection, scroll anchors or a chapter on which a visible pane depends.
    func releaseInactiveCaches() {
        trimReaderChapters(to: 0)
        lexiconSearchEntries.removeAll()
        lexiconEntrySnapshots.removeAll()
        lexiconEntrySnapshotOrder.removeAll()
        scriptureSearchResults.removeAll()
        searchChapterAvailability.removeAll()
        strongsNotesIndex = nil
        preparedStrongsNotes = nil
        cachedStudyReader = nil
        NoteTableLayout.releaseCachedImages()
        // Preserve bounded, content-free bookmarks. Dropping them when the
        // phone backgrounds loses the return point and can make distinct
        // notes look interchangeable during duplicate review.
        noteEditorPositions.pruneVacant()
        #if os(iOS)
        // Keep at most the active tab's two reachable neighbors. Recency
        // alone can retain unrelated tabs and discard the next Forward page.
        let adjacent = activeTab.map { tab in
            [false, true].compactMap { navigationHistory.peek(in: tab.id, forward: $0) }
        } ?? []
        navigationPageImages.trim(keeping: adjacent.map(\.page))
        #endif
    }

    // MARK: onboarding (the original's per-device `onboardingCompleted` gate)

    var onboardingShown = false

    // MARK: presenter (Mac second window)
    var presenterOpen = false
    #if os(macOS)
    @ObservationIgnored var presenterScrollRoute: PresenterScrollRoute?

    struct CompareScrollRoute {
        let visit: ComparePresentationVisit
        let column: ComparePresentationColumn
        let reporter: UUID
        weak var receiver: (any PresenterScrollReceiving)?
    }
    @ObservationIgnored var compareScrollRoutes: [UUID: CompareScrollRoute] = [:]

    /// Synchronous, process-only input. The audience must still be showing
    /// the exact column that supplied both the viewport and the wheel packet.
    func scrollComparePresenter(from scope: ComparePresenterMotionScope, input: PresenterRelativeScroll) -> Bool {
        let id = scope.columnIdentity
        guard presenterOpen, !PresenterSession.shared.held, !PresenterSession.shared.blank,
              scope.layout == CompareActiveVisitContext.Layout.independent.rawValue,
              scope.workspaceID == currentSessionId, scope.tabID == activeTab?.id,
              scope.navigationGeneration == navigationGestureGeneration,
              comparePresenterMotion.scopes[id] == scope,
              let route = compareScrollRoutes[id], route.visit == comparePresentation?.visit,
              route.visit.owner == scope.owner, route.visit.configuration == scope.configuration,
              route.column.id == id, route.column.destination == scope.columnDestination, route.column.edition == scope.edition,
              let visible = comparePresenterCoverage[id], !visible.paused, visible.reporter == route.reporter,
              visible.visit == route.visit, visible.column == route.column else { return false }
        return route.receiver?.scrollPresenter(input) == true
    }

    @discardableResult
    func scrollPresenter(from tabID: String, edition: ChapterEdition, input: PresenterRelativeScroll) -> Bool {
        guard presenterOpen, let tab = activeTab, tab.id == tabID, tab.tabType == .bible,
              !BibleState(tab.state).compareMode, ChapterEdition(BibleState(tab.state)) == edition,
              let coverage = presenterCoverage, coverage.tabId == tabID, coverage.edition == edition,
              coverage.columnID == nil, !coverage.paused,
              let route = presenterScrollRoute, route.tabID == tabID, route.edition == edition else { return false }
        return route.receiver?.scrollPresenter(input) == true
    }
    #endif
    struct PresenterCoverage: Equatable {
        let tabId: String
        let edition: ChapterEdition
        let columnID: Int?
        let columnIdentity: UUID?
        let range: PresenterVisibleRange
        let paused: Bool
    }
    /// Actual audience geometry, scoped to its rendered source; never saved or synced.
    var presenterCoverage: PresenterCoverage?
    /// CC-05: where the main window's note editor is scrolled (0…1), for the Presenter to follow.
    /// Ephemeral — never persisted or synced; keyed by note so a switch never applies an old offset.
    var presenterNoteViewport: PresenterNoteViewport?
    struct PresenterAnchor: Equatable {
        enum Position: Equatable {
            case opening
            case verse(Int, fraction: CGFloat, endBlend: CGFloat = 0)
            case end
        }

        let tabId: String
        let edition: ChapterEdition
        let position: Position
    }
    /// Transient reading position, published only while the presenter is open.
    var presenterAnchor: PresenterAnchor?
    struct PresenterSelection: Equatable {
        var tabId: String
        var edition: ChapterEdition
        var verses: Set<Int>
        var requestsFocus = true
        var focus: Int?
        var generation: UInt64
    }
    /// The main reader's selected verses, published only while the presenter is open.
    var presenterSelection: PresenterSelection?
    #if os(macOS)
    struct PresenterTextSelection: Equatable {
        let tabID: String
        let edition: ChapterEdition
        let ranges: [Int: PresenterTextRange]
        let generation: UInt64
    }
    var presenterTextSelection: PresenterTextSelection?

    struct ComparePresentationVisit: Hashable {
        let workspaceID: String
        let owner: UUID
        let tabID: String
        let generation: UInt64
        let configuration: ComparePresentationConfiguration
    }
    struct ComparePresentationColumn: Hashable, Identifiable {
        let id: UUID
        let columnID: Int
        let destination: String
        let edition: ChapterEdition
        let label: String
    }
    struct ComparePresentation: Equatable {
        struct Pane: Equatable {
            let column: ComparePresentationColumn
            let verses: Set<Int>
            let explicitFocus: Int?
        }

        let visit: ComparePresentationVisit
        let panes: [Pane]
    }
    struct ComparePresenterCoverage: Equatable {
        let visit: ComparePresentationVisit
        let column: ComparePresentationColumn
        let range: PresenterVisibleRange
        let paused: Bool
        let reporter: UUID
    }
    var comparePresentation: ComparePresentation?
    var comparePresenterCoverage: [UUID: ComparePresenterCoverage] = [:]
    let comparePresenterMotion = ComparePresenterMotion()
    #endif
    var eSwordImportShown = false

    /// Shows the getting-started flow only for a genuinely new library: not completed on this
    /// device *and* no notes, highlights or tags yet — so existing libraries (and QA copies of
    /// them) are never interrupted by a first-launch sheet.
    private func evaluateOnboarding() {
        guard let db = database?.connection,
              (try? settingsService?.all())?["onboardingCompleted"]?.boolValue != true else { return }
        let used = (try? db.query("SELECT (SELECT COUNT(*) FROM notes) + (SELECT COUNT(*) FROM highlights) + (SELECT COUNT(*) FROM verse_tags) AS n"))?
            .first.flatMap { row -> Int64? in if case .integer(let n)? = row["n"] { return n } else { return nil } } ?? 1
        onboardingShown = used == 0
    }

    func completeOnboarding() {
        try? settingsService?.set("onboardingCompleted", .bool(true))
        onboardingShown = false
        // Dismissing or resuming setup must not rewrite a real reading
        // tab. The explicit Read action chooses an installed destination.
    }

    func replayOnboarding() { onboardingShown = true }

    // MARK: library

    private func openLibrary() {
        do {
            try FileManager.default.createDirectory(at: UserLibrary.directory, withIntermediateDirectories: true)
            guard let lock = SingleInstanceLock(path: UserLibrary.directory.appendingPathComponent("berean.lock").path) else {
                libraryError = "Berean is already open in another window or process using this library."
                seedDefault(); return
            }
            self.lock = lock
            let db = try UserDatabase(path: UserLibrary.directory.appendingPathComponent("berean.db").path)
            try Migrator.migrate(db.connection, backup: { from, _ in try Self.backup(db.connection, from: from) })
            let svc = SessionsService(db: db.connection, now: { Int64(Date().timeIntervalSince1970 * 1000) })
            database = db
            notes = NotesService(db: db.connection, onChange: { [weak self] entity, id, operation in
                Task { @MainActor in
                    guard let self else { return }
                    // This window can remove a note while another editor is
                    // mid-debounce or offscreen. Preserve its original baseline
                    // before notifying views. A folder deletion reports a batch.
                    if entity == "note", operation == "delete" || operation == "bulk" {
                        self.checkpointPendingNoteDrafts(for: operation == "delete" ? id : nil)
                    }
                    self.notesRevision += 1
                }
            })
            prepareNoteDraftRecovery()
            settingsService = SettingsService(db: db.connection)
            workspaces = WorkspacesService(db: db.connection, now: { Int64(Date().timeIntervalSince1970 * 1000) }, uuid: { Self.newId() }, onChange: { _ in })
            savedWorkspaces = (try? workspaces?.list()) ?? []
            historyService = HistoryService(db: db.connection)
            studyTrailService = StudyTrailService(db: db.connection)
            verseTags = VerseTagsService(db: db.connection, onChange: { [weak self] _, _, _ in Task { @MainActor in self?.tagsRevision += 1 } })
            pdfs = PdfService(db: db.connection, onChange: { [weak self] _, _, _ in Task { @MainActor in self?.pdfsRevision += 1 } })
            transcripts = TranscriptService(db: db.connection)
            transcriptSearcher = try? TranscriptSearcher(databasePath: db.connection.path)
            chats = ChatsService(db: db.connection, onChange: { [weak self] _, _, _ in Task { @MainActor in self?.chatsRevision += 1 } })
            if let verseTags {
                tagGraph = TagGraphService(db: db.connection, tags: verseTags,
                                           onChange: { [weak self] _, _, _ in Task { @MainActor in self?.tagsRevision += 1 } })
            }
            loadSettings()
            highlights = HighlightsService(db: db.connection, onChange: { [weak self] _, _, _, _ in Task { @MainActor in self?.highlightsRevision += 1 } })
            let rows = try svc.launchRows()
            let h = TabPersistence.hydrate(sessions: rows.sessions, tabs: rows.tabs, groups: rows.groups,
                                           localState: rows.localState)
            // Enable the durable writer only after every persisted workspace row
            // has been read successfully. A failed read must not save a seeded
            // fallback over the library's real tabs.
            workspaceStore = WorkspaceStore(service: svc,
                                            sessions: h.sessions.map { SearchOptionsStore.restoring(in: $0) },
                                            displayOrders: h.displayOrders, archivedGroups: h.archivedGroups,
                                            orderKeys: h.keys)
            if h.sessions.isEmpty { seedDefault() } else {
                currentSessionId = UserLibrary.defaults.string(forKey: "currentSessionId").flatMap { id in sessions.contains { $0.id == id } ? id : nil } ?? sessions[0].id
                if let space = workspaceSpaces[currentSessionId].flatMap(SpaceId.init(rawValue:)),
                   let id = activeTabId(in: space), tabs(in: space).contains(where: { $0.id == id }) {
                    activeSpace = space
                }
            }
        } catch {
            libraryError = "Could not open the library: \(error)"
            seedDefault()
        }
    }

    /// Consistent online backup (VACUUM INTO) before upgrading an existing library.
    nonisolated static func backup(_ c: SQLiteConnection, from version: Int) throws {
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let url = UserLibrary.directory.appendingPathComponent("Backups", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try c.run("VACUUM INTO ?", [.text(url.appendingPathComponent("berean-v\(version)-\(stamp).db").path)])
    }

    private func seedDefault() {
        let s = Session(id: Self.newId(), name: "Study")
        sessions = [s]; currentSessionId = s.id
        openTab(.bible, in: .scripture, title: "Genesis 1", state: BibleState(bookId: "GEN", chapter: 1).object)
    }

    nonisolated static func newId() -> String { UUID().uuidString.lowercased() }

    private func loadSettings() {
        guard let all = try? settingsService?.all() else { return }
        loadingSettings = true
        if let v = all["fontSize"]?.numberValue { fontSize = v }
        if let v = all["lineHeight"]?.stringValue?.string { lineHeight = v }
        if let v = all["defaultText"]?.stringValue?.string { defaultText = v }
        if let v = all["hermasTranslation"]?.stringValue?.string, let edition = HermasText(rawValue: v) { hermasEdition = edition }
        if let v = all["wordReplacerEnabled"]?.boolValue { wordReplacerEnabled = v }
        if let v = all["idiomHighlightEnabled"]?.boolValue { idiomHighlightEnabled = v }
        if let v = all["themePreset"]?.stringValue?.string { themePreset = v }
        PrintPreferences.current = PrintPreferences(settings: all)
        wordReplacerRuleSet = WordReplacerRuleSet(stored: all["wordReplacerRules"])
        if let v = all["theme"]?.stringValue?.string { theme = v }
        if let v = all["notesFontFamily"]?.stringValue?.string, !v.isEmpty { notesFontFamily = v }
        if let v = all["scriptureFontFamily"]?.stringValue?.string { scriptureFontFamily = v }
        if let v = all["noteVerseRefsEnabled"]?.boolValue { noteVerseRefsEnabled = v }
        if let v = all["noteLexiconRefsEnabled"]?.boolValue { noteLexiconRefsEnabled = v }
        if let v = all["noteStrongsBlockSuggest"]?.boolValue { noteStrongsBlockSuggest = v }
        if let v = all["noteVerseBlockSuggest"]?.boolValue { noteVerseBlockSuggest = v }
        if let v = all["noteScriptureBlock"]?.boolValue { noteScriptureBlock = v }
        if let v = all["noteScriptureBlockThreshold"]?.numberValue {
            noteScriptureBlockThreshold = NoteScriptureSelection.threshold(v)
        }
        if let v = all["autoCopyOnHighlight"]?.boolValue { autoCopyOnHighlight = v }
        if let v = all["confirmNoteDelete"]?.boolValue { confirmNoteDelete = v }
        if let v = all["noteSpellCheck"]?.boolValue { noteSpellCheck = v }
        if let v = all["defaultNoteStatus"]?.stringValue?.string, !v.isEmpty { defaultNoteStatus = v }
        loadingSettings = false
    }

    /// One stored setting (original keys), for features that read settings on demand.
    func settingValue(_ key: String) -> JSValue? { (try? settingsService?.all())?[key] }

    func saveSetting(_ key: String, _ v: JSValue) {
        guard !loadingSettings else { return }
        try? settingsService?.set(key, v)
    }

    var lineSpacing: CGFloat { lineHeight == "compact" ? 2 : lineHeight == "spacious" ? 9 : 5 }


    func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            // A separate QA library can make the pending-save lifecycle race
            // deterministic without changing a user setting or persisted data.
            #if DEBUG && os(macOS)
            let arguments = ProcessInfo.processInfo.arguments
            let delay: Duration = Bundle.main.bundleIdentifier == "com.berean.native.mac.dev" && arguments.contains("--qa-library") && arguments.contains("--qa-slow-workspace-save")
                ? .seconds(10) : .milliseconds(400)
            #else
            let delay: Duration = .milliseconds(400)
            #endif
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            _ = self?.saveNow()
        }
    }

    /// False means live workspace edits still need a successful retry. Mac Quit
    /// must keep the process alive so the existing library alert can be shown.
    @discardableResult func saveNow(presentError: Bool = false) -> Bool {
        // An explicit lifecycle flush covers the queued debounce as well.
        saveTask?.cancel()
        saveTask = nil
        guard workspaceStore.canPersist else { return true }
        flushPdfPages()
        flushCompareBookmarks()
        flushSearchViewports()
        let started = ContinuousClock.now
        let interval = workspaceSaveSignposter.beginInterval("Save workspace state")
        defer {
            workspaceSaveSignposter.endInterval("Save workspace state", interval)
            let elapsed = started.duration(to: .now)
            if elapsed >= .milliseconds(250) {
                workspaceSaveLogger.warning("Workspace save exceeded 250ms: \(String(describing: elapsed), privacy: .public)")
            }
        }
        do {
            if try workspaceStore.save() {
                UserLibrary.defaults.set(currentSessionId, forKey: "currentSessionId")
            }
            if workspaceSaveFailure != nil {
                libraryError = workspaceSaveRecovery.succeeded(libraryError: libraryError)
            }
            return true
        } catch {
            let message = "Your workspace couldn’t be saved. \(error.localizedDescription)"
            libraryError = workspaceSaveRecovery.failed(message: message, libraryError: libraryError,
                                                         presentAgain: presentError)
            return false
        }
    }

    // MARK: sessions

    var sessionIndex: Int { sessions.firstIndex { $0.id == currentSessionId } ?? 0 }
    var session: Session { sessions.isEmpty ? Session(id: "", name: "") : sessions[sessionIndex] }

    func workspaceReadingSpace(_ id: String) -> SpaceId? {
        id == currentSessionId ? activeSpace : workspaceSpaces[id].flatMap(SpaceId.init(rawValue:))
    }

    @discardableResult
    func switchSession(_ id: String, preferredSpace: SpaceId? = nil, rememberPrevious: Bool = true) -> Bool {
        if id == currentSessionId { return true }
        guard sessions.contains(where: { $0.id == id }), mayChangePane() else { return false }
        activateSession(id, preferredSpace: preferredSpace, rememberPrevious: rememberPrevious)
        return true
    }

    /// Internal commit step. Compound operations check the outgoing editor
    /// before modifying the set of workspaces, while it still owns its draft.
    func activateSession(_ id: String, preferredSpace: SpaceId? = nil, rememberPrevious: Bool = true) {
        guard id != currentSessionId, let destination = sessions.first(where: { $0.id == id }) else { return }
        if rememberPrevious { rememberActiveTab() }
        scriptureHistoryRestore = nil
        currentSessionId = id
        let remembered = workspaceSpaces[id].flatMap(SpaceId.init(rawValue:))
        if let space = preferredSpace ?? remembered, !destination.tabs(in: space).isEmpty {
            activeSpace = space
        }
        if activeTab == nil {
            let ordered = destination.workspacePreviewTabs
            if let tab = ordered.first(where: { $0.spaceId == activeSpace }) ?? ordered.first {
                select(tab.id, in: tab.spaceId, rememberPrevious: false)
                return
            }
        }
        rememberWorkspaceSpace()
        scheduleSave()
    }
    @discardableResult
    func newSession(named name: String = "New Workspace") -> Bool {
        guard mayChangePane() else { return false }
        let s = Session(id: Self.newId(), name: name)
        sessions.append(s)
        activateSession(s.id)
        openTab(.bible, in: .scripture, title: "Genesis 1", state: BibleState(bookId: "GEN", chapter: 1).object)
        return true
    }
    /// Runs a user-initiated change and reports a failure instead of swallowing it (audit: silent `try?`).
    func attempt(_ failure: String, _ body: () throws -> Void) {
        do { try body() } catch { userMessage = "\(failure) (\(error.localizedDescription))" }
    }

    func highlightVerses(_ rows: [ChapterVerseRow], color: String, textID: String, copy: () -> Void) {
        guard !rows.isEmpty else { return }
        guard let highlights else { userMessage = "Highlights are unavailable."; return }
        attempt("Couldn’t highlight the verses") {
            try highlights.editReaderHighlights(rows.map { ($0.bookId, $0.chapter, $0.verseNum) },
                                                textId: textID, edit: .color(color))
            if autoCopyOnHighlight { copy() }
        }
    }

    func removeVerseHighlights(_ rows: [ChapterVerseRow], textID: String) {
        guard let highlights else { userMessage = "Highlights are unavailable."; return }
        attempt("Couldn’t remove the verse highlights") {
            try highlights.editReaderHighlights(rows.map { ($0.bookId, $0.chapter, $0.verseNum) },
                                                textId: textID, edit: .remove)
        }
    }

    func setSessionIcon(_ id: String, _ icon: String?) {
        guard let i = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[i].icon = icon; scheduleSave()
    }
        func renameSession(_ id: String, to name: String) {
        guard let i = sessions.firstIndex(where: { $0.id == id }), !name.isEmpty else { return }
        sessions[i].name = name; scheduleSave()
    }
    @discardableResult
    func deleteSession(_ id: String) -> Bool {
        guard sessions.count > 1, let i = sessions.firstIndex(where: { $0.id == id }),
              currentSessionId != id || mayChangePane() else { return false }
        let deleted = sessions.remove(at: i)
        // A workspace removal bypasses close(_:). Imported workspaces can
        // share legacy IDs, so keep all visits still owned by a live tab.
        let remaining = Set(sessions.flatMap(\.allTabs).map(\.id))
        for tab in deleted.allTabs where !remaining.contains(tab.id) {
            releaseClosedTabVisits(tab.id)
            pendingPdfPages.removeValue(forKey: tab.id)
            pdfDocumentEpochs.removeValue(forKey: tab.id)
        }
        studyPaneStates = studyPaneStates.filter { $0.key.workspace != id }
        studyMessageDraft?.discard(workspace: id)
        workspaceSpaces.removeValue(forKey: id)
        workspaceRecentTabIDs.removeValue(forKey: id)
        UserLibrary.defaults.set(workspaceRecentTabIDs, forKey: "nativeWorkspaceRecentTabIDs")
        UserLibrary.defaults.set(workspaceSpaces, forKey: "nativeWorkspaceSpaces")
        if currentSessionId == id {
            activateSession(sessions[0].id, rememberPrevious: false)
        }
        scheduleSave()
        return true
    }

    // MARK: Markdown files

    /// The note shown by the active tab (Notes space), if any.
    var activeNoteId: String? {
        guard let t = activeTab, t.tabType == .note else { return nil }
        return t.state["noteId"]?.stringValue?.string
    }

    func exportActiveNote() { if let id = activeNoteId { exportNote(id) } }

    /// File ▸ Export Note as Markdown… / the note Share menu: native save panel → .md in the vault format.
    func exportNote(_ id: String) {
        guard let note = try? notes?.one(id) else { userMessage = "This note could not be read."; return }
        NoteFileTransfer.exportMarkdown(NoteMarkdownFile.markdown(for: note), suggestedName: NoteMarkdownFile.fileName(title: note.title, id: note.id)) { [weak self] outcome in
            switch outcome {
            case .saved(let url): self?.lastExportURL = url
            case .cancelled: break
            case .failed(let why): self?.userMessage = "The note could not be exported. \(why)"
            }
        }
    }
    /// Where the last export was written (shown nowhere; kept for tests and diagnostics).
    var lastExportURL: URL?

    /// File ▸ Import Markdown… / Notes home: open panel → notes (berean_id updates, otherwise new notes).
    func importMarkdownFiles() {
        NoteFileTransfer.chooseMarkdownFiles { [weak self] files in
            guard let self, !files.isEmpty else { return }
            var created = 0, updated = 0, failed = 0, lastId: String?
            for f in files {
                switch Result(catching: { try self.notes?.importMarkdown(f.text, fileName: f.name) }) {
                case .success(.created(let id)?): created += 1; lastId = id
                case .success(.updated(let id)?): updated += 1; lastId = id
                default: failed += 1
                }
            }
            if files.count == 1, let lastId { self.openNote(lastId) }
            self.userMessage = "Imported \(created) new note\(created == 1 ? "" : "s")\(updated > 0 ? ", updated \(updated)" : "")\(failed > 0 ? ". \(failed) could not be imported." : ".")"
        }
    }

    // MARK: history (device-local `history` table, as the existing apps)

    static let historyEntryLimit = 5_000
    /// Original `historyMaxEntries` (50–10,000). Unset keeps the native 5,000 so nothing already kept is pruned.
    var historyMaxEntries: Int {
        get { _ = historySettingsRevision; return settingValue("historyMaxEntries")?.numberValue.map { min(10_000, max(50, Int($0))) } ?? Self.historyEntryLimit }
        set { saveSetting("historyMaxEntries", .number(Double(min(10_000, max(50, newValue))))); historySettingsRevision += 1 }
    }
    /// Original `tabNavMaxStack` (10–1,000, default 100): back/forward pages remembered per tab.
    var tabNavMaxStack: Int {
        get { _ = historySettingsRevision; return settingValue("tabNavMaxStack")?.numberValue.map { min(1_000, max(10, Int($0))) } ?? 100 }
        set { saveSetting("tabNavMaxStack", .number(Double(min(1_000, max(10, newValue))))); historySettingsRevision += 1 }
    }
    var historySettingsRevision = 0
    var printSettingsRevision = 0
    var customThemesRevision = 0
    /// Original "Clear all tab nav history".
    func clearAllTabNavigation() {
        advanceNavigationGestureGeneration()
        navigationHistory.removeAll()
        #if os(iOS)
        navigationPageImages.trim()
        #endif
    }
    var tabNavEntryCount: Int { navigationHistory.count }

    @discardableResult
    func recordHistory(type: String, title: String, bookId: String? = nil, chapter: Int? = nil, verse: Int? = nil, noteId: String? = nil, strongsNum: String? = nil, query: String? = nil, deduplicate: Bool = true) -> String? {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let e = HistoryEntry(id: "hist-\(now)-\(Self.newId().prefix(8))", type: type, title: title, timestamp: now, sessionId: currentSessionId, sessionName: session.name,
                             bookId: bookId, chapter: chapter, verse: verse, noteId: noteId, strongsNum: strongsNum, query: query)
        guard (try? historyService?.add(e, maxEntries: historyMaxEntries, deduplicate: deduplicate)) == true else { return nil }
        historyRevision += 1
        return e.id
    }

    func openHistory(newTab: Bool = false, preferActiveTab: Bool = false,
                    intent: TabOpeningIntent = .automatic) {
        openUtilityTab(.history, in: .search, title: "History", newTab: newTab, preferActiveTab: preferActiveTab, intent: intent)
    }

    func openTags(newTab: Bool = false, preferActiveTab: Bool = false,
                    intent: TabOpeningIntent = .automatic) {
        openUtilityTab(.tags, in: .notes, title: "Tags", newTab: newTab, preferActiveTab: preferActiveTab, intent: intent)
    }

    /// A video visit uses the same history as other documents.
    func openYouTube(newTab: Bool = false, preferActiveTab: Bool = false,
                    intent: TabOpeningIntent = .automatic) {
        guard mayChangePane() else { return }
        let disposition = intent.disposition(legacyNewTab: newTab, legacyPrefersCurrent: preferActiveTab && activeTab != nil)
        var state = JSObject(); state["videoId"] = .null; state["playlistId"] = .null
        if disposition == .currentTab, let current = activeTab {
            if current.tabType == .youtube { return }
            if replaceCurrentTab(.youtube, in: .youtube, title: "YouTube", state: state) { return }
        }
        openTab(.youtube, in: .youtube, title: "YouTube", state: state)
    }

    struct YouTubePageVisit: Hashable {
        let tabID: String
        let epoch: UUID?
    }

    struct YouTubeLoadRequest {
        let visit: YouTubePageVisit
        let url: URL
        let keepMatchingPage: Bool
        let revision = UUID()
    }

    /// Load request for an existing YouTube page (a transcript hit → video at that moment).
    var youtubeLoadRequest: YouTubeLoadRequest?

    func youtubePageVisit(for tabID: String) -> YouTubePageVisit {
        YouTubePageVisit(tabID: tabID, epoch: youtubePageEpochs[tabID])
    }

    private func discardYouTubePage(for tabID: String) {
        youtubePages.removeValue(forKey: tabID)
        if youtubeLoadRequest?.visit.tabID == tabID { youtubeLoadRequest = nil }
    }

    private func invalidateYouTubePage(for tabID: String) {
        discardYouTubePage(for: tabID)
        youtubePageEpochs[tabID] = UUID()
    }

    func pruneClosedYouTubePages() {
        let live = Set(sessions.flatMap(\.allTabs).filter { $0.tabType == .youtube }.map(\.id))
        for tabID in Set(youtubePages.keys).union(youtubePageEpochs.keys).subtracting(live) {
            discardYouTubePage(for: tabID)
            youtubePageEpochs.removeValue(forKey: tabID)
        }
    }

    /// Opens a video at the requested time.
    func openYouTubeVideo(_ videoId: String, startMs: Int = 0, newTab: Bool = false, preferActiveTab: Bool = false,
                    intent: TabOpeningIntent = .automatic) {
        guard mayChangePane() else { return }
        let disposition = intent.disposition(legacyNewTab: newTab, legacyPrefersCurrent: preferActiveTab && activeTab != nil)
        let secs = startMs / 1000
        guard let url = URL(string: "https://www.youtube.com/watch?v=\(videoId)" + (secs > 0 ? "&t=\(secs)s" : "")) else { return }
        var state = JSObject(); state["videoId"] = .string(JSString(videoId)); state["playlistId"] = .null
        state["url"] = .string(JSString(url.absoluteString))
        if disposition == .currentTab, let current = activeTab {
            let sameKind = current.tabType == .youtube && current.spaceId == .youtube
            if sameKind, ["videoId", "playlistId", "url"].allSatisfy({
                current.state[$0]?.stringValue?.string == state[$0]?.stringValue?.string
            }) {
                youtubeLoadRequest = YouTubeLoadRequest(visit: youtubePageVisit(for: current.id), url: url, keepMatchingPage: true)
                return
            }
            let previous = sameKind ? historyLocation(current) : nil
            if replaceCurrentTab(.youtube, in: .youtube, title: "YouTube", state: state) {
                // Record explicit video visits without recording routine web navigation.
                if let previous {
                    invalidateYouTubePage(for: current.id)
                    recordAuxiliaryLocationChange(from: previous)
                }
                return
            }
        }
        openTab(.youtube, in: .youtube, title: "YouTube", state: state)
    }

    /// The PDF library (a `pdf` tab without `pdfId`, as the original's picker).
    func openPdfLibrary(newTab: Bool = false, preferActiveTab: Bool = false,
                        intent: TabOpeningIntent = .automatic) {
        guard mayChangePane() else { return }
        let disposition = intent.disposition(legacyNewTab: newTab, legacyPrefersCurrent: preferActiveTab && activeTab != nil)
        if disposition == .currentTab {
            let previous = activeTab.flatMap { tab -> TabHistoryLocation? in
                guard tab.tabType == .pdf, tab.spaceId == .scripture,
                      tab.state["pdfId"]?.stringValue != nil else { return nil }
                return historyLocation(tab)
            }
            var state = JSObject()
            state["pdfId"] = .null
            state["page"] = .null
            state["title"] = .null
            if replaceCurrentTab(.pdf, in: .scripture, title: "PDFs", state: state) {
                // Record the switch to the library without recording individual PDF pages.
                if let previous { recordAuxiliaryLocationChange(from: previous) }
                return
            }
        }
        openTab(.pdf, in: .scripture, title: "PDFs", state: JSObject())
    }

    struct PdfDocumentVisit: Hashable {
        let tabID: String
        let pdfID: String
        let epoch: UUID?
    }

    private static func pdfDocumentID(in tab: BereanWorkspace.Tab) -> String? {
        tab.tabType == .pdf ? tab.state["pdfId"]?.stringValue?.string : nil
    }

    func pdfDocumentVisit(for tabID: String) -> PdfDocumentVisit? {
        guard let tab = findTab(tabID), let pdfID = Self.pdfDocumentID(in: tab) else { return nil }
        return PdfDocumentVisit(tabID: tabID, pdfID: pdfID, epoch: pdfDocumentEpochs[tabID])
    }

    private func invalidatePdfDocument(for tabID: String) {
        if activeTab?.id == tabID { advanceNavigationGestureGeneration() }
        pendingPdfPages.removeValue(forKey: tabID)
        pdfDocumentEpochs[tabID] = UUID()
    }

    private func pendingPdfPage(in tab: BereanWorkspace.Tab) -> Int? {
        guard let pending = pendingPdfPages[tab.id], pending.visit.pdfID == Self.pdfDocumentID(in: tab),
              pending.visit.epoch == pdfDocumentEpochs[tab.id] else { return nil }
        return pending.page
    }

    func tabIncludingPendingPdfPage(_ tab: BereanWorkspace.Tab) -> BereanWorkspace.Tab {
        guard let page = pendingPdfPage(in: tab) else { return tab }
        var snapshot = tab
        snapshot.state["page"] = .number(Double(page))
        return snapshot
    }

    func pdfPage(for visit: PdfDocumentVisit) -> Int {
        guard pdfDocumentVisit(for: visit.tabID) == visit, let tab = findTab(visit.tabID) else { return 1 }
        return pendingPdfPage(in: tab) ?? Int(exactly: tab.state["page"]?.numberValue ?? 1) ?? 1
    }

    func rememberPdfPage(_ page: Int, for visit: PdfDocumentVisit) {
        guard page > 0, pdfDocumentVisit(for: visit.tabID) == visit, pdfPage(for: visit) != page else { return }
        // PDFKit can report a page while laying out its view. Capture immediately
        // for Back, then fold it into the session during the normal debounced save.
        pendingPdfPages[visit.tabID] = (visit, page)
        if saveTask == nil { scheduleSave() }
    }

    private func flushPdfPages() {
        guard !pendingPdfPages.isEmpty else { return }
        for index in sessions.indices {
            for space in SpaceId.allCases {
                guard var tabs = sessions[index].tabs[space] else { continue }
                var changed = false
                for tabIndex in tabs.indices {
                    guard let page = pendingPdfPage(in: tabs[tabIndex]) else { continue }
                    tabs[tabIndex].state["page"] = .number(Double(page))
                    changed = true
                }
                if changed { sessions[index].tabs[space] = tabs }
            }
        }
        pendingPdfPages.removeAll()
    }

    /// Opens a PDF, optionally at a page.
    func openPdf(_ id: String, title: String, page: Int? = nil, replacing tabId: String? = nil) {
        guard mayChangePane() else { return }
        let disposition = TabOpeningIntent.automatic.disposition(legacyNewTab: false)
        var state = JSObject()
        state["pdfId"] = .string(JSString(id)); state["title"] = .string(JSString(title))
        if let page { state["page"] = .number(Double(page)) }
        if disposition == .currentTab, let current = activeTab {
            let previous = current.tabType == .pdf && current.state["pdfId"] != state["pdfId"] ? historyLocation(current) : nil
            if replaceCurrentTab(.pdf, in: .scripture, title: title, state: state) {
                if let previous { recordAuxiliaryLocationChange(from: previous) }
                return
            }
        }
        if let tabId, findTab(tabId) != nil {
            update(tabId) { $0.type = TabType.pdf.rawValue; $0.title = title; $0.state = state }
            return
        }
        openTab(.pdf, in: .scripture, title: title, state: state)
    }

    func openUtilityTab(_ type: TabType, in space: SpaceId, title: String, newTab: Bool, preferActiveTab: Bool = false,
                    intent: TabOpeningIntent = .automatic) {
        guard mayChangePane() else { return }
        let disposition = intent.disposition(legacyNewTab: newTab, legacyPrefersCurrent: preferActiveTab && activeTab != nil)
        if disposition == .currentTab, replaceCurrentTab(type, in: space, title: title, state: JSObject()) { return }
        openTab(type, in: space, title: title, state: JSObject())
    }

    // MARK: saved workspaces (same rows and state_json v2 as src/lib/workspaceSnapshot.ts)

    /// The existing desktop app restores this mosaic tree on load; the native reader keeps its
    /// layout preset per tab (BibleState.scriptureLayout), so a native save writes the desktop default.
    static let legacyDefaultPanelLayout = #"{"direction":"row","first":"bible-panel","second":"notes-panel","splitPercentage":58}"#

    func refreshWorkspaces() { savedWorkspaces = (try? workspaces?.list()) ?? [] }

    @discardableResult
    func saveWorkspace(named name: String, sessionID: String? = nil) -> Bool {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetID = sessionID ?? currentSessionId
        guard !name.isEmpty, let workspaces, let target = sessions.first(where: { $0.id == targetID }) else { return false }
        let state = WorkspaceSnapshot.stateJSON(for: target, displayOrder: displayOrders[targetID], preferredSpace: workspaceReadingSpace(targetID))
        guard (try? workspaces.save(name: name, layoutJSON: Self.legacyDefaultPanelLayout, stateJSON: state)) != nil else { return false }
        refreshWorkspaces(); return true
    }

    /// Opens (or switches to) the workspace's session `ws:<id>`, as `openWorkspaceSession` does:
    /// tab ids already open in another session get fresh ids so per-session tab rows stay distinct.
    @discardableResult
    func openWorkspace(_ id: String) -> Bool {
        let sid = WorkspaceSnapshot.sessionId(id)
        if sessions.contains(where: { $0.id == sid }) { return switchSession(sid) }
        guard let ws = try? workspaces?.load(id), mayChangePane() else { return false }
        let parsed = WorkspaceSnapshot.parse(ws.stateJSON)
        let restored = parsed.restoreSession(id: sid, name: ws.name,
                                             reservedIDs: Set(sessions.flatMap { $0.allTabs.map(\.id) }),
                                             makeID: Self.newId)
        sessions.append(restored.session)
        displayOrders[sid] = restored.displayOrder
        activateSession(sid, preferredSpace: parsed.preferredSpace)
        return true
    }

    func renameWorkspace(_ id: String, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        try? workspaces?.rename(id, to: name); refreshWorkspaces()
    }

    func deleteWorkspace(_ id: String) { try? workspaces?.delete(id); refreshWorkspaces() }

    // MARK: tabs

    func tabs(in space: SpaceId) -> [BereanWorkspace.Tab] { session.tabs(in: space) }
    func activeTabId(in space: SpaceId) -> String? { session.activeTabId[space] ?? nil }
    var activeTab: BereanWorkspace.Tab? { workspaceStore.activeTab(in: sessionIndex, space: activeSpace) }

    var activeReaderState: BibleState? {
        guard let tab = activeTab, tab.tabType == .bible else { return nil }
        return BibleState(tab.state)
    }

    func setReaderCompareMode(_ enabled: Bool, in tabId: String? = nil) {
        setReaderFlag(\.compareMode, to: enabled, in: tabId)
    }

    func setReaderStudyPanelOpen(_ enabled: Bool, in tabId: String? = nil) {
        setReaderFlag(\.rightPanelOpen, to: enabled, in: tabId)
    }

    private func setReaderFlag(_ flag: WritableKeyPath<BibleState, Bool>, to enabled: Bool, in tabId: String?) {
        guard let tab = activeTab, tab.tabType == .bible, tabId == nil || tab.id == tabId,
              BibleState(tab.state)[keyPath: flag] != enabled else { return }
        update(tab.id) { tab in
            var reader = BibleState(tab.state)
            reader[keyPath: flag] = enabled
            tab.state = reader.merged(into: tab.state)
        }
    }

    private func rememberActiveTab() {
        guard let id = activeTab?.id else { return }
        recentTabIDs.removeAll { $0 == id }
        recentTabIDs.insert(id, at: 0)
        if recentTabIDs.count > 20 { recentTabIDs.removeLast() }
        UserLibrary.defaults.set(recentTabIDs, forKey: "nativeRecentTabIDs")
        let open = Set(session.allTabs.map(\.id))
        let previous = workspaceRecentTabIDs[currentSessionId, default: []]
        workspaceRecentTabIDs[currentSessionId] = Array(([id] + previous.filter { $0 != id && open.contains($0) }).prefix(10))
        UserLibrary.defaults.set(workspaceRecentTabIDs, forKey: "nativeWorkspaceRecentTabIDs")
    }

    /// User-initiated switches must succeed before a sheet closes or a
    /// gesture commits. Structural updates use select only after preflight.
    @discardableResult
    func requestTab(_ tabId: String) -> Bool {
        guard let tab = findTab(tabId) else { return false }
        if activeTab?.id == tab.id, activeSpace == tab.spaceId { return true }
        guard mayChangePane() else { return false }
        select(tab.id, in: tab.spaceId)
        return true
    }

    func requestSpace(_ space: SpaceId) {
        guard space != activeSpace, mayChangePane() else { return }
        rememberActiveTab()
        activeSpace = space
    }

    func select(_ tabId: String, in space: SpaceId, rememberPrevious: Bool = true) {
        if activeTab?.id != tabId || activeSpace != space { advanceNavigationGestureGeneration() }
        if rememberPrevious, activeTab?.id != tabId { rememberActiveTab() }
        if let restore = scriptureHistoryRestore, restore.tabID != tabId { scriptureHistoryRestore = nil }
        sessions[sessionIndex].activeTabId[space] = tabId
        activeSpace = space
        scheduleSave()
    }

    @discardableResult
    func openTab(_ type: TabType, in space: SpaceId, title: String, state: JSObject, origin: BereanWorkspace.Tab? = nil) -> String {
        if sessions.isEmpty { seedDefault() }
        let id = Self.newId()
        let tab = BereanWorkspace.Tab(id: id, spaceId: space, type: type.rawValue, title: title, state: state, originTabId: origin?.id, originSpaceId: origin?.spaceId)
        insertTab(tab, after: activeTab?.id, inSpaceAfter: activeTabId(in: space))
        return id
    }

    private func insertTab(_ incoming: BereanWorkspace.Tab, after displayAnchor: String?, inSpaceAfter spaceAnchor: String?) {
        var tab = incoming
        if tab.tabType == .search { tab.state = SearchOptionsStore.capturing(SearchOptionsStore.restoring(tab.state)) }
        let space = tab.spaceId
        insertInDisplayOrder(tab.id, after: displayAnchor)
        var list = sessions[sessionIndex].tabs[space] ?? []
        if let spaceAnchor, let idx = list.firstIndex(where: { $0.id == spaceAnchor }) {
            list.insert(tab, at: idx + 1)
        } else {
            list.append(tab)
        }
        sessions[sessionIndex].tabs[space] = list
        select(tab.id, in: space)
    }

    /// Tab-type switcher (original TabTypeSwitcher): turns the current tab into another kind of tab in its place.
    /// Conversion preserves identity, pin, order and Back on both platforms.
    enum TabKind: String, CaseIterable { case scripture = "Scripture", notes = "Notes", lexicon = "Lexicon", search = "Search", history = "History" }
    func switchTab(_ tabId: String, to kind: TabKind) {
        guard let old = findTab(tabId), mayChangePane() else { return }
        #if os(macOS)
        // Convert the row the menu belongs to, including a background tab.
        if activeTab?.id != old.id { select(old.id, in: old.spaceId) }
        #endif
        guard activeTab?.id == old.id else { return }
        switch kind {
        case .scripture:
            openScripture(bookId: recentPassages.first?.bookId ?? "GEN", chapter: recentPassages.first?.chapter ?? 1,
                          textId: recentPassages.first?.textId, intent: .currentTab)
        case .notes: openNotesHome(intent: .currentTab)
        case .lexicon: openLexiconSearch(intent: .currentTab)
        case .search: openSearch("", intent: .currentTab)
        case .history: openHistory(intent: .currentTab)
        }
    }

    /// Closes every unpinned tab in the current workspace except `tabId` (pinned tabs stay, as in the original).
    func closeOthers(_ tabId: String) {
        guard let keep = findTab(tabId), activeTab?.id == tabId || mayChangePane() else { return }
        for t in orderedTabs where t.id != tabId && !t.isPinned { closeAfterPreflight(t.id) }
        select(keep.id, in: keep.spaceId)
    }

    /// Drop only disposable UI state once a tab has no owner. Navigation
    /// entries own decoded return data and indirectly retain page previews.
    /// Do not evict editor drafts, saved positions or other workspaces here.
    private func releaseClosedTabVisits(_ tabId: String) {
        navigationHistory.remove(tabId)
        historyBrowseOptions.removeValue(forKey: tabId)
        historyReturnRows.removeValue(forKey: tabId)
        noteListReturnTabs.removeValue(forKey: tabId)
        notesBrowseOptions.removeValue(forKey: tabId)
        notesFolderPositions.removeValue(forKey: tabId)
        notesSearchOffsets.removeValue(forKey: tabId)
        notesSearchReturnRows.removeValue(forKey: tabId)
        scriptureReadingPositions.removeValue(forKey: tabId)
        lexiconSearchPositions.removeValue(forKey: tabId)
        lexiconSearches.removeValue(forKey: tabId)
        if scriptureHistoryRestore?.tabID == tabId { scriptureHistoryRestore = nil }
        if scriptureJumpRequest?.tabID == tabId { scriptureJumpRequest = nil }
        discardYouTubePage(for: tabId)
        youtubePageEpochs.removeValue(forKey: tabId)
        invalidateScriptureEditionSelection(in: tabId)
        lexiconPanelHistory.removeValue(forKey: tabId)
        searchViewportRecords.removeValue(forKey: tabId)
        currentSearchVisits.removeValue(forKey: tabId)
        searchVisibleRows.removeValue(forKey: tabId)
        searchResultAnchors.removeValue(forKey: tabId)
        if searchHistoryRevision?.tabID == tabId { searchHistoryRevision = nil }
        compareScrollOffsets.removeValue(forKey: tabId)
        compareColumnScrollVerses.removeValue(forKey: tabId)
        compareIndependentVisitPositions.removeValue(forKey: tabId)
        compareVisitLayouts.removeValue(forKey: tabId)
        pendingCompareBookmarks.removeValue(forKey: tabId)
        compareBookmarkRecords.removeValue(forKey: tabId)
        compareSelections.removeValue(forKey: tabId)
        scripturePositionEpochs.removeValue(forKey: tabId)
        lexiconScrollOffsets.removeValue(forKey: tabId)
        lexiconScrollRenderingKeys.removeValue(forKey: tabId)
        lexiconOccurrenceOptions.removeValue(forKey: tabId)
        lexiconOccurrenceReturns.removeValue(forKey: tabId)
        if compareHistoryRestore?.tabID == tabId { compareHistoryRestore = nil }
        studyVerseFocus.removeValue(forKey: tabId)
        dailyCalendarPages.removeValue(forKey: tabId)
    }

    func close(_ tabId: String) {
        guard activeTab?.id != tabId || mayChangePane() else { return }
        closeAfterPreflight(tabId)
    }

    /// Archive and Close Others must finish one editor preflight for the
    /// entire batch before recording or removing even the first sibling.
    func closeAfterPreflight(_ tabId: String) {
        guard findTab(tabId) != nil else { return }
        let wasActive = activeTab?.id == tabId
        let ordered = orderedTabs
        let recent = recentTabIDs(in: currentSessionId)
        let returnID = TabCloseDestination.resolve(closing: tabId, ordered: ordered.map(\.id), recent: recent)
        if wasActive { advanceNavigationGestureGeneration() }
        studyPaneStates.removeValue(forKey: .init(workspace: currentSessionId, tab: tabId))
        let shared = sessions.contains { session in
            session.id != currentSessionId && session.allTabs.contains { $0.id == tabId }
        }
        if !shared { releaseClosedTabVisits(tabId) }
        defer {
            if wasActive, let id = returnID, let previous = findTab(id) { select(id, in: previous.spaceId, rememberPrevious: false) }
        }
        for sp in SpaceId.allCases {
            guard var list = sessions[sessionIndex].tabs[sp], let idx = list.firstIndex(where: { $0.id == tabId }) else { continue }
            let closed = list.remove(at: idx)
            sessions[sessionIndex].tabs[sp] = list
            if !shared, Self.pdfDocumentID(in: closed) != nil {
                // Archive restoration retains the original ID, including on an immediate return.
                invalidatePdfDocument(for: tabId)
            } else if !shared {
                pendingPdfPages.removeValue(forKey: tabId)
                pdfDocumentEpochs.removeValue(forKey: tabId)
            }
            if activeTabId(in: sp) == tabId { sessions[sessionIndex].activeTabId[sp] = list.isEmpty ? nil : list[min(idx, list.count - 1)].id }
            if closed.tabType == .note, let id = closed.state["noteId"]?.stringValue?.string {
                finalizeNoteIfClosed(id)
            }
            scheduleSave(); return
        }
    }

    func closeActiveTab() { if let t = activeTab { close(t.id) } }

    func duplicate(_ tabId: String) {
        guard mayChangePane(), var copy = findTab(tabId) else { return }
        copy.id = Self.newId()
        copy.isPinned = false
        insertTab(copy, after: tabId, inSpaceAfter: tabId)
    }

    func togglePin(_ tabId: String) { update(tabId) { $0.isPinned.toggle() } }

    func move(in space: SpaceId, from: IndexSet, to: Int) {
        var list = sessions[sessionIndex].tabs[space] ?? []
        list.move(fromOffsets: from, toOffset: to)
        sessions[sessionIndex].tabs[space] = list
        scheduleSave()
    }

    func moveTab(_ tabId: String, toSession target: String) {
        moveTabs([tabId], toSession: target)
    }

    @discardableResult
    func moveTabs(_ ids: [String], toSession target: String) -> Int {
        let sourceID = currentSessionId
        guard target != sourceID, let targetIndex = sessions.firstIndex(where: { $0.id == target }) else { return 0 }
        if let active = activeTab, ids.contains(active.id),
           !sessions[targetIndex].allTabs.contains(where: { $0.id == active.id }),
           !mayChangePane() { return 0 }
        let sourceIndex = sessionIndex
        var source = sessions[sourceIndex]
        var destination = sessions[targetIndex]
        let requested = Set(ids).subtracting(destination.allTabs.map(\.id))
        let order = orderedTabs
        let moving = order.filter { requested.contains($0.id) }
        guard !moving.isEmpty else { return 0 }
        let movedIDs = Set(moving.map(\.id))
        let sourceOrder = displayOrder(for: sourceID).filter { !movedIDs.contains($0) }
        let targetOrder = displayOrder(for: target) + moving.map(\.id)

        for space in SpaceId.allCases {
            let original = source.tabs(in: space)
            let remaining = original.filter { !movedIDs.contains($0.id) }
            let additions = moving.filter { $0.spaceId == space }
            guard !additions.isEmpty else { continue }
            source.tabs[space] = remaining
            if let current = source.activeTabId[space] ?? nil, movedIDs.contains(current),
               let index = original.firstIndex(where: { $0.id == current }) {
                let next = original.dropFirst(index + 1).first { !movedIDs.contains($0.id) }
                    ?? original.prefix(index).last { !movedIDs.contains($0.id) }
                source.activeTabId[space] = next?.id
            }
            destination.tabs[space, default: []].append(contentsOf: additions)
            if (destination.activeTabId[space] ?? nil) == nil { destination.activeTabId[space] = additions.first?.id }
        }
        let next = activeTab.flatMap { active -> BereanWorkspace.Tab? in
            guard movedIDs.contains(active.id), let index = order.firstIndex(where: { $0.id == active.id }) else { return nil }
            return order.dropFirst(index + 1).first { !movedIDs.contains($0.id) }
                ?? order.prefix(index).last { !movedIDs.contains($0.id) }
        }
        if let active = activeTab, movedIDs.contains(active.id) { advanceNavigationGestureGeneration() }
        var updated = sessions
        updated[sourceIndex] = source
        updated[targetIndex] = destination
        sessions = updated
        displayOrders[sourceID] = sourceOrder
        displayOrders[target] = targetOrder
        if let next { select(next.id, in: next.spaceId, rememberPrevious: false) }
        scheduleSave()
        return moving.count
    }

    func findTab(_ id: String) -> BereanWorkspace.Tab? {
        workspaceStore.tab(id: id, in: sessionIndex)
    }

    func update(_ tabId: String, recordHistory: Bool = true, capturePreview: Bool = true,
                retainingStudyColumn: Bool = false, _ change: (inout BereanWorkspace.Tab) -> Void) {
        for sp in SpaceId.allCases {
            guard let idx = sessions[sessionIndex].tabs[sp]?.firstIndex(where: { $0.id == tabId }) else { continue }
            let before = sessions[sessionIndex].tabs[sp]![idx]
            let sourceGeneration = navigationGestureGeneration
            // A same-tab mutation can invalidate the mounted visit before
            // history is recorded. Never sample on ordinary scroll saves.
            let outgoingPosition = recordHistory ? liveHistoryPosition(before) : nil
            change(&sessions[sessionIndex].tabs[sp]![idx])
            // Capture in the same mutation, before navigation/history or persistence can run.
            // A disappearing Search view must not cancel an options-save task.
            if sessions[sessionIndex].tabs[sp]![idx].tabType == .search {
                sessions[sessionIndex].tabs[sp]![idx].state = SearchOptionsStore.capturing(sessions[sessionIndex].tabs[sp]![idx].state)
            }
            if recordHistory, before.tabType == .bible {
                let updated = sessions[sessionIndex].tabs[sp]![idx].state
                if let columns = updated["compareColumns"], columns == before.state["compareColumns"] {
                    let moved = CompareColumn.followPassageChange(columns, from: BibleState(before.state), to: BibleState(updated))
                    if moved != columns { sessions[sessionIndex].tabs[sp]![idx].state["compareColumns"] = moved }
                }
            }
            // Explicit primary passage/range changes supersede manual Compare
            // intent. Presentation-only column reorder/pin operations retain it.
            if before.tabType == .bible, let bookmark = before.state[CompareVerseSelectionBookmark.field],
               sessions[sessionIndex].tabs[sp]![idx].tabType == .bible {
                let candidate = sessions[sessionIndex].tabs[sp]![idx]
                if candidate.state[CompareVerseSelectionBookmark.field] == bookmark,
                   Self.selectionLocation(before) != Self.selectionLocation(candidate)
                    || (candidate.state["nativeSelectedVerses"] ?? .null) != (before.state["nativeSelectedVerses"] ?? .null) {
                    sessions[sessionIndex].tabs[sp]![idx].state.remove(JSString(CompareVerseSelectionBookmark.field))
                }
            }
            let after = sessions[sessionIndex].tabs[sp]![idx]
            let readerMoved = before.tabType == .bible && (after.tabType != .bible
                || Self.selectionLocation(before) != Self.selectionLocation(after)
                || before.state["nativeSelectedVerses"] != after.state["nativeSelectedVerses"]
                || BibleState(before.state).compareMode != BibleState(after.state).compareMode)
            if readerMoved { invalidateScriptureEditionSelection(in: tabId) }
            if activeTab?.id == tabId,
               before.type != after.type || Self.navigationGestureLocation(before) != Self.navigationGestureLocation(after) {
                advanceNavigationGestureGeneration()
            }
            // Visiting the verse this sheet is already attached to is still
            // a distinct departure from its editor.
            #if os(iOS)
            let leftEditor = recordHistory && dismissedVerseNote?.tabID == tabId
            #else
            let leftEditor = false
            #endif
            let locationChanged = leftEditor || ((recordHistory || studyVerseFocus[tabId] != nil)
                && Self.location(before) != Self.location(after))
            if recordHistory, locationChanged {
                if scriptureHistoryRestore?.tabID == tabId { scriptureHistoryRestore = nil }
                if let restore = compareHistoryRestore, restore.tabID == tabId {
                    let state = BibleState(after.state)
                    if !state.compareMode || restore.passage != CompareColumn.passageKey(state, CompareColumn.resolved(in: after.state)) {
                        compareHistoryRestore = nil
                    }
                }
                if let saved = after.state["nativeSelectedVerses"], saved == before.state["nativeSelectedVerses"],
                   Self.selectionLocation(before) != Self.selectionLocation(after) {
                    sessions[sessionIndex].tabs[sp]![idx].state.remove("nativeSelectedVerses")
                }
                recordHistoryLocation(historyLocation(before, captured: outgoingPosition), in: tabId, limit: tabNavMaxStack,
                                      capturePreview: capturePreview, sourceGeneration: sourceGeneration)
            }
            // Chapter steps mutate the reader in place. The outgoing inspector
            // can be studying a different range, so snapshot it before clearing.
            var dropWord = readerMoved && locationChanged && !retainingStudyColumn
            if let focus = studyVerseFocus[tabId], locationChanged || retainingStudyColumn {
                // Reordering two identical columns can leave the navigation key
                // unchanged. Only the original column can keep a live lookup.
                if !retainingStudyColumn || !focus.survivesColumnEdit(in: after) {
                    studyVerseFocus.removeValue(forKey: tabId)
                    if focus.column != nil { dropWord = true }
                }
            }
            // Follow applies even with the inspector hidden, or after a cold
            // launch where only the saved definition survives. Clear after
            // taking the outgoing visit so tab Back can restore the full trail.
            if dropWord, after.tabType == .bible, studyPaneVisit(in: tabId)?.held == nil {
                let key = StudyPanelSlots.lexiconKey(in: before.state)
                if after.state[key] != nil, after.state[key] == before.state[key] {
                    sessions[sessionIndex].tabs[sp]![idx].state.remove(key)
                }
                lexiconPanelHistory[tabId]?[key.string] = nil
            }
            if Self.pdfDocumentID(in: before) != Self.pdfDocumentID(in: after) {
                invalidatePdfDocument(for: tabId)
            }
            if recordHistory, after.tabType == .bible, BibleState(after.state).compareMode {
                let destination = CompareHistoryDestination(state: after.state)
                if !BibleState(before.state).compareMode || CompareHistoryDestination(state: before.state) != destination {
                    let passage = destination.passage
                    let encoder = JSONEncoder()
                    encoder.outputFormatting = .sortedKeys
                    let payload = (try? encoder.encode(destination)).map { String(decoding: $0, as: UTF8.self) }
                    self.recordHistory(type: "compare", title: "Compare · \(passage.label)",
                                       bookId: passage.bookId, chapter: passage.chapter, verse: passage.verse, query: payload)
                }
            }
            if Self.compareVisitContext(in: before) != Self.compareVisitContext(in: after) {
                compareVisitLayouts.removeValue(forKey: tabId)
                clearCompareActiveVisit(for: tabId, state: after.state)
                if compareHistoryRestore?.tabID == tabId { compareHistoryRestore = nil }
            }
            if before.tabType == .search, after.tabType == .search,
               SearchViewports.configuration(in: before.state) != SearchViewports.configuration(in: after.state) {
                currentSearchVisits.removeValue(forKey: tabId)
                if let record = searchViewportRecords[tabId] ?? SearchViewports.record(in: after.state) {
                    searchViewportRecords[tabId] = SearchViewports.settingActive(nil, in: record)
                }
            }
            scheduleSave(); return
        }
    }

    // MARK: in-tab history (⌘[ / ⌘]) — the place a tab shows, not presentation details like scroll or panels

    #if os(iOS)
    /// Read-only page images belong to this process, never the library or sync payload.
    @ObservationIgnored weak var chapterSwipePreview: ChapterSwipeDeck?
    @ObservationIgnored weak var liveScriptureReader: ScripturePositionReader?
    @ObservationIgnored var navigationPageCapture: (owner: UUID, capture: () -> UIImage?, beginChapter: () -> Bool, rendered: () -> UInt64?)?
    @ObservationIgnored private let navigationPageImages = NavigationPageImages<UIImage> { image in
        autoreleasepool { image.jpegData(compressionQuality: 0.85) }
    }

    func historyPagePreview(forward: Bool) -> (title: String, image: UIImage?)? {
        guard let tab = activeTab, let target = navigationHistory.peek(in: tab.id, forward: forward) else { return nil }
        let image = navigationPageImages.pending(in: target.page) ?? target.page.data.flatMap { UIImage(data: $0) }
        return (target.verseNote == nil ? target.tab.navigationLabel : historyLabel(target), image)
    }

    private func captureHistoryPage(_ location: TabHistoryLocation, generation: UInt64) {
        // A second synchronous jump can happen before the first destination
        // was rendered. Do not give the new visit pixels from the prior note.
        guard activeTab?.id == location.tab.id, let source = navigationPageCapture,
              source.rendered() == generation,
              let image = chapterSwipePreview?.historySource ?? source.capture() else { return }
        navigationPageImages.capture(image, in: location.page)
    }
    #endif

    private func recordHistoryLocation(_ location: TabHistoryLocation, in tabID: String, limit: Int,
                                       capturePreview: Bool = true, sourceGeneration: UInt64) {
        navigationHistory.record(location, in: tabID, limit: limit)
        #if os(iOS)
        // Recording first releases abandoned Forward pages. A duplicate
        // location keeps the original stack entry, so refresh its image.
        guard capturePreview, let saved = navigationHistory.peek(in: tabID, forward: false) else { return }
        if !navigationPageImages.reuse(from: location.page, in: saved.page) {
            captureHistoryPage(saved, generation: sourceGeneration)
        }
        #endif
    }

    private struct TabHistoryLocation: Equatable {
        #if os(iOS)
        let page = NavigationPageStore.Page()
        var verseNote: VerseNoteVisit?

        // A cache miss must never turn the same destination into another visit.
        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.tab == rhs.tab && lhs.notesOptions == rhs.notesOptions && lhs.notesReturnTab == rhs.notesReturnTab
                && lhs.compareSelection == rhs.compareSelection && lhs.compareViewport == rhs.compareViewport
                && lhs.searchViewport == rhs.searchViewport && lhs.calendarPage == rhs.calendarPage
                && lhs.studyPane == rhs.studyPane && lhs.studyFocus == rhs.studyFocus
                && lhs.lexiconBackStacks == rhs.lexiconBackStacks && lhs.verseNote == rhs.verseNote
        }
        #endif
        var tab: BereanWorkspace.Tab
        var notesOptions: NotesHomeView.BrowseOptions?
        var notesReturnTab: String?
        var compareSelection: CompareSelectionSnapshot?
        var compareViewport: CompareViewportSnapshot?
        var searchViewport: SearchViewportVisit?
        var calendarPage: DailyNoteCalendar.Page?
        var studyPane: StudyPaneVisit?
        var studyFocus: StudyVerseFocus?
        // These bounded arrays hold Strong’s IDs only. Swift shares their
        // storage until a word is opened or panel Back is used.
        var lexiconBackStacks: [String: [String]]?
    }

    #if os(iOS)
    // The inspector must finish dismissing before UIKit can replace its host.
    // Record it as open only in the outgoing visit, never in the destination.
    @ObservationIgnored private var dismissedStudySource: BereanWorkspace.Tab?

    @ObservationIgnored private var dismissedVerseNote: (tabID: String, source: VerseNoteVisit)?

    /// Called only by the guarded dismissal of a saved verse editor. Do not
    /// attach its route to subsequent navigation, even if the link fails.
    func followVerseNoteLink(from source: VerseNoteVisit, in tabID: String, perform: () -> Void) {
        guard let reader = activeTab, reader.id == tabID, reader.tabType == .bible,
              source.edition == ChapterEdition(BibleState(reader.state)),
              !BibleState(reader.state).compareMode else { return }
        dismissedVerseNote = (tabID, source)
        defer { dismissedVerseNote = nil }
        perform()
    }

    func performAfterStudyDismissal(from tabID: String, _ action: () -> Void) {
        guard let reader = activeTab, reader.id == tabID, reader.tabType == .bible else { return }
        dismissedStudySource = reader
        defer { dismissedStudySource = nil }
        action()
    }
    #endif

    /// UIKit can leave a moving page before didEndDecelerating persists its
    /// final position. Read the mounted visit once, without writing the tab
    /// or triggering another history transaction. Never borrow a sibling's
    /// viewport or a partially restored destination.
    private func liveHistoryPosition(_ tab: BereanWorkspace.Tab) -> ScriptureReadingPosition? {
        #if os(iOS)
        guard tab.tabType == .bible, let reader = liveScriptureReader,
              let visit = reader.mountedVisit, visit.tabID == tab.id,
              visit == navigationGestureVisit, !BibleState(tab.state).compareMode,
              scriptureHistoryRestore?.tabID != tab.id else { return nil }
        return reader.capture(nil)
        #else
        return nil
        #endif
    }

    private func historyLocation(_ tab: BereanWorkspace.Tab) -> TabHistoryLocation {
        historyLocation(tab, captured: liveHistoryPosition(tab))
    }

    private func historyLocation(_ tab: BereanWorkspace.Tab, captured: ScriptureReadingPosition?) -> TabHistoryLocation {
        var snapshot = tabIncludingPendingPdfPage(tab)
        if tab.tabType == .bible {
            snapshot.state = applyingCompareBookmarks(in: tab.state, tabID: tab.id)
            #if os(iOS)
            if dismissedStudySource == tab { snapshot.state["rightPanelOpen"] = .bool(true) }
            #endif
        }
        var compareSelection: CompareSelectionSnapshot?
        var compareViewport: CompareViewportSnapshot?
        var searchViewport: SearchViewportVisit?
        if tab.tabType == .search {
            let configuration = SearchViewports.configuration(in: tab.state)
            let record = searchViewportRecords[tab.id] ?? SearchViewports.record(in: tab.state)
            if let record {
                searchViewportRecords[tab.id] = record
                snapshot.state = SearchViewports.installing(record, in: tab.state)
            }
            let live = currentSearchVisits[tab.id]
            let active = record.flatMap(SearchViewports.active)
            searchViewport = [live, active].compactMap { $0 }.first { $0.configuration == configuration }
                ?? SearchViewportVisit(configuration: configuration, context: nil, row: nil)
        }
        if tab.tabType == .bible {
            let state = BibleState(tab.state)
            let chapter = ChapterEdition(state).key
            if state.compareMode {
                let passage = CompareColumn.passageKey(state, CompareColumn.resolved(in: tab.state))
                if let saved = compareSelections[tab.id], saved.passage == passage { compareSelection = saved }
                var independent = compareIndependentVisitPositions[tab.id, default: [:]]
                let presentation = compareVisitPresentation(in: tab, state: snapshot.state)
                let context = Self.compareVisitContext(in: tab)
                let active = context.flatMap { CompareViewports.activeVisit(in: snapshot.state, context: $0) }
                if let active {
                    for (column, anchor) in active {
                        let key = CompareIndependentVisitKey(passage: passage, column: column)
                        if independent[key] == nil { independent[key] = anchor }
                    }
                }
                compareViewport = CompareViewportSnapshot(passage: passage,
                    context: presentation?.context, shared: presentation?.shared, coordinate: presentation?.coordinate,
                    sourceJump: Self.pendingCompareJump(in: tab, state: snapshot.state),
                    verses: compareColumnScrollVerses[tab.id, default: [:]], independent: independent)
            } else if let position = (captured ?? scriptureReadingPositions[tab.id]?[chapter])?.persisted,
                      position != ReaderViewports.position(in: snapshot.state, chapter: chapter) {
                snapshot.state = ReaderViewports.updating(snapshot.state, chapter: chapter, position: position)
            }
        }
        // A search and a definition may share a tab, never an outgoing search
        // viewport. Otherwise returning to G3056 can acquire the preceding query.
        if tab.tabType == .lexicon, tab.state["strongsNum"]?.stringValue?.string.isEmpty != false,
           let search = lexiconSearches[tab.id] {
            snapshot.state["searchQuery"] = .string(JSString(search.query))
            snapshot.state["searchLang"] = .string(JSString(search.lang))
            let context = LexiconSearchView.ScrollContext(query: search.query.trimmingCharacters(in: .whitespacesAndNewlines), lang: search.lang)
            let saved = LexiconSearchView.ScrollContext(query: (tab.state["searchQuery"]?.stringValue?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                                                        lang: tab.state["searchLang"]?.stringValue?.string ?? "all")
            let offset = lexiconSearchPositions[tab.id]?[context]
                ?? (saved == context ? CGFloat(tab.state["searchScrollTop"]?.numberValue ?? 0) : 0)
            snapshot.state["searchScrollTop"] = .number(Double(offset))
        }
        let location = TabHistoryLocation(tab: snapshot, notesOptions: notesBrowseOptions[tab.id],
                                          notesReturnTab: noteListReturnTabs[tab.id], compareSelection: compareSelection,
                                          compareViewport: compareViewport, searchViewport: searchViewport,
                                          calendarPage: tab.tabType == .calendar ? dailyCalendarPages[tab.id] : nil,
                                          studyPane: tab.tabType == .bible ? studyPaneVisit(in: tab.id) : nil,
                                          studyFocus: tab.tabType == .bible ? studyFocus(in: tab.id, state: BibleState(tab.state)) : nil,
                                          lexiconBackStacks: tab.tabType == .bible ? lexiconPanelHistory[tab.id] : nil)
        #if os(iOS)
        var visit = location
        if tab.tabType == .bible {
            if let source = dismissedVerseNote, source.tabID == tab.id {
                visit.verseNote = source.source
            } else if let restore = scriptureHistoryRestore, restore.tabID == tab.id,
                      restore.edition == ChapterEdition(BibleState(tab.state)) {
                // A rapid reversal may precede the first UIKit layout.
                visit.verseNote = restore.verseNote
            }
        }
        return visit
        #else
        return location
        #endif
    }

    /// Explicit location editing keeps this tab's identity, pin and sidebar position,
    /// including when the destination belongs to another Space or content type.
    @discardableResult
    private func replaceCurrentTab(_ type: TabType, in space: SpaceId, title: String, state: JSObject,
                                   origin: BereanWorkspace.Tab? = nil) -> Bool {
        guard let current = activeTab else { return false }
        if current.tabType == .bible {
            invalidateScriptureEditionSelection(in: current.id)
        }
        if current.tabType == type, current.spaceId == space {
            let previousPdfVisit = type == .pdf ? pdfDocumentVisit(for: current.id) : nil
            let previousPdfPage = previousPdfVisit == nil ? nil : pendingPdfPage(in: current)
            update(current.id) { tab in
                tab.state = state
                tab.originTabId = origin?.id == tab.id ? nil : origin?.id
                tab.originSpaceId = origin?.id == tab.id ? nil : origin?.spaceId
                if let previousPdfPage, state["page"] == nil, Self.pdfDocumentID(in: tab) == previousPdfVisit?.pdfID {
                    tab.state["page"] = .number(Double(previousPdfPage))
                }
                tab.title = title
            }
            if let previousPdfVisit, pdfDocumentVisit(for: current.id) == previousPdfVisit {
                invalidatePdfDocument(for: current.id)
            }
            return true
        }
        let previous = historyLocation(current)
        let sourceGeneration = navigationGestureGeneration
        #if os(iOS)
        // A cross-Space replacement removes the host from activeSpace before recording history.
        // Capture while the outgoing host still owns this scene.
        if current.spaceId != space { captureHistoryPage(previous, generation: sourceGeneration) }
        #endif
        let distinctOrigin = origin?.id == current.id ? nil : origin
        let destination = BereanWorkspace.Tab(id: current.id, spaceId: space, type: type.rawValue,
                                              title: title, state: type == .search ? SearchOptionsStore.capturing(state) : state,
                                              originTabId: distinctOrigin?.id, originSpaceId: distinctOrigin?.spaceId)
        guard sessions[sessionIndex].replaceTabContent(current.id, with: destination) != nil else { return false }
        if current.tabType == .pdf || type == .pdf { invalidatePdfDocument(for: current.id) }
        if current.tabType == .youtube || type == .youtube { invalidateYouTubePage(for: current.id) }
        if scriptureHistoryRestore?.tabID == current.id { scriptureHistoryRestore = nil }
        if compareHistoryRestore?.tabID == current.id { compareHistoryRestore = nil }
        advanceNavigationGestureGeneration()
        recordHistoryLocation(previous, in: current.id, limit: tabNavMaxStack, sourceGeneration: sourceGeneration)
        noteListReturnTabs.removeValue(forKey: current.id)
        notesBrowseOptions.removeValue(forKey: current.id)
        dailyCalendarPages.removeValue(forKey: current.id)
        studyPaneStates.removeValue(forKey: .init(workspace: currentSessionId, tab: current.id))
        lexiconSearches.removeValue(forKey: current.id)
        studyVerseFocus.removeValue(forKey: current.id)
        lexiconPanelHistory.removeValue(forKey: current.id)
        activeSpace = space
        scheduleSave()
        return true
    }

    private func restoreLocation(_ location: TabHistoryLocation, for id: String) {
        var destination = location.tab
        let current = findTab(id)
        if let current {
            let bookmarks = applyingCompareBookmarks(in: current.state, tabID: id)
            if destination.tabType == .bible {
                destination.state = CompareViewports.clearingPendingSourceJump(
                    in: CompareViewports.merging(current: bookmarks, into: destination.state))
            }
        }
        var stagedSearch: JSObject?
        if destination.tabType == .search {
            let latest = searchViewportRecords[id] ?? findTab(id).flatMap { SearchViewports.record(in: $0.state) } ?? JSObject()
            let configuration = SearchViewports.configuration(in: destination.state)
            let visit = location.searchViewport.flatMap { $0.configuration == configuration ? $0 : nil }
                ?? SearchViewportVisit(configuration: configuration, context: nil, row: nil)
            let record = SearchViewports.settingActive(visit, in: latest)
            destination.state = SearchViewports.installing(record, in: destination.state)
            stagedSearch = record
        }
        if destination.tabType == .bible {
            let reader = BibleState(destination.state)
            if !reader.compareMode { advanceScripturePositionEpoch(for: id, edition: ChapterEdition(reader)) }
        }
        guard sessions[sessionIndex].replaceTabContent(id, with: destination) != nil else { return }
        if current?.tabType == .pdf || destination.tabType == .pdf { invalidatePdfDocument(for: id) }
        if current?.tabType == .youtube || destination.tabType == .youtube { invalidateYouTubePage(for: id) }
        if destination.tabType == .bible { cacheCompareBookmarkState(destination.state, for: id) }
        currentSearchVisits.removeValue(forKey: id)
        if let stagedSearch {
            searchResultAnchors.removeValue(forKey: id)
            searchViewportRecords[id] = stagedSearch
            searchHistoryRevision = (id, UUID())
        } else if searchHistoryRevision?.tabID == id {
            searchHistoryRevision = nil
        }
        compareVisitLayouts.removeValue(forKey: id)
        var stagedVisit = false
        scriptureHistoryRestore = nil
        compareHistoryRestore = nil
        compareSelections[id] = location.compareSelection
        if scriptureJumpRequest?.tabID == id { scriptureJumpRequest = nil }
        invalidateScriptureEditionSelection(in: id)
        if location.tab.tabType == .bible {
            let state = BibleState(location.tab.state)
            if state.compareMode {
                let columns = CompareColumn.resolved(in: location.tab.state)
                let passage = CompareColumn.passageKey(state, columns)
                let viewport = location.compareViewport.flatMap { $0.passage == passage ? $0 : nil }
                    ?? CompareViewportSnapshot(passage: passage, context: nil, shared: nil, coordinate: nil,
                                               sourceJump: nil, verses: [:], independent: [:])
                let restored = viewport.restoring(verses: compareColumnScrollVerses[id, default: [:]],
                                                  independent: compareIndependentVisitPositions[id, default: [:]])
                compareScrollOffsets[id]?.removeValue(forKey: "aligned|" + passage)
                compareScrollOffsets[id]?.removeValue(forKey: "stacked|" + passage)
                compareColumnScrollVerses[id] = restored.verses
                compareIndependentVisitPositions[id] = restored.independent
                let context = viewport.context.flatMap { saved in
                    saved == Self.compareVisitContext(in: destination, layout: saved.layout) ? saved : nil
                }
                compareHistoryRestore = CompareHistoryRestore(tabID: id, passage: passage, layout: context?.layout,
                                                              sourceJump: viewport.sourceJump)
                // Stage the selected visit before the pane measures anything.
                // An immediate lifecycle save must already reopen this visit.
                if let context, context.layout == .independent {
                    var anchors: [CompareBookmarkColumn: CompareBookmarkAnchor] = [:]
                    for column in columns {
                        guard let identity = column.bookmarkColumn else { continue }
                        let key = CompareIndependentVisitKey(passage: passage, column: identity)
                        let verse = viewport.verses[passage + "|column:\(column.id)"]
                        anchors[identity] = viewport.independent[key] ?? verse.flatMap { CompareBookmarkAnchor(verse: $0) }
                    }
                    cacheCompareBookmarkState(CompareViewports.settingActiveVisit(in: destination.state, context: context,
                                                                                 anchors: anchors), for: id)
                    stagedVisit = true
                } else if let context, let shared = viewport.shared {
                    stageSharedCompareVisit(shared, for: id, context: context, coordinate: viewport.coordinate)
                    stagedVisit = true
                }
            } else {
                let edition = ChapterEdition(state)
                let position = ReaderViewports.position(in: location.tab.state, chapter: edition.key).map(ScriptureReadingPosition.init)
                scriptureReadingPositions[id, default: [:]][edition.key] = position
                scriptureHistoryRestore = ScriptureHistoryRestore(tabID: id, edition: edition,
                    position: position ?? ScriptureReadingPosition(offset: 0, verse: state.verse))
                #if os(iOS)
                scriptureHistoryRestore?.verseNote = location.verseNote
                #endif
            }
        }
        notesBrowseOptions[id] = location.notesOptions
        dailyCalendarPages[id] = location.calendarPage
        noteListReturnTabs[id] = location.notesReturnTab
        if !stagedVisit {
            clearCompareActiveVisit(for: id, state: destination.state)
        }
        if let sourceJump = location.compareViewport?.sourceJump,
           let context = Self.compareVisitContext(in: destination), BibleState(destination.state).verse == sourceJump {
            cacheCompareBookmarkState(CompareViewports.settingPendingSourceJump(
                in: compareBookmarkState(destination.state, for: id), context: context, verse: sourceJump), for: id)
        }
        if location.tab.tabType == .lexicon, location.tab.state["strongsNum"]?.stringValue?.string.isEmpty != false {
            let search = (query: location.tab.state["searchQuery"]?.stringValue?.string ?? "",
                          lang: location.tab.state["searchLang"]?.stringValue?.string ?? "all")
            lexiconSearches[id] = search
            let context = LexiconSearchView.ScrollContext(query: search.query.trimmingCharacters(in: .whitespacesAndNewlines), lang: search.lang)
            lexiconSearchPositions[id, default: [:]][context] = CGFloat(location.tab.state["searchScrollTop"]?.numberValue ?? 0)
            seedLexiconSearch(in: id)
        } else {
            lexiconSearches.removeValue(forKey: id)
            if lexiconSearchRequest?.tabID == id { lexiconSearchRequest = nil }
        }
        notesSearchSeed += 1
        studyVerseFocus[id] = location.studyFocus
        lexiconPanelHistory[id] = location.lexiconBackStacks
        let owner = StudyPassage.Owner(workspace: currentSessionId, tab: id)
        if let pane = location.studyPane {
            studyPaneState(for: id).visit = pane
        } else {
            studyPaneStates.removeValue(forKey: owner)
        }
        activeSpace = location.tab.spaceId
        scheduleSave()
    }

    @ObservationIgnored var historyBrowseOptions: [String: HistoryView.BrowseOptions] = [:]
    @ObservationIgnored var compareScrollOffsets: [String: [String: CGFloat]] = [:]
    @ObservationIgnored var compareColumnScrollVerses: [String: [String: Int]] = [:]
    struct CompareIndependentVisitKey: Hashable {
        let passage: String
        let column: CompareBookmarkColumn
    }

    // Each history entry owns a value snapshot, so old destination caches can
    // be discarded without losing any visits still on Back or Forward.
    nonisolated private static let compareIndependentVisitCapacity = 96
    @ObservationIgnored private(set) var compareIndependentVisitPositions: [String: [CompareIndependentVisitKey: CompareBookmarkAnchor]] = [:]

    func rememberCompareIndependentVisit(_ anchor: CompareBookmarkAnchor, for tabId: String, key: CompareIndependentVisitKey) {
        if compareIndependentVisitPositions[tabId]?[key] == nil,
           let existing = compareIndependentVisitPositions[tabId], existing.count >= Self.compareIndependentVisitCapacity,
           let stale = existing.keys.first(where: { $0.passage != key.passage }) ?? existing.keys.first {
            compareIndependentVisitPositions[tabId]?.removeValue(forKey: stale)
        }
        compareIndependentVisitPositions[tabId, default: [:]][key] = anchor
    }

    @ObservationIgnored var compareSelections: [String: CompareSelectionSnapshot] = [:]
    // Live semantic bookmarks stay out of SwiftUI observation while scrolling.
    // The bounded field is folded into local tab state once the existing save
    // debounce settles, and synchronously when a lifecycle flush is requested.
    private struct PendingCompareBookmark {
        let anchor: CompareBookmarkAnchor
        let order: UInt64
    }
    @ObservationIgnored private var compareBookmarkOrder: UInt64 = 0
    @ObservationIgnored private var pendingCompareBookmarks: [String: [CompareBookmarkScope: PendingCompareBookmark]] = [:]
    @ObservationIgnored private var compareBookmarkRecords: [String: JSObject] = [:]

    private struct CompareVisitPresentation {
        let context: CompareActiveVisitContext
        var shared: CompareViewports.SharedVisit?
        var coordinate: CompareSharedCoordinate?
    }
    @ObservationIgnored private var compareVisitLayouts: [String: CompareVisitPresentation] = [:]

    func rememberCompareVisitLayout(for tabId: String, layout: CompareActiveVisitContext.Layout) {
        guard activeTab?.id == tabId, let context = compareVisitContext(for: tabId, layout: layout),
              compareVisitLayouts[tabId]?.context != context else { return }
        compareVisitLayouts[tabId] = CompareVisitPresentation(context: context)
    }

    func compareVisitContext(for tabId: String, layout: CompareActiveVisitContext.Layout) -> CompareActiveVisitContext? {
        findTab(tabId).flatMap { Self.compareVisitContext(in: $0, layout: layout) }
    }

    private static func compareVisitContext(in tab: BereanWorkspace.Tab,
                                            layout: CompareActiveVisitContext.Layout = .independent) -> CompareActiveVisitContext? {
        guard tab.tabType == .bible else { return nil }
        let state = BibleState(tab.state)
        guard state.compareMode,
              let source = CompareBookmarkDestination(textID: state.translation, bookID: state.bookId, chapter: state.chapter)
        else { return nil }
        let columns = CompareColumn.resolved(in: tab.state)
        let identities = columns.compactMap(\.bookmarkColumn)
        guard identities.count == columns.count else { return nil }
        let pinned = Set(columns.filter(\.isPinned).compactMap { $0.bookmarkColumn?.id })
        return CompareActiveVisitContext(source: source, columns: identities,
                                         syncScrolling: tab.state["compareSyncScroll"]?.boolValue ?? true,
                                         pinnedColumnIDs: pinned, layout: layout)
    }

    private func compareVisitPresentation(in tab: BereanWorkspace.Tab, state: JSObject) -> CompareVisitPresentation? {
        if var observed = compareVisitLayouts[tab.id],
           observed.context == Self.compareVisitContext(in: tab, layout: observed.context.layout) {
            if observed.context.layout != .independent {
                observed.shared = observed.shared ?? CompareViewports.sharedActiveVisit(in: state, context: observed.context) ?? .empty
            }
            return observed
        }
        guard CompareViewports.hasActiveVisit(in: state) else { return nil }
        for layout in [CompareActiveVisitContext.Layout.aligned, .stacked] {
            if let context = Self.compareVisitContext(in: tab, layout: layout),
               let shared = CompareViewports.sharedActiveVisit(in: state, context: context) {
                return CompareVisitPresentation(context: context, shared: shared)
            }
        }
        if let context = Self.compareVisitContext(in: tab), CompareViewports.activeVisit(in: state, context: context) != nil {
            return CompareVisitPresentation(context: context)
        }
        return nil
    }

    private func compareBookmarkState(_ original: JSObject, for tabId: String) -> JSObject {
        guard let records = compareBookmarkRecords[tabId] else { return original }
        var state = original
        state[CompareViewports.field] = records.isEmpty ? nil : .object(records)
        return state
    }

    private func cacheCompareBookmarkState(_ state: JSObject, for tabId: String) {
        compareBookmarkRecords[tabId] = state[CompareViewports.field]?.objectValue ?? JSObject()
    }

    func compareActiveVisit(for tabId: String) -> [CompareBookmarkColumn: CompareBookmarkAnchor]? {
        guard let tab = findTab(tabId) else { return nil }
        let state = compareBookmarkState(tab.state, for: tabId)
        guard CompareViewports.hasActiveVisit(in: state), let context = Self.compareVisitContext(in: tab) else { return nil }
        return CompareViewports.activeVisit(in: state, context: context)
    }

    func stageIndependentCompareVisit(_ anchors: [CompareBookmarkColumn: CompareBookmarkAnchor], for tabId: String,
                                      context: CompareActiveVisitContext) {
        // A missing pane in an active visit suppresses its ordinary bookmark fallback.
        guard activeTab?.id == tabId, let tab = findTab(tabId), context.layout == .independent,
              context == Self.compareVisitContext(in: tab), !anchors.isEmpty,
              Set(anchors.keys) == Set(context.columns) else { return }
        let state = compareBookmarkState(tab.state, for: tabId)
        guard Self.pendingCompareJump(in: tab, state: state) == nil else { return }
        let updated = CompareViewports.settingActiveVisit(in: state, context: context, anchors: anchors)
        guard CompareViewports.activeVisit(in: updated, context: context) == anchors else { return }
        compareVisitLayouts[tabId] = CompareVisitPresentation(context: context)
        if updated != state {
            cacheCompareBookmarkState(updated, for: tabId)
            if saveTask == nil { scheduleSave() }
        }
    }

    func recordCompareActiveVisitPane(_ anchor: CompareBookmarkAnchor, for tabId: String, column: CompareBookmarkColumn) {
        guard activeTab?.id == tabId, let tab = findTab(tabId) else { return }
        let state = compareBookmarkState(tab.state, for: tabId)
        guard CompareViewports.hasActiveVisit(in: state), let context = Self.compareVisitContext(in: tab),
              context.columns.contains(column), let anchors = CompareViewports.activeVisit(in: state, context: context),
              anchors[column] != anchor else { return }
        cacheCompareBookmarkState(
            CompareViewports.updatingActiveVisit(in: state, context: context, anchors: [column: anchor]), for: tabId)
        if saveTask == nil { scheduleSave() }
    }

    func compareSharedActiveVisit(for tabId: String, context: CompareActiveVisitContext) -> CompareViewports.SharedVisit? {
        guard let tab = findTab(tabId), context == Self.compareVisitContext(in: tab, layout: context.layout) else { return nil }
        return CompareViewports.sharedActiveVisit(in: compareBookmarkState(tab.state, for: tabId), context: context)
    }

    func compareSharedCoordinate(for tabId: String, context: CompareActiveVisitContext,
                                 anchor: CompareBookmarkAnchor) -> CompareSharedCoordinate? {
        guard let presentation = compareVisitLayouts[tabId], presentation.context == context,
              presentation.shared == .position(anchor) else { return nil }
        return presentation.coordinate
    }

    func rememberSharedCompareVisit(_ visit: CompareViewports.SharedVisit, for tabId: String, context: CompareActiveVisitContext,
                                    coordinate: CompareSharedCoordinate? = nil, updateActive: Bool = false) {
        guard activeTab?.id == tabId, context == compareVisitContext(for: tabId, layout: context.layout) else { return }
        if updateActive, let active = compareSharedActiveVisit(for: tabId, context: context), active != visit {
            stageSharedCompareVisit(visit, for: tabId, context: context)
        }
        compareVisitLayouts[tabId] = CompareVisitPresentation(context: context, shared: visit, coordinate: coordinate)
    }

    func stageSharedCompareVisit(_ visit: CompareViewports.SharedVisit, for tabId: String, context: CompareActiveVisitContext,
                                 coordinate: CompareSharedCoordinate? = nil, resolvingJump: Bool = false) {
        guard let tab = findTab(tabId), context == Self.compareVisitContext(in: tab, layout: context.layout) else { return }
        let state = compareBookmarkState(tab.state, for: tabId)
        let base = resolvingJump ? CompareViewports.clearingPendingSourceJump(in: state) : state
        let updated = CompareViewports.settingSharedActiveVisit(in: base, context: context, visit: visit)
        guard CompareViewports.sharedActiveVisit(in: updated, context: context) == visit else { return }
        compareVisitLayouts[tabId] = CompareVisitPresentation(context: context, shared: visit, coordinate: coordinate)
        if resolvingJump, let request = scriptureJumpRequest, request.tabID == tabId,
           request.chapter == ChapterEdition(BibleState(tab.state)) {
            resolvedSharedCompareJumpRevision = request.revision
        }
        if updated != state {
            cacheCompareBookmarkState(updated, for: tabId)
            if saveTask == nil { scheduleSave() }
        }
    }

    private func clearCompareActiveVisit(for tabId: String, state: JSObject) {
        let state = compareBookmarkState(state, for: tabId)
        if CompareViewports.hasActiveVisit(in: state) {
            cacheCompareBookmarkState(CompareViewports.clearingActiveVisit(in: state), for: tabId)
        }
    }

    func compareBookmarkPosition(for tabId: String, scope: CompareBookmarkScope) -> CompareBookmarkAnchor? {
        guard let tab = findTab(tabId), validCompareBookmarkScope(scope, in: tab) else { return nil }
        if let pending = pendingCompareBookmarks[tabId]?[scope] { return pending.anchor }
        return CompareViewports.position(in: compareBookmarkState(tab.state, for: tabId), scope: scope)
    }

    func recordCompareBookmark(for tabId: String, scope: CompareBookmarkScope, anchor: CompareBookmarkAnchor) {
        guard activeTab?.id == tabId, let tab = findTab(tabId),
              validCompareBookmarkScope(scope, in: tab),
              compareBookmarkPosition(for: tabId, scope: scope) != anchor else { return }
        guard scope.accepts(anchor) else { return }
        compareBookmarkOrder &+= 1
        pendingCompareBookmarks[tabId, default: [:]][scope] = PendingCompareBookmark(anchor: anchor, order: compareBookmarkOrder)
        // Pixel samples can arrive each frame; the queued save drains the
        // newest values without rebuilding its timer on every sample.
        if anchor.precision == nil || saveTask == nil {
            scheduleSave()
        }
    }

    private func validCompareBookmarkScope(_ scope: CompareBookmarkScope, in tab: BereanWorkspace.Tab) -> Bool {
        guard tab.tabType == .bible else { return false }
        let state = BibleState(tab.state)
        guard state.compareMode,
              let source = CompareBookmarkDestination(textID: state.translation, bookID: state.bookId, chapter: state.chapter) else { return false }
        let resolved = CompareColumn.resolved(in: tab.state)
        let columns = resolved.compactMap(\.bookmarkColumn)
        guard columns.count == resolved.count, Set(columns.map(\.id)).count == columns.count else { return false }
        switch scope {
        case .independent(let column): return columns.contains(column)
        case .aligned(let anchor, let configured), .stacked(let anchor, let configured):
            return anchor == source && configured == columns
        }
    }

    private func applyingCompareBookmarks(in original: JSObject, tabID: String) -> JSObject {
        var state = compareBookmarkState(original, for: tabID)
        if let pending = pendingCompareBookmarks[tabID] {
            for (scope, value) in pending.sorted(by: { $0.value.order < $1.value.order }) {
                state = CompareViewports.updating(state, scope: scope, position: value.anchor)
            }
        }
        // Remember even an empty map so history cannot resurrect an evicted bookmark.
        cacheCompareBookmarkState(state, for: tabID)
        pendingCompareBookmarks.removeValue(forKey: tabID)
        return state
    }

    private func flushCompareBookmarks() {
        // History capture can drain the pending queue into the ignored records
        // before the next save. Include those records in the lifecycle flush too.
        let pendingIDs = Set(pendingCompareBookmarks.keys).union(compareBookmarkRecords.keys)
        guard !pendingIDs.isEmpty else { return }
        for workspace in sessions.indices {
            for space in SpaceId.allCases {
                guard var tabs = sessions[workspace].tabs[space] else { continue }
                var changed = false
                for index in tabs.indices where pendingIDs.contains(tabs[index].id) {
                    let state = applyingCompareBookmarks(in: tabs[index].state, tabID: tabs[index].id)
                    if tabs[index].tabType == .bible, state != tabs[index].state {
                        tabs[index].state = state
                        changed = true
                    }
                }
                if changed { sessions[workspace].tabs[space] = tabs }
            }
        }
    }
    private struct CompareViewportSnapshot: Equatable {
        let passage: String
        let context: CompareActiveVisitContext?
        let shared: CompareViewports.SharedVisit?
        let coordinate: CompareSharedCoordinate?
        let sourceJump: Int?
        let verses: [String: Int]
        let independent: [CompareIndependentVisitKey: CompareBookmarkAnchor]

        init(passage: String, context: CompareActiveVisitContext?, shared: CompareViewports.SharedVisit?,
             coordinate: CompareSharedCoordinate?, sourceJump: Int?,
             verses: [String: Int],
             independent: [CompareIndependentVisitKey: CompareBookmarkAnchor]) {
            self.passage = passage
            self.context = context
            self.shared = shared
            self.coordinate = coordinate
            self.sourceJump = sourceJump
            self.verses = verses.filter { Self.hasColumnKey($0.key, for: passage) }
            self.independent = independent.filter { $0.key.passage == passage }
        }

        // A visit with no bookmark clears the destination's later bookmark.
        func restoring(verses: [String: Int],
                       independent: [CompareIndependentVisitKey: CompareBookmarkAnchor])
            -> (verses: [String: Int], independent: [CompareIndependentVisitKey: CompareBookmarkAnchor]) {
            let otherVerses = verses.filter { !Self.hasColumnKey($0.key, for: passage) }
            let remaining = max(0, AppModel.compareIndependentVisitCapacity - self.independent.count)
            let otherIndependent = independent.lazy.filter { $0.key.passage != passage }.prefix(remaining)
            var restoredIndependent = self.independent
            for (key, anchor) in otherIndependent { restoredIndependent[key] = anchor }
            return (otherVerses.merging(self.verses) { _, restored in restored },
                    restoredIndependent)
        }

        private static func hasColumnKey(_ key: String, for passage: String) -> Bool {
            key.hasPrefix(passage + "|column:")
        }
    }

    struct CompareHistoryRestore: Equatable {
        let tabID: String
        let passage: String
        let layout: CompareActiveVisitContext.Layout?
        let sourceJump: Int?
        let revision = UUID()
    }

    struct CompareSharedCoordinate: Equatable {
        let rendering: String
        let offset: CGFloat
    }
    var compareHistoryRestore: CompareHistoryRestore?
    @ObservationIgnored private(set) var resolvedSharedCompareJumpRevision: UUID?

    /// Explicit verse commands jump to the requested selection. Ordinary Compare visits restore scrolling.
    func prepareCompareJump(in tabId: String, edition: ChapterEdition) {
        update(tabId, recordHistory: false) { Self.clearSavedCompareSelection(in: &$0.state) }
        compareSelections.removeValue(forKey: tabId)
        if compareHistoryRestore?.tabID == tabId { compareHistoryRestore = nil }
        let prefix = edition.key + "|"
        compareScrollOffsets[tabId] = compareScrollOffsets[tabId]?.filter {
            !$0.key.hasPrefix("aligned|" + prefix) && !$0.key.hasPrefix("stacked|" + prefix)
        }
        compareColumnScrollVerses[tabId] = compareColumnScrollVerses[tabId]?.filter { !$0.key.hasPrefix(prefix) }
        compareIndependentVisitPositions[tabId] = compareIndependentVisitPositions[tabId]?.filter { !$0.key.passage.hasPrefix(prefix) }
    }
    @ObservationIgnored var lexiconScrollOffsets: [String: [String: CGFloat]] = [:]
    @ObservationIgnored var lexiconScrollRenderingKeys: [String: [String: String]] = [:]
    @ObservationIgnored var lexiconSearchPositions: [String: [LexiconSearchView.ScrollContext: CGFloat]] = [:]
    /// Live Lexicon query cache. Settled edits also use the legacy searchQuery/searchLang state fields.
    @ObservationIgnored var lexiconSearches: [String: (query: String, lang: String)] = [:]
    struct LexiconSearchRequest: Equatable {
        let tabID: String
        let query: String
        let lang: String
        let nonce = UUID()
    }
    var lexiconSearchRequest: LexiconSearchRequest?

    private func seedLexiconSearch(in tabID: String) {
        let saved = lexiconSearches[tabID] ?? (query: "", lang: "all")
        lexiconSearchRequest = LexiconSearchRequest(tabID: tabID, query: saved.query, lang: saved.lang)
    }
    /// A chapter step asked for outside the reader (command palette); the reader for `tabId` performs it.
    struct ChapterStepRequest: Equatable { let tabId: String; let delta: Int; let nonce = UUID() }
    var chapterStepRequest: ChapterStepRequest?
    /// iPhone: the reader scrolled down far enough to tuck its passage capsule and the dock away.
    var readerChromeHidden = false
    /// A reader opened from a note link shows a "‹ Note" pill back to it (original `noteBack`). In memory only.
    struct NoteReturn: Equatable { let readerTabId: String; let chapterKey: String; let noteId: String; let title: String }
    // A detached editor can send a passage to the reader without being the
    // outgoing document itself. Only offer that fallback on the original visit.
    private var detachedNoteReturn: (generation: UInt64, target: NoteReturn)?
    var noteReturn: NoteReturn? {
        guard let current = activeTab, current.tabType == .bible else { return nil }
        if let fallback = detachedNoteReturn, fallback.generation == navigationGestureGeneration,
           fallback.target.readerTabId == current.id { return fallback.target }
        guard let previous = navigationHistory.peek(in: current.id, forward: false) else { return nil }
        #if os(iOS)
        if let origin = previous.verseNote {
            return NoteReturn(readerTabId: current.id, chapterKey: ChapterEdition(BibleState(current.state)).key,
                              noteId: origin.noteID, title: "Verse Note")
        }
        #endif
        let source = previous.tab
        guard source.tabType == .note, let noteID = source.state["noteId"]?.stringValue?.string else { return nil }
        let st = BibleState(current.state)
        return NoteReturn(readerTabId: current.id, chapterKey: "\(st.translation)|\(st.bookId)|\(st.chapter)",
                          noteId: noteID, title: source.navigationLabel)
    }

    func returnToSourceNote(_ source: NoteReturn) {
        guard noteReturn == source else { return }
        #if os(iOS)
        if navigationHistory.peek(in: source.readerTabId, forward: false)?.verseNote?.noteID == source.noteId {
            goBack()
            return
        }
        #endif
        if detachedNoteReturn?.generation == navigationGestureGeneration {
            detachedNoteReturn = nil
            openNote(source.noteId, intent: .currentTab)
        } else {
            goBack()
        }
    }
    @ObservationIgnored var lexiconOccurrenceOptions: [String: [String: LexiconEntryView.OccurrenceOptions]] = [:]
    @ObservationIgnored var lexiconOccurrenceReturns: [String: [String: LexiconEntryView.OccurrenceKey]] = [:]
    @ObservationIgnored var historyReturnRows: [String: String] = [:]
    // Bounded read-only chapter preparation shared by readers and adjacent-page prefetch.
    var readerChapterRevision = 0
    @ObservationIgnored var readerPresentations: [ChapterEdition: ScriptureChapterPresentation] = [:]
    @ObservationIgnored var readerChapterCache: [ChapterEdition: PreparedReaderChapter] = [:]
    @ObservationIgnored var readerEditionAvailability: [ChapterEditionAvailability.Books: ChapterEditionAvailability] = [:]
    @ObservationIgnored var readerChapterOrder: [ChapterEdition] = []
    @ObservationIgnored var readerChapterLoads: [ChapterEdition: Task<PreparedReaderChapter, Never>] = [:]
    @ObservationIgnored var scriptureReadingPositions: [String: [String: ScriptureReadingPosition]] = [:]
    @ObservationIgnored private var scripturePositionEpochs: [String: [ChapterEdition: UInt64]] = [:]
    var scriptureJumpRequest: (tabID: String, chapter: ChapterEdition, revision: UUID)?
    var scriptureHistoryRestore: ScriptureHistoryRestore?
    @ObservationIgnored var scriptureEditionSources: [String: ScriptureEditionTransition] = [:]
    @ObservationIgnored var scriptureEditionRequests: [String: UUID] = [:]
    @ObservationIgnored var scriptureEditionSelections: [String: ScriptureEditionSelectionLease] = [:]
    var scriptureEditionSelectionNotices: [String: ScriptureEditionSelectionNotice] = [:]

    func invalidateScriptureEditionSelection(in tabId: String) {
        scriptureEditionRequests.removeValue(forKey: tabId)
        scriptureEditionSelections.removeValue(forKey: tabId)
        scriptureEditionSources.removeValue(forKey: tabId)
        if scriptureEditionSelectionNotices[tabId] != nil {
            scriptureEditionSelectionNotices.removeValue(forKey: tabId)
        }
    }
    @ObservationIgnored private var searchViewportRecords: [String: JSObject] = [:]
    @ObservationIgnored private var currentSearchVisits: [String: SearchViewportVisit] = [:]
    var searchHistoryRevision: (tabID: String, revision: UUID)?

    func isCurrentSearchViewport(tabId: String, context: ScriptureSearchScrollContext) -> Bool {
        guard let tab = activeTab, tab.id == tabId, tab.tabType == .search else { return false }
        return SearchViewports.configuration(in: tab.state) == context.configuration
    }

    func searchViewportAnchor(tabId: String, context: ScriptureSearchScrollContext) -> SearchViewportVisit? {
        guard let tab = findTab(tabId) else { return nil }
        if let live = currentSearchVisits[tabId], live.configuration == context.configuration,
           live.context == context.persistenceKey {
            return live.row == nil ? nil : live
        }
        guard let record = searchViewportRecords[tabId] ?? SearchViewports.record(in: tab.state) else { return nil }
        return SearchViewports.restoration(in: record, configuration: context.configuration, context: context.persistenceKey)
    }

    @discardableResult
    func rememberSearchViewport(tabId: String, context: ScriptureSearchScrollContext, row: String?,
                                alignment: SearchViewportAlignment = .top, persist: Bool) -> Bool {
        guard isCurrentSearchViewport(tabId: tabId, context: context),
              let visit = SearchViewportVisit(configuration: context.configuration, context: context.persistenceKey,
                                               row: row, alignment: alignment) else { return false }
        currentSearchVisits[tabId] = visit
        guard persist, let tab = findTab(tabId) else { return true }
        if alignment == .top {
            if row != nil, searchVisibleRows[tabId]?[context] == nil,
               let remembered = searchVisibleRows[tabId], remembered.count >= SearchViewports.capacity,
               let expired = remembered.keys.first {
                searchVisibleRows[tabId]?.removeValue(forKey: expired)
            }
            if let row {
                searchVisibleRows[tabId, default: [:]][context] = row
            } else {
                searchVisibleRows[tabId]?.removeValue(forKey: context)
            }
        }
        let record = searchViewportRecords[tabId] ?? SearchViewports.record(in: tab.state) ?? JSObject()
        let updated = alignment == .center ? SearchViewports.settingActive(visit, in: record)
            : SearchViewports.updating(record, visit: visit)
        guard updated != record else { return true }
        searchViewportRecords[tabId] = updated
        if saveTask == nil { scheduleSave() }
        return true
    }

    private func flushSearchViewports() {
        // Live samples are cheap and observation-ignored during momentum. A lifecycle save
        // still includes the latest sample even if scrolling has not reached idle yet.
        for session in sessions {
            for tab in session.allTabs where tab.tabType == .search {
                guard let visit = currentSearchVisits[tab.id], visit.configuration == SearchViewports.configuration(in: tab.state) else { continue }
                let record = searchViewportRecords[tab.id] ?? SearchViewports.record(in: tab.state) ?? JSObject()
                let updated = SearchViewports.settingActive(visit, in: SearchViewports.updating(record, visit: visit))
                if updated != record { searchViewportRecords[tab.id] = updated }
            }
        }
        guard !searchViewportRecords.isEmpty else { return }
        for workspace in sessions.indices {
            for space in SpaceId.allCases {
                guard var tabs = sessions[workspace].tabs[space] else { continue }
                var changed = false
                for index in tabs.indices {
                    guard tabs[index].tabType == .search, let record = searchViewportRecords[tabs[index].id] else { continue }
                    let state = SearchViewports.installing(record, in: tabs[index].state)
                    if state != tabs[index].state {
                        tabs[index].state = state
                        changed = true
                    }
                }
                if changed { sessions[workspace].tabs[space] = tabs }
            }
        }
    }

    @ObservationIgnored var scriptureSearchResults: [ScriptureSearchRequest: ScriptureSearchResult] = [:]
    @ObservationIgnored var searchChapterAvailability: [ScriptureSearchChapterValidationInput: Bool] = [:]
    @ObservationIgnored var lexiconSearchEntries: [LexiconSearchCacheKey: [LexiconEntry]] = [:]
    @ObservationIgnored var lexiconEntrySnapshots: [LexiconEntryView.WarmKey: LexiconEntryView.WarmSnapshot] = [:]
    @ObservationIgnored var lexiconEntrySnapshotOrder: [LexiconEntryView.WarmKey] = []

    // Cap retained results independently of what the live search can display.
    #if os(iOS)
    static let warmRowBudget = 8_000
    #else
    static let warmRowBudget = 20_000
    #endif

    func retainLexiconEntry(_ snapshot: LexiconEntryView.WarmSnapshot, for key: LexiconEntryView.WarmKey) {
        guard snapshot.core.occurrences.count <= Self.warmRowBudget else { return }
        lexiconEntrySnapshots.removeValue(forKey: key)
        lexiconEntrySnapshotOrder.removeAll { $0 == key }
        while lexiconEntrySnapshots.count >= 12
            || lexiconEntrySnapshots.values.reduce(0, { $0 + $1.core.occurrences.count }) + snapshot.core.occurrences.count > Self.warmRowBudget {
            guard let expired = lexiconEntrySnapshotOrder.first else { break }
            lexiconEntrySnapshotOrder.removeFirst()
            lexiconEntrySnapshots.removeValue(forKey: expired)
        }
        lexiconEntrySnapshots[key] = snapshot
        lexiconEntrySnapshotOrder.append(key)
    }
    @ObservationIgnored var searchResultAnchors: [String: [ScriptureSearchScrollContext: String]] = [:]
    @ObservationIgnored var notesSearchOffsets: [String: [NotesHomeView.SearchPosition: CGFloat]] = [:]
    @ObservationIgnored var notesSearchReturnRows: [String: [NotesHomeView.SearchPosition: String]] = [:]
    @ObservationIgnored var dailyCalendarPages: [String: DailyNoteCalendar.Page] = [:]
    @ObservationIgnored var notesBrowseOptions: [String: NotesHomeView.BrowseOptions] = [:]
    @ObservationIgnored var notesFolderPositions: [String: [NotesFolderScrollContext: String]] = [:]
    @ObservationIgnored var searchVisibleRows: [String: [ScriptureSearchScrollContext: String]] = [:]
    private var navigationHistory = TabNavigationHistory<TabHistoryLocation>()

    private static func selectionLocation(_ tab: BereanWorkspace.Tab) -> [JSValue] {
        ["bookId", "chapter", "translation", "verse", "endVerse", "endChapter"].map { tab.state[$0] ?? .null }
    }

    private static func clearSavedCompareSelection(in state: inout JSObject) {
        state.remove(JSString(CompareVerseSelectionBookmark.field))
        if state["nativeSelectedVerses"]?["compareColumn"] != nil {
            state.remove("nativeSelectedVerses")
        }
    }

    static func location(_ t: BereanWorkspace.Tab) -> String {
        let keys: [String]
        switch t.tabType {
        case .bible: keys = ["bookId", "chapter", "translation", "verse", "endVerse", "nativeSelectedVerses"]
        case .note:
            if let note = t.state["noteId"]?.stringValue?.string { return "editor:" + note }
            if let folder = t.state["listFolderId"]?.stringValue?.string { return "folder:" + folder }
            return "notes-home"
        case .lexicon: keys = ["strongsNum", "searchQuery", "searchLang"]
        case .search:
            keys = ["query", "scopeTexts", "bookIds", "wordMode", "testament",
                    "tagFilter", "tagFilterAll", "nativeSearchFocusText", "nativeSearchChapter"]
        default: keys = []
        }
        let base = keys.map { k in t.state[k].flatMap { $0 == .null ? nil : JSON.stringify($0).string } ?? "-" }.joined(separator: "|")
        guard t.tabType == .bible else { return base }
        let anchor = BibleState(t.state)
        guard anchor.compareMode else { return base }
        let columns = (t.state["compareColumns"]?.arrayValue ?? []).enumerated().compactMap { index, value in
            value.objectValue.flatMap { CompareColumn(id: index, record: $0, anchor: anchor) }?.historyKey
        }
        return base + "|compare|" + columns.joined(separator: ",")
    }

    private static func navigationGestureLocation(_ tab: BereanWorkspace.Tab) -> String {
        // Keep existing history identity semantics unchanged. Input leases also
        // distinguish document destinations that history's generic keys omit.
        var location = Self.location(tab)
        switch tab.tabType {
        case .pdf: location += "|pdf:" + (Self.pdfDocumentID(in: tab) ?? "-")
        case .youtube: location += "|url:" + (tab.state["url"]?.stringValue?.string ?? "-")
        case .bible: location += "|endChapter:" + (tab.state["endChapter"].map { JSON.stringify($0).string } ?? "-")
        default: break
        }
        return location
    }

    #if DEBUG && targetEnvironment(simulator)
    @ObservationIgnored private var exercisedNavigationGestureRace = false
    #endif

    /// Explicit, simulator-only negative test on a caller-owned Genesis tab.
    /// Round-trip the visit in one actor turn while leaving its page/history
    /// identical; the original touch must still be invalidated by generation.
    func exerciseNavigationGestureRaceIfRequested(_ kind: String) {
        #if DEBUG && targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        guard Bundle.main.bundleIdentifier == "com.berean.native.ios.dev",
              arguments.contains("--qa-navigation-gestures"), !exercisedNavigationGestureRace,
              let mode = arguments.firstIndex(of: "--qa-navigation-lease-race"), mode + 1 < arguments.count,
              arguments[mode + 1] == kind,
              let owner = arguments.firstIndex(of: "--qa-navigation-test-tab"), owner + 1 < arguments.count,
              let tab = activeTab, tab.id == arguments[owner + 1], tab.tabType == .bible else { return }
        let reader = BibleState(tab.state)
        guard !reader.compareMode, reader.bookId == "GEN", ["kjva", "lxx"].contains(reader.translation) else { return }
        exercisedNavigationGestureRace = true
        let before = navigationGestureGeneration
        let history = navigationHistory
        let originalState = tab.state
        update(tab.id) { $0.state["translation"] = .string(JSString(reader.translation == "kjva" ? "lxx" : "kjva")) }
        update(tab.id) { $0.state = originalState }
        navigationHistory = history
        IOSNavigationGestureDiagnostics.mark("race-injected-" + kind)
        IOSNavigationGestureDiagnostics.measure("race-generation-delta", CGFloat(navigationGestureGeneration &- before))
        IOSNavigationGestureDiagnostics.flush()
        #endif
    }

    var navigationGestureVisit: NavigationGestureVisit {
        let current = activeTab
        return NavigationGestureVisit(workspaceID: currentSessionId, tabID: current?.id,
            kind: current?.type ?? "", location: current.map(Self.navigationGestureLocation) ?? "",
            generation: navigationGestureGeneration)
    }

    /// Duplicate review cannot safely discard a tab's unique return trail.
    func tabHasNavigationHistory(_ id: String) -> Bool {
        navigationHistory.canGoBack(in: id) || navigationHistory.canGoForward(in: id)
    }

    var canGoBack: Bool { activeTab.map { navigationHistory.canGoBack(in: $0.id) } ?? false }
    var canGoForward: Bool { activeTab.map { navigationHistory.canGoForward(in: $0.id) } ?? false }

    func goBack() { traverseHistory(forward: false) }
    func goForward() { traverseHistory(forward: true) }

    /// Menu items carry identity and visit generation, never a document or image.
    /// A key command or a workspace change can invalidate an open menu.
    struct HistoryChoice: Identifiable {
        let workspace: String
        let tab: String
        let generation: UInt64
        let forward: Bool
        let steps: Int
        let title: String
        let symbol: String
        var id: String { "\(workspace)/\(tab)/\(generation)/\(forward)/\(steps)" }
    }

    private func historyLabel(_ location: TabHistoryLocation) -> String {
        let tab = location.tab
        #if os(iOS)
        if location.verseNote != nil { return "Verse Note · " + tab.navigationLabel }
        #endif
        if tab.tabType == .note, tab.state["noteId"]?.stringValue == nil,
           let query = location.notesOptions?.query.trimmingCharacters(in: .whitespacesAndNewlines), !query.isEmpty {
            return "Notes · \(query)"
        }
        if tab.tabType == .bible {
            let reader = BibleState(tab.state)
            let prefix = reader.compareMode ? "Compare · " : ""
            return prefix + tab.navigationLabel + " · " + textInfo(reader.translation).short
        }
        if tab.tabType == .lexicon, let query = tab.state["searchQuery"]?.stringValue?.string,
           !query.isEmpty, (tab.state["strongsNum"]?.stringValue?.string ?? "").isEmpty {
            return "Lexicon · \(query)"
        }
        return tab.navigationLabel
    }

    func nextHistoryTitle(forward: Bool) -> String? {
        guard let tab = activeTab else { return nil }
        return navigationHistory.peek(in: tab.id, forward: forward).map(historyLabel)
    }

    func historyChoices(forward: Bool, limit: Int = 12) -> [HistoryChoice] {
        guard let tab = activeTab else { return [] }
        return navigationHistory.destinations(in: tab.id, forward: forward, limit: limit).enumerated().map { offset, location in
            HistoryChoice(workspace: currentSessionId, tab: tab.id, generation: navigationGestureGeneration,
                          forward: forward, steps: offset + 1, title: historyLabel(location), symbol: location.tab.symbol)
        }
    }

    func visitHistoryChoice(_ choice: HistoryChoice) {
        guard choice.workspace == currentSessionId, choice.tab == activeTab?.id,
              choice.generation == navigationGestureGeneration else { return }
        traverseHistory(forward: choice.forward, steps: choice.steps)
    }

    private func traverseHistory(forward: Bool, steps: Int = 1) {
        guard mayChangePane(), let current = activeTab else { return }
        let outgoing = historyLocation(current)
        guard let location = navigationHistory.traverse(in: current.id, current: outgoing, forward: forward, steps: steps) else { return }
        #if os(iOS)
        navigationPageImages.discard(location.page)
        captureHistoryPage(outgoing, generation: navigationGestureGeneration)
        #endif
        advanceNavigationGestureGeneration()
        restoreLocation(location, for: current.id)
    }

    /// ⌃Tab / ⌃⇧Tab: the next / previous tab in the sidebar list (all tab types, the user's order).
    func selectNextTab(_ delta: Int) {
        let list = orderedTabs
        guard !list.isEmpty else { return }
        let cur = list.firstIndex { $0.id == activeTab?.id } ?? 0
        let t = list[(cur + delta + list.count) % list.count]
        requestTab(t.id)
    }

    // MARK: opening content

    func books(for textId: String) async -> [BookRow] {
        if let b = books[textId] { return b }
        let b = await bible.getBooks(textId)
        books[textId] = b
        return b
    }

    /// A reference opens Scripture, a Strong's number opens the lexicon, and words open search.
    func openQuery(_ q: String, newTab: Bool = false, intent: TabOpeningIntent = .automatic) {
        let query = q.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return }
        if let passage = resolvePassage(query, preferring: activeTab.flatMap({ $0.tabType == .bible ? BibleState($0.state).translation : nil })) {
            visitScripture(passage, reuseTab: !newTab, intent: intent)
        } else if let id = StrongsId.normalize(query) {
            openLexicon(id, reuseTab: !newTab, intent: intent)
        } else {
            openSearch(query, reuseTab: !newTab, intent: intent)
        }
    }

    /// Whole-book find (original Find on Page across the book): a Search tab scoped to one book and text.
    func openBookSearch(_ query: String, bookId: String, textId: String, reuseTab: Bool = true,
                        returningTo sourceTabID: String? = nil, intent: TabOpeningIntent = .automatic) {
        guard mayChangePane() else { return }
        recordScriptureSearch("\(textId): \(query)", bookId: bookId)
        var o = JSObject()
        o["query"] = .string(JSString(query))
        o["bookIds"] = .array([.string(JSString(bookId))])
        o["scopeTexts"] = .array([.string(JSString(textId))])
        o["nativeSearchFocusText"] = .null
        let disposition = intent.disposition(legacyNewTab: !reuseTab)
        if disposition == .currentTab,
           replaceCurrentTab(.search, in: .search, title: "Search: \(query)", state: o) { return }
        openTab(.search, in: .search, title: "Search: \(query)", state: o, origin: activeTab)
    }

    func openSearch(_ rawQuery: String, reuseTab: Bool = true, returningTo sourceTabID: String? = nil,
                    preferActiveTab: Bool = false,
                    intent: TabOpeningIntent = .automatic) {
        guard mayChangePane() else { return }
        let qualified = editionQualifiedQuery(rawQuery)
        let query = qualified?.query ?? rawQuery
        let scope = qualified.map { JSValue.array([.string(JSString($0.text))]) }
        recordScriptureSearch(rawQuery)
        var o = JSObject()
        o["query"] = .string(JSString(query))
        o["scopeTexts"] = scope ?? .null
        o["nativeSearchFocusText"] = .null
        let disposition = intent.disposition(legacyNewTab: !reuseTab, legacyPrefersCurrent: preferActiveTab && activeTab != nil)
        if disposition == .currentTab {
            // The palette describes a fresh search across the requested texts.
            // Explicit current-tab navigation can replace a filtered search too.
            for key in ["bookIds", "wordMode", "testament", "tagFilter", "tagFilterAll", "nativeSearchChapter"] {
                o[key] = .null
            }
        }
        if disposition == .currentTab,
           replaceCurrentTab(.search, in: .search, title: "Search: \(query)", state: o) { return }
        openTab(.search, in: .search, title: "Search: \(query)", state: o)
    }

    // Navigation history is device-local. Keep native search options with their history IDs
    // while leaving the legacy history query and library schema intact.
    private static var searchHistoryOptionsKey: String {
        "berean.native.searchHistoryOptions." + UserLibrary.directory.lastPathComponent
    }

    private static let searchHistoryStateKeys = [
        "scopeTexts", "bookIds", "wordMode", "testament",
        "tagFilter", "tagFilterAll", "nativeSearchChapter", "sort", "grouping",
    ]

    private var historySearchOptions: [String: String] {
        get { UserLibrary.defaults.dictionary(forKey: Self.searchHistoryOptionsKey) as? [String: String] ?? [:] }
        set { UserLibrary.defaults.set(newValue, forKey: Self.searchHistoryOptionsKey) }
    }

    private static func scriptureSearchState(_ state: JSObject) -> JSObject {
        var result = JSObject()
        for key in searchHistoryStateKeys { result[key] = state[key] }
        return result
    }

    func recordScriptureSearch(_ query: String, bookId: String? = nil, tabState: JSObject? = nil) {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let bookSuffix = bookId.map { " · \(Reference.bookName($0))" } ?? ""
        var options = historySearchOptions
        let snapshot = tabState.map { JSON.stringify(.object(Self.scriptureSearchState($0))).string }
        let previousID = (try? historyService?.all(limit: 1))?.first?.id
        let previousSnapshot = previousID.flatMap { options[$0] }
        if let id = recordHistory(type: "search", title: "\"\(query)\"\(bookSuffix)", bookId: bookId, query: query,
                                  deduplicate: snapshot == previousSnapshot),
           let snapshot {
            options[id] = snapshot
            if options.count > Self.historyEntryLimit {
                for id in options.keys.sorted().prefix(options.count - Self.historyEntryLimit) { options.removeValue(forKey: id) }
            }
            historySearchOptions = options
        }
        SearchHistory.record(query)
    }

    func reopenSavedScriptureSearch(_ entry: HistoryEntry, intent: TabOpeningIntent = .automatic) -> Bool {
        guard mayChangePane() else { return false }
        guard let snapshot = historySearchOptions[entry.id],
              let state = (try? JSON.parse(snapshot))?.objectValue,
              let savedQuery = entry.query, !savedQuery.isEmpty else { return false }
        let query = editionQualifiedQuery(savedQuery)?.query ?? savedQuery
        var search = Self.scriptureSearchState(state)
        search["query"] = .string(JSString(query))
        let disposition = intent.disposition(legacyNewTab: false)
        if disposition == .currentTab,
           replaceCurrentTab(.search, in: .search, title: "Search: \(query)", state: search) { return true }
        openTab(.search, in: .search, title: "Search: \(query)", state: search)
        return true
    }

    func deleteHistoryEntry(_ id: String) throws {
        try historyService?.delete(id)
        var options = historySearchOptions
        if options.removeValue(forKey: id) != nil { historySearchOptions = options }
    }

    func clearHistory() throws {
        try historyService?.clear()
        UserLibrary.defaults.removeObject(forKey: Self.searchHistoryOptionsKey)
    }

    @ObservationIgnored private var studyPaneStates: [StudyPassage.Owner: StudyPaneState] = [:]

    func studyPaneState(for tabID: String) -> StudyPaneState {
        let owner = StudyPassage.Owner(workspace: currentSessionId, tab: tabID)
        if let state = studyPaneStates[owner] { return state }
        let state = StudyPaneState()
        studyPaneStates[owner] = state
        return state
    }

    func studyPaneVisit(in tabID: String) -> StudyPaneVisit? {
        let owner = StudyPassage.Owner(workspace: currentSessionId, tab: tabID)
        guard let visit = studyPaneStates[owner]?.visit, visit != StudyPaneVisit() else { return nil }
        return visit
    }

    /// The reader is the navigation owner. Compare can be studying a different
    /// edition, a pinned book or even an adjacent chapter of an aligned run.
    private struct StudyVerseFocus: Equatable {
        let reader: ChapterEdition
        let comparing: Bool
        let source: ChapterEdition
        let verse: Int?
        let selectedVerses: [Int]
        let lookup: UUID?
        // Slot indices and pin flags are presentation details. Use the
        // displayed destination with its stable column ID, including aliases.
        let column: CompareBookmarkColumn?

        func survivesColumnEdit(in tab: BereanWorkspace.Tab) -> Bool {
            guard let column, comparing, tab.tabType == .bible else { return false }
            let after = BibleState(tab.state)
            return after.compareMode && ChapterEdition(after) == reader && CompareColumn.contains(column, in: tab.state)
        }
    }

    private var studyVerseFocus: [String: StudyVerseFocus] = [:]

    func focusStudyVerse(_ verse: Int?, in tabId: String, selectedVerses: [Int] = [], source: ChapterEdition? = nil,
                         lookup: UUID? = nil, column: CompareBookmarkColumn? = nil) {
        guard let tab = findTab(tabId), tab.tabType == .bible else { return }
        let state = BibleState(tab.state)
        let reader = ChapterEdition(state)
        let edition = state.compareMode ? source ?? studyEdition(in: tabId, state: state) : reader
        let origin = column ?? (source == nil ? studyFocus(in: tabId, state: state)?.column : nil)
        let focus = StudyVerseFocus(reader: reader, comparing: state.compareMode, source: edition,
                                    verse: verse, selectedVerses: selectedVerses, lookup: lookup,
                                    column: state.compareMode ? origin : nil)
        if studyVerseFocus[tabId] != focus { studyVerseFocus[tabId] = focus }
    }

    private func studyFocus(in tabId: String, state: BibleState) -> StudyVerseFocus? {
        guard let focus = studyVerseFocus[tabId],
              focus.reader == ChapterEdition(state), focus.comparing == state.compareMode else { return nil }
        return focus
    }

    func studyLookupID(in tabId: String, state: BibleState) -> UUID? {
        studyFocus(in: tabId, state: state)?.lookup
    }

    func studyEdition(in tabId: String, state: BibleState) -> ChapterEdition {
        studyFocus(in: tabId, state: state)?.source ?? ChapterEdition(state)
    }

    func rememberCompareSelection(_ snapshot: CompareSelectionSnapshot, in tabID: String, userInitiated: Bool,
                                  containsStudyRows: ((CompareColumn, ChapterEdition, [Int]) -> Bool)? = nil) {
        guard let tab = findTab(tabID), tab.tabType == .bible else { return }
        let reader = BibleState(tab.state)
        let columns = CompareColumn.resolved(in: tab.state)
        guard reader.compareMode, CompareColumn.passageKey(reader, columns) == snapshot.passage else { return }
        let previous = compareSelections[tabID]
        compareSelections[tabID] = snapshot
        // Reattaching a view must not undo a narrower study scope restored
        // by Back, or one chosen from the notes and reference menus.
        if !userInitiated, let focus = studyFocus(in: tabID, state: reader) {
            if let origin = focus.column {
                // A linked Psalm can include a few verses from a neighboring
                // chapter. Recheck the visible rows when a column becomes independent.
                let words = focus.selectedVerses.isEmpty ? [focus.verse].compactMap { $0 } : focus.selectedVerses
                if let column = columns.first(where: { $0.selectionBookmarkColumn == origin }),
                   containsStudyRows?(column, focus.source, words) != false { return }
                if studyPaneVisit(in: tabID)?.held == nil {
                    clearLexiconEntry(in: tabID, key: StudyPanelSlots.lexiconKey(in: tab.state))
                }
            } else if previous == snapshot { return }
        }
        guard let target = snapshot.target, target.scope == snapshot.selection.scope,
              !snapshot.selection.verses.isEmpty,
              let column = columns.first(where: { $0.id == target.column && $0.historyKey == target.destination
                  && $0.text == target.edition.text && $0.book == target.edition.book }) else {
            focusStudyVerse(nil, in: tabID, source: ChapterEdition(reader))
            return
        }
        focusStudyVerse(snapshot.selection.focus, in: tabID, selectedVerses: snapshot.selection.verses.sorted(),
                        source: target.edition, column: column.selectionBookmarkColumn)
    }

    func studyVerse(in tabId: String, state: BibleState) -> Int? {
        if let focus = studyFocus(in: tabId, state: state) { return focus.verse }
        return state.verse
    }

    func studySelectedVerses(in tabId: String, state: BibleState) -> [Int] {
        if let focus = studyFocus(in: tabId, state: state) { return focus.selectedVerses }
        return readerSelectedVerses(in: tabId, state: state)
    }

    func readerSelectedVerses(in tabId: String, state: BibleState) -> [Int] {
        guard !state.compareMode, let tab = findTab(tabId),
              let first = state.verse, (1...999).contains(first) else { return [] }
        if let last = state.endVerse, (first...999).contains(last),
           tab.state["endChapter"]?.numberValue == nil {
            return Array(first...last)
        }
        return ResolvedPassage.savedVerses(in: tab.state, reader: state).sorted()
    }

    func studyStrongsVerses(in tabId: String, state: BibleState) -> [Int] {
        let selected = studySelectedVerses(in: tabId, state: state)
        if !selected.isEmpty { return selected }
        return studyVerse(in: tabId, state: state).map { [$0] } ?? []
    }

    // Panel history is local to a reader and its active slot, never tab Back history.
    private var lexiconPanelHistory: [String: [String: [String]]] = [:]

    #if os(macOS)
    /// A split pane and a dedicated layout use different legacy keys for Words.
    /// Move the definition and its return trail together, even when a different
    /// tool is currently in front and the Words view is not mounted.
    func changeStudyLayout(in tabID: String, _ change: (inout JSObject) -> Void) {
        guard let tab = activeTab, tab.id == tabID, tab.tabType == .bible else { return }
        let old = StudyPanelSlots.lexiconKey(in: tab.state)
        var new = old
        update(tabID, recordHistory: false) { target in
            change(&target.state)
            new = StudyPanelSlots.lexiconKey(in: target.state)
            if old != new {
                target.state[new] = target.state[old]
                target.state.remove(old)
            }
        }
        if old != new, var stacks = lexiconPanelHistory[tabID] {
            stacks[new.string] = stacks.removeValue(forKey: old.string)
            lexiconPanelHistory[tabID] = stacks.isEmpty ? nil : stacks
        }
    }
    #endif

    func canGoBackInLexicon(tabId: String, key: JSString) -> Bool {
        !(lexiconPanelHistory[tabId]?[key.string] ?? []).isEmpty
    }

    func lexiconBackReturnsToVerses(tabId: String, key: JSString) -> Bool {
        lexiconPanelHistory[tabId]?[key.string]?.last == ""
    }

    private func rememberLexiconEntry(in tabId: String, key: JSString, next: String) {
        let previous = findTab(tabId)?.state[key]?.stringValue?.string ?? ""
        guard previous != next else { return }
        var entries = lexiconPanelHistory[tabId]?[key.string] ?? []
        if entries.last != previous { entries.append(previous) }
        lexiconPanelHistory[tabId, default: [:]][key.string] = Array(entries.suffix(tabNavMaxStack))
    }

    func clearLexiconEntry(in tabId: String, key: JSString) {
        lexiconPanelHistory[tabId]?[key.string] = nil
        update(tabId, recordHistory: false) { $0.state.remove(key) }
    }

    func goBackInLexicon(tabId: String, key: JSString) {
        guard let tab = activeTab, tab.id == tabId, tab.tabType == .bible,
              StudyPanelSlots.lexiconKey(in: tab.state) == key else { return }
        var entries = lexiconPanelHistory[tabId]?[key.string] ?? []
        let previous = entries.popLast() ?? ""
        lexiconPanelHistory[tabId, default: [:]][key.string] = entries
        update(tabId, recordHistory: false) {
            if previous.isEmpty { $0.state.remove(key) }
            else { $0.state[key] = .string(JSString(previous)) }
        }
    }

    func inspectStrongs(_ id: String, in tabId: String, textId: String, bookId: String, chapter: Int, verse: Int? = nil,
                        readerSelection: [Int]? = nil, comparisonSelection: [Int]? = nil, column: CompareBookmarkColumn? = nil) {
        guard !id.isEmpty, let tab = activeTab, tab.id == tabId, tab.tabType == .bible,
              studyPaneVisit(in: tabId)?.held == nil else { return }
        let reader = BibleState(tab.state)
        let key = StudyPanelSlots.lexiconKey(in: tab.state)
        if let comparisonSelection {
            guard reader.compareMode, let verse, comparisonSelection.contains(verse), activeTab?.id == tabId else { return }
            if let column {
                guard column.destination.textID == textId, column.destination.bookID == bookId,
                      CompareColumn.contains(column, in: tab.state) else { return }
            }
            let edition = ChapterEdition(book: bookId, chapter: chapter, text: textId)
            let changed = studyEdition(in: tabId, state: reader) != edition
                || studyStrongsVerses(in: tabId, state: reader) != comparisonSelection
                || studyFocus(in: tabId, state: reader)?.column != column
            // An inline word belongs to the clicked column even when a different
            // column has the dashed selection. Keep that selection untouched.
            focusStudyVerse(verse, in: tabId, selectedVerses: comparisonSelection, source: edition,
                            lookup: UUID(), column: column)
            if changed {
                lexiconPanelHistory[tabId, default: [:]][key.string] = [""]
            } else {
                rememberLexiconEntry(in: tabId, key: key, next: id)
            }
        } else {
            guard !reader.compareMode, reader.translation == textId, reader.bookId == bookId,
                  reader.chapter == chapter else { return }
            if let readerSelection, let verse {
                guard readerSelection.contains(verse) else { return }
                let changed = studyStrongsVerses(in: tabId, state: reader) != readerSelection
                focusStudyVerse(verse, in: tabId, selectedVerses: readerSelection, lookup: UUID())
                if changed { clearLexiconEntry(in: tabId, key: key) }
            }
            rememberLexiconEntry(in: tabId, key: key, next: id)
        }
        let source = RecentPassage(textId: textId, bookId: bookId, chapter: chapter, verse: verse)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let payload = (try? encoder.encode(source)).map { String(decoding: $0, as: UTF8.self) }
        recordHistory(type: "strongs-click", title: id, bookId: bookId, chapter: chapter,
                      verse: verse, strongsNum: id, query: payload)
        update(tabId, recordHistory: false) { tab in
            var reader = BibleState(tab.state)
            #if os(macOS)
            if let layout = ScriptureLayout(rawValue: reader.scriptureLayout), !layout.showsLexicon {
                reader.scriptureLayout = ScriptureLayout.standard.rawValue
            }
            #endif
            reader.rightPanelOpen = true
            tab.state = reader.merged(into: tab.state)
            StudyPanelSlots.focus(.lexicon, in: &tab.state)
            tab.state[StudyPanelSlots.lexiconKey(in: tab.state)] = .string(JSString(id))
        }
    }

    func navigateLexicon(_ strongs: String, in tabId: String) {
        guard let tab = findTab(tabId) else { return }
        if tab.tabType == .bible {
            rememberLexiconEntry(in: tabId, key: StudyPanelSlots.lexiconKey(in: tab.state), next: strongs)
            update(tabId, recordHistory: false) {
                $0.state[StudyPanelSlots.lexiconKey(in: $0.state)] = .string(JSString(strongs))
            }
        } else if tab.tabType == .lexicon {
            update(tabId) {
                $0.state["strongsNum"] = .string(JSString(strongs))
                $0.title = strongs
            }
        } else {
            return
        }
        recordHistory(type: "lexicon", title: strongs, strongsNum: strongs)
    }

    /// A Lexicon tab on the search view (no entry yet), optionally seeded with a query.
    func openLexiconSearch(_ query: String = "", newTab: Bool = false, preferActiveTab: Bool = false,
                    intent: TabOpeningIntent = .automatic) {
        guard mayChangePane() else { return }
        let disposition = intent.disposition(legacyNewTab: newTab, legacyPrefersCurrent: preferActiveTab && activeTab != nil)
        if disposition == .currentTab {
            var state = JSObject(); state["strongsNum"] = .string("")
            state["searchQuery"] = .string(JSString(query)); state["searchLang"] = .string("all")
            state["searchScrollTop"] = .number(0)
            if replaceCurrentTab(.lexicon, in: .lexicon, title: "Lexicon", state: state), let tab = activeTab {
                lexiconSearches[tab.id] = (query, "all")
                lexiconSearchPositions[tab.id, default: [:]][.init(query: query.trimmingCharacters(in: .whitespacesAndNewlines), lang: "all")] = 0
                seedLexiconSearch(in: tab.id)
                return
            }
        }
        var o = JSObject(); o["strongsNum"] = .string("")
        let id = openTab(.lexicon, in: .lexicon, title: "Lexicon", state: o, origin: activeTab)
        if !query.isEmpty { lexiconSearches[id] = (query, "all") }
        seedLexiconSearch(in: id)
    }

    func openLexicon(_ strongs: String, from origin: BereanWorkspace.Tab? = nil, reuseTab: Bool = true,
                     preferActiveTab: Bool = false,
                    intent: TabOpeningIntent = .automatic) {
        guard mayChangePane() else { return }
        recordHistory(type: "lexicon", title: strongs, strongsNum: strongs)
        var o = JSObject(); o["strongsNum"] = .string(JSString(strongs))
        let disposition = intent.disposition(legacyNewTab: !reuseTab, legacyPrefersCurrent: preferActiveTab && activeTab != nil)
        if disposition == .currentTab,
           replaceCurrentTab(.lexicon, in: .lexicon, title: strongs, state: o, origin: origin) {
            if let id = activeTab?.id {
                lexiconSearches.removeValue(forKey: id)
                if lexiconSearchRequest?.tabID == id { lexiconSearchRequest = nil }
            }
            return
        }
        openTab(.lexicon, in: .lexicon, title: strongs, state: o, origin: origin)
    }

    func refreshNoteTabTitles(_ note: Note) {
        for tab in tabs(in: .notes) where tab.tabType == .note
            && tab.state["noteId"]?.stringValue?.string == note.id && tab.title != note.displayTitle {
            update(tab.id, recordHistory: false) { $0.title = note.displayTitle }
        }
    }

    /// Global Notes navigation leaves existing editors and their folder return paths intact.
    /// Bumped when something outside Notes Home seeds its search (palette "Search Notes for …").
    var notesSearchSeed = 0

    /// Opens Notes Home searching every note for `query` (original Floating Search "Search Notes").
    func openNotesSearch(_ query: String, newTab: Bool = false, preferActiveTab: Bool = false,
                    intent: TabOpeningIntent = .automatic) {
        guard mayChangePane() else { return }
        let disposition = intent.disposition(legacyNewTab: newTab, legacyPrefersCurrent: preferActiveTab && activeTab != nil)
        let sourceGeneration = navigationGestureGeneration
        let previous = disposition == .newTab ? nil : activeTab.map { historyLocation($0) }
        openNotesHome(newTab: newTab, preferActiveTab: preferActiveTab, preserveSearch: true, intent: intent)
        guard let tab = activeTab else { return }
        var options = notesBrowseOptions[tab.id] ?? NotesHomeView.BrowseOptions()
        options.query = query
        options.searchEverywhere = true
        notesBrowseOptions[tab.id] = options
        notesSearchSeed += 1
        if let previous { recordAuxiliaryLocationChange(from: previous, sourceGeneration: sourceGeneration) }
    }

    /// Query/filter options live outside tab JSON, but still belong to in-tab history.
    private func recordAuxiliaryLocationChange(from previous: TabHistoryLocation, sourceGeneration: UInt64? = nil) {
        guard let tab = activeTab, tab.id == previous.tab.id, previous != historyLocation(tab) else { return }
        // Changing Space or leaving an editor already saved the outgoing page.
        // Only query-only visits need the extra recording below.
        if let sourceGeneration, navigationGestureGeneration != sourceGeneration,
           navigationHistory.peek(in: tab.id, forward: false) == previous { return }
        let generation = sourceGeneration ?? navigationGestureGeneration
        advanceNavigationGestureGeneration()
        recordHistoryLocation(previous, in: tab.id, limit: tabNavMaxStack, sourceGeneration: generation)
    }

    func openNotesHome(newTab: Bool = false, preferActiveTab: Bool = false, preserveSearch: Bool = false,
                       intent: TabOpeningIntent = .automatic) {
        guard mayChangePane() else { return }
        let disposition = intent.disposition(legacyNewTab: newTab, legacyPrefersCurrent: preferActiveTab && activeTab != nil)
        if disposition == .currentTab {
            let sourceGeneration = navigationGestureGeneration
            let previous = activeTab.map { historyLocation($0) }
            var state = JSObject(); state["noteId"] = .null; state["listFolderId"] = .null
            if replaceCurrentTab(.note, in: .notes, title: "Notes", state: state) {
                if !preserveSearch, let tab = activeTab {
                    notesBrowseOptions[tab.id] = NotesHomeView.BrowseOptions()
                    notesSearchSeed += 1
                    if let previous { recordAuxiliaryLocationChange(from: previous, sourceGeneration: sourceGeneration) }
                }
                return
            }
        }
        openNote(nil, newTab: true, intent: .newTab)
    }

    @ObservationIgnored private var noteListReturnTabs: [String: String] = [:]

    var notesListReturnTitle: String {
        if let title = nextHistoryTitle(forward: false) { return title }
        if let editor = activeTab, let source = noteListReturnTabs[editor.id],
           let tab = findTab(source), tab.id != editor.id {
            return tab.title
        }
        let location = activeTab?.state["listFolderId"]?.stringValue?.string
        return NotesHomeView.title(location, (try? notes?.folders()) ?? [])
    }

    func returnToNotesList() {
        if canGoBack { goBack(); return }
        if let editor = activeTab, let source = noteListReturnTabs[editor.id],
           let tab = findTab(source), tab.id != editor.id {
            if requestTab(source) { noteListReturnTabs.removeValue(forKey: editor.id) }
            return
        }
        openNote(nil)
    }

    func hasMountedNoteEditor(_ id: String) -> Bool { mountedNoteEditors[id]?.isEmpty == false }

    func mountNoteEditor(_ id: String, editor: UUID) {
        pendingNoteFinalizations.removeValue(forKey: id)
        mountedNoteEditors[id, default: []].insert(editor)
    }

    func leaveNoteEditor(_ id: String, editor: UUID, saved: Note?) {
        guard mountedNoteEditors[id]?.remove(editor) != nil,
              mountedNoteEditors[id]?.isEmpty == true else { return }
        mountedNoteEditors.removeValue(forKey: id)
        if let saved, saved.id == id, saved.deletedAt == nil,
           JSText.trim(saved.title).isEmpty, saved.type != "idiom", !NoteFinalize.isSystemNote(saved) {
            pendingNoteFinalizations[id] = saved
        }
        finalizeNoteIfClosed(id)
    }

    private func finalizeNoteIfClosed(_ id: String) {
        func showsNote(_ tab: BereanWorkspace.Tab) -> Bool {
            tab.tabType == .note && tab.state["noteId"]?.stringValue?.string == id
        }
        guard !noteDraftRecords.values.contains(where: { $0.baseline.noteID == id }),
              noteDraftRecoveryIssues.isEmpty,
              mountedNoteEditors[id] == nil, let baseline = pendingNoteFinalizations[id],
              !sessions.contains(where: { $0.allTabs.contains(where: showsNote) }) else { return }
        pendingNoteFinalizations.removeValue(forKey: id)
        // Archive restores the original destination. Keep its note available even when every live tab closes.
        guard !archivedGroups.contains(where: { $0.tabs.contains(where: showsNote) }) else { return }
        let storedFormat = settingValue("untitledNoteNameFormat")?.stringValue?.string
        let format = storedFormat.flatMap(NoteFinalize.NameFormat.init(rawValue:)) ?? .long
        attempt("Couldn’t finish the note") { _ = try notes?.finalizeUnchanged(baseline, format: format) }
    }

    func openNote(_ id: String?, newTab: Bool = false, fromList source: String? = nil, preferActiveTab: Bool = false,
                  intent: TabOpeningIntent = .automatic, matching query: String? = nil, phrase: Bool = false) {
        guard mayChangePane() else { return }
        let note = id.flatMap { try? notes?.one($0) }
        if let note {
            refreshNoteTabTitles(note)
            recordHistory(type: "note", title: note.displayTitle, noteId: note.id)
        }
        var o = JSObject(); o["noteId"] = id.map { .string(JSString($0)) } ?? .null; o["isNew"] = .bool(false)
        let title = note?.displayTitle ?? "Notes"
        func prepareSearchDestination(_ tabID: String) {
            noteEditorPositions.cancelSearch()
            guard let query, !query.isEmpty, let note, note.deletedAt == nil, !note.content.isEmpty,
                  note.displayTitle.caseInsensitiveCompare(query) != .orderedSame else { return }
            noteEditorPositions.requestSearch(workspaceID: currentSessionId, tabID: tabID, noteID: note.id,
                                              terms: NotePreviewWindow.terms(query, phrase: phrase))
        }
        let disposition = intent.disposition(legacyNewTab: newTab, legacyPrefersCurrent: preferActiveTab && activeTab != nil)
        if disposition == .currentTab {
            var state = o
            var destinationTitle = title
            if let current = activeTab, current.tabType == .note,
               let folder = current.state["listFolderId"] {
                state["listFolderId"] = folder
                if id == nil {
                    destinationTitle = NotesHomeView.title(folder.stringValue?.string, (try? notes?.folders()) ?? [])
                }
            }
            if replaceCurrentTab(.note, in: .notes, title: destinationTitle, state: state) {
                if let tab = activeTab {
                    noteListReturnTabs.removeValue(forKey: tab.id)
                    prepareSearchDestination(tab.id)
                }
                return
            }
        }
        let openedID = openTab(.note, in: .notes, title: title, state: o)
        prepareSearchDestination(openedID)
        if let source, let editor = activeTab, editor.id != source {
            noteListReturnTabs[editor.id] = source
        }
    }

    /// Creates a note, optionally opening the Notes space instead of leaving navigation to the caller.
    @discardableResult
    func newNote(verseRef: String? = nil, textId: String = "kjva", title: String? = nil, content: String = "",
                 openEditor: Bool = true, folderId: String? = nil) -> String? {
        guard let notes else { libraryError = "The library is not open."; return nil }
        do {
            let label = verseRef.flatMap { r -> String? in
                let p = r.split(separator: ".").map(String.init)
                guard p.count == 3, let c = Int(p[1]), let v = Int(p[2]) else { return nil }
                return ResolvedPassage(textId: textId, bookId: p[0], chapter: c, verse: v).label
            }
            let n = try notes.create(.init(type: verseRef == nil ? "general" : "verse", title: title ?? label ?? "", content: content, verseRef: verseRef, textId: textId, folderId: folderId)).note
            if openEditor { openNote(n.id) }
            return n.id
        } catch { libraryError = "Could not create the note: \(error)"; return nil }
    }

    /// New idiom note, as the original (title = term, `idiom_term` lowercased, meaning).
    var idiomDraft: (term: String, meaning: String)?

    @discardableResult
    func createIdiom(term: String, meaning: String) throws -> String {
        let t = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { throw IdiomCreationError.emptyTerm }
        guard let notes else { throw IdiomCreationError.unavailable }
        let n = try notes.create(.init(type: "idiom", title: t, content: "", idiomTerm: t.lowercased(),
                                      idiomMeaning: meaning)).note
        notesRevision += 1
        openNote(n.id)
        return n.id
    }

    /// Prints (or saves as PDF) every idiom note as a reference book, as the original's idiom export.
    func exportIdioms() {
        guard let db = database?.connection, let notes else { return }
        let ids = ((try? db.query("SELECT id FROM notes WHERE type = 'idiom' AND deleted_at IS NULL")) ?? []).compactMap { $0["id"]?.string }
        let all = ids.compactMap { try? notes.one($0) }
        guard !all.isEmpty else { userMessage = "There are no idiom notes to export yet."; return }
        printMarkup(title: "Idioms", markup: IdiomReferenceBook.html(all, hermas: hermasEdition))
    }

    func reopenComparison(bookId: String, chapter: Int, verse: Int?, destination: CompareHistoryDestination?,
                          intent: TabOpeningIntent = .automatic) {
        var reader = BibleState(bookId: bookId, chapter: chapter)
        reader.translation = destination?.passage.textId ?? defaultText
        reader.verse = verse
        reader.endVerse = destination?.passage.endVerse
        reader.showStrongs = destination?.showStrongs == true
        reader.compareMode = true
        var state = reader.object
        state["compareColumns"] = .array(destination?.columns.map(\.value) ?? [])
        if destination?.independentScrolling == true { state["compareSyncScroll"] = .bool(false) }
        if let hidden = destination?.hiddenAnnotations, !hidden.isEmpty {
            state["hiddenAnnotations"] = .array(hidden.map { .string(JSString($0)) })
        }
        if let verse, reader.endVerse == nil,
           let groups = destination?.passage.verseGroups, groups.count > 1,
           groups.allSatisfy({ (1...999).contains($0.lowerBound) && (1...999).contains($0.upperBound) }),
           groups.contains(where: { $0.contains(verse) }) {
            let passage = ResolvedPassage(textId: reader.translation, bookId: bookId, chapter: chapter,
                                          verse: verse, verseGroups: groups)
            state["nativeSelectedVerses"] = passage.savedSelection
        }
        let title = Reference.readerChapterLabel(bookId, chapter, textId: reader.translation)
        guard mayChangePane() else { return }
        let disposition = intent.disposition(legacyNewTab: false)
        if disposition == .currentTab,
           replaceCurrentTab(.bible, in: .scripture, title: title, state: state) { return }
        openTab(.bible, in: .scripture, title: title, state: state)
    }

    func openNativeDevURL(_ url: URL) {
        guard url.scheme?.lowercased() == DeepLink.nativeDevScheme else { return }
        showStudyTools = false
        openBereanLink(DeepLink.parse(url.absoluteString, hermas: hermasEdition))
    }

    static func isBereanLink(_ url: URL) -> Bool {
        let schemes = ["berean", "berean-dev", "berean-pdf", "berean-dev-pdf", DeepLink.nativeDevScheme]
        return schemes.contains(url.scheme?.lowercased() ?? "")
    }

    /// Resolve local links before a sheet commits a departure. A missing
    /// target is feedback for the current editor, not a new history visit.
    enum PreparedLink {
        case ready(@MainActor () -> Void)
        case unavailable(String)
    }

    func openBereanLink(_ route: DeepLinkRoute?, returningTo sourceTabID: String? = nil) {
        switch prepareBereanLink(route, returningTo: sourceTabID) {
        case .ready(let visit): visit()
        case .unavailable(let message): userMessage = message
        }
    }

    func prepareBereanLink(_ route: DeepLinkRoute?, returningTo sourceTabID: String? = nil) -> PreparedLink {
        switch route {
        case .verse:
            guard let passage = resolveLinkedPassage(route) else {
                return .unavailable("This Scripture link is unavailable.")
            }
            return .ready { self.visitScripture(passage, returningTo: sourceTabID) }
        case .note(let id):
            guard let target = try? notes?.one(id) else { return .unavailable("This note is unavailable.") }
            guard target.deletedAt == nil else { return .unavailable("This note is in Trash. Restore it in Notes to open it.") }
            return .ready { self.openNote(id, fromList: sourceTabID) }
        case .lexicon(let id):
            return .ready { self.openLexicon(id, reuseTab: true) }
        case .search(let query):
            return .ready { self.openSearch(query, reuseTab: true) }
        case .daily:
            return .ready { self.openTodayDailyNote() }
        case .workspace(let name):
            guard let workspace = workspaceItems.first(where: { $0.name.localizedStandardCompare(name) == .orderedSame }) else {
                return .unavailable("This workspace is unavailable.")
            }
            return .ready { self.open(workspace) }
        case .session(let id):
            guard sessions.contains(where: { $0.id == id }) else { return .unavailable("This workspace is unavailable.") }
            return .ready { self.switchSession(id) }
        case .pdf(let id, let page):
            guard let pdf = try? pdfs?.get(id) else { return .unavailable("This PDF isn’t in your library on this device.") }
            return .ready { self.openPdf(pdf.id, title: pdf.title, page: page) }
        case .video(let id, let start):
            guard let ms = Int(exactly: ((start ?? 0) * 1000).rounded(.towardZero)), ms >= 0 else {
                return .unavailable("This video start time is invalid.")
            }
            return .ready { self.openYouTubeVideo(id, startMs: ms) }
        case .trail(let id):
            guard (try? studyTrailService?.trails())?.contains(where: { $0.id == id }) ?? false else {
                return .unavailable("This study trail is unavailable.")
            }
            return .ready {
                self.studyTrailOpenRequest = id
                self.showStudyTrail = true
            }
        case .chat:
            return .ready {
                #if os(iOS)
                self.chatShown = true
                #else
                self.chatWindowRequest += 1
                #endif
            }
        default:
            return .unavailable("This Berean link can’t be opened here.")
        }
    }

    /// Opens a passage from a note and remembers the note for the reader's return pill.
    func visitScripture(_ passage: ResolvedPassage, fromNote noteId: String, title: String) {
        let detached = activeTab?.state["noteId"]?.stringValue?.string != noteId
        guard mayChangePane() else { return }
        visitScripture(passage, intent: .currentTab)
        if detached, let tab = activeTab, tab.tabType == .bible, passage.isShown(in: tab) {
            let target = NoteReturn(readerTabId: tab.id, chapterKey: "\(passage.textId)|\(passage.bookId)|\(passage.chapter)",
                                    noteId: noteId, title: title.isEmpty ? "Note" : title)
            detachedNoteReturn = (navigationGestureGeneration, target)
        }
    }

    var canChangeCurrentTab: Bool {
        activeTab != nil
    }

    /// Only an explicit Switch to Tab may focus another tab, even for an exact match.
    func goToScripture(_ passage: ResolvedPassage, newTab: Bool, preferActiveTab: Bool = false, intent: TabOpeningIntent = .automatic) {
        visitScripture(passage, reuseTab: !newTab,
                       preferActiveTab: preferActiveTab, intent: intent)
    }

    func visitScripture(_ passage: ResolvedPassage, reuseTab: Bool = true, returningTo sourceTabID: String? = nil,
                        preferActiveTab: Bool = false, intent: TabOpeningIntent = .automatic) {
        guard mayChangePane() else { return }
        openScripture(bookId: passage.bookId, chapter: passage.chapter, verse: passage.verse,
                      endVerse: passage.endVerse, textId: passage.textId, reuseTab: reuseTab, verseGroups: passage.verseGroups,
                      preferActiveTab: preferActiveTab, intent: intent)

        recordRecent(textId: passage.textId, bookId: passage.bookId, chapter: passage.chapter,
                     verse: passage.verse, endVerse: passage.endVerse, verseGroups: passage.verseGroups)
    }

    func openScripture(bookId: String, chapter: Int, verse: Int? = nil, endVerse: Int? = nil, textId: String? = nil, reuseTab: Bool = true, verseGroups: [ClosedRange<Int>] = [],
                       preferActiveTab: Bool = false, intent: TabOpeningIntent = .automatic) {
        guard mayChangePane() else { return }
        let isLetter = PassageAliases.isLetterOfJeremiah(bookId, chapter: chapter)
        let translation = textId ?? (isLetter ? letterOfJeremiahEdition() : nil) ?? defaultText
        let address = PassageAliases.resolve(bookId, chapter: chapter, textId: translation)
        var st = BibleState(bookId: address.bookId, chapter: address.chapter)
        st.verse = verse
        if let verse, let endVerse, endVerse > verse { st.endVerse = endVerse }
        st.translation = translation
        let title = Reference.readerChapterLabel(st.bookId, st.chapter, textId: st.translation)
        let passage = ResolvedPassage(textId: st.translation, bookId: st.bookId, chapter: st.chapter, verse: verse,
                                      endVerse: st.endVerse, verseGroups: verseGroups)
        let disposition = intent.disposition(legacyNewTab: !reuseTab, legacyPrefersCurrent: preferActiveTab && activeTab != nil)
        var state = st.object
        state["nativeSelectedVerses"] = passage.savedSelection
        if disposition == .currentTab, let current = activeTab, current.tabType == .bible {
            // Same-tab Go To keeps both pane assignments. A held reader may
            // be using the second slot while Notes occupies the first.
            for key in ["scriptureLayout", "showStrongs", "rightPanelOpen", "rightPanelTab",
                        "rightPanelSlotB", "rightPanelSlotBTabs", "rightPanelLexiconEntry", "rightPanelLexiconEntryB"] {
                state[key] = current.state[key]
            }
        } else if let layout = UserLibrary.defaults.string(forKey: "defaultScriptureLayout"), !layout.isEmpty {
            state["scriptureLayout"] = .string(JSString(layout))
        }
        if disposition == .newTab || !replaceCurrentTab(.bible, in: .scripture, title: title, state: state) {
            openTab(.bible, in: .scripture, title: title, state: state)
        }
        if let tab = activeTab, tab.tabType == .bible, passage.isShown(in: tab, allowCompare: true) {
            let edition = ChapterEdition(st)
            if verse != nil {
                requestScriptureJump(in: tab.id, to: edition)
            } else {
                requestScriptureOpening(in: tab.id, to: edition)
            }
        }
    }

    private func stageCompareJump(in tabID: String, to chapter: ChapterEdition) {
        guard let tab = findTab(tabID), let context = Self.compareVisitContext(in: tab) else { return }
        let source = BibleState(tab.state)
        guard ChapterEdition(source) == chapter, let verse = source.verse else { return }
        if compareHistoryRestore?.tabID == tabID { compareHistoryRestore = nil }
        let state = compareBookmarkState(tab.state, for: tabID)
        cacheCompareBookmarkState(CompareViewports.settingPendingSourceJump(in: state, context: context, verse: verse), for: tabID)
        if saveTask == nil { scheduleSave() }
    }

    private static func pendingCompareJump(in tab: BereanWorkspace.Tab, state: JSObject) -> Int? {
        guard let context = compareVisitContext(in: tab) else { return nil }
        return CompareViewports.pendingSourceJump(in: state, context: context, selectedVerse: BibleState(tab.state).verse)
    }

    func pendingCompareJump(for tabID: String) -> Int? {
        guard let tab = findTab(tabID) else { return nil }
        return Self.pendingCompareJump(in: tab, state: compareBookmarkState(tab.state, for: tabID))
    }

    func resolveIndependentCompareJump(for tabID: String) {
        guard let tab = findTab(tabID), let context = Self.compareVisitContext(in: tab),
              let verse = pendingCompareJump(for: tabID) else { return }
        let source = BibleState(tab.state)
        let columns = CompareColumn.resolved(in: tab.state)
        let state = compareBookmarkState(tab.state, for: tabID)
        let active = CompareViewports.activeVisit(in: state, context: context)
        var anchors: [CompareBookmarkColumn: CompareBookmarkAnchor] = [:]
        var stagedJump = false
        for column in columns {
            guard let identity = column.bookmarkColumn else { continue }
            if column.follows(source), let mapped = column.mappedVerse(verse, from: source),
               let anchor = CompareBookmarkAnchor(verse: mapped) {
                anchors[identity] = anchor
                stagedJump = true
            } else if active == nil {
                anchors[identity] = compareBookmarkPosition(for: tabID, scope: .independent(identity))
            }
        }
        let base = CompareViewports.clearingPendingSourceJump(in: state)
        let resolved = stagedJump ? CompareViewports.updatingActiveVisit(in: base, context: context, anchors: anchors) : base
        cacheCompareBookmarkState(resolved, for: tabID)
        if saveTask == nil { scheduleSave() }
    }

    func scripturePositionEpoch(for tabID: String, edition: ChapterEdition) -> UInt64 {
        scripturePositionEpochs[tabID]?[edition] ?? 0
    }

    private func advanceScripturePositionEpoch(for tabID: String, edition: ChapterEdition) {
        invalidateScriptureEditionSelection(in: tabID)
        if activeTab?.id == tabID { advanceNavigationGestureGeneration() }
        scripturePositionEpochs[tabID, default: [:]][edition, default: 0] &+= 1
    }

    func advanceScriptureEditionPositionEpochs(in tabID: String, from source: ChapterEdition, to target: ChapterEdition) {
        advanceScripturePositionEpoch(for: tabID, edition: source)
        advanceScripturePositionEpoch(for: tabID, edition: target)
    }

    func requestScriptureOpening(in tabID: String, to chapter: ChapterEdition, atEnd: Bool = false) {
        guard let tab = findTab(tabID), tab.tabType == .bible else { return }
        let reader = BibleState(tab.state)
        guard !reader.compareMode, ChapterEdition(reader) == chapter, reader.verse == nil else { return }
        advanceScripturePositionEpoch(for: tabID, edition: chapter)
        if scriptureJumpRequest?.tabID == tabID { scriptureJumpRequest = nil }
        if scriptureHistoryRestore?.tabID == tabID { scriptureHistoryRestore = nil }
        let position = ScriptureReadingPosition(offset: 0, verse: nil, atEnd: atEnd)
        saveScripturePosition(tabId: tabID, edition: chapter, position: position)
        scriptureHistoryRestore = ScriptureHistoryRestore(tabID: tabID, edition: chapter, position: position)
    }

    func requestScriptureJump(in tabID: String, to chapter: ChapterEdition) {
        advanceScripturePositionEpoch(for: tabID, edition: chapter)
        if scriptureHistoryRestore?.tabID == tabID { scriptureHistoryRestore = nil }
        scriptureReadingPositions[tabID]?.removeValue(forKey: chapter.key)
        update(tabID, recordHistory: false) {
            Self.clearSavedCompareSelection(in: &$0.state)
            $0.state = ReaderViewports.updating($0.state, chapter: chapter.key, position: nil)
        }
        stageCompareJump(in: tabID, to: chapter)
        scriptureJumpRequest = (tabID, chapter, UUID())
    }
}

/// Typed view over a Scripture tab's state object (`BibleTabState`); unknown keys are preserved.
struct BibleState: Equatable {
    var bookId: String
    var chapter: Int
    var verse: Int? = nil
    var endVerse: Int? = nil
    var translation = "kjva"
    var showStrongs = false
    var rightPanelOpen = false
    var rightPanelTab = "lexicon"
    var rightPanelLexiconEntry: String? = nil
    var compareMode = false
    var scriptureLayout = "standard"

    init(bookId: String, chapter: Int) { self.bookId = bookId; self.chapter = chapter }

    init(_ o: JSObject) {
        bookId = o["bookId"]?.stringValue?.string ?? "GEN"
        chapter = o["chapter"]?.numberValue.map { Int($0) } ?? 1
        verse = o["verse"]?.numberValue.map { Int($0) }
        endVerse = o["endVerse"]?.numberValue.flatMap { Int(exactly: $0) }
        translation = o["translation"]?.stringValue?.string ?? "kjva"
        showStrongs = o["showStrongs"]?.boolValue ?? false
        rightPanelOpen = o["rightPanelOpen"]?.boolValue ?? false
        rightPanelTab = o["rightPanelTab"]?.stringValue?.string ?? "lexicon"
        rightPanelLexiconEntry = o["rightPanelLexiconEntry"]?.stringValue?.string
        compareMode = o["compareMode"]?.boolValue ?? false
        scriptureLayout = o["scriptureLayout"]?.stringValue?.string ?? "standard"
    }

    var object: JSObject { merged(into: JSObject()) }

    func merged(into base: JSObject) -> JSObject {
        var o = base
        o["bookId"] = .string(JSString(bookId)); o["chapter"] = .number(Double(chapter))
        if let verse { o["verse"] = .number(Double(verse)) } else { o.remove("verse") }
        if let endVerse { o["endVerse"] = .number(Double(endVerse)) } else { o.remove("endVerse") }
        o["translation"] = .string(JSString(translation)); o["showStrongs"] = .bool(showStrongs)
        if o["scrollPosition"] == nil { o["scrollPosition"] = .number(0) }
        o["rightPanelOpen"] = .bool(rightPanelOpen); o["rightPanelTab"] = .string(JSString(rightPanelTab))
        if let e = rightPanelLexiconEntry { o["rightPanelLexiconEntry"] = .string(JSString(e)) } else { o.remove("rightPanelLexiconEntry") }
        if compareMode { o["compareMode"] = .bool(true) } else { o.remove("compareMode") }
        o["scriptureLayout"] = .string(JSString(scriptureLayout))
        return o
    }
}


/// Scripture and Notes font choices — the existing app's FONT_FAMILY_OPTIONS keys; web fonts the platform lacks map to the
/// nearest system face (system design for sans, New York for book serifs).
enum ScriptureFont {
    static let options: [(id: String, label: String)] = [
        ("system", "System (San Francisco)"), ("serif", "Serif (Georgia)"), ("palatino", "Palatino"), ("sourceserif", "Book serif (New York)"),
        ("sansserif", "Sans-serif"), ("mono", "Monospace"),
    ]
    #if os(macOS)
    static func nativeFont(_ family: String, size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        let system = NSFont.systemFont(ofSize: size, weight: weight)
        let custom: NSFont?
        switch family {
        case "serif": custom = NSFont(name: "Georgia", size: size)
        case "palatino": custom = NSFont(name: "Palatino", size: size)
        case "mono": return .monospacedSystemFont(ofSize: size, weight: weight)
        case "garamond", "crimson", "lora", "merriweather", "sourceserif":
            return system.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: size) } ?? system
        default: return system
        }
        guard let custom else { return system }
        return weight == .regular ? custom : NSFontManager.shared.convert(custom, toHaveTrait: .boldFontMask)
    }
    #else
    static func nativeFont(_ family: String, size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        let system = UIFont.systemFont(ofSize: size, weight: weight)
        let custom: UIFont?
        switch family {
        case "serif": custom = UIFont(name: "Georgia", size: size)
        case "palatino": custom = UIFont(name: "Palatino-Roman", size: size)
        case "mono": return .monospacedSystemFont(ofSize: size, weight: weight)
        case "garamond", "crimson", "lora", "merriweather", "sourceserif":
            return system.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? system
        default: return system
        }
        guard let custom else { return system }
        guard weight != .regular,
              let descriptor = custom.fontDescriptor.withSymbolicTraits(custom.fontDescriptor.symbolicTraits.union(.traitBold))
        else { return custom }
        return UIFont(descriptor: descriptor, size: size)
    }
    #endif

    static func font(_ family: String, size: Double) -> Font {
        switch family {
        case "serif": return .custom("Georgia", size: size)
        case "palatino": return .custom("Palatino", size: size)
        case "garamond", "crimson", "lora", "merriweather", "sourceserif": return .system(size: size, design: .serif)
        case "mono": return .system(size: size, design: .monospaced)
        default: return .system(size: size)
        }
    }
}


/// The active note editor's proportional scroll position, published only while the Presenter is open.
struct PresenterNoteViewport: Equatable {
    let noteId: String
    let fraction: Double
}


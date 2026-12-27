import SwiftUI
import BereanCore
import BereanWorkspace

/// The legacy `ScriptureLayout` presets (src/types `ScriptureLayout`, synced as `scriptureLayout`) rendered with
/// native resizable split views. Every preset the existing app offers is supported; panels are the same
/// study panels (tabbed, Notes, Lexicon, Cross References).
enum ScriptureLayout: String, CaseIterable, Identifiable {
    case standard, panelBottom = "panel-bottom", notesBottom = "notes-bottom", lexiconCrossref = "lexicon-crossref", reading,
         panelLeft = "panel-left", notesWide = "notes-wide", scriptureWide = "scripture-wide", compareNotes = "compare-notes",
         studyGrid = "study-grid", scriptureFocus = "scripture-focus", notesRight = "notes-right", notesTop = "notes-top",
         tripleCol = "triple-col", commentary, splitBottom = "split-bottom"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: "Scripture · Panel"
        case .panelBottom: "Scripture over Panel"
        case .notesBottom: "Scripture over Notes"
        case .lexiconCrossref: "Scripture & Notes · Lexicon & Cross Refs"
        case .reading: "Reading"
        case .panelLeft: "Panel · Scripture"
        case .notesWide: "Slim Scripture · Wide Panel"
        case .scriptureWide: "Wide Scripture · Slim Panel"
        case .compareNotes: "Compare over Notes"
        case .studyGrid: "Scripture · Lexicon over Cross Refs"
        case .scriptureFocus: "Focus"
        case .notesRight: "Scripture · Notes"
        case .notesTop: "Notes over Scripture"
        case .tripleCol: "Notes · Scripture · Lexicon"
        case .commentary: "Commentary (Notes · Scripture)"
        case .splitBottom: "Scripture over Notes · Lexicon"
        }
    }
    var symbol: String {
        switch self {
        case .reading, .scriptureFocus: "doc.plaintext"
        case .panelBottom, .notesBottom, .compareNotes, .notesTop, .splitBottom: "rectangle.split.1x2"
        case .lexiconCrossref, .studyGrid: "rectangle.split.2x2"
        case .tripleCol: "rectangle.split.3x1"
        default: "rectangle.split.2x1"
        }
    }
    var showsNotes: Bool {
        switch self {
        case .reading, .scriptureFocus, .studyGrid: false
        default: true
        }
    }

    var showsReferences: Bool {
        switch self {
        case .standard, .panelBottom, .panelLeft, .notesWide, .scriptureWide, .studyGrid, .lexiconCrossref: true
        default: false
        }
    }

    var showsLexicon: Bool {
        switch self {
        case .reading, .scriptureFocus, .notesBottom, .notesRight, .notesTop, .compareNotes, .commentary: false
        default: true
        }
    }

    /// The standard layout uses the window's native inspector; everything else is laid out here.
    var usesInspector: Bool { self == .standard }
}

/// These three shortcuts only change presentation. A reader can retain a
/// comparison, split inspector assignments, scroll and custom metadata in Read.
struct ScripturePresentation: Equatable {
    enum Mode: String, CaseIterable {
        case read = "Read", study = "Study", compare = "Compare"

        var symbol: String {
            switch self {
            case .read: "book"
            case .study: "sidebar.right"
            case .compare: "rectangle.split.2x1"
            }
        }
    }

    let layout: String
    let inspector: Bool
    let comparing: Bool

    init(_ state: JSObject) {
        layout = state["scriptureLayout"]?.stringValue?.string ?? ScriptureLayout.standard.rawValue
        inspector = state["rightPanelOpen"]?.boolValue ?? false
        comparing = state["compareMode"]?.boolValue ?? false
    }

    init(mode: Mode) {
        layout = ScriptureLayout.standard.rawValue
        inspector = mode == .study
        comparing = mode == .compare
    }

    init(preset: ScriptureLayout, current: Self) {
        layout = preset.rawValue
        switch preset {
        case .reading, .scriptureFocus: inspector = false; comparing = false
        case .standard: inspector = true; comparing = current.comparing
        case .compareNotes: inspector = current.inspector; comparing = true
        default: inspector = current.inspector; comparing = current.comparing
        }
    }

    var mode: Mode? {
        guard layout == ScriptureLayout.standard.rawValue else { return nil }
        return comparing ? .compare : (inspector ? .study : .read)
    }

    func apply(to state: inout JSObject) {
        state["scriptureLayout"] = .string(JSString(layout))
        state["rightPanelOpen"] = .bool(inspector)
        if comparing { state["compareMode"] = .bool(true) }
        else { state.remove("compareMode") }
    }
}

extension WindowPanes {
    /// Reconcile against the original reader, even after the new tab received
    /// focus. Selecting the new tab first in the old tree would replace the reader.
    /// A narrow window uses the canvas's existing switchable-pane presentation.
    func addingLookup(_ lookup: String, beside reader: String, tabs: [BereanWorkspace.Tab]) throws -> Self {
        guard let target = layout.panes.first(where: { $0.id == layout.focusedPaneID && $0.tabID == reader }),
              tabs.contains(where: { $0.id == reader && $0.tabType == .bible }),
              tabs.contains(where: { $0.id == lookup && ($0.tabType == .lexicon || $0.tabType == .bible) }) else {
            throw PaneLayout.Failure.staleTab
        }
        var next = try Self(workspace: workspace, tabs: tabs, active: reader, previous: self)
        guard next.layout == layout else { throw PaneLayout.Failure.staleTab }
        let sizes = next.minimums
        try next.history.transition(in: next.documents) { trial, live in
            try trial.perform(.insert(tabID: lookup, paneID: UUID().uuidString, splitID: UUID().uuidString,
                                      beside: target.id, edge: .right),
                              liveTabIDs: live, in: Self.minimum, minimums: sizes, presentation: .focused)
        }
        return next
    }
}

/// Enough room for navigation controls and study tools at the narrowest supported widths.
enum MacLayoutLimits {
    static let sidebarMinimum: CGFloat = 240
    static let studyPanelMinimum: CGFloat = 320
    static let windowMinimum: CGFloat = 1000
}

enum StudyPanelKind { case tabbed, notes, lexicon, crossrefs }

struct StudyPanel: View {
    @Environment(AppModel.self) private var app
    let tabId: String
    let kind: StudyPanelKind
    var body: some View {
        let state = app.findTab(tabId)?.state ?? JSObject()
        let st = BibleState(state)
        Group {
            if kind == .tabbed {
                StudyInspector(tabId: tabId)
            } else {
                let live = StudyPassage(app, tab: tabId, reader: st)
                let held = app.studyPaneState(for: tabId).visit.held
                let source = held?.owner == live.owner ? (held ?? live) : live
                VStack(spacing: 0) {
                    if held?.owner == live.owner {
                        let caption = source.passage.label + (source.text == "lxx" ? " LXX" : "")
                        HStack(spacing: 8) {
                            Label(caption, systemImage: "pin.fill")
                                .font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                                .help("Holding " + caption)
                            Spacer(minLength: 0)
                            Button("Follow") { app.resumeStudyFollowing(live, displaying: source) }
                                .buttonStyle(OptionButtonStyle()).help("Follow the current passage")
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6)
                    }
                    dedicatedPanel(source, state: state, reader: st)
                }
            }
        }
        .frame(minWidth: MacLayoutLimits.studyPanelMinimum, minHeight: 160)
        .background(.background.secondary)
    }

    @ViewBuilder private func dedicatedPanel(_ source: StudyPassage, state: JSObject, reader: BibleState) -> some View {
        switch kind {
        case .tabbed: EmptyView()
        case .notes:
            VerseNotesView(bookId: source.book, chapter: source.chapter, verse: source.verse,
                           textId: source.text, selectedVerses: Set(source.selected),
                           allowsChapterScope: true, studyState: app.studyPaneState(for: tabId)).id(source.owner)
        case .lexicon:
            let selection = StudyWordSelection(source: source, state: state, lookup: app.studyLookupID(in: tabId, state: reader))
            StudyLexiconContent(tabId: tabId, reader: reader, lexiconKey: selection.slot, passage: source)
                .onChange(of: selection) { old, current in
                    current.clearPreviousEntry(after: old, in: app)
                }
        case .crossrefs:
            CrossRefsView(bookId: source.book, chapter: source.chapter, verse: source.verse,
                          textId: source.text, selectedVerses: source.selected, sourceTabID: tabId,
                          studyState: app.studyPaneState(for: tabId))
        }
    }
}

/// Scripture tab content arranged by preset.
struct ScriptureLayoutView: View {
    let tabId: String
    let layout: ScriptureLayout

    var scripture: some View { ScriptureView(tabId: tabId).frame(minWidth: 320, minHeight: 200) }
    func panel(_ k: StudyPanelKind) -> some View { StudyPanel(tabId: tabId, kind: k) }

    var body: some View {
        switch layout {
        case .standard, .reading, .scriptureFocus: scripture
        case .panelBottom: VSplitView { scripture; panel(.tabbed) }
        case .notesBottom, .compareNotes: VSplitView { scripture; panel(.notes) }
        case .notesTop: VSplitView { panel(.notes); scripture }
        case .panelLeft: HSplitView { panel(.tabbed).frame(idealWidth: 340); scripture }
        case .notesWide: HSplitView { scripture.frame(idealWidth: 420); panel(.tabbed).frame(idealWidth: 640) }
        case .scriptureWide: HSplitView { scripture.frame(idealWidth: 780); panel(.tabbed).frame(idealWidth: 300) }
        case .notesRight: HSplitView { scripture; panel(.notes).frame(idealWidth: 360) }
        case .commentary: HSplitView { panel(.notes).frame(idealWidth: 520); scripture.frame(idealWidth: 520) }
        case .tripleCol: HSplitView { panel(.notes); scripture; panel(.lexicon) }
        case .studyGrid: HSplitView { scripture; VSplitView { panel(.lexicon); panel(.crossrefs) }.frame(idealWidth: 360) }
        case .lexiconCrossref: HSplitView { VSplitView { scripture; panel(.notes) }; VSplitView { panel(.lexicon); panel(.crossrefs) }.frame(idealWidth: 360) }
        case .splitBottom: VSplitView { scripture; HSplitView { panel(.notes); panel(.lexicon) } }
        }
    }
}

/// Keep the frequently used views one click away. The nested menu keeps all
/// legacy layouts, including split panel configurations from older workspaces.
struct ScriptureLayoutMenu: View {
    @Environment(AppModel.self) private var app
    let tabId: String
    @State private var previous: (workspace: String, tab: String, choice: ScripturePresentation)?

    var body: some View {
        let workspace = app.currentSessionId
        let current = ScripturePresentation(app.findTab(tabId)?.state ?? JSObject())
        let preset = ScriptureLayout(rawValue: current.layout)
        let name = current.mode?.rawValue ?? preset?.title ?? "Custom Layout"
        Menu {
            ForEach(ScripturePresentation.Mode.allCases, id: \.self) { mode in
                Button {
                    apply(.init(mode: mode), replacing: current, in: workspace)
                } label: {
                    Label(mode.rawValue, systemImage: current.mode == mode ? "checkmark" : mode.symbol)
                }
                .accessibilityAddTraits(current.mode == mode ? .isSelected : [])
            }
            Divider()
            Menu("More Layouts", systemImage: "rectangle.3.group") {
                if let previous, previous.workspace == workspace, previous.tab == tabId, previous.choice != current {
                    let title = ScriptureLayout(rawValue: previous.choice.layout)?.title ?? "Custom Layout"
                    Button("Restore \(title)", systemImage: "arrow.uturn.backward") {
                        apply(previous.choice, replacing: current, in: workspace)
                    }
                    Divider()
                }
                ForEach(ScriptureLayout.allCases) { layout in
                    Button {
                        apply(.init(preset: layout, current: current), replacing: current, in: workspace)
                    } label: {
                        Label(layout.title, systemImage: preset == layout && current.mode != .read ? "checkmark" : layout.symbol)
                    }
                }
            }
        } label: {
            Label("Layout", systemImage: current.mode?.symbol ?? preset?.symbol ?? "rectangle.3.group")
        }
        .menuIndicator(.hidden)
        .accessibilityValue(Text(name))
        .help("Layout · \(name)")
    }

    private func apply(_ target: ScripturePresentation, replacing current: ScripturePresentation, in workspace: String) {
        guard app.currentSessionId == workspace, let tab = app.activeTab, tab.id == tabId, tab.tabType == .bible,
              ScripturePresentation(tab.state) == current, target != current else { return }
        if current.mode == nil { previous = (workspace, tabId, current) }
        app.changeStudyLayout(in: tabId) { target.apply(to: &$0) }
    }
}

extension MacStudyPanes {
    /// The ordinary visit APIs own history, defaults and edition-aware jumps.
    /// Only this explicit action requests a fresh document beside the source.
    func openBeside(_ app: AppModel, readerID: String, passage: ResolvedPassage, word: String?) {
        guard session == nil, let reader = app.activeTab, reader.id == readerID, reader.tabType == .bible,
              let origin = preferred(app), app.mayChangePane() else { return }
        for item in origin.layout.panes where item.tabID != readerID {
            guard let tab = app.findTab(item.tabID) else { continue }
            if let word {
                guard tab.tabType == .lexicon, tab.state["strongsNum"]?.stringValue?.string == word else { continue }
            } else if !passage.isShown(in: tab) { continue }
            app.select(tab.id, in: tab.spaceId)
            return
        }
        let type: TabType = word == nil ? .bible : .lexicon
        let trial = BereanWorkspace.Tab(id: UUID().uuidString, spaceId: word == nil ? .scripture : .lexicon,
                                        type: type.rawValue, title: "")
        guard (try? origin.addingLookup(trial.id, beside: readerID, tabs: app.session.allTabs + [trial])) != nil else {
            app.userMessage = "Close a pane before opening another lookup."
            return
        }
        if let word { app.openLexicon(word, from: reader, intent: .newTab) }
        else { app.visitScripture(passage, intent: .newTab) }
        guard origin.workspace == app.currentSessionId, let fresh = app.activeTab, fresh.tabType == type,
              !origin.documents.liveTabIDs.contains(fresh.id) else { return }
        do { saved = try origin.addingLookup(fresh.id, beside: readerID, tabs: app.session.allTabs) }
        catch { app.userMessage = "The layout changed. The lookup opened in its own tab." }
    }
}

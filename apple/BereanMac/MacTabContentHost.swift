import SwiftUI
import BereanReference
import BereanWorkspace

/// Renders the requested document identity rather than choosing a document from
/// global focus. The canvas isolates secondary panes from window commands.
struct MacTabContentHost: View {
    @Environment(AppModel.self) private var app
    let tabID: String

    @ViewBuilder var body: some View {
        if let tab = app.findTab(tabID) {
            switch tab.tabType {
            case .bible:
                let st = BibleState(tab.state)
                let layout = ScriptureLayout(rawValue: st.scriptureLayout) ?? .standard
                ScriptureLayoutView(tabId: tab.id, layout: layout)
                    .id(tab.id)
                    .navigationTitle(Reference.readerChapterLabel(st.bookId, st.chapter, textId: st.translation))
                    .navigationSubtitleCompat(st.compareMode ? "Compare" : textInfo(st.translation).name)
                    .toolbar {
                        if isActiveBibleTab {
                            if st.compareMode, #available(macOS 26.0, *) {
                                ToolbarSpacer(.flexible, placement: .primaryAction)
                            }
                            ToolbarItem(placement: .primaryAction) {
                                Menu {
                                    Picker("Layout", selection: Binding(get: { layout }, set: { v in
                                        guard isActiveBibleTab else { return }
                                        app.update(tab.id) { t in
                                            guard t.tabType == .bible else { return }
                                            var s = BibleState(t.state)
                                            s.scriptureLayout = v.rawValue
                                            if v == .standard { s.rightPanelOpen = true }
                                            t.state = s.merged(into: t.state)
                                        }
                                    })) { ForEach(ScriptureLayout.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) } }
                                        .pickerStyle(.inline)
                                } label: { Label("Layout", systemImage: layout.symbol) }
                                .menuIndicator(.hidden)
                            }
                        }
                    }
            case .lexicon:
                LexiconTabHost(tab: tab)
            case .search:
                SearchResultsView(tabId: tab.id).id(tab.id)
            case .note:
                if let id = tab.state["noteId"]?.stringValue?.string {
                    NoteDetailView(noteId: id, sourceTabID: tab.id).id([tab.id, id])
                } else {
                    NotesHomeView(tabId: tab.id, model: app).id(tab.id)
                }
            case .calendar:
                DailyNoteCalendar(tabId: tab.id).id(tab.id)
            case .settings:
                ScrollView([.horizontal, .vertical]) { SettingsView() }
            case .history:
                HistoryView(tabId: tab.id).id(tab.id)
            case .tags:
                TagManagerView(tabID: tab.id).id(tab.id)
            case .pdf:
                PdfTabView(tabId: tab.id).id(tab.id)
            case .youtube:
                if #available(iOS 26.0, macOS 26.0, *) {
                    let visit = app.youtubePageVisit(for: tab.id)
                    YouTubeTabView(visit: visit, app: app).id(visit)
                } else {
                    ContentUnavailableView("YouTube Needs iOS 26", systemImage: "play.rectangle",
                                           description: Text("Update to iOS 26 or later to watch YouTube in Berean."))
                }
            default:
                ContentUnavailableView(tab.title, systemImage: tab.symbol,
                                       description: Text("This kind of tab arrives in a later native build. It stays saved with your workspace."))
            }
        } else {
            ContentUnavailableView("Tab Unavailable", systemImage: "rectangle.slash",
                                   description: Text("This tab is no longer open in this workspace."))
        }
    }

    private var isActiveBibleTab: Bool {
        guard let tab = app.activeTab else { return false }
        return tab.id == tabID && tab.tabType == .bible
    }
}

import SwiftUI
import BereanReference
import BereanWorkspace

/// Renders the requested document identity rather than choosing a document from
/// global focus. The canvas isolates secondary panes from window commands.
struct MacTabContentHost: View {
    @Environment(AppModel.self) private var app
    @Environment(\.isSecondaryStudyPane) private var secondaryPane
    let tabID: String

    @ViewBuilder var body: some View {
        if let tab = app.findTab(tabID) {
            switch tab.tabType {
            case .bible:
                let st = BibleState(tab.state)
                let layout = ScriptureLayout(rawValue: st.scriptureLayout) ?? .standard
                ScriptureLayoutView(tabId: tab.id, layout: layout)
                    .id(readerHost(tab: tab.id, layout: layout))
                    .navigationTitle(Reference.readerChapterLabel(st.bookId, st.chapter, textId: st.translation))
                    .navigationSubtitleCompat(st.compareMode ? "Compare" : textInfo(st.translation).name)
                    .toolbar {
                        if !secondaryPane {
                            if st.compareMode, #available(macOS 26.0, *) {
                                ToolbarSpacer(.flexible, placement: .primaryAction)
                            }
                            ToolbarItem(placement: .primaryAction) {
                                ScriptureLayoutMenu(tabId: tab.id)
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

    // The primary canvas owns its toolbar by construction. Observing the
    // outgoing tab's active flag here briefly removed the toolbar on each switch.
    // Embedded panels own per-tab editing state. For reader-only layouts,
    // ScriptureView replaces its document and Compare columns internally.
    private enum ReaderHost: Hashable {
        case reader(workspace: String)
        case document(tab: String)
    }

    private func readerHost(tab: String, layout: ScriptureLayout) -> ReaderHost {
        if !secondaryPane, layout == .standard || layout == .reading || layout == .scriptureFocus {
            return .reader(workspace: app.currentSessionId)
        }
        return .document(tab: tab)
    }
}

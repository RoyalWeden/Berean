// Only staged by prepare.py. Exercise the window's real canvas and hosted
// editors. Geometry alone cannot prove which documents actually mounted.
#if DEBUG && os(macOS)
import SwiftUI
import AppKit
import BereanWorkspace

struct StudyPaneProbe: NSViewRepresentable {
    final class Marker: NSView {
        var tab = ""
        var active = false
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    let tab: String
    let active: Bool
    func makeNSView(context: Context) -> Marker { Marker() }
    func updateNSView(_ marker: Marker, context: Context) {
        marker.tab = tab
        marker.active = active
    }
}

@MainActor
enum StudyPaneCheck {
    private struct Document {
        let id: String
        let name: String
        let marker: String?
    }

    private static func mounted(_ window: NSWindow, source: Document, target: Document) -> String? {
        guard let root = window.contentView else { return "no content" }
        var views: [NSView] = [root]
        var markers: [StudyPaneProbe.Marker] = []
        var editors: [NoteTextView] = []
        while let node = views.popLast() {
            guard node.window === window, !node.isHidden else { continue }
            if let probe = node as? StudyPaneProbe.Marker { markers.append(probe) }
            if let editor = node as? NoteTextView { editors.append(editor) }
            views.append(contentsOf: node.subviews)
        }
        guard markers.count == 2, let primary = markers.first(where: { $0.tab == target.id && $0.active }),
              let secondary = markers.first(where: { $0.tab == source.id && !$0.active }) else {
            return "wrong mounted hosts (\(markers.count))"
        }
        let a = primary.convert(primary.bounds, to: nil), b = secondary.convert(secondary.bounds, to: nil)
        guard [a, b].allSatisfy({ $0.width > 100 && $0.height > 100 }), !a.intersects(b) else {
            return "invalid document frames \(a) and \(b)"
        }
        for item in [source, target] {
            guard let mark = item.marker else { continue }
            guard let view = editors.first(where: { $0.string.contains(mark) }) else {
                return "missing \(item.name) editor"
            }
            let focused = item.id == target.id
            if view.isEditable != focused || (!focused && (view.acceptsFirstResponder || window.firstResponder === view)) {
                return "\(item.name) accepts input on wrong side"
            }
        }
        return nil
    }

    static func run(_ app: AppModel, panes: MacStudyPanes, log: @MainActor (String) -> Void) async {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("--study-73"), args.contains("--panes-74"),
              UserLibrary.directory.lastPathComponent == "BereanNativeQA-codex-study-73",
              Bundle.main.bundleIdentifier == "com.berean.native.mac.dev",
              let window = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil && $0.frame.width > 650 }) else {
            log("FAIL isolated Mac window required")
            return
        }
        app.completeOnboarding()
        let original = app.currentSessionId
        guard app.newSession(named: "Split testing"), app.currentSessionId != original else {
            log("FAIL isolated workspace")
            return
        }
        let workspace = app.currentSessionId
        let initialFrame = window.frame
        defer {
            panes.cancel()
            panes.saved = nil
            app.switchSession(original)
            if app.currentSessionId == original { app.deleteSession(workspace) }
            window.setFrame(initialFrame, display: false)
        }
        window.setContentSize(.init(width: 1240, height: 780))
        let markA = UUID().uuidString, markB = UUID().uuidString
        guard let noteA = app.newNote(title: "Creation", content: markA + "\n\nJohn 1:1", openEditor: false),
              let noteB = app.newNote(title: "Wisdom", content: markB + "\n\nProverbs 8", openEditor: false) else {
            log("FAIL fixture notes")
            return
        }
        let routes: [(String, String?, () -> Void)] = [
            ("John", nil, { app.openScripture(bookId: "JHN", chapter: 1, textId: "kjva", intent: .currentTab) }),
            ("Psalm", nil, { app.openScripture(bookId: "PSA", chapter: 3, textId: "lxx", intent: .newTab) }),
            ("Search", nil, { app.openSearch("lovingkindness", intent: .newTab) }),
            ("Filtered", nil, { app.openBookSearch("hope", bookId: "ROM", textId: "kjva", intent: .newTab) }),
            ("Lexicon", nil, { app.openLexicon("G3056", intent: .newTab) }),
            ("Words", nil, { app.openLexiconSearch("wisdom", intent: .newTab) }),
            ("Creation", markA, { app.openNote(noteA, intent: .newTab) }),
            ("Wisdom", markB, { app.openNote(noteB, intent: .newTab) }),
            ("Notes", nil, { app.openNotesHome(intent: .newTab) }),
            ("Note search", nil, { app.openNotesSearch("Creation", intent: .newTab) }),
            ("History", nil, { app.openHistory(intent: .newTab) }),
            ("Tags", nil, { app.openTags(intent: .newTab) }),
            ("Calendar", nil, { app.openCalendar(intent: .newTab) }),
            ("Settings", nil, { _ = app.openTab(.settings, in: .search, title: "Settings", state: JSObject()) })
        ]
        var documents: [Document] = []
        for (name, marker, open) in routes {
            open()
            guard let id = app.activeTab?.id, !documents.contains(where: { $0.id == id }) else {
                log("FAIL opening \(name)")
                return
            }
            documents.append(Document(id: id, name: name, marker: marker))
        }

        let order = app.orderedTabs.map(\.id)
        let edges: [PaneLayout.Edge] = [.left, .right, .top, .bottom]
        var checks = 0
        try? await Task.sleep(for: .milliseconds(650))
        for source in documents {
            for target in documents where source.id != target.id {
                let label = "\(source.name) → \(target.name)"
                guard !Task.isCancelled, app.currentSessionId == workspace, app.requestTab(source.id) else {
                    log("FAIL focus \(label)")
                    return
                }
                await Task.yield()
                let edge = edges[checks % edges.count]
                panes.split(target.id, edge, app)
                var issue: String?
                for _ in 0..<30 {
                    try? await Task.sleep(for: .milliseconds(50))
                    issue = mounted(window, source: source, target: target)
                    if issue == nil { break }
                }
                guard issue == nil, app.activeTab?.id == target.id, app.orderedTabs.map(\.id) == order,
                      let state = panes.current(app), state.layout.panes.count == 2,
                      let focused = state.layout.focusedPaneID,
                      state.layout.panes.first(where: { $0.id == focused })?.tabID == target.id else {
                    log("FAIL split \(label) \(issue ?? "unexpected focus, order or count")")
                    return
                }
                panes.remove(focused, app)
                guard app.activeTab?.id == source.id, app.orderedTabs.map(\.id) == order, panes.saved == nil else {
                    log("FAIL returning from \(label)")
                    return
                }
                checks += 1
            }
            log("PASS \(source.name) · \(checks) pairs")
        }
        log("PANES \(checks) ordered pairs · \(documents.count) documents · 4 edges")
    }
}
#endif

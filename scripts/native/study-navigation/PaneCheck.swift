// The Mac and phone fixtures must exercise the same tabs and stored IDs.
#if DEBUG && (os(macOS) || targetEnvironment(simulator))
import Foundation

@MainActor
enum StudyPaneDocuments {
    struct Document {
        let id: String
        let name: String
        let marker: String?
    }

    static func make(_ app: AppModel, log: @MainActor (String) -> Void) -> [Document]? {
        let markA = UUID().uuidString, markB = UUID().uuidString
        guard let noteA = app.newNote(title: "Creation", content: markA + "\n\nJohn 1:1", openEditor: false),
              let noteB = app.newNote(title: "Wisdom", content: markB + "\n\nProverbs 8", openEditor: false) else {
            log("FAIL fixture notes")
            return nil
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
                return nil
            }
            documents.append(Document(id: id, name: name, marker: marker))
        }
        return documents
    }
}
#endif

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
    static weak var sidebar: SidebarDragMap?

    private typealias Document = StudyPaneDocuments.Document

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
            // These short notes fit in the available editor. The enclosing
            // clip view may have a nonzero document origin after a host swap.
            guard view.visibleRect.height > 0, abs(view.visibleRect.minY - view.bounds.minY) < 1 else {
                return "\(item.name) first line hidden at \(view.visibleRect.minY)"
            }
            let focused = item.id == target.id
            if view.isEditable != focused || (!focused && (view.acceptsFirstResponder || window.firstResponder === view)) {
                return "\(item.name) accepts input on wrong side"
            }
        }
        return nil
    }

    /// Compare like-for-like local runs. Physical footprint includes the entire
    /// process. Timing includes host layout and is not a pass/fail budget.
    private static func footprintKiB() -> String {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.stride)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return status == KERN_SUCCESS ? String(info.phys_footprint / 1024) : "unknown"
    }

    private static func scale(_ app: AppModel, panes: MacStudyPanes, window: NSWindow, workspace: String,
                              log: @MainActor (String) -> Void) async {
        app.openScripture(bookId: "PSA", chapter: 3, textId: "kjva", intent: .currentTab)
        try? await Task.sleep(for: .milliseconds(950))
        guard !Task.isCancelled, app.currentSessionId == workspace, let base = app.activeTab else {
            log("FAIL missing scale workspace")
            return
        }
        log("START footprintKiB=\(footprintKiB())")
        let tabs = (1...500).map { index in
            var copy = base
            copy.id = UUID().uuidString
            copy.title = "Study \(index)"
            copy.isPinned = index <= 5
            return copy
        }
        let order = tabs.map(\.id)
        guard let lastID = order.last else { log("FAIL no tabs"); return }
        let index = app.sessionIndex
        app.sessions[index].tabs = [.scripture: tabs]
        app.sessions[index].activeTabId = [.scripture: lastID]
        app.displayOrders[workspace] = order
        try? await Task.sleep(for: .milliseconds(850))
        window.contentView?.layoutSubtreeIfNeeded()
        guard app.currentSessionId == workspace, app.activeTab?.id == tabs.last?.id,
              let initial = panes.current(app), let source = tabs.first else {
            log("FAIL loading tabs")
            return
        }
        log("LOADED footprintKiB=\(footprintKiB())")
        let payload = PaneTabDragPayload(windowID: panes.window, workspaceID: workspace, tabID: source.id)
        let drag = PaneDropSession(payload: payload, layout: initial.layout)
        var elapsed: [Duration] = []
        for i in 0..<300 {
            let start = ContinuousClock.now
            guard let state = panes.current(app),
                  let candidate = try? drag.hover(x: Double(7 + i % 13), y: panes.viewport.height / 2, history: state.history,
                                                  context: state.context(window: panes.window, viewport: panes.viewport)),
                  candidate.destination.tabID == source.id else {
                log("FAIL hover \(i)")
                return
            }
            elapsed.append(start.duration(to: .now))
        }
        drag.cancel()
        log("HOVER count=\(elapsed.count) median=\(elapsed.sorted()[elapsed.count / 2])")
        for tab in tabs.reversed().dropFirst().prefix(8) {
            guard !Task.isCancelled, app.currentSessionId == workspace, app.requestTab(tab.id) else {
                log("FAIL scale focus")
                return
            }
            try? await Task.sleep(for: .milliseconds(60))
            window.contentView?.layoutSubtreeIfNeeded()
            guard app.activeTab?.id == tab.id, app.orderedTabs.map(\.id) == order, panes.saved == nil else {
                log("FAIL focus, order or stale split")
                return
            }
        }
        log("SCALE 500 tabs · 300 previews · 8 switches · footprintKiB=\(footprintKiB())")

        // Test the edges and the middle of the same lazy list. A successful
        // model selection alone says nothing about the row being visible.
        for index in [0, 3, 255, 499, 498, 232, 7] {
            let id = order[index]
            let priorY = sidebar?.fullyVisible(id) == true ? sidebar?.rows[id]?.minY : nil
            guard !Task.isCancelled, app.currentSessionId == workspace, app.requestTab(id) else {
                log("FAIL reveal request \(index)")
                return
            }
            for _ in 0..<40 {
                try? await Task.sleep(for: .milliseconds(45))
                if sidebar?.fullyVisible(id) == true { break }
            }
            // Let estimated row heights settle before checking the final location.
            try? await Task.sleep(for: .milliseconds(215))
            window.contentView?.layoutSubtreeIfNeeded()
            guard app.currentSessionId == workspace, app.activeTab?.id == id, app.orderedTabs.map(\.id) == order,
                  let map = sidebar, let rect = map.rows[id], !rect.isEmpty,
                  map.bounds.insetBy(dx: 0, dy: -0.5).contains(rect) else {
                log("FAIL clipped or missing row \(index)")
                return
            }
            if let priorY, abs(priorY - rect.minY) > 1 {
                log("FAIL visible row \(index) moved from \(priorY) to \(rect.minY)")
                return
            }
        }
        log("REVEAL 7 destinations · visible neighbours stayed in place")
    }

    /// Exercise the production hover and release path in a real window. This
    /// does not synthesize mouse input. AppKit gesture delivery is a separate check.
    private static func drop(_ target: Document, beside source: Document, edge: PaneLayout.Edge,
                             app: AppModel, panes: MacStudyPanes) -> String? {
        let bounds = panes.pageFrame
        guard bounds.width > 200, bounds.height > 200 else { return "empty page" }
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        var point = center
        switch edge {
        case .left: point.x = bounds.minX + 20
        case .right: point.x = bounds.maxX - 20
        case .top: point.y = bounds.minY + 20
        case .bottom: point.y = bounds.maxY - 20
        }
        let order = app.orderedTabs.map(\.id)
        let payload = PaneTabDragPayload(windowID: panes.window, workspaceID: app.currentSessionId, tabID: target.id)
        func gesture() -> SidebarTabDrag {
            SidebarTabDrag(payload: payload, order: .init(rows: [], source: target.id))
        }
        let cancelled = gesture()
        panes.previewDrag(cancelled, at: point, app: app)
        guard let preview = panes.preview, preview.destination.tabID == target.id, preview.neighbor.tabID == source.id,
              preview.edge == edge, app.activeTab?.id == source.id, app.orderedTabs.map(\.id) == order else {
            return "incorrect or mutating preview"
        }
        panes.finishDrag(cancelled, at: center, app: app)
        guard panes.preview == nil, panes.saved == nil, app.activeTab?.id == source.id else {
            return "neutral release changed layout"
        }
        let current = gesture()
        panes.previewDrag(current, at: point, app: app)
        guard let proposed = panes.preview else { return "missing second preview" }
        panes.finishDrag(current, at: point, app: app)
        guard panes.preview == nil, panes.saved?.layout == proposed.layout else { return "preview and release differ" }
        return nil
    }

    static func run(_ app: AppModel, panes: MacStudyPanes, log: @MainActor (String) -> Void) async {
        let args = ProcessInfo.processInfo.arguments
        let drops = args.contains("--drops-74")
        guard args.contains("--study-73"), drops || args.contains("--panes-74") || args.contains("--pane-scale-74") || args.contains("--reader-visits-74"),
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
        if args.contains("--reader-visits-74") {
            await ReaderVisitCheck.run(app, window: window, log: log)
            return
        }
        if args.contains("--pane-scale-74") {
            await scale(app, panes: panes, window: window, workspace: workspace, log: log)
            return
        }
        guard let documents = StudyPaneDocuments.make(app, log: log) else { return }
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
                if drops {
                    if let reason = drop(target, beside: source, edge: edge, app: app, panes: panes) {
                        log("FAIL drop \(label) \(reason)")
                        return
                    }
                } else {
                    panes.split(target.id, edge, app)
                }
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
        let mode = drops ? "DROPS" : "PANES"
        log("\(mode) \(checks) ordered pairs · \(documents.count) documents · 4 edges")
    }
}
#endif

import Testing
import BereanCore
import BereanWorkspace

@Suite("Live split documents and drag lifetime")
struct PaneDocumentsTests {
    private let size = PaneLayout.Size(width: 1280, height: 768)
    private let minimum = PaneLayout.Size(width: 250, height: 200)
    private let payload = PaneTabDragPayload(windowID: "win", workspaceID: "study", tabID: "two")

    private func tab(_ id: String, _ note: String? = nil, type: TabType = .note) -> Tab {
        var state = JSObject()
        if let note { state["noteId"] = .string(JSString(note)) }
        return Tab(id: id, spaceId: .notes, type: type.rawValue, title: "Untitled", state: state)
    }

    private func context(_ note: String? = "B", workspace: String = "study", width: Double = 1280) throws -> PaneDropSession.Context {
        try .init(windowID: "win", workspaceID: workspace,
                  documents: PaneDocuments(tabs: [tab("one", "A"), tab("two", note), tab("three", "A")]),
                  viewport: .init(width: width, height: 768),
                  minimums: ["one": minimum, "two": minimum, "three": minimum])
    }

    private func single() throws -> PaneLayoutHistory {
        PaneLayoutHistory(try PaneLayout(root: .leaf(id: "first", tabID: "one")))
    }

    @Test @MainActor func previewIsStableAndDropIsSingleUse() throws {
        for edge in PaneLayout.Edge.allCases {
            var history = try single()
            let scope = try context()
            let drag = PaneDropSession(payload: payload, layout: history.current)
            let preview = try drag.preview(beside: "first", edge: edge, history: history, context: scope)
            #expect(try drag.preview(beside: "first", edge: edge, history: history, context: scope) == preview)
            #expect(history.undoCount == 0)
            #expect(history.current.panes.count == 1)
            #expect(preview.destination.tabID == "two")
            try drag.drop(preview, history: &history, context: scope)
            #expect(history.current == preview.layout)
            #expect(history.undoCount == 1)
            #expect(throws: PaneDocuments.Failure.expiredDrag) { try drag.drop(preview, history: &history, context: scope) }
            #expect(history.undoCount == 1)
        }
    }

    @Test @MainActor func sameNoteConversionAndChangedGeometryInvalidateDrop() throws {
        for changed in [try context("A"), try context(workspace: "different"), try context(width: 1000), try context(width: 400)] {
            var history = try single()
            let original = history.current
            let drag = PaneDropSession(payload: payload, layout: original)
            let preview = try drag.preview(beside: "first", edge: .right, history: history, context: context())
            #expect(throws: (any Error).self) { try drag.drop(preview, history: &history, context: changed) }
            #expect(history.current == original)
            #expect(history.undoCount == 0)
            #expect(throws: PaneDocuments.Failure.expiredDrag) { try drag.drop(preview, history: &history, context: context()) }
        }
    }

    @Test @MainActor func canceledAndForeignPreviewsCannotCommit() throws {
        var history = try single()
        let drag = PaneDropSession(payload: payload, layout: history.current)
        let other = PaneDropSession(payload: payload, layout: history.current)
        let preview = try drag.preview(beside: "first", edge: .bottom, history: history, context: context())
        #expect(throws: PaneDocuments.Failure.expiredDrag) { try other.drop(preview, history: &history, context: context()) }
        drag.cancel()
        #expect(throws: PaneDocuments.Failure.expiredDrag) { try drag.drop(preview, history: &history, context: context()) }
        #expect(history.undoCount == 0)
    }

    @Test @MainActor func distinctTabsForSameEditorAreRejectedButFoldersAndLinksAreAllowed() throws {
        var history = try single()
        let drag = PaneDropSession(payload: payload, layout: history.current)
        #expect(throws: PaneDocuments.Failure.duplicateEditor) {
            try drag.preview(beside: "first", edge: .top, history: history, context: context("A"))
        }
        let preview = try drag.preview(beside: "first", edge: .top, history: history, context: context(nil))
        try drag.drop(preview, history: &history, context: context(nil))
        try PaneDocuments(tabs: [tab("one", "A"), tab("two", "A", type: .bible)]).validate(history.current)
        try PaneDocuments(tabs: [tab("one"), tab("two")]).validate(history.current)
        #expect(throws: PaneDocuments.Failure.invalidNote) { try context("").documents.validate(history.current) }
        #expect(throws: PaneDocuments.Failure.ambiguousTab) { try PaneDocuments(tabs: [tab("one"), tab("one")]) }
        #expect(throws: PaneLayout.Failure.staleTab) { try PaneDocuments(tabs: [tab("one")]).validate(history.current) }
    }

    @Test @MainActor func duplicateAfterNavigationCannotCorruptSelectUndoOrRedo() throws {
        var history = try single()
        let scope = try context()
        let drag = PaneDropSession(payload: payload, layout: history.current)
        let preview = try drag.preview(beside: "first", edge: .left, history: history, context: scope)
        try drag.drop(preview, history: &history, context: scope)
        #expect(throws: PaneDocuments.Failure.duplicateEditor) {
            try history.transition(in: scope.documents) { next, live in
                try next.select(tabID: "three", emptyPaneID: "unused", liveTabIDs: live, in: size, minimums: scope.minimums)
            }
        }
        #expect(history.current == preview.layout)
        try history.transition(in: scope.documents) { next, live in
            try next.perform(.remove(paneID: preview.destination.paneID), liveTabIDs: live, in: size, minimums: scope.minimums)
        }
        let changed = try context("A").documents
        #expect(throws: PaneDocuments.Failure.duplicateEditor) {
            try history.transition(in: changed) { next, live in
                try next.undo(liveTabIDs: live, in: size, minimums: scope.minimums)
            }
        }
        #expect(history.undoCount == 2 && history.redoCount == 0)
        _ = try history.transition(in: scope.documents) { next, live in
            try next.undo(liveTabIDs: live, in: size, minimums: scope.minimums)
            return try next.undo(liveTabIDs: live, in: size, minimums: scope.minimums)
        }
        #expect(throws: PaneDocuments.Failure.duplicateEditor) {
            try history.transition(in: changed) { next, live in
                try next.redo(liveTabIDs: live, in: size, minimums: scope.minimums)
            }
        }
        #expect(history.undoCount == 0 && history.redoCount == 2)
    }

    @Test @MainActor func neutralCenterExitAndCornerHysteresis() throws {
        var history = try single()
        let drag = PaneDropSession(payload: payload, layout: history.current)
        let scope = try context()
        func hover(_ x: Double, _ y: Double) throws -> PaneDropSession.Preview? {
            try drag.hover(x: x, y: y, history: history, context: scope)
        }
        let left = try #require(try hover(2, 200))
        #expect(try hover(16, 11) == left)
        let top = try #require(try hover(32, 2))
        #expect(top != left)
        #expect(top.destination.size.width == size.width)
        #expect(try hover(300, 126) == top)
        #expect(try hover(300, 135) == nil)
        #expect(try hover(300, 126) == nil)
        #expect(try hover(640, 384) == nil)
        #expect(try hover(.nan, 2) == nil)
        #expect(try hover(-1, 2) == nil)
        #expect(try hover(1280, 20) == nil)
        #expect(throws: PaneDocuments.Failure.changedTarget) { try drag.drop(top, history: &history, context: scope) }
        #expect(history.undoCount == 0)
    }

    @Test @MainActor func nestedHoverIsRelativeToLeafAndNeverToDivider() throws {
        var history = try single()
        let scope = try context()
        let first = PaneDropSession(payload: payload, layout: history.current)
        let right = try #require(try first.hover(x: 1270, y: 300, history: history, context: scope))
        try first.drop(right, history: &history, context: scope)
        let drag = PaneDropSession(payload: payload, layout: history.current)
        #expect(try drag.hover(x: 640, y: 300, history: history, context: scope) == nil)
        #expect(try drag.hover(x: 645, y: 300, history: history, context: scope) == nil)
        let left = try #require(try drag.hover(x: 4, y: 300, history: history, context: scope))
        #expect(left.destination.paneID == right.destination.paneID)
        #expect(left.destination.x == 0)
        try drag.drop(left, history: &history, context: scope)
        #expect(history.current.panes.map(\.tabID) == ["two", "one"])
        #expect(history.undoCount == 2)
    }
}

extension PaneDocumentsTests {
    @Test @MainActor func windowRoundTripsEveryDocumentPairAndEdge() throws {
        let kinds = TabType.allCases.map { Optional($0) } + [nil]
        for a in kinds {
            for b in kinds {
                for edge in PaneLayout.Edge.allCases {
                    let tabs = [tab("one", a == nil ? nil : "A", type: a ?? .note), tab("two", b == nil ? nil : "B", type: b ?? .note), tab("three")]
                    var state = try WindowPanes(workspace: "study", tabs: tabs, active: "one", previous: nil)
                    let drag = PaneDropSession(payload: payload, layout: state.layout)
                    let ctx = state.context(window: "win", viewport: size)
                    let x = edge == .left ? 1.0 : edge == .right ? 1279 : 640
                    let y = edge == .top ? 1.0 : edge == .bottom ? 767 : 384
                    let preview = try #require(try drag.hover(x: x, y: y, history: state.history, context: ctx))
                    try drag.drop(preview, history: &state.history, context: ctx)
                    let frames = try state.layout.frames(in: size, minimums: state.minimums)
                    #expect(frames.count == 2 && frames.contains(preview.destination))
                    #expect(state.layout == preview.layout)
                    let focus = try WindowPanes(workspace: "study", tabs: tabs, active: "one", previous: state)
                    #expect(focus.layout.root == state.layout.root)
                    var replace = try WindowPanes(workspace: "study", tabs: tabs, active: "three", previous: focus)
                    #expect(Set(replace.layout.panes.map(\.tabID)) == ["two", "three"])
                    try replace.remove(try #require(replace.layout.focusedPaneID))
                    #expect(replace.layout.panes.map(\.tabID) == ["two"])
                    let collision = try WindowPanes(workspace: "study", tabs: [tab("one", "A"), tab("two", "A")], active: "one", previous: state)
                    #expect(collision.layout.panes.map(\.tabID) == ["one"])
                    let switched = try WindowPanes(workspace: "other", tabs: tabs, active: "two", previous: state)
                    #expect(switched.layout.panes.count == 1)
                }
            }
        }
    }
}

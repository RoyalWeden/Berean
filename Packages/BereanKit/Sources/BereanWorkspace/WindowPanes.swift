import Foundation

/// Ephemeral, per-window composition. Reconcile before rendering, including when
/// navigation changes the document inside a pre-existing tab ID.
public struct WindowPanes {
    public let workspace: String
    public let documents: PaneDocuments
    public var history: PaneLayoutHistory
    public var layout: PaneLayout { history.current }
    public static let minimum = PaneLayout.Size(width: 320, height: 235)
    public let minimums: [String: PaneLayout.Size]

    /// The expensive part depends on the canonical tabs, never on pointer
    /// coordinates, the selected pane, divider positions or visible bounds.
    /// Store only document identities and sizes, not the tabs or their content.
    struct Index {
        let workspace: String
        let documents: PaneDocuments
        let minimums: [String: PaneLayout.Size]

        init(workspace: String, tabs: [Tab]) throws {
            self.workspace = workspace
            documents = try PaneDocuments(tabs: tabs)
            minimums = Dictionary(uniqueKeysWithValues: documents.liveTabIDs.map { ($0, WindowPanes.minimum) })
        }
    }

    public init(workspace: String, tabs: [Tab], active: String, previous: WindowPanes?) throws {
        try self.init(index: Index(workspace: workspace, tabs: tabs), active: active, previous: previous)
    }

    init(index: Index, active: String, previous: WindowPanes?) throws {
        workspace = index.workspace
        documents = index.documents
        minimums = index.minimums
        let live = documents.liveTabIDs
        guard live.contains(active) else { throw PaneLayout.Failure.staleTab }
        let single = try PaneLayout(root: .leaf(id: "primary", tabID: active))
        var current = single
        if let previous, previous.workspace == workspace {
            let surviving = try previous.layout.reconciling(liveTabIDs: live)
            // Closing a focused tab must not replace the remaining neighbour
            // with the sidebar's automatic next selection.
            if previous.layout.panes.contains(where: { $0.id == previous.layout.focusedPaneID && !live.contains($0.tabID) }),
               !surviving.panes.contains(where: { $0.tabID == active }) {
                current = single
            } else {
                current = try surviving.selecting(tabID: active, emptyPaneID: "primary", liveTabIDs: live,
                                                  in: Self.minimum, minimums: minimums, presentation: .focused)
            }
            // A history jump can turn either pane into the other's note editor.
            // Keep the active editor, without closing any underlying tabs.
            do { try documents.validate(current) }
            catch PaneDocuments.Failure.duplicateEditor { current = single }
        }
        history = PaneLayoutHistory(current, capacity: 1)
    }

    public func context(window: String, viewport: PaneLayout.Size) -> PaneDropSession.Context {
        .init(windowID: window, workspaceID: workspace, documents: documents, viewport: viewport, minimums: minimums)
    }

    public mutating func remove(_ pane: String) throws {
        let sizes = minimums
        try history.transition(in: documents) { trial, ids in
            try trial.perform(.remove(paneID: pane), liveTabIDs: ids, in: Self.minimum,
                              minimums: sizes, presentation: .focused)
        }
    }
}

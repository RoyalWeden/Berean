import Foundation

/// A fresh view of the current workspace. Rebuild after navigation, including
/// changes that reuse the same tab ID (Go, history and editor/list transitions).
public struct PaneDocuments: Sendable {
    public enum Failure: Error, Equatable {
        case ambiguousTab, invalidNote, duplicateEditor, expiredDrag, changedTarget
    }

    public let liveTabIDs: Set<String>
    private let editors: [String: String]

    public init(tabs: [Tab]) throws {
        var live = Set<String>()
        var editors = [String: String]()
        for tab in tabs {
            guard !tab.id.isEmpty, live.insert(tab.id).inserted else { throw Failure.ambiguousTab }
            // Notes lists, folders and documents containing note links are not editors.
            if tab.tabType == .note, let id = tab.state["noteId"]?.stringValue?.string {
                editors[tab.id] = id
            }
        }
        self.liveTabIDs = live
        self.editors = editors
    }

    /// Check every leaf, including those temporarily hidden on compact screens.
    /// Unrelated duplicate tabs may still exist in the workspace.
    public func validate(_ layout: PaneLayout) throws {
        try layout.validate(liveTabIDs: liveTabIDs)
        var owners = Set<String>()
        for pane in layout.panes {
            guard let noteID = editors[pane.tabID] else { continue }
            guard !noteID.isEmpty else { throw Failure.invalidNote }
            guard owners.insert(noteID).inserted else { throw Failure.duplicateEditor }
        }
    }
}

extension PaneLayoutHistory {
    /// Apply to a value copy so a conflict discovered after undo/redo also leaves
    /// both history stacks intact. Validate the result, allowing a repair that
    /// closes a duplicate pane after external changes.
    public mutating func transition<Result>(in documents: PaneDocuments,
        _ edit: (inout PaneLayoutHistory, Set<String>) throws -> Result) throws -> Result {
        var candidate = self
        let result = try edit(&candidate, documents.liveTabIDs)
        try documents.validate(candidate.current)
        self = candidate
        return result
    }
}

/// Local lifetime of a single drag. The transfer payload identifies the source,
/// but a decoded payload alone cannot revive this session after drop or cancel.
@MainActor public final class PaneDropSession {
    public struct Preview: Equatable, Sendable {
        public let layout: PaneLayout
        public let destination: PaneLayout.Frame
        public let neighbor: PaneLayout.Frame
        public let edge: PaneLayout.Edge
        fileprivate var target: String { neighbor.paneID }
        fileprivate let sessionID: UUID
    }

    private let payload: PaneTabDragPayload
    private let initial: PaneLayout
    private let sessionID = UUID()
    private let splitID = UUID().uuidString
    private let paneID = UUID().uuidString
    private var active = true
    private var displayed: Preview?

    public init(payload: PaneTabDragPayload, layout: PaneLayout) {
        self.payload = payload
        self.initial = layout
    }

    public func cancel() { active = false; displayed = nil }

    public struct Context: Sendable {
        public let windowID: String
        public let workspaceID: String
        public let documents: PaneDocuments
        public let viewport: PaneLayout.Size
        public let minimums: [String: PaneLayout.Size]
        public let divider: Double

        public init(windowID: String, workspaceID: String, documents: PaneDocuments,
                    viewport: PaneLayout.Size, minimums: [String: PaneLayout.Size], divider: Double = 8) {
            self.windowID = windowID
            self.workspaceID = workspaceID
            self.documents = documents
            self.viewport = viewport
            self.minimums = minimums
            self.divider = divider
        }
    }

    public func preview(beside target: String, edge: PaneLayout.Edge, history: PaneLayoutHistory,
                        context: Context) throws -> Preview {
        displayed = nil
        var trial = history
        let result = try propose(beside: target, edge: edge, history: &trial, context: context)
        displayed = result
        return result
    }

    /// Recompute from current documents and geometry. Never apply a preview's
    /// stored tree, even when its pane IDs still exist.
    public func drop(_ preview: Preview, history: inout PaneLayoutHistory, context: Context) throws {
        guard active, preview.sessionID == sessionID else { throw PaneDocuments.Failure.expiredDrag }
        defer { cancel() }
        guard preview == displayed else { throw PaneDocuments.Failure.changedTarget }
        var trial = history
        let result = try propose(beside: preview.target, edge: preview.edge, history: &trial, context: context)
        guard result == preview else { throw PaneDocuments.Failure.changedTarget }
        history = trial
    }

    private func propose(beside target: String, edge: PaneLayout.Edge, history: inout PaneLayoutHistory,
                         context: Context) throws -> Preview {
        guard active, payload.isValid(windowID: context.windowID, workspaceID: context.workspaceID,
                                      liveTabIDs: context.documents.liveTabIDs) else {
            throw PaneDocuments.Failure.expiredDrag
        }
        guard history.current == initial else { throw PaneDocuments.Failure.changedTarget }
        try context.documents.validate(initial)
        let edit: PaneLayout.Edit
        if let source = initial.panes.first(where: { $0.tabID == payload.tabID }) {
            edit = .move(paneID: source.id, splitID: splitID, beside: target, edge: edge)
        } else {
            edit = .insert(tabID: payload.tabID, paneID: paneID, splitID: splitID, beside: target, edge: edge)
        }
        try history.transition(in: context.documents) { candidate, live in
            try candidate.perform(edit, liveTabIDs: live, in: context.viewport,
                                  minimums: context.minimums, divider: context.divider)
        }
        let frames = try history.current.frames(in: context.viewport, minimums: context.minimums, divider: context.divider)
        guard let frame = frames.first(where: { $0.tabID == payload.tabID }),
              let neighbor = frames.first(where: { $0.paneID == target }) else { throw PaneLayout.Failure.missingPane }
        return Preview(layout: history.current, destination: frame, neighbor: neighbor, edge: edge, sessionID: sessionID)
    }
}

extension PaneDropSession {
    /// Coordinates are in the same top-left viewport as PaneLayout.frames.
    /// Measure the edge band in points, capped on large displays. At a corner,
    /// keep the existing edge until the pointer clearly favours another.
    public func hover(x: Double, y: Double, history: PaneLayoutHistory, context: Context) throws -> Preview? {
        let previous = displayed
        displayed = nil
        guard x.isFinite, y.isFinite else { return nil }
        let frames = try history.current.frames(in: context.viewport, minimums: context.minimums, divider: context.divider)
        guard let leaf = frames.first(where: {
            x >= $0.x && y >= $0.y && x < $0.x + $0.size.width && y < $0.y + $0.size.height
        }), leaf.tabID != payload.tabID else { return nil }

        let band = min(120, min(leaf.size.width, leaf.size.height) * 0.24)
        let slack = min(12, band * 0.2)
        let distances: [(edge: PaneLayout.Edge, distance: Double)] = [
            (.left, x - leaf.x), (.right, leaf.x + leaf.size.width - x),
            (.top, y - leaf.y), (.bottom, leaf.y + leaf.size.height - y)
        ]
        guard let closest = distances.min(by: { $0.distance < $1.distance }) else { return nil }
        let edge: PaneLayout.Edge
        if let previous, previous.target == leaf.paneID,
           let old = distances.first(where: { $0.edge == previous.edge }),
           old.distance <= band + slack, old.distance <= closest.distance + slack {
            edge = old.edge
        } else if closest.distance <= band {
            edge = closest.edge
        } else {
            return nil
        }
        return try preview(beside: leaf.paneID, edge: edge, history: history, context: context)
    }
}

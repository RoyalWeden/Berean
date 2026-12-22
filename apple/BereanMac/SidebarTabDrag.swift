import AppKit
import UniformTypeIdentifiers
#if canImport(BereanWorkspace)
import BereanWorkspace
#endif

/// Never write pin or order changes on hover. Only the source moves, and only
/// relative to the row under the pointer. Discard the preview if the live list
/// changes under us. Titles, reading position and other content may still change.
struct SidebarReorder {
    struct Row: Equatable {
        let id: String
        var pinned: Bool
        let group: String
    }

    let original: [Row]
    let source: String
    private(set) var rows: [Row]
    private var lastTarget: String?

    init(rows: [Row], source: String) {
        self.original = rows
        self.rows = rows
        self.source = source
    }

    mutating func enter(_ target: String) {
        guard target != source, lastTarget != target,
              let from = rows.firstIndex(where: { $0.id == source }),
              let to = rows.firstIndex(where: { $0.id == target }),
              rows[from].group == rows[to].group else { return }
        lastTarget = target
        let pinned = rows[to].pinned
        var moved = rows.remove(at: from)
        moved.pinned = pinned
        rows.insert(moved, at: to)
    }

    struct Move: Equatable {
        let pinned: Bool
        let siblings: [String]
        let from: Int
        let destination: Int
    }

    /// Preserve all hidden slots and the workspace’s existing cross-group order.
    /// The app applies the pin first, then performs this single SwiftUI move.
    func move(ifCurrent live: [Row], displayOrder: [String]) -> Move? {
        guard live == original, rows != original,
              let sourceRow = rows.first(where: { $0.id == source }) else { return nil }
        let ids = rows.filter { $0.pinned == sourceRow.pinned && $0.group == sourceRow.group }.map(\.id)
        let visible = Set(ids)
        let current = displayOrder.filter { visible.contains($0) }
        guard current.count == ids.count, Set(current) == visible,
              let from = current.firstIndex(of: source), let to = ids.firstIndex(of: source),
              current.filter({ $0 != source }) == ids.filter({ $0 != source }) else { return nil }
        return Move(pinned: sourceRow.pinned, siblings: current, from: from, destination: to > from ? to + 1 : to)
    }
}

/// A private tab type keeps verse text, Compare and files out of live reorder.
/// Match the specific drag as well, so a cancelled or foreign window drag
/// cannot act on a remembered tab. Never export workspace IDs as plain text.
struct SidebarTabDrag {
    static let type = UTType(exportedAs: "com.berean.native.workspace-tab", conformingTo: .data)
    let payload: PaneTabDragPayload
    var order: SidebarReorder
    let marker = UTType(exportedAs: "com.berean.native.drag-" + UUID().uuidString.lowercased(), conformingTo: .data)

    private final class Lifetime: Sendable {
        let ended: @MainActor @Sendable () -> Void
        init(_ ended: @escaping @MainActor @Sendable () -> Void) { self.ended = ended }
        deinit { Task { @MainActor [ended] in ended() } }
    }

    func provider(ended: @escaping @MainActor @Sendable () -> Void) -> NSItemProvider {
        let provider = NSItemProvider()
        let lifetime = Lifetime(ended)
        // Advertise only a random per-drag marker through AppKit.
        // All document and workspace identity stays in memory.
        let data = Data(marker.identifier.utf8)
        for identifier in [Self.type.identifier, marker.identifier] {
            provider.registerDataRepresentation(forTypeIdentifier: identifier, visibility: .all) { [lifetime] finish in
                withExtendedLifetime(lifetime) { finish(data, nil) }
                return nil
            }
        }
        return provider
    }
}

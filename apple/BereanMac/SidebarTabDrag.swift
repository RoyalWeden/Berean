import AppKit
import Observation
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

/// Window-local coordinates only. Row geometry changes during ordinary
/// scrolling must not invalidate the sidebar or keep offscreen documents alive.
final class SidebarDragMap {
    var bounds = CGRect.zero
    var rows: [String: CGRect] = [:]
    var attempted = false

    var scrollY: CGFloat = 0
    var lastY: CGFloat = 0

    /// The same window-space frames power row dragging and reveal. A missing
    /// lazy row or a row clipped at either end still needs to be scrolled to.
    func fullyVisible(_ id: String) -> Bool {
        guard !bounds.isEmpty, let frame = rows[id], !frame.isEmpty else { return false }
        // Estimated lazy row heights can leave a subpixel at the boundary.
        return bounds.insetBy(dx: 0, dy: -0.5).contains(frame)
    }

    func edge(at point: CGPoint) -> Int {
        guard bounds.contains(point), bounds.height >= 66 else { return 0 }
        if point.y < bounds.minY + 22 { return -1 }
        if point.y > bounds.maxY - 22 { return 1 }
        return 0
    }

    func nextOffset(toward direction: Int) -> CGFloat? {
        let next = min(max(0, scrollY + CGFloat(direction) * 36), max(0, lastY))
        return abs(next - scrollY) > 0.5 ? next : nil
    }

    func row(at point: CGPoint) -> String? {
        guard bounds.contains(point) else { return nil }
        return rows.first(where: { $0.value.contains(point) })?.key
    }
}

/// A gesture never advertises a document or even a marker on the pasteboard.
/// The pointer is observed only by the floating label, never by the list.
@Observable final class SidebarTabDrag {
    let payload: PaneTabDragPayload
    let marker = UUID()
    var order: SidebarReorder
    var point = CGPoint.zero
    private(set) var target: String?

    init(payload: PaneTabDragPayload, order: SidebarReorder) {
        self.payload = payload
        self.order = order
    }

    func enter(_ row: String?) {
        guard let row else {
            if target != nil {
                order = SidebarReorder(rows: order.original, source: order.source)
                target = nil
            }
            return
        }
        // A preview moves the source row underneath the pointer. Keep the
        // preview until the pointer enters a different row or leaves the list.
        guard row != order.source, row != target else { return }
        guard let source = order.original.first(where: { $0.id == order.source }),
              order.original.contains(where: { $0.id == row && $0.group == source.group }) else {
            enter(nil)
            return
        }
        order.enter(row)
        target = row
    }

    func acceptsRelease(over row: String?) -> Bool {
        guard let target, let row else { return false }
        return row == target || row == order.source
    }
}

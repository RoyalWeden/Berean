import Foundation

/// Presentation choices are local to the shelf. Never rewrite the user's
/// display order, even when surfacing the tabs visited most recently.
struct IOSTabShelf {
    static let listThreshold = 12
    private let ranks: [String: Int]
    let recent: Set<String>

    init(open: [String], current: String?, recent: [String]) {
        let available = Set(open)
        var ranks: [String: Int] = [:]
        var cues = Set<String>()
        for id in [current].compactMap({ $0 }) + recent where available.contains(id) && ranks[id] == nil {
            ranks[id] = ranks.count
            if id != current && cues.count < 2 { cues.insert(id) }
        }
        self.ranks = ranks
        self.recent = cues
    }

    /// Call separately for pinned and ordinary tabs. Unvisited tabs retain
    /// their exact manual order, including ties between identical titles.
    func sorted<T: Identifiable>(_ tabs: [T], byRecent: Bool) -> [T] where T.ID == String {
        guard byRecent else { return tabs }
        return tabs.sorted { (ranks[$0.id] ?? Int.max) < (ranks[$1.id] ?? Int.max) }
    }

    static func showsGrid(preference: String, workspaceSize: Int) -> Bool {
        switch preference {
        case "grid": true
        case "list": false
        default: workspaceSize < listThreshold
        }
    }

    /// List scrolls to a row, not an individual card in the middle of that
    /// row. Pinned and ordinary cards start new rows independently.
    struct Target: Equatable {
        let id: String
        let row: Int
        var shouldRevealOnOpen: Bool { row >= 3 }
    }

    static func target<T: Identifiable>(_ current: String?, pinned: [T], ordinary: [T], columns: Int) -> Target?
    where T.ID == String {
        guard let current, columns > 0 else { return nil }
        if let index = pinned.firstIndex(where: { $0.id == current }) {
            return Target(id: pinned[(index / columns) * columns].id, row: index / columns)
        }
        guard let index = ordinary.firstIndex(where: { $0.id == current }) else { return nil }
        let preceding = pinned.isEmpty ? 0 : 1 + (pinned.count - 1) / columns
        return Target(id: ordinary[(index / columns) * columns].id, row: preceding + index / columns)
    }

    struct Strip<T: Identifiable>: Identifiable where T.ID == String {
        let id: String
        let tabs: ArraySlice<T>
    }

    static func strips<T: Identifiable>(_ tabs: [T], columns: Int) -> [Strip<T>] where T.ID == String {
        rows(count: tabs.count, columns: columns).map { range in
            Strip(id: tabs[range.lowerBound].id, tabs: tabs[range])
        }
    }

    /// Group only one horizontal strip into each lazy List cell. A 30-tab
    /// workspace should never measure or load the previews of all 30 at once.
    static func columns(width: CGFloat, largeText: Bool) -> Int {
        guard width.isFinite, !largeText else { return 1 }
        // Allow grouped-list margins, a 12pt gap and 148pt for each card.
        return Int(min(4, max(1, (width - 40 + 12) / 160)))
    }

    static func rows(count: Int, columns: Int) -> [Range<Int>] {
        guard count > 0, columns > 0 else { return [] }
        return stride(from: 0, to: count, by: columns).map { $0..<min(count, $0 + columns) }
    }
}

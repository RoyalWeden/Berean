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

/// Navigation belongs to a tab identity, even when its content changes type.
/// Opening or selecting another tab never changes either tab's page history.
public struct TabNavigationHistory<Location: Equatable> {
    private var back: [String: [Location]] = [:]
    private var forward: [String: [Location]] = [:]

    public init() {}
    public var count: Int { back.values.reduce(0) { $0 + $1.count } + forward.values.reduce(0) { $0 + $1.count } }
    public func canGoBack(in tabID: String) -> Bool { !(back[tabID] ?? []).isEmpty }
    public func canGoForward(in tabID: String) -> Bool { !(forward[tabID] ?? []).isEmpty }

    /// The next traversal destination without consuming it or changing either stack.
    public func peek(in tabID: String, forward movingForward: Bool) -> Location? {
        movingForward ? forward[tabID]?.last : back[tabID]?.last
    }

    public mutating func record(_ location: Location, in tabID: String, limit: Int) {
        if back[tabID]?.last != location { back[tabID, default: []].append(location) }
        back[tabID] = Array((back[tabID] ?? []).suffix(max(1, limit)))
        forward[tabID] = []
    }

    /// Nearest first, so the same order works for the Back and Forward menus.
    public func destinations(in tabID: String, forward movingForward: Bool, limit: Int) -> [Location] {
        guard limit > 0, let stack = movingForward ? forward[tabID] : back[tabID] else { return [] }
        return Array(stack.suffix(limit).reversed())
    }

    /// Jump to a menu item without displaying or loading the skipped documents.
    /// The reverse stack is identical to the result of taking one step at a time.
    /// A menu which became stale must never cause a partial traversal.
    public mutating func traverse(in tabID: String, current: Location, forward movingForward: Bool, steps: Int = 1) -> Location? {
        let count = movingForward ? forward[tabID]?.count : back[tabID]?.count
        guard steps > 0, steps <= (count ?? 0) else { return nil }
        var destination = current
        for _ in 0..<steps {
            if movingForward {
                back[tabID, default: []].append(destination)
                destination = forward[tabID, default: []].removeLast()
            } else {
                forward[tabID, default: []].append(destination)
                destination = back[tabID, default: []].removeLast()
            }
        }
        return destination
    }

    public mutating func remove(_ tabID: String) {
        back.removeValue(forKey: tabID)
        forward.removeValue(forKey: tabID)
    }
    public mutating func removeAll() { back.removeAll(); forward.removeAll() }
}

public enum TabCloseDestination {
    /// Candidates must be confined to the current workspace. Stale/closed IDs are ignored.
    public static func resolve(closing id: String, ordered: [String], recent: [String]) -> String? {
        let live = Set(ordered.filter { $0 != id })
        if let previous = recent.first(where: { live.contains($0) }) { return previous }
        guard let index = ordered.firstIndex(of: id) else { return nil }
        return ordered.dropFirst(index + 1).first(where: { live.contains($0) })
            ?? ordered.prefix(index).last(where: { live.contains($0) })
    }
}

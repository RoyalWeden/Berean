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

    public mutating func traverse(in tabID: String, current: Location, forward movingForward: Bool) -> Location? {
        let destination: Location?
        if movingForward {
            destination = forward[tabID]?.popLast()
            if destination != nil { back[tabID, default: []].append(current) }
        } else {
            destination = back[tabID]?.popLast()
            if destination != nil { forward[tabID, default: []].append(current) }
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

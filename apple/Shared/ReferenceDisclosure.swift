/// Value semantics matter here. A history entry must keep its own choices
/// after the live reader changes source, collapses a group or leaves the tab.
/// Store only the scoped controls and last destination, never result bodies.
struct ReferenceDisclosure: Equatable {
    /// Each TSKe heading starts at row zero. Note links can move after
    /// editing, so include the source ID to avoid landing on another note.
    struct Link: Hashable {
        let verse: Int
        let section: Int
        let row: Int
        let noteID: String?

        func returnPoint(grouped: Bool) -> Destination {
            grouped ? .verse(verse) : .link(self)
        }
    }

    enum Destination: Hashable {
        case verse(Int)
        case link(Link)
        case mention(String)
    }

    var source: String?
    var chapterScope: String?
    private var lastScope: String?
    private var lastDestination: Destination?

    /// A fresh verse command follows the new focus. A history replay restores
    /// the snapshot directly instead of going through this path.
    mutating func followSelection() {
        chapterScope = nil
        lastScope = nil
        lastDestination = nil
    }

    mutating func mark(_ destination: Destination, scope: String) {
        lastScope = scope
        lastDestination = destination
    }

    func destination(in scope: String) -> Destination? {
        lastScope == scope ? lastDestination : nil
    }

    enum Mode: Equatable { case closed, preview, open }
    static let previewLimit = 2

    /// Return at most two rows in source order, with their original groups.
    /// A heading can change the meaning of a link (e.g. one pointing here).
    static func previewGroups<Group>(_ groups: [Group], count: (Group) -> Int) -> [(group: Group, limit: Int)] {
        var result: [(Group, Int)] = []
        var remaining = previewLimit
        for group in groups {
            let take = min(count(group), remaining)
            guard take > 0 else { continue }
            result.append((group, take))
            remaining -= take
            if remaining == 0 { break }
        }
        return result
    }

    private var choices: [String: [Int: Bool]] = [:]
    private var order: [String] = []

    func mode(for verse: Int, scope: String, first: Int?, count: Int) -> Mode {
        guard count > 0 else { return .closed }
        if let open = choices[scope]?[verse] { return open ? .open : .closed }
        guard verse == first else { return .closed }
        return count <= Self.previewLimit ? .open : .preview
    }

    mutating func set(_ open: Bool, verses: Set<Int>, scope: String) {
        guard !verses.isEmpty else { return }
        if !open, case .verse(let number) = destination(in: scope), verses.contains(number) {
            lastScope = nil
            lastDestination = nil
        }
        var current = choices[scope] ?? [:]
        for verse in verses { current[verse] = open }
        choices[scope] = current
        order.removeAll { $0 == scope }
        order.append(scope)
        // Keep source switches and short study detours, never reference text.
        if order.count > 6 {
            let oldest = order.removeFirst()
            choices.removeValue(forKey: oldest)
            if lastScope == oldest {
                lastDestination = nil
                lastScope = nil
            }
        }
    }

    static func previewVerse(available: Set<Int>, focus: Int?, wholeChapter: Bool) -> Int? {
        guard !wholeChapter else { return nil }
        if let focus, available.contains(focus) { return focus }
        return available.min()
    }
}

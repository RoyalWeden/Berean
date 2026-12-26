import Observation

/// A preview is neither a collapsed heading nor an instruction to lay out
/// every row. Store only deliberate changes and only for this inspector.
@Observable
final class ReferenceDisclosure {
    enum Mode: Equatable { case closed, preview, open }
    static let previewLimit = 2
    private var choices: [String: [Int: Bool]] = [:]
    private var order: [String] = []

    func mode(for verse: Int, scope: String, first: Int?, count: Int) -> Mode {
        guard count > 0 else { return .closed }
        if let open = choices[scope]?[verse] { return open ? .open : .closed }
        guard verse == first else { return .closed }
        return count <= Self.previewLimit ? .open : .preview
    }

    func set(_ open: Bool, verses: Set<Int>, scope: String) {
        guard !verses.isEmpty else { return }
        var current = choices[scope] ?? [:]
        for verse in verses { current[verse] = open }
        choices[scope] = current
        order.removeAll { $0 == scope }
        order.append(scope)
        // Keep source switches and short study detours, never reference text.
        if order.count > 6 { choices.removeValue(forKey: order.removeFirst()) }
    }

    static func previewVerse(available: Set<Int>, focus: Int?, wholeChapter: Bool) -> Int? {
        guard !wholeChapter else { return nil }
        if let focus, available.contains(focus) { return focus }
        return available.min()
    }
}

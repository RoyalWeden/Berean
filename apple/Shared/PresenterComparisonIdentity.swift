import Foundation

/// The source mount and unordered content that identify a Presenter comparison.
struct PresenterComparisonIdentity<Destination: Hashable>: Hashable {
    struct Column: Hashable {
        let id: UUID
        let destination: Destination
    }

    struct Mount: Hashable {
        let workspaceID: String
        let tabID: String
        let owner: UUID
    }

    let mount: Mount
    let columns: Set<Column>

    init?(workspaceID: String, tabID: String, owner: UUID, columns: [Column]) {
        guard !columns.isEmpty, Set(columns.map(\.id)).count == columns.count else { return nil }
        mount = Mount(workspaceID: workspaceID, tabID: tabID, owner: owner)
        self.columns = Set(columns)
    }

    /// Keep the audience scroll view only where the same presenter owner
    /// still shows the very same destination. A matching edition by itself
    /// is ambiguous when the same chapter is open twice.
    func unchangedColumns(in next: Self) -> Set<UUID> {
        guard mount == next.mount else { return [] }
        return Set(columns.intersection(next.columns).map(\.id))
    }
}

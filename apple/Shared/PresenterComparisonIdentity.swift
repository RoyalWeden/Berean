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
}

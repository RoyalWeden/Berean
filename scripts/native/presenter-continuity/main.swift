// Compile with apple/Shared/PresenterComparisonIdentity.swift.
import Foundation

typealias Comparison = PresenterComparisonIdentity<String>
let owner = UUID()
let first = Comparison.Column(id: UUID(), destination: "KJV Psalm 119")
let duplicateEdition = Comparison.Column(id: UUID(), destination: first.destination)
let third = Comparison.Column(id: UUID(), destination: "LXX Psalm 118")
let fourth = Comparison.Column(id: UUID(), destination: "KJV Psalm 120")

func identity(
    _ columns: [Comparison.Column], workspaceID: String = "workspace", tabID: String = "tab",
    owner: UUID = owner
) -> Comparison? {
    Comparison(workspaceID: workspaceID, tabID: tabID, owner: owner, columns: columns)
}

let columns = [first, duplicateEdition, third, fourth]
guard let original = identity(columns) else { fatalError("Distinct UUIDs must allow duplicate destinations") }

// Moving panes to different display ranks leaves content identity intact.
let reordered = [duplicateEdition, fourth, first, third]
precondition(identity(reordered) == original)
precondition(original.columns.count == 4)

let retargeted = Comparison.Column(id: first.id, destination: "KJV Psalm 121")
let replacement = Comparison.Column(id: UUID(), destination: first.destination)
let added = Comparison.Column(id: UUID(), destination: "KJV Psalm 122")
for changed in [
    [retargeted, duplicateEdition, third, fourth],
    [replacement, duplicateEdition, third, fourth],
    [duplicateEdition, third, fourth],
    columns + [added],
] {
    guard let candidate = identity(changed) else { fatalError("Changed content should still be valid") }
    precondition(candidate.mount == original.mount && candidate != original)
}

for changed in [
    identity(columns, workspaceID: "another workspace"),
    identity(columns, tabID: "another tab"),
    identity(columns, owner: UUID()),
] {
    guard let candidate = changed else { fatalError("Changed mounts should still be valid") }
    precondition(candidate.columns == original.columns && candidate.mount != original.mount)
}

precondition(identity([]) == nil)
precondition(identity([first, first]) == nil)
precondition(identity([first, retargeted]) == nil)
print("Presenter comparison identity passed: reorder, duplicate editions, content changes, mount isolation and invalid UUIDs")

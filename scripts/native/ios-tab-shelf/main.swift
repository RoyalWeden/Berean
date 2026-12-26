// swiftc apple/BereanIOS/IOSTabShelf.swift scripts/native/ios-tab-shelf/main.swift -o <path>
import Foundation

struct Tab: Identifiable, Equatable {
    let id: String
    let pinned: Bool
}

for size in [0, 1, 3, 11, 12, 13, 23, 30, 97, 302] {
    precondition(IOSTabShelf.showsGrid(preference: "automatic", workspaceSize: size) == (size < 12))
    precondition(IOSTabShelf.showsGrid(preference: "grid", workspaceSize: size))
    precondition(!IOSTabShelf.showsGrid(preference: "list", workspaceSize: size))
    let tabs = (0..<size).map { Tab(id: String($0), pinned: $0 % 4 == 0) }
    let current = tabs.last?.id
    let recent = ["not open", "2", "2", "4", "0", "3", "1", "14"]
    let shelf = IOSTabShelf(open: tabs.map(\.id), current: current, recent: recent)
    precondition(shelf.recent.count <= 2)
    precondition(shelf.recent.isSubset(of: Set(tabs.map(\.id))))
    if let current { precondition(!shelf.recent.contains(current)) }
    if size >= 11 { precondition(shelf.recent == ["2", "4"]) }
    for pinned in [false, true] {
        let visible = tabs.filter { $0.pinned == pinned }
        precondition(shelf.sorted(visible, byRecent: false) == visible)
        let result = shelf.sorted(visible, byRecent: true)
        precondition(result.count == visible.count && Set(visible.map(\.id)) == Set(result.map(\.id)))
        if let tab = visible.last, tab.id == current { precondition(result.first == tab) }
        let unvisited = visible.filter { $0.id != current && !recent.contains($0.id) }
        precondition(Array(result.suffix(unvisited.count)) == unvisited)
        for width: CGFloat in [280, 320, 360, 375, 390, 414, 430, 600, 812, 1024, 1920] {
            let columns = IOSTabShelf.columns(width: width, largeText: false)
            precondition((1...4).contains(columns))
            precondition(IOSTabShelf.columns(width: width, largeText: true) == 1)
            let rows = IOSTabShelf.rows(count: result.count, columns: columns)
            precondition(rows.allSatisfy { !$0.isEmpty && $0.count <= columns })
            precondition(rows.flatMap { result[$0] } == result)
            precondition(rows.dropLast().allSatisfy { $0.count == columns })
        }
    }
}
precondition(IOSTabShelf.columns(width: 375, largeText: false) == 2)
precondition(IOSTabShelf.columns(width: .infinity, largeText: false) == 1)
precondition(IOSTabShelf.columns(width: .nan, largeText: false) == 1)
precondition(IOSTabShelf.rows(count: 4, columns: 0).isEmpty)
print("Tab shelf passed layout overrides, recent order, current/pinned isolation, 10 workspace sizes and 11 widths.")

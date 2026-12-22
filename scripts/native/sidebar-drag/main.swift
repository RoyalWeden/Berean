import SwiftUI
import UniformTypeIdentifiers

typealias Row = SidebarReorder.Row

// Model the app's exact persist operation. Other groups stay in their existing
// slots. Pin order is derived from the live tab flag after applying the move.
func apply(_ move: SidebarReorder.Move, to display: [String]) -> [String] {
    var changed = move.siblings
    changed.move(fromOffsets: IndexSet(integer: move.from), toOffset: move.destination)
    var iterator = changed.makeIterator()
    return display.map { move.siblings.contains($0) ? iterator.next()! : $0 }
}

let display = ["a", "b", "c", "d", "e"]
var cases = 0
for mask in 0..<32 {
    let pinned = Set(display.enumerated().compactMap { mask & (1 << $0.offset) == 0 ? nil : $0.element })
    for grouped in [false, true] {
        func group(_ id: String) -> String { grouped && ["a", "d"].contains(id) ? "notes" : "main" }
        let rows = (display.filter { pinned.contains($0) } + display.filter { !pinned.contains($0) }).map {
            Row(id: $0, pinned: pinned.contains($0), group: group($0))
        }
        for source in display {
            for target in display {
                var drag = SidebarReorder(rows: rows, source: source)
                drag.enter(target)
                let first = drag.rows
                drag.enter(target)
                precondition(drag.rows == first)
                precondition(drag.move(ifCurrent: Array(rows.dropLast()), displayOrder: display) == nil)
                precondition(drag.move(ifCurrent: rows.reversed(), displayOrder: display) == nil)
                let result = drag.move(ifCurrent: rows, displayOrder: display)
                if source == target || group(source) != group(target) {
                    precondition(result == nil && drag.rows == rows)
                    continue
                }
                guard let move = result else { fatalError("Missing reorder \(source) to \(target)") }
                let order = apply(move, to: display)
                precondition(move.pinned == pinned.contains(target))
                precondition(Set(order) == Set(display))
                for id in display where group(id) != group(source) {
                    precondition(order.firstIndex(of: id) == display.firstIndex(of: id))
                }
                for pin in [true, false] {
                    let actual = order.filter { group($0) == group(source) && ($0 == source ? move.pinned : pinned.contains($0)) == pin }
                    let expected = drag.rows.filter { $0.group == group(source) && $0.pinned == pin }.map(\.id)
                    precondition(actual == expected)
                }
                cases += 1
            }
        }
    }
}
print("\(cases) sidebar previews persisted exactly across pinned, unpinned and grouped rows")

@MainActor func testProvider() async {
    let drag = SidebarTabDrag(payload: .init(windowID: "window", workspaceID: "study", tabID: "one"),
                              order: .init(rows: [.init(id: "one", pinned: false, group: "")], source: "one"))
    let other = SidebarTabDrag(payload: drag.payload, order: drag.order)
    let exported = try! PropertyListSerialization.propertyList(from: Data(contentsOf: URL(fileURLWithPath: "apple/Config/NativeDevInfo.plist")), format: nil) as! [String: Any]
    let declarations = exported["UTExportedTypeDeclarations"] as! [[String: Any]]
    precondition(declarations.contains { $0["UTTypeIdentifier"] as? String == SidebarTabDrag.type.identifier })
    let nonce = await withCheckedContinuation { (continuation: CheckedContinuation<Data?, Never>) in
        drag.provider {}.loadDataRepresentation(forTypeIdentifier: SidebarTabDrag.type.identifier) { data, _ in
            continuation.resume(returning: data)
        }
    }
    precondition(nonce == Data(drag.marker.identifier.utf8))
    var releases = 0
    autoreleasepool {
        let provider = drag.provider { releases += 1 }
        precondition(provider.hasItemConformingToTypeIdentifier(SidebarTabDrag.type.identifier))
        precondition(provider.hasItemConformingToTypeIdentifier(drag.marker.identifier))
        precondition(!provider.hasItemConformingToTypeIdentifier(other.marker.identifier))
        precondition(!provider.hasItemConformingToTypeIdentifier(UTType.text.identifier))
        for item in [NSItemProvider(object: "John 3:16" as NSString), NSItemProvider(object: "one" as NSString),
                     NSItemProvider(object: URL(fileURLWithPath: "/tmp/example") as NSURL)] {
            precondition(!item.hasItemConformingToTypeIdentifier(SidebarTabDrag.type.identifier))
        }
        precondition(releases == 0)
    }
    for _ in 0..<50 where releases == 0 { try? await Task.sleep(for: .milliseconds(10)) }
    precondition(releases == 1)
    print("Declared drag type, nonce-only transport, text/file exclusion and cancellation cleanup passed")
}
await testProvider()

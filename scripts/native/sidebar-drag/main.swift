import SwiftUI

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

let geometry = SidebarDragMap()
geometry.bounds = CGRect(x: 0, y: 90, width: 240, height: 540)
geometry.rows = [
    "one": CGRect(x: 8, y: 86, width: 224, height: 34),
    "two": CGRect(x: 8, y: 122, width: 224, height: 34),
    "offscreen": CGRect(x: 8, y: 630, width: 224, height: 34)
]
precondition(geometry.row(at: CGPoint(x: 120, y: 87)) == nil) // clipped top
precondition(geometry.row(at: CGPoint(x: 120, y: 99)) == "one")
precondition(geometry.row(at: CGPoint(x: 120, y: 121)) == nil) // gap
precondition(geometry.row(at: CGPoint(x: 120, y: 124)) == "two")
precondition(geometry.row(at: CGPoint(x: 120, y: 631)) == nil) // clipped bottom
precondition(geometry.row(at: CGPoint(x: 280, y: 130)) == nil) // page

precondition(geometry.fullyVisible("two"))
precondition(!geometry.fullyVisible("one") && !geometry.fullyVisible("offscreen"))
precondition(!geometry.fullyVisible("not-mounted"))
geometry.rows["bottom"] = CGRect(x: 8, y: 596, width: 224, height: 34)
precondition(geometry.fullyVisible("bottom"))
geometry.rows["bottom"]?.origin.y += 0.25
precondition(geometry.fullyVisible("bottom"))
geometry.rows["bottom"]?.origin.y += 0.75
precondition(!geometry.fullyVisible("bottom"))
geometry.rows["bottom"] = .zero
precondition(!geometry.fullyVisible("bottom"))
let initial = SidebarDragMap()
initial.rows = geometry.rows
precondition(!initial.fullyVisible("two"))

geometry.lastY = 1000
precondition(geometry.edge(at: CGPoint(x: 80, y: 100)) == -1 && geometry.nextOffset(toward: -1) == nil)
precondition(geometry.edge(at: CGPoint(x: 80, y: 613)) == 1 && geometry.nextOffset(toward: 1) == 36)
precondition(geometry.edge(at: CGPoint(x: 80, y: 213)) == 0)
precondition(geometry.edge(at: CGPoint(x: 300, y: 613)) == 0)
geometry.scrollY = 995
precondition(geometry.nextOffset(toward: 1) == 1000)
geometry.scrollY = 1000
precondition(geometry.nextOffset(toward: 1) == nil)

let payload = PaneTabDragPayload(windowID: "window", workspaceID: "study", tabID: "one")
let rows = [Row(id: "one", pinned: false, group: "study"), Row(id: "two", pinned: true, group: "study"),
            Row(id: "three", pinned: false, group: "other")]
let drag = SidebarTabDrag(payload: payload, order: .init(rows: rows, source: "one"))
let other = SidebarTabDrag(payload: drag.payload, order: drag.order)
precondition(drag.marker != other.marker)
precondition(!drag.acceptsRelease(over: "one"))
drag.enter("two")
precondition(drag.acceptsRelease(over: "two"))
precondition(drag.order.rows.first?.id == "two" && drag.order.rows[1].pinned)
drag.enter("one") // the lifted row has moved underneath the pointer
precondition(drag.acceptsRelease(over: "one"))
precondition(!drag.acceptsRelease(over: nil))
precondition(!drag.acceptsRelease(over: "three"))
drag.enter("three")
precondition(drag.order.rows == rows && drag.target == nil)
drag.enter("two")
drag.enter(nil)
precondition(drag.order.rows == rows && !drag.acceptsRelease(over: "two"))
let ids = Set(rows.map(\.id))
precondition(payload.isValid(windowID: "window", workspaceID: "study", liveTabIDs: ids))
precondition(!payload.isValid(windowID: "second", workspaceID: "study", liveTabIDs: ids))
precondition(!payload.isValid(windowID: "window", workspaceID: "other", liveTabIDs: ids))
precondition(!payload.isValid(windowID: "window", workspaceID: "study", liveTabIDs: ["two"]))
print("Window-local hit testing, release, cancelled previews and identity checks passed")

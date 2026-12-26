import Foundation

// Exercise the same per-visit ownership as the phone's history, including
// a duplicate address at two distinct positions in a trail.
struct Visit: Equatable {
    let label: Int
    let page = NavigationPageStore.Page()
    static func ==(left: Visit, right: Visit) -> Bool { left.label == right.label }
}

let store = NavigationPageStore(countLimit: 3, byteLimit: 12)
let bytes = Data(repeating: 1, count: 4)
var trail = TabNavigationHistory<Visit>()
func record(_ label: Int) {
    let visit = Visit(label: label)
    trail.record(visit, in: "a", limit: 8)
    store.store(bytes, in: trail.peek(in: "a", forward: false)!.page)
}
func back(_ label: Int, expecting: Int) {
    let current = Visit(label: label)
    let target = trail.traverse(in: "a", current: current, forward: false)
    precondition(target?.label == expecting && target?.page.data == bytes)
    store.discard(target!.page)
    store.store(bytes, in: current.page)
}
record(1)
record(1)
precondition(store.count == 1 && trail.count == 1)
record(2)
record(1)
precondition(store.count == 3 && store.bytes == 12)
back(3, expecting: 1)
precondition(store.count == 3) // destination consumed before charging the outgoing page
back(1, expecting: 2)
precondition(store.count == 3)
record(2)
precondition(store.count == 2 && !trail.canGoForward(in: "a"))
trail.remove("a")
precondition(store.bytes == 0)
for n in 0..<50 { record(n) }
precondition(store.count == 3)
store.trim(keeping: [trail.peek(in: "a", forward: false)!.page])
precondition(store.count == 1 && store.bytes == 4)
trail.removeAll()
precondition(store.count == 0)
let single = NavigationPageStore.Page()
store.store(bytes, in: single)
store.store(Data(count: 13), in: single)
precondition(single.data == nil && store.bytes == 0)
let wide = NavigationPageStore()
wide.store(Data(count: 1_000_001), in: single)
wide.trim(keeping: [single])
precondition(single.data == nil)
print("Passed navigation page eviction, branch removal, revisits, pressure and tab cleanup")

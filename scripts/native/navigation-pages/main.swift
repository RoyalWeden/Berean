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
@MainActor func record(_ label: Int) {
    let visit = Visit(label: label)
    trail.record(visit, in: "a", limit: 8)
    store.store(bytes, in: trail.peek(in: "a", forward: false)!.page)
}
@MainActor func back(_ label: Int, expecting: Int) {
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

// A stalled worker makes fast follow-up gestures deterministic. All reads
// and invalidations below must be usable before encoding finishes.
@MainActor
func checkImageQueue() async {
    typealias Page = NavigationPageStore.Page
    let gate = DispatchSemaphore(value: 0)
    let images = NavigationPageImages<UInt8> { token in
        if token == 1 { precondition(gate.wait(timeout: .now() + 8) == .success) }
        if token == 255 { return nil }
        if token == 254 { return Data(count: 4_000_001) }
        return Data([token])
    }
    func drain() async {
        for _ in 0..<2_000 {
            if !images.encoding { return }
            try? await Task.sleep(for: .milliseconds(2))
        }
        preconditionFailure("History thumbnail encoder did not drain")
    }
    let first = Page(), duplicate = Page(), newer = Page(), latest = Page()
    images.capture(1, in: first)
    precondition(images.pending(in: first) == 1 && first.data == nil)
    precondition(images.reuse(from: first, in: duplicate))
    precondition(images.pending(in: first) == nil && images.pending(in: duplicate) == 1)
    precondition(images.reuse(from: duplicate, in: duplicate))
    images.capture(2, in: newer)
    images.capture(3, in: latest)
    precondition(images.pendingCount == 2 && images.pending(in: newer) == nil && newer.data == nil)
    precondition(images.pending(in: latest) == 3)
    let last = Page()
    precondition(images.reuse(from: latest, in: last))
    precondition(images.pending(in: last) == 3 && images.pending(in: latest) == nil)
    gate.signal()
    await drain()
    precondition(duplicate.data == Data([1]) && last.data == Data([3]) && images.count == 2)
    precondition(images.reuse(from: last, in: newer) && newer.data == Data([3]) && last.data == nil)
    precondition(!images.reuse(from: first, in: last))
    images.capture(1, in: first)
    images.capture(4, in: first)
    images.capture(5, in: first)
    gate.signal()
    await drain()
    precondition(first.data == Data([5]), "A stale completion replaced newer pixels")
    images.capture(1, in: duplicate)
    images.capture(6, in: newer)
    images.discard(duplicate)
    images.discard(newer)
    gate.signal()
    await drain()
    precondition(duplicate.data == nil && newer.data == nil)
    images.capture(1, in: newer)
    images.capture(7, in: duplicate)
    images.trim(keeping: [first, newer])
    precondition(images.pendingCount == 0 && images.count == 1)
    images.capture(8, in: latest)
    gate.signal()
    await drain()
    precondition(newer.data == nil && duplicate.data == nil && first.data == Data([5]) && latest.data == Data([8]))
    weak var abandoned: Page?
    do {
        let page = Page()
        abandoned = page
        images.capture(1, in: page)
    }
    precondition(abandoned == nil, "An encoder retained the abandoned visit")
    gate.signal()
    await drain()
    precondition(images.count == 2 && images.bytes == 2)
    images.capture(255, in: latest)
    images.capture(254, in: first)
    await drain()
    precondition(images.bytes == 0 && images.pendingCount == 0, "Oversized or failed pages persisted")
    print("Passed immediate reversal, queued replacement, trim, duplicate, failed encode and stale completion checks")
}
await checkImageQueue()

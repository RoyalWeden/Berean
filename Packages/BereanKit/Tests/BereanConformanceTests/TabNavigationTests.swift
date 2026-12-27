import Testing
import BereanWorkspace

@Suite("Independent tab navigation") struct TabNavigationTests {
    @Test func jumpMenusKeepSkippedDocumentsAndNeverPartiallyTraverse() {
        var history = TabNavigationHistory<String>()
        let pages = ["Notes · Inbox", "Draft", "KJVA John 1:1", "G3056", "Search · Word #11", "LXX Gen 1:1"]
        for page in pages.dropLast() { history.record(page, in: "A", limit: 20) }
        history.record("Other draft", in: "B", limit: 20)
        #expect(history.destinations(in: "A", forward: false, limit: 2) == ["Search · Word #11", "G3056"])
        #expect(history.destinations(in: "A", forward: false, limit: -1).isEmpty)
        #expect(history.destinations(in: "absent", forward: true, limit: 8).isEmpty)
        for steps in [-1, 0, pages.count, Int.max] {
            #expect(history.traverse(in: "A", current: pages[5], forward: false, steps: steps) == nil)
            #expect(!history.canGoForward(in: "A"))
            #expect(history.peek(in: "A", forward: false) == pages[4])
        }
        #expect(history.traverse(in: "A", current: pages[5], forward: false, steps: 4) == "Draft")
        #expect(history.destinations(in: "A", forward: true, limit: 20) == Array(pages[2...]))
        #expect(history.peek(in: "A", forward: false) == pages[0])
        #expect(history.traverse(in: "A", current: "Draft", forward: true, steps: 3) == pages[4])
        #expect(history.destinations(in: "A", forward: false, limit: 20) == Array(pages[0...3].reversed()))
        #expect(history.peek(in: "A", forward: true) == pages[5])
        #expect(history.peek(in: "B", forward: false) == "Other draft")
        #expect(history.count == pages.count)
    }

    @Test func jumpIsEquivalentToIndividualStepsAtEveryDepth() {
        var original = TabNavigationHistory<Int>()
        for index in 0..<64 { original.record(index, in: "reader", limit: 64) }
        for depth in 1...64 {
            var history = original
            #expect(history.traverse(in: "reader", current: 64, forward: false, steps: depth) == 64 - depth)
            #expect(history.destinations(in: "reader", forward: true, limit: 64) == Array((65 - depth)...64))
            #expect(history.traverse(in: "reader", current: 64 - depth, forward: true, steps: depth) == 64)
            #expect(history.destinations(in: "reader", forward: false, limit: 64) == Array((0..<64).reversed()))
            #expect(history.count == 64)
        }
    }

    @Test func previewsAreReadOnlyAndKeepTabStacksIndependent() {
        var history = TabNavigationHistory<String>()
        history.record("A1", in: "A", limit: 100)
        history.record("A2", in: "A", limit: 100)
        history.record("B1", in: "B", limit: 100)
        #expect(history.traverse(in: "A", current: "A3", forward: false) == "A2")
        let snapshot = history
        for _ in 0..<3 {
            #expect(snapshot.peek(in: "A", forward: false) == "A1")
            #expect(snapshot.peek(in: "A", forward: true) == "A3")
            #expect(snapshot.peek(in: "B", forward: false) == "B1")
            #expect(snapshot.peek(in: "B", forward: true) == nil)
            #expect(snapshot.peek(in: "unknown", forward: false) == nil)
            #expect(snapshot.peek(in: "unknown", forward: true) == nil)
            #expect(snapshot.count == 3)
        }
        // Consume both directions after repeated previews to check the full order.
        var traversed = snapshot
        #expect(traversed.traverse(in: "A", current: "A2", forward: false) == "A1")
        #expect(traversed.traverse(in: "A", current: "A1", forward: false) == nil)
        #expect(traversed.traverse(in: "A", current: "A1", forward: true) == "A2")
        #expect(traversed.traverse(in: "A", current: "A2", forward: true) == "A3")
        #expect(traversed.traverse(in: "A", current: "A3", forward: true) == nil)
        #expect(traversed.traverse(in: "B", current: "B2", forward: false) == "B1")
        #expect(traversed.count == snapshot.count)
    }

    @Test func previewsFollowTraversalBranchingAndExistingHistoryLimit() {
        var history = TabNavigationHistory<Int>()
        for value in 0..<5 { history.record(value, in: "A", limit: 2) }
        #expect(history.peek(in: "A", forward: false) == 4)
        #expect(history.count == 2)
        #expect(history.traverse(in: "A", current: 5, forward: false) == 4)
        #expect(history.peek(in: "A", forward: false) == 3)
        #expect(history.peek(in: "A", forward: true) == 5)
        #expect(history.traverse(in: "A", current: 4, forward: true) == 5)
        #expect(history.peek(in: "A", forward: false) == 4)
        #expect(history.peek(in: "A", forward: true) == nil)
        #expect(history.traverse(in: "A", current: 5, forward: false) == 4)
        history.record(4, in: "A", limit: 2)
        #expect(history.peek(in: "A", forward: false) == 4)
        #expect(history.peek(in: "A", forward: true) == nil)
        #expect(history.count == 2)
        #expect(history.traverse(in: "A", current: 6, forward: false) == 4)
        #expect(history.traverse(in: "A", current: 4, forward: false) == 3)
        #expect(history.peek(in: "A", forward: false) == nil)
    }

    @Test func previewsClearOnlyWithTheirTabOrGlobalReset() {
        var history = TabNavigationHistory<Int>()
        for tab in ["A", "B"] {
            history.record(1, in: tab, limit: 10)
            history.record(2, in: tab, limit: 10)
            #expect(history.traverse(in: tab, current: 3, forward: false) == 2)
        }
        history.remove("A")
        #expect(history.peek(in: "A", forward: false) == nil)
        #expect(history.peek(in: "A", forward: true) == nil)
        #expect(history.peek(in: "B", forward: false) == 1)
        #expect(history.peek(in: "B", forward: true) == 3)
        #expect(history.count == 2)
        history.removeAll()
        #expect(history.peek(in: "B", forward: false) == nil)
        #expect(history.peek(in: "B", forward: true) == nil)
        #expect(history.count == 0)
    }

    @Test func newTabCannotInheritSourceHistory() {
        var history = TabNavigationHistory<String>()
        history.record("search:faith@row-27", in: "search", limit: 100)
        #expect(history.traverse(in: "search", current: "search:hope@row-8", forward: false) == "search:faith@row-27")
        // Opening/visiting a reader is a selection operation, never a page record.
        #expect(!history.canGoBack(in: "new-reader"))
        #expect(history.traverse(in: "new-reader", current: "Romans8:1", forward: false) == nil)
        #expect(history.canGoForward(in: "search"))
        #expect(history.traverse(in: "search", current: "search:faith@row-27", forward: true) == "search:hope@row-8")
    }
    @Test func typeReplacementStaysInSameIdentityAndRestoresViewport() {
        var history = TabNavigationHistory<String>()
        let search = "search:faith@row-27"
        let reader = "reader:Romans8@verse-12"
        history.record(search, in: "current", limit: 100)
        history.record(reader, in: "current", limit: 100)
        #expect(history.traverse(in: "current", current: "note:abc@offset-40", forward: false) == reader)
        #expect(history.traverse(in: "current", current: reader, forward: false) == search)
        #expect(history.traverse(in: "current", current: search, forward: true) == reader)
        history.record(reader, in: "current", limit: 100)
        #expect(!history.canGoForward(in: "current"))
    }
    @Test func closeReturnsToLastUsedAcrossSpacesAndSkipsStaleTabs() {
        let ordered = ["reader", "notes", "search", "new"]
        #expect(TabCloseDestination.resolve(closing: "new", ordered: ordered, recent: ["closed", "foreign", "new", "notes", "search"]) == "notes")
        #expect(TabCloseDestination.resolve(closing: "notes", ordered: ["reader", "notes", "search"], recent: ["new", "reader"]) == "reader")
        #expect(TabCloseDestination.resolve(closing: "only", ordered: ["only"], recent: ["foreign"]) == nil)
        #expect(TabCloseDestination.resolve(closing: "notes", ordered: ordered, recent: []) == "search")
    }
    @Test func boundedHistoryAndClosedTabCleanup() {
        var history = TabNavigationHistory<Int>()
        for value in 0..<10 { history.record(value, in: "A", limit: 3) }
        history.record(99, in: "B", limit: 3)
        #expect(history.count == 4)
        #expect(history.traverse(in: "A", current: 10, forward: false) == 9)
        history.remove("A")
        #expect(!history.canGoBack(in: "A"))
        #expect(!history.canGoForward(in: "A"))
        #expect(history.canGoBack(in: "B"))
        history.removeAll()
        #expect(history.count == 0)
    }
}

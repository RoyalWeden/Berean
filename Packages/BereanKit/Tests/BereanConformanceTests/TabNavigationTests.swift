import Testing
import BereanWorkspace

@Suite("Independent tab navigation") struct TabNavigationTests {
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

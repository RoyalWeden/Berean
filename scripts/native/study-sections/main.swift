let disclosure = ReferenceDisclosure()
let key = "lxx|PSA|3|7,8|tske"
let second = "lxx|PSA|3|7,8|classic"
precondition(ReferenceDisclosure.previewVerse(available: [7, 8], focus: 8, wholeChapter: false) == 8)
precondition(ReferenceDisclosure.previewVerse(available: [7, 8], focus: 6, wholeChapter: false) == 7)
precondition(ReferenceDisclosure.previewVerse(available: [], focus: 8, wholeChapter: false) == nil)
precondition(ReferenceDisclosure.previewVerse(available: [7, 8], focus: 7, wholeChapter: true) == nil)
precondition(disclosure.mode(for: 7, scope: key, first: 7, count: 32) == .preview)
precondition(disclosure.mode(for: 8, scope: key, first: 7, count: 29) == .closed)
precondition(disclosure.mode(for: 7, scope: key, first: 7, count: 2) == .open)
disclosure.set(false, verses: [7], scope: key)
precondition(disclosure.mode(for: 7, scope: key, first: 7, count: 32) == .closed)
precondition(disclosure.mode(for: 7, scope: second, first: 7, count: 32) == .preview)
let psalm = Set(1...176)
for turn in 0..<32 {
    let open = turn.isMultiple(of: 2)
    disclosure.set(open, verses: psalm, scope: second)
    for n in psalm { precondition(disclosure.mode(for: n, scope: second, first: 1, count: 79) == (open ? .open : .closed)) }
}
precondition(disclosure.mode(for: 7, scope: key, first: 7, count: 32) == .closed)
for i in 1...6 { disclosure.set(true, verses: [8], scope: "other-\(i)") }
precondition(disclosure.mode(for: 7, scope: key, first: 7, count: 32) == .preview)
precondition(disclosure.mode(for: 8, scope: "other-6", first: 8, count: 0) == .closed)
print("Cross references: focus, preview, collapse and bounded state across source changes, 5,632 bulk transitions passed")

// A direct link and a return link may straddle the two-row cutoff.
let groups: [(label: String, rows: Int)] = [("empty", 0), ("See also", 1), ("Referenced by", 48), ("later", 5)]
var visited = 0
let preview = ReferenceDisclosure.previewGroups(groups) { visited += 1; return $0.rows }
precondition(visited == 3 && preview.map(\.group.label) == ["See also", "Referenced by"])
precondition(preview.map(\.limit) == [1, 1])
let one = ReferenceDisclosure.previewGroups([3, 4], count: { $0 })
precondition(one.count == 1 && one.first?.limit == ReferenceDisclosure.previewLimit)
precondition(ReferenceDisclosure.previewGroups([0, 0], count: { $0 }).isEmpty)
print("Cross references preserve group headings and stop after two rows")

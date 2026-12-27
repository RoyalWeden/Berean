var disclosure = ReferenceDisclosure()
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
disclosure.source = "notes"
disclosure.chapterScope = "lxx|PSA|3|7,8"
disclosure.set(true, verses: [8], scope: key)
disclosure.mark(.verse(8), scope: key)
let savedVisit = disclosure
let source = ReferenceDisclosure.Link(verse: 8, section: 0, row: 14, noteID: "source-8")
let replacement = ReferenceDisclosure.Link(verse: 8, section: 0, row: 14, noteID: "other-8")
let firstHeading = ReferenceDisclosure.Link(verse: 8, section: 0, row: 14, noteID: nil)
let secondHeading = ReferenceDisclosure.Link(verse: 8, section: 1, row: 14, noteID: nil)
precondition(Set([source, replacement, firstHeading, secondHeading]).count == 4)
precondition(source.returnPoint(grouped: false) == .link(source))
precondition(source.returnPoint(grouped: true) == .verse(8))
var singleVisit = disclosure
singleVisit.mark(source.returnPoint(grouped: false), scope: key)
precondition(singleVisit.destination(in: key) == .link(source))
precondition(singleVisit.destination(in: second) == nil)
precondition(singleVisit.destination(in: key) != .link(replacement))
disclosure.set(false, verses: [8], scope: key)
disclosure.source = "classic"
disclosure.chapterScope = nil
precondition(disclosure.destination(in: key) == nil)
precondition(savedVisit.destination(in: key) == .verse(8))
precondition(savedVisit.destination(in: second) == nil)
precondition(savedVisit.mode(for: 8, scope: key, first: 7, count: 5) == .open)
precondition(savedVisit.source == "notes" && savedVisit.chapterScope == "lxx|PSA|3|7,8")
disclosure.mark(.mention("id-3"), scope: key)
precondition(disclosure.destination(in: key) == .mention("id-3"))
precondition(disclosure.destination(in: second) == nil)
var explicitLookup = savedVisit
explicitLookup.followSelection()
precondition(explicitLookup.chapterScope == nil && explicitLookup.destination(in: key) == nil)
precondition(explicitLookup.source == "notes")
precondition(savedVisit.destination(in: key) == .verse(8))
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
precondition(disclosure.destination(in: key) == nil)
print("Reference visits retain independent source, chapter scope, verse and note return targets")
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

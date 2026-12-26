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

// swiftc -swift-version 6 apple/Shared/NoteEditorPositions.swift scripts/native/note-position/main.swift -o /tmp/note-position
import Foundation

@MainActor final class Editor: NoteEditorPositionSource {
    var position: NoteEditorPosition?
    func currentNotePosition() -> NoteEditorPosition? { position }
}

let body = "# Study\n😀 **שָׁלוֹם** and [[John 3:16]]\n"
let range = (body as NSString).range(of: "שָׁלוֹם")
let saved = NoteEditorPosition(text: body, selection: range, offsetY: 277.5)!
precondition(saved.matches(body) && saved.selection == range)
precondition(!saved.matches(body.replacingOccurrences(of: "John", with: "Luke")))
let tail = NSRange(location: body.utf16.count, length: 0)
let caret = NoteEditorPosition(text: body, selection: tail, offsetY: 10)!
precondition(caret.matches(body) && caret.selection == tail)
precondition(!caret.matches(String(body.dropLast())))
let decomposed = "👩🏽‍💻 Cafe\u{301} + שָׁלוֹם"
let composed = "👩🏽‍💻 Caf\u{e9} + שָׁלוֹם"
for (before, after) in [(decomposed, composed), (composed, decomposed)] {
    let oldRange = (before as NSString).range(of: "שָׁלוֹם")
    let newRange = (after as NSString).range(of: "שָׁלוֹם")
    precondition(NoteEditorPosition.equivalentSelection(oldRange, from: before, to: after) == newRange)
    let end = NSRange(location: before.utf16.count, length: 0)
    precondition(NoteEditorPosition.equivalentSelection(end, from: before, to: after)
        == NSRange(location: after.utf16.count, length: 0))
    precondition(NoteEditorPosition.equivalentSelection(.init(location: 1, length: 0), from: before, to: after) == nil)
    precondition(NoteEditorPosition.equivalentSelection(oldRange, from: before, to: after + "!") == nil)
    precondition(NoteEditorPosition.equivalentSelection(.init(location: NSNotFound, length: 0), from: before, to: after) == nil)
}
let start = NSRange(location: 0, length: 0)
let reordered = NoteEditorPosition(text: "a\u{323}\u{301}", selection: start, offsetY: 0)!
precondition(!reordered.matches("a\u{301}\u{323}"))
for invalid in [
    NSRange(location: -1, length: 0), NSRange(location: 0, length: -1),
    NSRange(location: NSNotFound, length: 0), NSRange(location: 1, length: Int.max),
    NSRange(location: 1, length: 0), NSRange(location: 0, length: 1),
    NSRange(location: 3, length: 0)
] {
    precondition(NoteEditorPosition(text: "😀", selection: invalid, offsetY: 0) == nil)
}
for invalid in [CGFloat.nan, .infinity, -.infinity] {
    precondition(NoteEditorPosition(text: body, selection: range, offsetY: invalid) == nil)
}
precondition(saved.offset(contentHeight: 1000, viewportHeight: 500) == 277.5)
precondition(saved.offset(contentHeight: 1000, viewportHeight: 500, top: 20) == 257.5)
precondition(saved.offset(contentHeight: 600, viewportHeight: 500, top: 20, bottom: 18) == 118)
precondition(saved.offset(contentHeight: 50, viewportHeight: 500, top: 12) == -12)
precondition(NoteEditorPosition(text: "", selection: start, offsetY: -35)?.offsetY == 0)

let positions = NoteEditorPositions()
@MainActor func anchor(_ workspace: String = "w", _ tab: String = "t", _ note: String = "n") -> NoteEditorPositions.Anchor {
    positions.anchor(workspaceID: workspace, tabID: tab, noteID: note)!
}
let first = Editor(), returning = Editor(), third = Editor()
let initial = anchor()
precondition(initial.attach(first, text: body) == nil)
first.position = saved
initial.detach(first)
precondition(initial === anchor())
precondition(initial !== anchor("other"))
precondition(initial !== anchor("w", "other"))
precondition(initial !== anchor("w", "t", "other"))
precondition(positions.anchor(workspaceID: "w", tabID: "", noteID: "sticky") == nil)
@MainActor func interchangeable() -> Bool {
    positions.sameBookmark(workspaceID: "w", noteID: "n", firstTab: "t", secondTab: "other")
}
precondition(!interchangeable())
let copy = anchor("w", "other")
let other = Editor()
_ = copy.attach(other, text: body)
other.position = saved
precondition(!interchangeable())
copy.detach(other)
precondition(interchangeable())
_ = copy.attach(other, text: body)
other.position = NoteEditorPosition(text: body, selection: range, offsetY: 250)
copy.detach(other)
precondition(!interchangeable())
precondition(positions.sameBookmark(workspaceID: "elsewhere", noteID: "n", firstTab: "t", secondTab: "other"))
let restored = anchor().attach(returning, text: body)
precondition(restored?.selection == range && restored?.offsetY == 277.5)
returning.position = caret
// Very fast Back can attach a new editor before SwiftUI dismantles the last.
precondition(anchor().attach(third, text: body)?.selection == tail)
returning.position = saved
anchor().detach(returning)
third.position = caret
anchor().detach(third)
precondition(anchor().attach(first, text: body)?.selection == tail)
initial.detach(first)
precondition(anchor().attach(returning, text: "changed") == nil)
returning.position = nil
initial.detach(returning)
precondition(anchor().attach(third, text: body) == nil)

let bounded = NoteEditorPositions(capacity: 2)
@MainActor func tab(_ id: String) -> NoteEditorPositions.Anchor {
    bounded.anchor(workspaceID: "w", tabID: id, noteID: "n")!
}
let a = tab("a"), b = tab("b")
precondition(tab("a") === a)
_ = tab("c")
precondition(tab("a") === a && tab("b") !== b)
weak var old = tab("old")
for index in 0..<10000 { _ = tab(String(index)) }
precondition(old == nil)
positions.clear()
initial.detach(third)
precondition(anchor() !== initial)
print("Note position checks passed for source changes, UTF-16, viewport limits, tab/workspace/note isolation, rapid return and eviction")

let live = tab("still-mounted")
let reader = Editor()
_ = live.attach(reader, text: body)
reader.position = saved
for index in 0..<1000 { _ = tab("other-\(index)") }
bounded.pruneVacant()
precondition(live === tab("still-mounted"))
live.detach(reader)
bounded.pruneVacant()
precondition(tab("still-mounted").attach(reader, text: body) == saved)
precondition(!bounded.sameBookmark(workspaceID: "w", noteID: "n", firstTab: "still-mounted", secondTab: "elsewhere"))
let empty = tab("empty")
bounded.pruneVacant()
precondition(tab("empty") !== empty)
print("Active panes and resumable note positions survive pressure, vacant anchors are pruned")

// A search destination is a one-shot signal between navigation and a particular
// TextKit instance. It is never a selection, document edit or synchronized value.
let visits = NoteEditorPositions(capacity: 2)
@MainActor func visit(_ id: String) -> NoteEditorPositions.Anchor {
    visits.anchor(workspaceID: "w", tabID: id, noteID: "note")!
}
@MainActor func request(_ words: [String], in id: String = "active") {
    visits.requestSearch(workspaceID: "w", tabID: id, noteID: "note", terms: words)
}
let rich = "[first](https://example.test/garden)\n**Garden** and water."
let hiddenURL = (rich as NSString).range(of: "https://example.test/garden")
let excluded = IndexSet(integersIn: hiddenURL.location..<NSMaxRange(hiddenURL))
let visibleGarden = (rich as NSString).range(of: "Garden")
request(["water", "garden"])
let active = visit("active")
precondition(!visits.sameBookmark(workspaceID: "w", noteID: "note", firstTab: "active", secondTab: "other"))
precondition(visit("other").takeSearchMatch(in: rich, hidden: excluded) == nil)
visits.pruneVacant()
for n in 0..<100 { _ = visit("pressure-\(n)") }
precondition(visit("active") === active)
precondition(active.takeSearchMatch(in: rich, hidden: excluded) == visibleGarden)
precondition(active.takeSearchMatch(in: rich, hidden: excluded) == nil)
request(["example"])
precondition(active.takeSearchMatch(in: rich, hidden: excluded) == nil)
request(["water"])
visits.cancelSearch()
precondition(active.takeSearchMatch(in: rich, hidden: []) == nil)
request(["water"])
request(["garden"], in: "different")
precondition(active.takeSearchMatch(in: rich, hidden: []) == nil)
precondition(visit("different").takeSearchMatch(in: rich, hidden: excluded) == visibleGarden)
let alreadyMounted = Editor()
_ = active.attach(alreadyMounted, text: rich)
request(["garden"])
precondition(active.takeSearchMatch(in: rich, hidden: excluded) == nil)
active.detach(alreadyMounted)

let languages = "😀 ⻌ Cafe\u{301} ושָׁלוֹם 👩‍👩‍👦"
request(["cafe"])
precondition(active.takeSearchMatch(in: languages, hidden: []) == (languages as NSString).range(of: "Cafe\u{301}"))
request(["שָׁלוֹם"])
precondition(active.takeSearchMatch(in: languages, hidden: []) == (languages as NSString).range(of: "שָׁלוֹם"))
request(["👩"])
precondition(active.takeSearchMatch(in: languages, hidden: []) == nil)
let image = String(repeating: "garden", count: 200_000)
request(["garden"])
precondition(active.takeSearchMatch(in: image + "garden", hidden: IndexSet(integersIn: 0..<image.utf16.count))
             == NSRange(location: image.utf16.count, length: 6))
precondition(NoteEditorPosition.searchOffset(midY: 20, contentHeight: 1000, viewportHeight: 500, top: 20) == -20)
precondition(NoteEditorPosition.searchOffset(midY: 600, contentHeight: 1000, viewportHeight: 500) == 425)
precondition(NoteEditorPosition.searchOffset(midY: 992, contentHeight: 1000, viewportHeight: 500, top: 20, bottom: 48) == 548)
precondition(NoteEditorPosition.searchOffset(midY: 300, contentHeight: 350, viewportHeight: 600) == 0)
print("Note search scrolls once, respects active editors and discards hidden and partial matches")

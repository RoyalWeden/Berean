import Foundation
import BereanCore
import BereanWorkspace

precondition(ScriptureLayout.allCases.count == 16)
var checks = 0
for raw in ScriptureLayout.allCases.map(\.rawValue) + ["custom-user-layout"] {
    for open in [true, false] {
        for compare in [true, false] {
            var state = JSObject()
            state["scriptureLayout"] = .string(JSString(raw))
            state["rightPanelOpen"] = .bool(open)
            state["rightPanelSlotB"] = .string("lexicon")
            state["rightPanelLexiconEntryB"] = .string("H1254")
            state["compareColumns"] = .array([.string("lxx"), .string("kjva")])
            state["futureAttribute"] = .number(42)
            state["nativeSelectedVerses"] = .array([.number(2), .number(4)])
            if compare { state["compareMode"] = .bool(true) }
            let original = ScripturePresentation(state)
            let choices = ScripturePresentation.Mode.allCases.map(ScripturePresentation.init(mode:))
                + ScriptureLayout.allCases.map { ScripturePresentation(preset: $0, current: original) }
            for choice in choices {
                var changed = state
                choice.apply(to: &changed)
                precondition(ScripturePresentation(changed) == choice)
                if choice.layout == ScriptureLayout.compareNotes.rawValue { precondition(choice.comparing) }
                for key: JSString in ["rightPanelSlotB", "rightPanelLexiconEntryB", "compareColumns",
                                      "futureAttribute", "nativeSelectedVerses"] {
                    precondition(changed[key] == state[key])
                }
                original.apply(to: &changed)
                precondition(changed == state)
                checks += 1
            }
        }
    }
}
for mode in ScripturePresentation.Mode.allCases {
    let view = ScripturePresentation(mode: mode)
    precondition(view.mode == mode && view.inspector == (mode == .study) && view.comparing == (mode == .compare))
}
print("\(checks) mode and preset round trips, including unknown layout metadata")

func tab(_ id: String, _ type: TabType = .bible) -> Tab {
    Tab(id: id, spaceId: type == .lexicon ? .lexicon : .scripture, type: type.rawValue, title: id)
}
let reader = tab("reader")
let word = tab("word", .lexicon)
let passage = tab("passage")
let extra = tab("hidden")
let tabs = [reader, word, passage, extra]
let original = try WindowPanes(workspace: "a", tabs: [reader, extra], active: reader.id, previous: nil)
let pair = try original.addingLookup(word.id, beside: reader.id, tabs: tabs)
precondition(pair.layout.panes.map(\.tabID) == [reader.id, word.id])
precondition(pair.layout.focusedPaneID == pair.layout.panes.last?.id)
let compact = try pair.layout.frames(in: WindowPanes.minimum, minimums: pair.minimums, presentation: .focused)
precondition(compact.count == 1 && compact.first?.tabID == word.id)
let large = try pair.layout.frames(in: .init(width: 1024, height: 700), minimums: pair.minimums)
precondition(large.count == 2 && large[1].x > large[0].x)
let selected = try WindowPanes(workspace: "a", tabs: tabs, active: reader.id, previous: pair)
let triple = try selected.addingLookup(passage.id, beside: reader.id, tabs: tabs)
precondition(triple.layout.panes.map(\.tabID) == [reader.id, passage.id, word.id])
let retained = try WindowPanes(workspace: "a", tabs: tabs, active: passage.id, previous: triple)
precondition(retained.layout == triple.layout)
let different = try WindowPanes(workspace: "b", tabs: tabs, active: reader.id, previous: triple)
precondition(different.layout.panes.map(\.tabID) == [reader.id])
for (source, id, docs) in [(reader.id, word.id, tabs), (reader.id, extra.id, [reader, extra]),
                           (word.id, extra.id, tabs), (reader.id, "missing", tabs),
                           (reader.id, extra.id, [tab(reader.id, .note), word, extra]),
                           (reader.id, extra.id, [reader, word, tab(extra.id, .note)])] {
    do {
        _ = try selected.addingLookup(id, beside: source, tabs: docs)
        fatalError("Accepted invalid lookup \(id) beside \(source)")
    } catch {}
}
precondition(selected.layout.panes.map(\.tabID) == [reader.id, word.id])
print("Open Beside preserves siblings across narrow and wide windows, rejects six stale or invalid opens")

// Supply controlled reader observations and capture writes. No library, undo
// or sync services are involved. The selection and slot guards are production code.
@MainActor final class AppModel {
    var currentSessionId = "a"
    var activeTab: Tab?
    var selected: [Int] = []
    var clears: [JSString] = []
    func studyEdition(in tab: String, state: BibleState) -> (book: String, chapter: Int, text: String) {
        (state.bookId, state.chapter, state.translation)
    }
    func studyVerse(in tab: String, state: BibleState) -> Int? { state.verse }
    func studySelectedVerses(in tab: String, state: BibleState) -> [Int] { selected }
    func clearLexiconEntry(in tab: String, key: JSString) { clears.append(key) }

    func observe(_ tab: Tab, _ focus: Int, _ selected: [Int], entry: String = "G26", secondary: Bool = false, chapter: Int = 3,
                 lookup: UUID? = nil) -> StudyWordSelection {
        var reader = BibleState(bookId: "JHN", chapter: chapter)
        reader.verse = focus
        var state = reader.object
        if secondary { state["rightPanelSlotB"] = .string("lexicon") }
        state[StudyPanelSlots.lexiconKey(in: state)] = .string(JSString(entry))
        var observed = tab
        observed.state = state
        activeTab = observed
        self.selected = selected
        return StudyWordSelection(source: StudyPassage(self, tab: tab.id, reader: reader), state: state, lookup: lookup)
    }
}
let app = AppModel()
let first = app.observe(reader, 2, [2])
let held = app.observe(reader, 6, [1, 2, 5, 6])
precondition(held.source.passage.verseGroups == [1...2, 5...6] && held.source.passage.verse == 6)
let another = app.observe(extra, 7, [7])
another.clearPreviousEntry(after: first, in: app)
held.clearPreviousEntry(after: first, in: app)
app.currentSessionId = "b"
let workspace = app.observe(reader, 8, [8])
workspace.clearPreviousEntry(after: first, in: app)
app.currentSessionId = "a"
let replaced = app.observe(reader, 10, [10], entry: "G27")
replaced.clearPreviousEntry(after: first, in: app)
let split = app.observe(reader, 11, [11], secondary: true)
split.clearPreviousEntry(after: first, in: app)
let invalidFocus = app.observe(reader, 99, [1, 2])
precondition(invalidFocus.source.passage.verse == 1)
held.clearPreviousEntry(after: first, in: app)
precondition(!held.source.isCurrent(in: app) && app.clears.isEmpty)
invalidFocus.clearPreviousEntry(after: first, in: app)
let next = app.observe(reader, 7, [7], secondary: true)
next.clearPreviousEntry(after: split, in: app)
precondition(app.clears == ["rightPanelLexiconEntry", "rightPanelLexiconEntryB"])
print("Both word slots follow fresh selections, held ranges and stale tab, entry, workspace and slot changes stay intact")

let sameNumber = app.observe(reader, 7, [7], secondary: true, chapter: 4)
sameNumber.clearPreviousEntry(after: next, in: app)
precondition(app.clears == ["rightPanelLexiconEntry", "rightPanelLexiconEntryB", "rightPanelLexiconEntryB"])
print("Selecting the same verse number in a different chapter also clears the old entry")

let sameWordElsewhere = app.observe(reader, 1, [1], secondary: true, chapter: 5, lookup: UUID())
sameWordElsewhere.clearPreviousEntry(after: sameNumber, in: app)
precondition(app.clears.count == 3)
let ordinarySelection = app.observe(reader, 2, [2], secondary: true, chapter: 5)
ordinarySelection.clearPreviousEntry(after: sameWordElsewhere, in: app)
precondition(app.clears.count == 4)
print("A repeated direct word lookup survives its new passage, then clears on an ordinary selection")

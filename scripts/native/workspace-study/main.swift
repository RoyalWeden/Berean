import Foundation
import BereanCore
import BereanWorkspace

var scripture = Tab(id: "reader", spaceId: .scripture, type: "bible", title: "One bible")
scripture.state["bookId"] = .string("GEN")
scripture.state["chapter"] = .number(1)
scripture.state["translation"] = .string("kjva")
scripture.state = ReaderViewports.updating(scripture.state, chapter: "kjva|GEN|1",
                                           position: ReaderViewport(offset: 120, verse: 9))
var note = Tab(id: "pin", spaceId: .notes, type: "note", title: "Creation", isPinned: true)
note.state["noteId"] = .string("note")
var search = Tab(id: "search", spaceId: .scripture, type: "search", title: "Search")
search.state["query"] = .string("heaven")
var word = Tab(id: "word", spaceId: .lexicon, type: "lexicon", title: "One lexicon")
word.state["strongsNum"] = .string("H7225")
let settings = Tab(id: "preferences", spaceId: .scripture, type: "settings", title: "Settings")
let session = Session(id: "s", name: "Session 8", tabs: [.scripture: [settings, search, scripture],
                                                        .notes: [note], .lexicon: [word]],
                      activeTabId: [.scripture: scripture.id, .lexicon: word.id])
let live = WorkspaceItem(session: session, preferredSpace: .scripture)
precondition(scripture.navigationLabel == "Genesis 1:9")
precondition(search.navigationLabel == "Search: heaven")
precondition(word.navigationLabel == "H7225")
precondition(live.displayName == "Genesis 1:9 · Creation")
precondition(live.name == "Session 8" && live.tabCount == 5)
precondition(live.switcherDetail(matching: "") == "Session 8 · 5 tabs")
precondition(live.switcherDetail(matching: "heaven").contains("heaven"))
precondition(live.matches("Session 8 creation heaven H7225") && !live.matches("heaven G25"))
precondition(WorkspaceItem(session: session, preferredSpace: .lexicon).displayName == "H7225 · Creation")
precondition(WorkspaceStudy.suggestion([settings, search]) == "heaven")
precondition(WorkspaceStudy.suggestion([settings]) == nil)
var named = session
named.name = "Morning reading"
precondition(WorkspaceItem(session: named).displayName == named.name)
named.tabs[.scripture]?[2].title = "Genesis 1"
precondition(WorkspaceItem(session: named).matches("Genesis 1:9"))
precondition(!WorkspaceItem(session: named).switcherDetail(matching: "Genesis").contains("Genesis 1 · Genesis"))
let saved = WorkspaceItem(kind: .saved("snap"), name: "Session 8", tabCount: 1, tabTitles: ["Genesis"])
precondition(saved.displayName == "Session 8")
var repeated = named
repeated.tabs[.scripture, default: []].append(scripture)
for space in SpaceId.allCases {
    let workspaces = [session, named, session, named, repeated]
    for workspace in workspaces {
        let item = WorkspaceItem(session: workspace, preferredSpace: space)
        let summary = WorkspaceItem(session: workspace, preferredSpace: space, titles: .menu)
        precondition(summary.tabTitles.count <= 2)
        precondition(summary.menuLabel == item.menuLabel)
        precondition(summary.displayName == item.displayName && summary.displayDetail == item.displayDetail)
        precondition(summary.tabCount == item.tabCount && summary.id == item.id)
    }
    let full = WorkspaceItem.distinguishingMatchingNames(workspaces.map { WorkspaceItem(session: $0, preferredSpace: space) })
    let labels = WorkspaceItem.distinguishingMatchingNames(workspaces.map {
        WorkspaceItem(session: $0, preferredSpace: space, titles: .destination)
    })
    precondition(labels.allSatisfy { $0.tabTitles.isEmpty })
    precondition(full.map(\.displayName) == labels.map(\.displayName))
    precondition(full.map(\.tabDestinationName) == labels.map(\.tabDestinationName))
    precondition(full.map(\.tabCount) == labels.map(\.tabCount))
}
// The first two rows can be different tabs with the same label. Hidden tabs
// are searchable even though the closed workspace button never needs them.
var secondReader = scripture
secondReader.id = "another-reader"
let many = Session(id: "many", name: "Reading", tabs: [.scripture: [scripture, secondReader, search, settings]],
                   activeTabId: [.scripture: scripture.id])
let summary = WorkspaceItem(session: many, titles: .menu)
let searchable = WorkspaceItem(session: many)
precondition(summary.tabTitles == searchable.previewLabels())
precondition(summary.tabTitles.count == 2 && summary.menuLabel == searchable.menuLabel)
precondition(searchable.matches("Settings") && searchable.tabTitles.count == 4)
precondition(WorkspaceItem(session: session, titles: .menu).tabTitles.isEmpty)
let sameNames = WorkspaceItem.distinguishingMatchingNames([live, live])
precondition(sameNames.map(\.matchingNameLabel) == ["1 of 2", "2 of 2"])
precondition(WorkspaceItem.exactMatches(for: "session 8", in: [live]) == [live])
precondition(WorkspaceItem.exactMatches(for: live.displayName, in: [live]) == [live])

var variant = scripture
variant.state["verse"] = .number(4)
variant.state["showStrongs"] = .bool(true)
precondition(WorkspaceStudy.suggestion([variant, note]) == "Genesis 1:4 · Word study")
variant.state["compareMode"] = .bool(true)
precondition(WorkspaceStudy.suggestion([variant, note]) == "Genesis 1:4 · Compare")
variant.state["translation"] = .string("lxx")
precondition(WorkspaceStudy.suggestion([variant])?.contains("LXX") == true)
var unnamed = note
unnamed.title = "Untitled Note"
unnamed.state["content"] = .string("Never expose this draft")
precondition(WorkspaceStudy.suggestion([unnamed]) == nil)

let tabs = [settings, search, note, scripture, word]
let order = WorkspaceTabOrder(tabs: tabs, recentIDs: ["gone", "pin", "reader", "reader", "search"])
precondition(order.pinned == [note])
precondition(order.regular == [settings, search, scripture, word])
precondition(order.recent == [scripture, search])
var second = scripture
second.id = "second"
var third = scripture
third.id = "third"
let kept = [second.id: scripture, third.id: scripture]
let preview = WorkspaceTabReview(workspaceID: "s", selected: [second, third], originals: kept)
precondition(preview.keptCount == 1 && preview.ids == ["second", "third"])
precondition(preview == WorkspaceTabReview(workspaceID: "s", selected: [second, third], originals: kept))
precondition(preview != WorkspaceTabReview(workspaceID: "another", selected: [second, third], originals: kept))
precondition(preview != WorkspaceTabReview(workspaceID: "s", selected: [second], originals: kept))
precondition(preview != WorkspaceTabReview(workspaceID: "s", selected: [second, third], originals: [second.id: variant]))
second.state["chapter"] = .number(3)
precondition(preview != WorkspaceTabReview(workspaceID: "s", selected: [second, third], originals: kept))
print("Workspace names, search, pinned/recent order and review safety passed")

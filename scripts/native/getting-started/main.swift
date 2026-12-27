import Foundation
import BereanBible
import BereanCore
import BereanSQLite
import BereanWorkspace

let root = CommandLine.arguments[1]
let bible = BibleService { text in
    root + "/" + (Corpora.files[text] ?? text) + ".db"
}
let missing = BibleService { _ in nil }
let unavailable = await GettingStartedPlan.firstPassage(in: "kjva", bible: missing)
let legacyMissing = await GettingStartedPlan.firstPassage(in: "unknown-edition", bible: bible)
precondition(unavailable == nil && legacyMissing == nil)
let setup = GettingStartedPlan.choices(current: "kjva")
precondition(setup == availableTexts)
precondition(GettingStartedPlan.choices(current: "kjva", matching: "LXX").map(\.id) == ["lxx"])
precondition(GettingStartedPlan.choices(current: "kjva", matching: "Taylor Hermas").map(\.id) == ["hermas_taylor"])
precondition(GettingStartedPlan.choices(current: "kjva", matching: "no matching book").isEmpty)
precondition(GettingStartedPlan.choices(current: "unknown-edition").last?.id == "unknown-edition")

let guide = AppModel()
guide.theme = "dark"
let editions = GettingStartedPlan.choices(current: "kjv")
precondition(editions.count == availableTexts.count + 1)
for edition in editions {
    guard let passage = await GettingStartedPlan.firstPassage(in: edition.id, bible: bible) else {
        fatalError("No opening passage in " + edition.id)
    }
    let chapters = await bible.chapterNumbers(passage.bookId, textId: edition.id)
    let rows = await bible.queryChapter(passage.bookId, passage.chapter, textId: edition.id)
    precondition(passage.chapter == chapters.first && !rows.isEmpty && !passage.label.isEmpty)
    if edition.id == "1clement" { precondition(passage.chapter == 0) }
    guide.defaultText = edition.id
    guide.permitsDeparture = false
    let before = guide.visits
    precondition(guide.performStartingTask(.read(passage)) != nil)
    precondition(guide.visits == before)
    guide.permitsDeparture = true
    precondition(guide.performStartingTask(.read(passage)) == nil)
    precondition(guide.visits.last == edition.id && guide.defaultText == edition.id)
}
guide.defaultText = "lxx"
precondition(guide.performStartingTask(.read(guide.recentPassages[0])) != nil)
let before = guide.visits
guide.permitsDeparture = false
precondition(guide.performStartingTask(.note) != nil && guide.created == 0)
precondition(guide.performStartingTask(.search) != nil && guide.visits == before)
guide.permitsDeparture = true
guide.notes = nil
precondition(guide.performStartingTask(.note) != nil && guide.created == 0)
guide.notes = true
guide.noteCreationSucceeds = false
precondition(guide.performStartingTask(.note) != nil && guide.created == 0)
guide.noteCreationSucceeds = true
precondition(guide.performStartingTask(.note) == nil && guide.created == 1)
precondition(guide.performStartingTask(.search) == nil)
precondition(guide.visits == before + ["note-1", "wisdom"] && guide.theme == "dark" && guide.defaultText == "lxx")

for phone in [true, false] {
    for video in [true, false] {
        let groups = GettingStartedCatalog.supportedGroups(onPhone: phone, video: video)
        let tasks = groups.flatMap(\.tasks)
        let ids = Set(tasks.map(\.id))
        precondition(groups.allSatisfy { !$0.tasks.isEmpty } && ids.count == tasks.count)
        precondition(ids.contains("youtube-open") == video && ids.contains("adv-verse-compare-notes") != phone)
        precondition(ids.contains("right-panel"))
        precondition(ids.isDisjoint(with: ["floating-tab", "adv-vault-sync", "open-welcome-note"]))
        precondition(ids.isSuperset(of: ["open-passage", "general-note", "search-text"]))
    }
}

let progress = AppModel()
progress.settings["completedStepIds"] = .array([.string("future:step"), .string("open-passage:search"),
                                              .string("adv-vault-sync:settings")])
let prior = progress.completedStepIds
let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
try db.exec("""
    CREATE TABLE notes (deleted_at INTEGER, verse_ref TEXT, type TEXT, content TEXT);
    CREATE TABLE highlights (id INTEGER PRIMARY KEY);
    INSERT INTO notes VALUES (NULL, NULL, 'general', ''), (9, NULL, 'general', 'trashed');
    """)
progress.database = AppModel.MemoryLibrary(connection: db)
progress.session.tabs = [.scripture: [Tab(id: "initial", spaceId: .scripture, type: "bible", title: "Genesis 1")]]
progress.detectCompletedTasks()
precondition(progress.completedStepIds == prior && progress.gettingStartedRevision == 0)
try db.exec("""
    INSERT INTO notes VALUES (NULL, NULL, 'general', 'text'), (NULL, 'GEN.1.2', 'verse', 'text');
    INSERT INTO highlights DEFAULT VALUES;
    """)
progress.detectCompletedTasks()
precondition(progress.completedStepIds.isSuperset(of: prior))
precondition(progress.completedStepIds.isSuperset(of: ["verse-note:create", "general-note:write", "highlight-verse:color"]))
precondition(progress.gettingStartedRevision == 1)
progress.detectCompletedTasks()
precondition(progress.gettingStartedRevision == 1)
let task = GettingStartedCatalog.all.first { $0.id == "search-text" }!
let beforeToggle = progress.completedStepIds
progress.setTask(task, done: true)
precondition(progress.completedStepIds.isSuperset(of: ["search-text:open", "search-text:query"]))
progress.setTask(task, done: false)
precondition(progress.completedStepIds == beforeToggle)
print("Guide verified \(editions.count) opening chapters, blocked and successful routes, four device profiles and legacy step preservation")

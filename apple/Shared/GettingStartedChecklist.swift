import SwiftUI
import BereanCore
import BereanWorkspace
import BereanReference

/// "Getting Started" checklist (original TasksPanel.tsx): original task and step IDs, auto-detected
/// from native state where possible, otherwise marked by hand. Progress persists as the original's
/// `completedStepIds` (`"<task>:<step>"`) so a later sync keeps both apps in agreement.
struct GettingStartedTask: Identifiable {
    let id: String, title: String, subtitle: String, steps: [String]
}

enum GettingStartedCatalog {
    static let groups: [(label: String, tasks: [GettingStartedTask])] = [
        ("First Steps", [
            .init(id: "open-welcome-note", title: "Read the Getting Started guide", subtitle: "Open the Welcome note Berean created for you on first launch.", steps: ["space", "open"]),
            .init(id: "open-passage", title: "Open a passage", subtitle: "Open the chapter title and choose a book and chapter, or enter a reference like John 3:16.", steps: ["search", "navigate"]),
        ]),
        ("Reading Scripture", [
            .init(id: "change-translation", title: "Choose another text", subtitle: "Open the chapter title and choose a text such as Septuagint or Jubilees.", steps: ["bible", "switch"]),
            .init(id: "enable-strongs", title: "Show Strong's numbers", subtitle: "Try Genesis 1 in KJV + Apocrypha. The numbers appear only in chapters with indexed words.", steps: ["bible", "toggle"]),
            .init(id: "navigate-history", title: "Navigate with reading history", subtitle: "Open another passage in this tab, then go Back and Forward.", steps: ["passages", "history"]),
        ]),
        ("Study Tools", [
            .init(id: "strongs-hover", title: "Look up a Strong's number", subtitle: "Select a number beside a word to see its definition.", steps: ["enable", "hover"]),
            .init(id: "open-lexicon", title: "Open a full lexicon entry", subtitle: "Look up H7225 or G3056 to open its dictionary entry.", steps: ["strongs", "click"]),
            .init(id: "compare-verse", title: "Compare a verse across translations", subtitle: "Try Genesis 1 in KJV and the Septuagint side by side.", steps: ["bible", "compare"]),
            .init(id: "search-text", title: "Search across all texts", subtitle: "Search for “wisdom” and choose All Texts.", steps: ["open", "query"]),
        ]),
        ("Annotation", [
            .init(id: "highlight-verse", title: "Highlight words or phrases", subtitle: "Select words in a verse, then choose Highlight.", steps: ["bible", "color"]),
            .init(id: "verse-note", title: "Attach a note to a verse", subtitle: "Select a verse number and choose Note to write beside that verse.", steps: ["bible", "dot", "create"]),
            .init(id: "general-note", title: "Write a note", subtitle: "Start a note and add a heading or a reference like Psalm 23.", steps: ["create", "write", "table"]),
        ]),
        ("YouTube", [
            .init(id: "youtube-open", title: "Open a YouTube video", subtitle: "Watch study content without leaving Berean.", steps: ["space", "url"]),
            .init(id: "youtube-pip", title: "Use Picture in Picture", subtitle: "Keep a video playing while you study.", steps: ["play", "pip"]),
        ]),
        ("Layout & Organization", [
            .init(id: "right-panel", title: "Open the study panel", subtitle: "Choose Chapter Notes or Cross References while reading a passage.", steps: ["bible", "panel"]),
            .init(id: "floating-tab", title: "Open a tab in a new window", subtitle: "Great for a second display (Mac).", steps: ["open", "float"]),
            .init(id: "session", title: "Create a workspace", subtitle: "Use a separate workspace when you want to keep a study’s tabs together.", steps: ["create", "switch"]),
        ]),
        ("Personalize", [
            .init(id: "open-settings", title: "Explore settings", subtitle: "Fonts, themes, texts, and more.", steps: ["settings", "nav"]),
        ]),
        ("Advanced", [
            .init(id: "adv-strongs-search", title: "Search by Strong's number", subtitle: "Find every occurrence of a Hebrew or Greek root.", steps: ["open", "query"]),
            .init(id: "adv-cross-ref", title: "Browse cross-references", subtitle: "Select a verse and open its cross references to find related passages.", steps: ["bible", "crossrefs"]),
            .init(id: "adv-verse-compare-notes", title: "Compare a verse and take notes side-by-side", subtitle: "Use the study panel inside Compare to annotate while comparing.", steps: ["compare", "note"]),
            .init(id: "adv-vault-sync", title: "Connect your Octarine / Obsidian vault", subtitle: "Not yet available in this version of Berean.", steps: ["settings"]),
        ]),
    ]
    // Legacy and unavailable tasks retain their stored keys. They must not
    // prevent someone from completing the guide on their current device.
    static func supportedGroups(onPhone: Bool, video: Bool) -> [(label: String, tasks: [GettingStartedTask])] {
        var hidden: Set<String> = ["open-welcome-note", "adv-vault-sync", "floating-tab"]
        if onPhone { hidden.insert("adv-verse-compare-notes") }
        if !video { hidden.formUnion(["youtube-open", "youtube-pip"]) }
        return groups.compactMap { group in
            let tasks = group.tasks.filter { !hidden.contains($0.id) }
            return tasks.isEmpty ? nil : (group.label, tasks)
        }
    }

    static var supported: [(label: String, tasks: [GettingStartedTask])] {
        let video: Bool
        if #available(iOS 26, macOS 26, *) { video = true } else { video = false }
        #if os(iOS)
        return supportedGroups(onPhone: true, video: video)
        #else
        return supportedGroups(onPhone: false, video: video)
        #endif
    }

    static var all: [GettingStartedTask] { supported.flatMap(\.tasks) }
    static func keys(_ task: GettingStartedTask) -> [String] { task.steps.map { "\(task.id):\($0)" } }
}

extension AppModel {
    var completedStepIds: Set<String> {
        Set((settingValue("completedStepIds")?.arrayValue ?? []).compactMap { $0.stringValue?.string })
    }

    func setTask(_ task: GettingStartedTask, done: Bool) {
        var ids = completedStepIds
        let keys = GettingStartedCatalog.keys(task)
        if done { ids.formUnion(keys) } else { ids.subtract(keys) }
        saveSetting("completedStepIds", .array(ids.sorted().map { .string(JSString($0)) }))
        gettingStartedRevision += 1
    }

    /// Native detection (the original used per-step detectors on its store).
    func detectCompletedTasks() {
        let tabs = session.allTabs
        let bibles = tabs.filter { $0.tabType == .bible }.map { BibleState($0.state) }
        var done: Set<String> = []
        if !recentPassages.isEmpty { done.insert("open-passage") }
        if bibles.contains(where: { $0.translation != "kjva" }) { done.insert("change-translation") }
        if bibles.contains(where: \.showStrongs) { done.insert("enable-strongs") }
        if canGoBack { done.insert("navigate-history") }
        if tabs.contains(where: { $0.tabType == .lexicon }) { done.formUnion(["open-lexicon", "strongs-hover"]) }
        if bibles.contains(where: \.compareMode) { done.insert("compare-verse") }
        if bibles.contains(where: { $0.compareMode && $0.rightPanelOpen && $0.rightPanelTab == "notes" }) { done.insert("adv-verse-compare-notes") }
        if bibles.contains(where: \.rightPanelOpen) { done.insert("right-panel") }
        let searches = tabs.filter { $0.tabType == .search }.compactMap {
            $0.state["query"]?.stringValue?.string.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
        if !searches.isEmpty { done.insert("search-text") }
        if searches.contains(where: { StrongsId.normalize($0) != nil }) { done.insert("adv-strongs-search") }
        if tabs.contains(where: { $0.tabType == .youtube && $0.state["videoId"]?.stringValue != nil }) { done.insert("youtube-open") }
        if sessions.count > 1 { done.insert("session") }
        // Never load note bodies into the guide or miss older notes beyond a
        // page of recent results. Each query stops at the first matching row.
        if let db = database?.connection {
            func exists(_ sql: String) -> Bool { (try? db.query(sql).isEmpty) == false }
            if exists("SELECT 1 FROM notes WHERE deleted_at IS NULL AND verse_ref IS NOT NULL LIMIT 1") {
                done.insert("verse-note")
            }
            if exists("SELECT 1 FROM notes WHERE deleted_at IS NULL AND type = 'general' AND content <> '' LIMIT 1") {
                done.insert("general-note")
            }
            if exists("SELECT 1 FROM highlights LIMIT 1") { done.insert("highlight-verse") }
        }
        let previous = completedStepIds
        var ids = previous
        for task in GettingStartedCatalog.all where done.contains(task.id) {
            ids.formUnion(GettingStartedCatalog.keys(task))
        }
        guard ids != previous else { return }
        saveSetting("completedStepIds", .array(ids.sorted().map { .string(JSString($0)) }))
        gettingStartedRevision += 1
    }
}

struct GettingStartedChecklist: View {
    var body: some View { GettingStartedGuide(opensChecklist: true) }
}

struct GettingStartedTasks: View {
    @Environment(AppModel.self) private var app
    let resume: () -> Void

    var body: some View {
        let _ = app.gettingStartedRevision
        let completed = app.completedStepIds
        let isDone: (GettingStartedTask) -> Bool = { GettingStartedCatalog.keys($0).allSatisfy(completed.contains) }
        let groups = GettingStartedCatalog.supported
        let tasks = groups.flatMap(\.tasks)
        let done = tasks.count(where: isDone)
        List {
            Section {
                Button(action: resume) {
                    Label("Resume Getting Started", systemImage: "book")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(OptionButtonStyle())
                .accessibilityHint("Read a passage, search, write a note, or choose text and appearance.")
                .accessibilityIdentifier("getting-started-resume")
                VStack(alignment: .leading, spacing: 7) {
                    Text(done == tasks.count ? "All done!" : "\(done) of \(tasks.count) complete").font(.headline)
                    ProgressView(value: Double(done), total: Double(tasks.count)).accessibilityHidden(true)
                    Text("Some steps update automatically. Select a row to change its checkmark.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 6)
            }
            ForEach(groups, id: \.label) { group in
                Section(group.label) {
                    ForEach(group.tasks) { task in
                        taskRow(task, done: isDone(task))
                    }
                }
            }
        }
        .onAppear { app.detectCompletedTasks() }
    }

    private func taskRow(_ task: GettingStartedTask, done: Bool) -> some View {
        let toggle = { app.setTask(task, done: !done) }
        return Button(action: toggle) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(done ? Color.accentColor : Color.secondary)
                    .imageScale(.large).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(task.title).font(.body.weight(.medium))
                    Text(task.subtitle).font(.callout).foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
            }
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        #if os(macOS)
        .optionHover()
        #endif
        .accessibilityValue(done ? "Complete" : "Incomplete")
        .accessibilityIdentifier("getting-started-task-" + task.id)
        .contextMenu {
            Button(done ? "Mark as Not Done" : "Mark as Done",
                   systemImage: done ? "circle" : "checkmark.circle", action: toggle)
        }
        .swipeActions {
            Button(done ? "Not Done" : "Done", action: toggle).tint(done ? .gray : .green)
        }
    }
}

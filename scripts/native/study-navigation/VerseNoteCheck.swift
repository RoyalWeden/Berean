// Mounted editor integration. Include only in a disposable iPhone simulator host.
#if DEBUG && targetEnvironment(simulator)
import UIKit
import BereanNotes

@MainActor
enum VerseNoteCheck {
    static func run(_ app: AppModel, direct: Bool, log: (String) -> Void) async {
        guard let sim = ProcessInfo.processInfo.environment["SIMULATOR_UDID"],
              ProcessInfo.processInfo.arguments.contains("--study-simulator=" + sim),
              Bundle.main.bundleIdentifier == "com.berean.native.ios.dev", let notes = app.notes,
              let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first
        else { log("FAIL simulator or library unavailable"); return }
        func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
        typealias Editor = RichNoteEditorIOS.Coordinator
        func find(_ view: UIView) -> (NoteUITextView, Editor)? {
            if let tv = view as? NoteUITextView, let editor = tv.delegate as? Editor, tv.window === window,
               tv.textStorage.length > 500, tv.contentSize.height > 950, !tv.isHidden { return (tv, editor) }
            for child in view.subviews { if let match = find(child) { return match } }
            return nil
        }
        func editor(_ id: String) async -> (NoteUITextView, Editor)? {
            for _ in 0..<125 {
                if Task.isCancelled { return nil }
                if app.hasMountedNoteEditor(id), find(window) != nil {
                    await pause(500)
                    if let result = find(window) { return result }
                }
                await pause(40)
            }
            return nil
        }
        app.completeOnboarding()
        let before = app.currentSessionId
        app.newSession(named: "Disposable verse editor")
        let session = app.currentSessionId
        guard session != before else { log("FAIL workspace creation"); return }
        var created: String?
        defer {
            app.switchSession(before)
            if app.currentSessionId == before { app.deleteSession(session) }
            if let created { try? notes.delete(created) }
        }
        let content = (1...82).map { "Reading \($0). The first and second chapters." }.joined(separator: "\n\n")
            + "\n\n[Read the next passage](berean://verse/Gen/2/1) and G3056"
        guard let record = try? notes.create(.init(type: "verse", title: "A note on creation", content: content,
                                                    verseRef: "GEN.1.1", textId: "lxx")), !record.existed else {
            log("FAIL refused a missing or previously existing fixture"); return
        }
        let id = record.note.id
        created = id
        let source = VerseNoteVisit(edition: ChapterEdition(book: "GEN", chapter: 1, text: "lxx"),
                                    verse: 1, noteID: id, direct: direct)
        app.openScripture(bookId: "GEN", chapter: 1, textId: "lxx", intent: .currentTab)
        let count = app.session.allTabs.count
        guard let tab = app.activeTab?.id else { log("FAIL no tab"); return }
        await pause(950)
        // Seed the same transient route that Back supplies. Both subsequent
        // departures go through the mounted editor and its actual dismissal.
        app.scriptureHistoryRestore = ScriptureHistoryRestore(tabID: tab, edition: source.edition,
            position: .init(offset: 0, verse: 1), verseNote: source)
        guard let (page, first) = await editor(id) else { log("FAIL initial editor"); return }
        page.selectedRange = NSRange(location: 743, length: 0)
        page.setContentOffset(.init(x: 0, y: 980), animated: false)
        await pause(90)
        guard let position = first.currentNotePosition(), position.offsetY > 500 else { log("FAIL no source position"); return }
        func check(_ label: String, _ coordinator: Editor) {
            let result = coordinator.currentNotePosition()
            if let result, result.selection == position.selection, abs(result.offsetY - position.offsetY) < 2,
               app.activeTab?.id == tab, app.session.allTabs.count == count {
                log("\(label) caret \(result.selection.location) offset \(Int(result.offsetY))")
            } else {
                log("FAIL \(label) position \(result?.selection.location ?? -1) at \(Int(result?.offsetY ?? -1))")
            }
        }
        // Stale links must not commit a dismissal or an invisible history
        // visit. Check both a missing note and a real soft-deleted record.
        guard let retired = try? notes.create(.init(type: "note", title: UUID().uuidString, content: "Retired")),
              !retired.existed else { log("FAIL missing retired-note fixture"); return }
        do { try notes.delete(retired.note.id) }
        catch { log("FAIL trash link fixture"); return }
        let generation = app.navigationGestureGeneration
        for (label, url) in [("MISSING", "berean://note/\(UUID().uuidString)"),
                             ("TRASH", "berean://note/\(retired.note.id)"),
                             ("UNKNOWN", "berean://not-a-destination/id")] {
            first.parent.onLink(URL(string: url)!)
            await pause(1100)
            guard page.window != nil, app.hasMountedNoteEditor(id), app.navigationGestureGeneration == generation,
                  app.activeReaderState?.chapter == 1 else { log("FAIL \(label) dismissed the verse editor"); return }
            check(label, first)
        }
        first.parent.onLink(URL(string: "berean://verse/Gen/2/1")!)
        await pause(1000)
        guard !app.hasMountedNoteEditor(id), let state = app.activeReaderState,
              state.bookId == "GEN", state.translation == "lxx", state.chapter == 2, state.verse == 1,
              app.nextHistoryTitle(forward: false)?.hasPrefix("Verse Note") == true,
              let pill = app.noteReturn, pill.noteId == id else { log("FAIL linked edition or return"); return }
        app.returnToSourceNote(pill)
        guard let (_, second) = await editor(id) else { log("FAIL pill return"); return }
        check("PILL", second)
        second.parent.onLink(URL(string: "berean://lexicon/G3056")!)
        await pause(1000)
        guard app.activeTab?.tabType == .lexicon, !app.hasMountedNoteEditor(id) else { log("FAIL word visit"); return }
        app.goBack()
        app.goForward()
        app.goBack()
        guard let (_, third) = await editor(id) else { log("FAIL word return"); return }
        check("BACK", third)
        // The underlying chapter is itself a valid link. Treat the editor as
        // a real visit even when the two Scripture addresses are identical.
        third.parent.onLink(URL(string: "berean://verse/Gen/1")!)
        await pause(950)
        guard !app.hasMountedNoteEditor(id), app.activeReaderState?.chapter == 1,
              app.nextHistoryTitle(forward: false)?.hasPrefix("Verse Note") == true else {
            log("FAIL same-address departure")
            return
        }
        app.goBack()
        guard let (_, fourth) = await editor(id) else { log("FAIL same-address return"); return }
        check("SAME", fourth)
        fourth.parent.onLink(URL(string: "berean://verse/Gen/2/1?text=kjva")!)
        await pause(1000)
        guard !app.hasMountedNoteEditor(id), app.activeReaderState?.translation == "kjva",
              app.activeTab?.id == tab, app.session.allTabs.count == count,
              (try? notes.one(id))?.content == content else { log("FAIL explicit edition, note contents or tab identity"); return }
        do {
            try notes.delete(id)
            created = nil
        } catch { log("FAIL trash fixture"); return }
        app.goBack()
        await pause(850)
        guard !app.hasMountedNoteEditor(id), app.activeReaderState?.translation == "lxx",
              app.activeReaderState?.chapter == 1 else { log("FAIL deleted note reopened or reader lost"); return }
        log("EDITOR \(direct ? "direct" : "nested") explicit edition, unchanged contents, deleted note fallback")
    }
}
#endif

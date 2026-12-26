// Integration fixture compiled into an isolated debug build only. Never in the app targets.
#if DEBUG
import Foundation
import BereanWorkspace
import BereanReference

@MainActor
enum StudyRouteCheck {
    static func run(_ app: AppModel, log: (String) -> Void) -> String? {
        #if os(macOS)
        guard UserLibrary.directory.lastPathComponent == "BereanNativeQA-codex-study-73",
              Bundle.main.bundleIdentifier == "com.berean.native.mac.dev" else { return nil }
        #elseif targetEnvironment(simulator)
        guard let device = ProcessInfo.processInfo.environment["SIMULATOR_UDID"],
              ProcessInfo.processInfo.arguments.contains("--study-simulator=" + device),
              Bundle.main.bundleIdentifier == "com.berean.native.ios.dev" else { return nil }
        // The matrix tests visit state independently of rendered page previews.
        let capture = app.navigationPageCapture
        app.navigationPageCapture = nil
        defer { app.navigationPageCapture = capture }
        #else
        return nil
        #endif
        guard ProcessInfo.processInfo.arguments.contains("--study-73") else { return nil }
        app.completeOnboarding()
        let initialTab = app.activeTab?.id
        let passage = ResolvedPassage(textId: "kjva", bookId: "JHN", chapter: 1, verse: 1, endVerse: 3, verseGroups: [])
        guard let note = app.newNote(title: "Creation and the Word",
                                    content: "## Reading notes\n\nCompare **John 1:1** with Genesis 1:1.\n\n- G3056\n- H7225\n\n| Passage | Term |\n| --- | --- |\n| John 1:1 | G3056 |\n| Genesis 1:1 | H7225 |",
                                    openEditor: false) else { log("FAIL new note"); return nil }
        let routes: [(String, () -> Void)] = [
            ("passage", { app.visitScripture(passage) }),
            ("LXX", { app.openScripture(bookId:"PSA", chapter:3, verse:2, textId:"lxx") }),
            ("search", { app.openSearch("faith") }),
            ("filtered", { app.openBookSearch("hope", bookId:"ROM", textId:"kjva") }),
            ("lexicon", { app.openLexicon("G3056") }),
            ("words", { app.openLexiconSearch("love") }),
            ("editor", { app.openNote(note) }),
            ("notes", { app.openNotesHome() }),
            ("note search", { app.openNotesSearch("Word") }),
            ("history", { app.openHistory() }),
            ("tags", { app.openTags() }),
            ("calendar", { app.openCalendar() })
        ]
        app.visitScripture(passage, intent:.newTab)
        guard let sibling = app.activeTab else { log("FAIL sibling"); return nil }
        app.openSearch("seed", intent:.newTab)
        guard let target = app.activeTab, target.id != sibling.id else { log("FAIL explicit creation"); return nil }
        app.togglePin(target.id)
        let count = app.session.allTabs.count
        let order = app.orderedTabs.map(\.id)
        var failures = 0, checks = 0
        func expect(_ test: Bool, _ message: @autoclosure () -> String) {
            checks += 1
            if !test {
                failures += 1
                if failures < 20 { log("FAIL " + message()) }
            }
        }
        func place() -> String {
            guard let tab = app.activeTab else { return "none" }
            var place = "\(tab.type) \(AppModel.location(tab))"
            if tab.tabType == .note && tab.state["noteId"]?.stringValue == nil {
                place += " " + (app.notesBrowseOptions[tab.id]?.query ?? "")
            }
            return place
        }
        for (a, first) in routes {
            for (b, second) in routes where a != b {
                first()
                let start = place()
                second()
                let end = place()
                let path = "\(a) → \(b)"
                expect(start != end, "\(path) equal locations \(end)")
                expect(app.activeTab?.id == target.id && app.session.allTabs.count == count, "\(path) left target")
                expect(app.findTab(sibling.id) == sibling, "\(path) changed sibling")
                expect(app.activeTab?.isPinned == true && app.orderedTabs.map(\.id) == order, "\(path) changed pin or order")
                app.goBack()
                expect(place() == start, "\(path) back \(place()) expected \(start)")
                app.goForward()
                expect(place() == end, "\(path) forward \(place()) expected \(end)")
            }
        }
        // The reader can be following John 1:1–3 while My Notes is focused
        // on an independent range. The chapter arrows mutate the same tab.
        app.visitScripture(passage)
        app.setReaderStudyPanelOpen(true)
        app.focusStudyVerse(7, in: target.id, selectedVerses: [7, 9])
        app.update(target.id) { tab in
            var state = BibleState(tab.state)
            state.chapter = 2
            state.verse = nil
            state.endVerse = nil
            tab.state = state.merged(into: tab.state)
        }
        if let state = app.activeReaderState {
            expect(state.chapter == 2 && app.studyVerse(in: target.id, state: state) == nil
                && app.studySelectedVerses(in: target.id, state: state).isEmpty, "next chapter inherited inspector focus")
        } else { expect(false, "next chapter lost the reader") }
        app.focusStudyVerse(5, in: target.id, selectedVerses: [5])
        app.goBack()
        if let state = app.activeReaderState {
            expect(state.chapter == 1 && state.verse == 1 && state.endVerse == 3, "Back lost reader range")
            expect(app.studyVerse(in: target.id, state: state) == 7
                && app.studySelectedVerses(in: target.id, state: state) == [7, 9], "Back lost independent study focus")
        } else { expect(false, "Back lost chapter one") }
        app.goForward()
        if let state = app.activeReaderState {
            expect(state.chapter == 2 && app.studyVerse(in: target.id, state: state) == 5
                && app.studySelectedVerses(in: target.id, state: state) == [5], "Forward lost independent study focus")
        } else { expect(false, "Forward lost chapter two") }
        expect(app.activeTab?.id == target.id && app.session.allTabs.count == count, "extra tab during chapter visits")
        // Opening an inspector match must not lose a query, the actual note
        // identity or a held passage when the same tab becomes an editor.
        app.visitScripture(passage)
        app.setReaderStudyPanelOpen(true)
        app.focusStudyVerse(2, in: target.id, selectedVerses: [2, 4])
        let panel = app.studyPaneState(for: target.id)
        panel.visit.query = "creation"
        panel.visit.allNotes = true
        panel.visit.openedNote = note
        panel.visit.sort = .modified
        #if os(macOS)
        if let reader = app.activeReaderState {
            panel.visit.held = StudyPassage(app, tab: target.id, reader: reader)
        } else {
            expect(false, "failed to open inspector reader")
        }
        #endif
        let original = panel.visit
        #if os(iOS)
        var leaked = false
        app.performAfterStudyDismissal(from: sibling.id) { leaked = true }
        expect(!leaked, "a stale inspector opened on a different tab")
        app.setReaderStudyPanelOpen(false)
        app.performAfterStudyDismissal(from: target.id) { app.openNote(note, intent: .currentTab) }
        #else
        app.openNote(note, intent: .currentTab)
        #endif
        expect(app.activeTab?.tabType == .note && app.studyPaneVisit(in: target.id) == nil, "editor inherited study state")
        panel.visit.query = "late edit to detached panel"
        app.goBack()
        expect(app.activeReaderState?.rightPanelOpen == true, "Back lost inspector")
        expect(app.studyPaneVisit(in: target.id) == original, "Back lost note search or held passage")
        expect(app.studyPaneVisit(in: sibling.id) == nil, "sibling inherited a study query")
        if let state = app.activeReaderState {
            expect(app.studySelectedVerses(in: target.id, state: state) == [2, 4], "Back lost inspector verse focus")
        }
        app.goForward()
        expect(app.activeTab?.tabType == .note && app.studyPaneVisit(in: target.id) == nil, "editor on Forward inherited notes query")
        app.goBack()
        expect(app.studyPaneVisit(in: target.id) == original, "second Back lost opened note")
        app.studyPaneState(for: target.id).visit.query = "another query"
        app.openHistory()
        expect(!app.canGoForward, "branch retained abandoned note")
        app.goBack()
        expect(app.studyPaneVisit(in: target.id)?.query == "another query", "study state on a new branch")
        expect(app.activeTab?.id == target.id && app.session.allTabs.count == count, "extra tab during inspector visits")
        // A calendar is a distinct visit, even when this tab holds a note,
        // a search and more than one calendar page in its Back stack.
        let day = Date(timeIntervalSince1970: 1_795_000_000)
        app.openCalendar()
        app.dailyCalendarPages[target.id] = .week(day)
        app.openNote(note)
        expect(app.dailyCalendarPages[target.id] == nil, "editor inherited calendar page")
        app.goBack()
        expect(app.activeTab?.tabType == .calendar && app.dailyCalendarPages[target.id] == .week(day), "week on Back")
        app.goForward()
        expect(app.dailyCalendarPages[target.id] == nil, "editor on Forward inherited calendar page")
        app.openCalendar()
        app.dailyCalendarPages[target.id] = .timeline(day)
        app.openHistory()
        expect(app.dailyCalendarPages[target.id] == nil, "history inherited timeline")
        app.goBack()
        expect(app.dailyCalendarPages[target.id] == .timeline(day), "timeline on Back")
        app.goBack()
        expect(app.activeTab?.state["noteId"]?.stringValue?.string == note, "intermediate editor on Back")
        app.goBack()
        expect(app.dailyCalendarPages[target.id] == .week(day), "older week overwritten by timeline")
        app.goForward()
        app.goForward()
        expect(app.dailyCalendarPages[target.id] == .timeline(day), "timeline on Forward")
        app.openNotesHome()
        app.notesBrowseOptions[target.id] = .init(dailyDate: day)
        app.openNote(note)
        app.goBack()
        expect(app.notesBrowseOptions[target.id]?.dailyDate == day, "mini calendar lost its month")
        expect(app.activeTab?.id == target.id && app.session.allTabs.count == count, "extra tab during calendar visits")
        app.openNote(note)
        app.visitScripture(passage, fromNote:note, title:"Creation and the Word")
        if let source = app.noteReturn {
            app.returnToSourceNote(source)
            expect(app.activeTab?.state["noteId"]?.stringValue?.string == note && app.canGoForward, "source note return")
            app.goForward()
            expect(app.noteReturn?.noteId == note, "source note on Forward")
        } else { expect(false, "no return to note") }
        app.openSearch("faith")
        app.visitScripture(passage)
        app.openLexicon("G3056")
        app.openNote(note)
        let choices = app.historyChoices(forward:false)
        if choices.count >= 3 {
            app.visitHistoryChoice(choices[2])
            expect(app.activeTab?.tabType == .search, "jump three")
            let old = place()
            app.visitHistoryChoice(choices[1])
            expect(place() == old, "stale menu click")
            if let forward = app.historyChoices(forward:true).last {
                app.visitHistoryChoice(forward)
                expect(app.activeTab?.state["noteId"]?.stringValue?.string == note, "jump forward")
            } else { expect(false, "missing forward choice") }
        } else { expect(false, "history menu short") }
        let gate = UUID()
        app.paneDeparture[gate] = { false }
        let frozen = place()
        app.visitScripture(passage)
        app.goBack()
        app.openTags()
        app.openSearch("please do not overwrite a draft")
        app.openLexicon("G3056")
        app.openNotesHome()
        expect(place() == frozen && app.session.allTabs.count == count, "draft veto")
        app.paneDeparture[gate] = nil
        for kind in AppModel.TabKind.allCases {
            let before = place()
            app.switchTab(target.id, to:kind)
            expect(app.activeTab?.id == target.id && app.activeTab?.isPinned == true, "switch \(kind)")
            app.goBack()
            expect(place() == before, "undo type \(kind)")
        }
        for (label, open) in routes {
            open()
            let origin = place()
            app.visitScripture(passage, intent: .newTab)
            guard let added = app.activeTab, added.id != target.id else { expect(false, "explicit new from \(label)"); continue }
            expect(app.session.allTabs.count == count + 1 && !app.canGoBack, "new tab history \(label)")
            app.close(added.id)
            expect(app.activeTab?.id == target.id && place() == origin, "close returns to \(label)")
        }
        log("MATRIX \(routes.count * (routes.count - 1)) ordered routes \(checks) checks \(failures) failures")
        app.togglePin(target.id)
        app.select(target.id, in:app.findTab(target.id)?.spaceId ?? .notes)
        app.close(sibling.id)
        if let initialTab, let start = app.findTab(initialTab) {
            app.select(start.id, in:start.spaceId)
            app.close(target.id)
        }
        return note
    }
}
#endif

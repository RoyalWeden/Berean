// Integration fixture compiled into an isolated debug build only. Never in the app targets.
#if DEBUG
import Foundation
import BereanWorkspace
import BereanReference
import BereanBible

@MainActor
enum StudyRouteCheck {
    private static func checkSearchScope(_ app: AppModel, expect: (Bool, String) -> Void) {
        typealias Filters = ScriptureChapterScope.Filters
        func selection(_ texts: [String], _ books: [String] = [], _ group: String = "all",
                       focus: String? = nil) -> Filters {
            Filters(texts: texts, books: books, testament: group, focus: focus)
        }
        let listed = availableTexts.map(\.id)
        let all = app.searchBookCatalog(for: listed)
        let catalog = app.searchBookCatalog(for: ["kjv"])
        let expected = listed.flatMap { id in (app.books[id] ?? []).map { "\(id)|\($0.id)" } }
        expect(all.map(\.id) == expected, "catalog or book order differs from the picker")
        expect(!all.isEmpty, "listed books never finished loading")
        expect(!all.contains(where: { $0.textId == "kjv" }), "regular search listed legacy KJV")
        expect(!selection(listed).textChoices.contains(where: { $0.id == "kjv" }), "legacy KJV in the menu")
        expect(selection(["kjv"]).textChoices.filter { $0.id == "kjv" }.count == 1, "missing explicit KJV menu entry")
        expect(catalog.contains { $0.textId == "kjv" && $0.book.id == "JHN" }, "missing explicit KJV catalog")
        for (editions, group, issue) in [
            (["lxx"], "NT", ScriptureScopeConflict.group as ScriptureScopeConflict?),
            (["didache_hoole"], "NT", .group), (["kjv"], "Apocrypha", .group),
            (["kjv"], "NT", nil), (["kjva"], "OT", nil), (["kjva"], "Apocrypha", nil),
            (["kjva", "lxx"], "NT", nil)
        ] {
            expect(selection(editions, [], group).conflict(in: catalog) == issue, "group \(editions) \(group)")
        }
        expect(selection(["lxx"], ["JHN"]).conflict(in: catalog) == .books, "book conflict")
        expect(selection(["kjva", "lxx"], ["JHN"], focus: "lxx").conflict(in: catalog) == .edition, "edition conflict")
        expect(selection(["kjva", "lxx"], [], "NT", focus: "lxx").conflict(in: catalog) == .edition, "focused group conflict")
        expect(selection(["lxx"], ["JHN", "GEN"]).conflict(in: catalog) == nil, "partial scope isn't empty")
        expect(selection(["lxx"], [], "NT").conflict(in: []) == nil, "reported conflict while loading")
        var text = "lxx"
        for (books, source, book) in [(["GEN"], "lxx", "GEN"), (["GEN", "JHN"], "lxx", ""),
                                      (["JHN"], "kjva", "JHN"), ([], "kjva", ""), (["GEN"], "kjva", "GEN")] {
            let next = selection(listed, books).chapterStart(in: all, preferring: text, chapter: nil)
            expect(next.text == source && next.book == book, "chapter start for \(books)")
            text = next.text
        }
        let legacy = selection(["kjv"], ["JHN"]).chapterStart(in: catalog, preferring: "kjva", chapter: nil)
        expect(legacy.text == "kjv" && legacy.book == "JHN", "explicit KJV chapter selection")
        let chapter = ScriptureChapterScope(textId: "kjva", bookId: "JHN", chapter: 1)
        let start = selection(listed).chapterStart(in: all, preferring: "lxx", chapter: chapter)
        expect(start.text == "kjva" && start.book == "JHN", "chapter has priority after a saved search")
    }

    /// Test the actual history/selection model. The dashed selection and the live
    /// word lookup deliberately start in different editions.
    private static func checkCompareFocus(_ app: AppModel, in tab: String, expect: (Bool, String) -> Void) {
        app.openScripture(bookId: "PSA", chapter: 3, textId: "kjva", intent: .currentTab)
        app.setReaderCompareMode(true)
        guard let anchor = app.activeReaderState else { expect(false, "missing Compare test reader"); return }
        let initial = CompareViewports.repairColumnIDs(in: ["kjva", "lxx", "kjv"].enumerated().map {
            CompareColumn(id: $0.offset, text: $0.element, anchor: anchor).record
        })
        func install(_ records: [JSObject]) {
            app.update(tab, retainingStudyColumn: true) { $0.state["compareColumns"] = .array(records.map(JSValue.object)) }
        }
        install(initial)
        func remount(first: Bool = false) {
            guard let reader = app.activeTab, reader.id == tab,
                  let state = app.activeReaderState else { expect(false, "lost Compare reader"); return }
            let columns = CompareColumn.resolved(in: reader.state)
            guard let primary = columns.first(where: { $0.text == "kjva" }) else { expect(false, "missing primary"); return }
            let target = CompareSelectedPassage(column: primary.id, destination: primary.historyKey, edition: ChapterEdition(state))
            var selection = ReaderVerseSelection()
            selection.replace(scope: target.scope, verses: [3, 5], focus: 5, ordered: Array(1...8))
            let snapshot = CompareSelectionSnapshot(passage: CompareColumn.passageKey(state, columns),
                readerVerse: state.verse, readerSelection: [], readerSavedSelection: nil,
                manualSavedSelection: nil, target: target, selection: selection)
            if !first { app.compareSelections[tab] = snapshot }
            app.rememberCompareSelection(snapshot, in: tab, userInitiated: first)
        }
        remount(first: true)
        guard let original = app.activeTab else { expect(false, "missing Compare tab"); return }
        let key = StudyPanelSlots.lexiconKey(in: original.state)
        app.clearLexiconEntry(in: tab, key: key)
        let first = StudyPassage(app, tab: tab, reader: anchor)
        app.openStudyWord("H3068", verse: 3, from: first, slot: key)
        let firstLookup = app.studyLookupID(in: tab, state: anchor)
        let second = StudyPassage(app, tab: tab, reader: anchor)
        expect(second.words == [3, 5] && second.verse == 3 && firstLookup != nil, "Words lost its first occurrence")
        app.goBackInLexicon(tabId: tab, key: key)
        app.openStudyWord("H3068", verse: 5, from: first, slot: key)
        expect(app.activeTab?.state[key] == nil, "outdated Words list claimed the next lookup")
        app.openStudyWord("H3068", verse: 4, from: second, slot: key)
        expect(app.activeTab?.state[key] == nil, "Words accepted a verse outside the selection")
        app.openStudyWord("H3068", verse: 5, from: second, slot: key)
        expect(app.studyVerse(in: tab, state: anchor) == 5 && app.studySelectedVerses(in: tab, state: anchor) == [3, 5]
               && app.studyLookupID(in: tab, state: anchor) != firstLookup, "Words conflated two occurrences")
        app.goBackInLexicon(tabId: tab, key: key)
        func openGreek() {
            guard let state = app.activeTab?.state,
                  let column = CompareColumn.resolved(in: state).first(where: { $0.text == "lxx" }),
                  let identity = column.selectionBookmarkColumn else { expect(false, "missing Greek source"); return }
            app.inspectStrongs("G2962", in: tab, textId: "lxx", bookId: "PSA", chapter: 3,
                              verse: 1, comparisonSelection: [1], column: identity)
        }
        openGreek()
        app.navigateLexicon("G5101", in: tab)
        let lookup = app.studyLookupID(in: tab, state: anchor)
        func assertSurvives(_ operation: String) {
            let live = StudyPassage(app, tab: tab, reader: anchor)
            expect(live.text == "lxx" && live.chapter == 3 && live.verse == 1 && live.words == [1],
                   "\(operation) lost the focused Greek verse")
            expect(lookup != nil && app.studyLookupID(in: tab, state: anchor) == lookup,
                   "\(operation) replaced the current lookup")
            expect(app.activeTab?.state[key]?.stringValue?.string == "G5101", "\(operation) lost the definition")
            expect(app.compareSelections[tab]?.selection.verses == [3, 5], "\(operation) disturbed the selection")
        }
        var swapped = [initial[1], initial[0], initial[2]]
        install(swapped)
        remount()
        assertSurvives("reorder")
        swapped[0]["nativePinnedPassage"] = .bool(true)
        install(swapped)
        remount()
        assertSurvives("pin")
        swapped[2]["chapter"] = .number(4)
        install(swapped)
        remount()
        assertSurvives("step sibling")
        swapped.removeLast()
        install(swapped)
        remount()
        assertSurvives("remove sibling")
        swapped[0]["chapter"] = .number(4)
        install(swapped)
        remount()
        let after = StudyPassage(app, tab: tab, reader: anchor)
        expect(after.text == "kjva" && after.words == [3, 5], "changing source kept its old study verse")
        expect(app.activeTab?.state[key] == nil && !app.canGoBackInLexicon(tabId: tab, key: key),
               "changing source left the old definition or panel history")
        app.goBack()
        assertSurvives("Back to original source")
        app.goBackInLexicon(tabId: tab, key: key)
        expect(app.activeTab?.state[key]?.stringValue?.string == "G2962", "Back failed to restore Greek word trail")
        app.goForward()
        expect(app.activeTab?.state[key] == nil, "Forward revived the old definition")
        // Duplicate destinations have distinct identities. The other copy is
        // not a substitute for the column that owned the lookup.
        let duplicate = CompareViewports.repairColumnIDs(in: [initial[0], initial[1], initial[1]])
        install(duplicate)
        remount()
        // Repair replaces *both* duplicate IDs. A callback rendered before
        // that repair must not claim one of their newly allocated identities.
        app.inspectStrongs("G5101", in: tab, textId: "lxx", bookId: "PSA", chapter: 3, verse: 1,
                           comparisonSelection: [1], column: CompareColumn.resolved(in: original.state)[1].selectionBookmarkColumn)
        expect(app.activeTab?.state[key] == nil, "stale column callback changed the word")
        openGreek()
        install([duplicate[2], duplicate[0], duplicate[1]])
        remount()
        expect(app.studyEdition(in: tab, state: anchor).text == "lxx", "duplicate reorder lost the original")
        install([duplicate[2], duplicate[0]])
        remount()
        expect(app.activeTab?.state[key] == nil && app.studyEdition(in: tab, state: anchor).text == "kjva",
               "a different copy of the same passage claimed the old word")
        install(initial)
        remount()
        openGreek()
        if let snapshot = app.compareSelections[tab] {
            app.rememberCompareSelection(snapshot, in: tab, userInitiated: false,
                containsStudyRows: { _, _, _ in false })
            expect(app.activeTab?.state[key] == nil && app.studyEdition(in: tab, state: anchor).text == "kjva",
                   "missing aligned rows retained an unavailable definition")
        }
        #if os(macOS)
        openGreek()
        let held = StudyPassage(app, tab: tab, reader: anchor)
        app.studyPaneState(for: tab).visit.held = held
        install([initial[0], initial[2]])
        remount()
        app.setReaderCompareMode(false)
        expect(app.studyPaneVisit(in: tab)?.held == held && app.activeTab?.state[key]?.stringValue?.string == "G2962",
               "removing a column or leaving Compare changed a held definition")
        app.goBackInLexicon(tabId: tab, key: key)
        guard let reader = app.activeReaderState else { expect(false, "no live reader after leaving Compare"); return }
        let live = StudyPassage(app, tab: tab, reader: reader)
        let visible = ChapterEdition(reader)
        for tool in InspectorTool.allCases {
            let preview = app.studyPreviewIfNeeded(tool, in: tab, source: visible, verse: 2,
                                                    selected: [2, 4], word: tool == .lexicon ? "H3068" : nil)
            expect(preview?.visit == app.navigationGestureVisit && preview?.source == visible &&
                   preview?.selected == [2, 4] && preview?.tool == tool, "missing reader preview for \(tool)")
            if tool == .lexicon {
                expect(preview?.word?.number == "H3068" && preview?.word?.verse == 2, "first preview missed the word")
            }
            app.showPassageStudy(tool, in: tab, source: visible, verse: 2, selected: [2, 4])
            expect(app.studyPaneVisit(in: tab)?.held == held && StudyPassage(app, tab: tab, reader: reader) == live,
                   "late study action changed Hold or the underlying focus")
        }
        app.inspectStrongs("H3068", in: tab, textId: visible.text, bookId: visible.book,
                           chapter: visible.chapter, verse: 2, readerSelection: [2])
        expect(app.activeTab?.state[key] == nil, "reader lookup replaced held Words")
        app.openStudyWord("G5101", verse: 1, from: held, slot: key)
        expect(app.activeTab?.state[key]?.stringValue?.string == "G5101" &&
               StudyPassage(app, tab: tab, reader: reader) == live,
               "held Words link changed the live reader")
        app.resumeStudyFollowing(live, displaying: held)
        expect(app.activeTab?.state[key] == nil && app.studyPaneVisit(in: tab)?.held == nil &&
               !app.canGoBackInLexicon(tabId: tab, key: key), "Follow left a definition from the held passage")
        expect(app.studyPreviewIfNeeded(.lexicon, in: tab, source: visible, verse: 2, selected: [2]) == nil,
               "unheld reader intercepted an ordinary word")
        app.openStudyWord("G5101", verse: 1, from: held, slot: key)
        expect(app.activeTab?.state[key] == nil, "old held word wrote after Follow")
        #else
        app.setReaderCompareMode(false)
        #endif
        app.clearLexiconEntry(in: tab, key: key)
    }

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
        checkSearchScope(app) { expect($0, $1) }
        var document = BereanWorkspace.Tab(id: "fixture", spaceId: .notes, type: "note", title: "**Light**")
        document.state["noteId"] = .string("example")
        expect(document.navigationLabel == "Light" && document.title == "**Light**", "formatted title changed the source")
        document.state["noteId"] = .null
        document.state["listFolderId"] = .string("example")
        expect(document.navigationLabel == "**Light**", "interpreted a literal folder name as markup")
        var queryTab = target
        queryTab.title = "Search"
        queryTab.state["query"] = .string("**Light**")
        expect(queryTab.navigationLabel == "Search: **Light**", "rendered literal search punctuation as markup")

        let plainLink = DeepLink.parse("berean://verse/Gen/1/1", hermas: app.hermasEdition)
        for edition in ["lxx", "kjva"] {
            let result = app.noteAttachment(plainLink, in: edition)
            expect(result?.bookId == "GEN" && result?.verse == 1 && result?.textId == edition, "lost note edition \(edition)")
            let explicit = edition == "lxx" ? "kjva" : "lxx"
            let link = DeepLink.parse("berean://verse/Genesis/1/1-5?text=" + explicit, hermas: app.hermasEdition)
            let range = app.noteAttachment(link, in: edition)
            expect(range?.textId == explicit && range?.verse == 1 && range?.endVerse == 5, "lost explicit range \(explicit)")
        }
        expect(app.noteAttachment(.verse(bookId: "GEN", chapter: 1, verse: 1, play: true), in: "lxx") == nil,
               "note attachment consumed a playback link")
        expect(app.noteAttachment(.verse(bookId: "GEN", chapter: 1, textId: "missing"), in: "lxx") == nil,
               "unknown explicit edition silently fell back")
        let beforePlan = app.activeTab
        func ready(_ route: DeepLinkRoute?) -> Bool {
            if case .ready = app.prepareBereanLink(route) { return true }
            return false
        }
        expect(!ready(.note(id: UUID().uuidString)), "missing note accepted")
        expect(!ready(.session(id: UUID().uuidString)), "missing workspace accepted")
        expect(!ready(.verse(bookId: "GEN", chapter: 1, textId: "missing")), "missing edition accepted")
        expect(!ready(.video(id: "unused", startTime: 1e300)), "unrepresentable video start time accepted")
        expect(!ready(nil) && !ready(.share), "unknown or unsupported link accepted")
        expect(ready(.note(id: note)) && ready(.verse(bookId: "GEN", chapter: 1)) &&
               ready(.lexicon(strongsNum: "G3056")) && ready(.video(id: "unused", startTime: 0.525)),
               "valid local link not ready")
        expect(app.activeTab == beforePlan, "preparing a link changed the active tab")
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
        // A non-primary Compare column owns its notes, Strong's words and references.
        // The test deliberately leaves the anchor reader on a different edition.
        app.openScripture(bookId: "PSA", chapter: 3, verse: 1, textId: "lxx", intent: .currentTab)
        app.setReaderCompareMode(true)
        app.update(target.id, recordHistory: false) { tab in
            let base = BibleState(tab.state)
            tab.state["compareColumns"] = .array([
                .object(CompareColumn(id: 0, text: "lxx", anchor: base).record),
                .object(CompareColumn(id: 1, text: "kjva", anchor: base).record)
            ])
        }
        if let visit = app.activeTab, let state = app.activeReaderState {
            let columns = CompareColumn.resolved(in: visit.state)
            let source = ChapterEdition(book: "PSA", chapter: 3, text: "kjva")
            guard let column = columns.last, column.text == source.text else {
                log("FAIL missing KJVA column")
                return nil
            }
            let picked = CompareSelectedPassage(column: column.id, destination: column.historyKey, edition: source)
            var selection = ReaderVerseSelection()
            selection.replace(scope: picked.scope, verses: [3, 5], focus: 5, ordered: Array(1...8))
            let location = CompareColumn.passageKey(state, columns)
            let snapshot = CompareSelectionSnapshot(passage: location, readerVerse: state.verse,
                readerSelection: [1], readerSavedSelection: visit.state["nativeSelectedVerses"],
                manualSavedSelection: nil, target: picked, selection: selection)
            app.rememberCompareSelection(snapshot, in: target.id, userInitiated: true)
            let expected = StudyPassage(app, tab: target.id, reader: state)
            expect(expected.text == "kjva" && expected.chapter == 3 && expected.book == "PSA"
                && expected.verse == 5 && expected.words == [3, 5], "Compare followed the wrong edition")
            let lexiconKey = StudyPanelSlots.lexiconKey(in: visit.state)
            for row in [2, 4, 2] {
                app.inspectStrongs("G2962", in: target.id, textId: "lxx", bookId: "PSA", chapter: 3,
                                   verse: row, comparisonSelection: [row])
                let focus = StudyPassage(app, tab: target.id, reader: state)
                expect(focus.text == "lxx" && focus.verse == row && focus.words == [row],
                       "Greek lookup followed the Hebrew selection")
                expect(app.studyLookupID(in: target.id, state: state) != nil &&
                       app.activeTab?.state[lexiconKey]?.stringValue?.string == "G2962",
                       "same number in a different row was treated as an old lookup")
                expect(app.compareSelections[target.id] == snapshot && app.session.allTabs.count == count,
                       "word lookup changed the selected verses or opened a tab")
            }
            app.goBackInLexicon(tabId: target.id, key: lexiconKey)
            expect(app.activeTab?.state[lexiconKey] == nil && app.studyStrongsVerses(in: target.id, state: state) == [2],
                   "lexicon Back did not show words for the Greek row")
            app.inspectStrongs("H3068", in: target.id, textId: "kjva", bookId: "PSA", chapter: 3,
                               verse: 3, comparisonSelection: [3, 5])
            expect(app.studyEdition(in: target.id, state: state) == source &&
                   app.studyStrongsVerses(in: target.id, state: state) == [3, 5],
                   "inline lookup discarded other verses in its selection")
            let study = app.studyPaneState(for: target.id)
            study.visit.query = "stale note search"
            study.visit.allNotes = true
            study.visit.openedNote = note
            for tool in [InspectorTool.notes, .lexicon, .crossrefs] {
                app.showPassageStudy(tool, in: target.id, source: source, verse: 5, selected: [3, 5])
                if let now = app.activeReaderState, let current = app.activeTab {
                    expect(now.compareMode && now.rightPanelOpen && now.translation == "lxx"
                        && current.state["compareColumns"] == visit.state["compareColumns"], "\(tool) rewrote Compare")
                    expect(current.state["rightPanelTab"]?.stringValue?.string == tool.rawValue
                        && StudyPassage(app, tab: target.id, reader: now) == expected, "\(tool) lost column focus")
                } else { expect(false, "\(tool) replaced the reader") }
            }
            expect(!study.visit.allNotes && study.visit.query.isEmpty && study.visit.openedNote == nil,
                   "explicit Verse Notes reopened an unrelated search")
            app.openNote(note, fromList: target.id, intent: .currentTab)
            app.goBack()
            if let restored = app.activeReaderState {
                expect(restored.compareMode && restored.translation == "lxx"
                    && StudyPassage(app, tab: target.id, reader: restored) == expected
                    && app.compareSelections[target.id] == snapshot, "Back lost the Compare edition or selection")
            } else { expect(false, "Back did not return to Compare") }
            app.focusStudyVerse(3, in: target.id, selectedVerses: [3], source: source)
            app.rememberCompareSelection(snapshot, in: target.id, userInitiated: false)
            expect(app.studySelectedVerses(in: target.id, state: state) == [3], "reattachment broadened a deliberate study scope")
            let empty = CompareSelectionSnapshot(passage: location, readerVerse: state.verse, readerSelection: [1],
                readerSavedSelection: nil, manualSavedSelection: nil, target: nil, selection: ReaderVerseSelection())
            app.rememberCompareSelection(empty, in: target.id, userInitiated: true)
            let cleared = StudyPassage(app, tab: target.id, reader: state)
            expect(cleared.text == "lxx" && cleared.words.isEmpty, "clearing Compare left a stale passage")
            app.setReaderCompareMode(false)
            app.visitScripture(passage)
            app.rememberCompareSelection(snapshot, in: target.id, userInitiated: true)
            if let now = app.activeReaderState {
                let after = StudyPassage(app, tab: target.id, reader: now)
                expect(after.book == "JHN" && after.words == [1, 2, 3], "late Compare update stole a different reader")
            } else { expect(false, "missing new reader after Compare") }
            expect(app.activeTab?.id == target.id && app.session.allTabs.count == count, "extra tab during Compare study")
        } else { expect(false, "missing Compare reader") }
        checkCompareFocus(app, in: target.id) { expect($0, $1) }
        // Panel Back belongs to the visit which opened the word. Reusing a
        // reader tab for Notes or a second word study must not share the trail.
        app.visitScripture(passage, intent: .currentTab)
        if let reader = app.activeTab {
            let key = StudyPanelSlots.lexiconKey(in: reader.state)
            func entry() -> String? { app.activeTab?.state[key]?.stringValue?.string }
            app.clearLexiconEntry(in: target.id, key: key)
            app.inspectStrongs("G3056", in: target.id, textId: "kjva", bookId: "JHN", chapter: 2,
                               verse: 1, readerSelection: [1])
            expect(entry() == nil, "stale word from another chapter")
            app.inspectStrongs("G3056", in: target.id, textId: "kjva", bookId: "JHN", chapter: 1,
                               verse: 1, readerSelection: [1, 2, 3])
            let clicked = StudyPassage(app, tab: target.id, reader: BibleState(reader.state))
            expect(clicked.verse == 1 && clicked.words == [1, 2, 3], "reader lookup lost its range")
            app.navigateLexicon("G3004", in: target.id)
            app.openNote(note, fromList: target.id, intent: .currentTab)
            expect(!app.canGoBackInLexicon(tabId: target.id, key: key), "editor retained the reader's word trail")
            app.openScripture(bookId: "GEN", chapter: 1, verse: 1, textId: "kjva", intent: .currentTab)
            app.inspectStrongs("H430", in: target.id, textId: "kjva", bookId: "GEN", chapter: 1, verse: 1)
            app.navigateLexicon("H433", in: target.id)
            app.goBack()
            app.goBack()
            expect(entry() == "G3004", "tab Back lost the Greek definition")
            app.goBackInLexicon(tabId: target.id, key: key)
            expect(entry() == "G3056", "panel Back crossed into another visit")
            app.goBackInLexicon(tabId: target.id, key: key)
            expect(entry() == nil && !app.canGoBackInLexicon(tabId: target.id, key: key), "Words list crossed visits")
            app.goForward()
            app.goForward()
            expect(entry() == "H433", "tab Forward lost the Hebrew definition")
            app.goBackInLexicon(tabId: target.id, key: key)
            expect(entry() == "H430", "panel Back lost Hebrew history on Forward")
            #if os(macOS)
            let secondary: JSString = "rightPanelLexiconEntryB"
            app.navigateLexicon("H433", in: target.id)
            func moveWords(_ second: Bool) {
                app.changeStudyLayout(in: target.id) { state in
                    var slots = StudyPanelSlots(state)
                    slots.move(.lexicon, toSecondary: second)
                    slots.write(to: &state)
                }
            }
            func layout(_ preset: ScriptureLayout) {
                app.changeStudyLayout(in: target.id) { state in
                    let target = ScripturePresentation(preset: preset, current: ScripturePresentation(state))
                    target.apply(to: &state)
                }
            }
            moveWords(true)
            expect(entry() == nil && app.activeTab?.state[secondary]?.stringValue?.string == "H433",
                   "split lost the current definition")
            expect(app.canGoBackInLexicon(tabId: target.id, key: secondary) &&
                   !app.canGoBackInLexicon(tabId: target.id, key: key), "split left word trail in old pane")
            app.goBackInLexicon(tabId: target.id, key: key)
            app.goBackInLexicon(tabId: target.id, key: secondary)
            expect(app.activeTab?.state[secondary]?.stringValue?.string == "H430", "split lost panel Back")
            layout(.studyGrid)
            expect(entry() == "H430" && app.lexiconBackReturnsToVerses(tabId: target.id, key: key),
                   "dedicated layout lost split lookup")
            app.navigateLexicon("H433", in: target.id)
            if let state = app.activeReaderState {
                for preset in ScriptureLayout.allCases {
                    layout(preset)
                    let chapter = ChapterEdition(state)
                    for tool in InspectorTool.allCases {
                        let expected = switch tool {
                        case .notes: !preset.showsNotes
                        case .lexicon: !preset.showsLexicon
                        case .crossrefs: !preset.showsReferences
                        }
                        let preview = app.studyPreviewIfNeeded(tool, in: target.id, source: chapter,
                                                               verse: 1, selected: [1])
                        expect((preview != nil) == expected, "\(preset) handled \(tool) incorrectly")
                    }
                }
            }
            layout(.standard)
            expect(app.activeTab?.state[secondary]?.stringValue?.string == "H433",
                   "split did not receive updated definition from dedicated layout")
            moveWords(false)
            app.goBackInLexicon(tabId: target.id, key: key)
            expect(entry() == "H430" && !app.canGoBackInLexicon(tabId: target.id, key: secondary),
                   "moving Words home lost history or left a stale trail")
            moveWords(true)
            app.navigateLexicon("H433", in: target.id)
            if let state = app.activeReaderState {
                let source = StudyPassage(app, tab: target.id, reader: state)
                app.studyPaneState(for: target.id).visit.held = source
                app.openScripture(bookId: "PSA", chapter: 3, textId: "kjva", intent: .currentTab)
                func checkSplit(_ phase: String, word: String) {
                    guard let current = app.activeTab else { expect(false, "lost tab"); return }
                    expect(current.id == target.id && StudyPanelSlots.lexiconKey(in: current.state) == secondary,
                           "\(phase) lost the Words pane")
                    expect(current.state[secondary]?.stringValue?.string == word &&
                           app.studyPaneVisit(in: target.id)?.held == source, "\(phase) lost the held word")
                }
                checkSplit("Go To", word: "H433")
                app.goBackInLexicon(tabId: target.id, key: secondary)
                checkSplit("Words Back", word: "H430")
                app.goBack()
                checkSplit("Back", word: "H433")
                app.goForward()
                checkSplit("Forward", word: "H430")
                if let visible = app.activeReaderState {
                    app.resumeStudyFollowing(StudyPassage(app, tab: target.id, reader: visible), displaying: source)
                }
                moveWords(false)
            }
            #endif
            app.visitScripture(passage, intent: .currentTab)
            app.inspectStrongs("G3056", in: target.id, textId: "kjva", bookId: "JHN", chapter: 1,
                               verse: 1, readerSelection: [1, 2, 3])
            app.navigateLexicon("G3004", in: target.id)
            app.openScripture(bookId: "GEN", chapter: 5, textId: "kjva", intent: .currentTab)
            expect(entry() == nil && !app.canGoBackInLexicon(tabId: target.id, key: key),
                   "Follow carried a Greek definition to another chapter")
            app.goBack()
            expect(entry() == "G3004" && app.canGoBackInLexicon(tabId: target.id, key: key),
                   "Back lost the followed definition")
            app.goForward()
            expect(entry() == nil && !app.canGoBackInLexicon(tabId: target.id, key: key),
                   "Forward revived a followed definition after changing chapters")
            expect(app.session.allTabs.count == count && app.activeTab?.id == target.id, "panel traversal changed tabs")
        }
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
        let scope = "kjva|JHN|1|2|[2, 4]"
        let chapterRefs = scope + "|true|notes"
        panel.visit.references.source = "notes"
        panel.visit.references.chapterScope = scope
        panel.visit.references.set(true, verses: [2, 4], scope: chapterRefs)
        panel.visit.references.mark(.verse(4), scope: chapterRefs)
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
        panel.visit.references.source = "classic"
        panel.visit.references.chapterScope = nil
        panel.visit.references.set(false, verses: [4], scope: chapterRefs)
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
        let restored = app.studyPaneState(for: target.id).visit.references
        expect(restored.source == "notes" && restored.chapterScope == scope, "Back lost the chapter reference source")
        expect(restored.destination(in: chapterRefs) == .verse(4) &&
               restored.mode(for: 4, scope: chapterRefs, first: nil, count: 3) == .open,
               "reference visit shared mutable groups with a detached panel")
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
        // A blocked save must leave the previous editor, tab order and
        // workspace intact. Exercise keyboard, shelf, dock and batch actions.
        let workspace = app.currentSessionId
        app.newSession(named: "Navigation guard target")
        let otherWorkspace = app.currentSessionId
        guard workspace != otherWorkspace, let otherTab = app.activeTab else {
            log("FAIL no independent workspace for blocked departures")
            return nil
        }
        app.switchSession(workspace)
        let gate = UUID()
        app.paneDeparture[gate] = { false }
        let frozen = place()
        let protectedID = app.activeTab?.id
        let beforeGuard = app.orderedTabs.map(\.id)
        let generation = app.navigationGestureGeneration
        let archivedCount = app.archivedGroups.count
        let activeSpace = app.activeSpace
        let beforeSessions = app.sessions.map(\.id)
        func unchangedAfter(_ operation: String) {
            expect(app.currentSessionId == workspace && app.activeSpace == activeSpace &&
                   app.activeTab?.id == protectedID && app.navigationGestureGeneration == generation &&
                   app.orderedTabs.map(\.id) == beforeGuard && app.sessions.map(\.id) == beforeSessions &&
                   app.archivedGroups.count == archivedCount && place() == frozen, "blocked departure changed \(operation)")
        }
        app.selectNextTab(1)
        unchangedAfter("keyboard tab")
        let delta = beforeGuard.first == protectedID ? 1 : -1
        expect(!app.stepTab(delta), "dock reported a blocked move")
        unchangedAfter("dock")
        guard let neighbor = beforeGuard.first(where: { $0 != protectedID }) else { log("FAIL missing neighbor"); return nil }
        expect(!app.requestTab(neighbor), "shelf reported a blocked move")
        unchangedAfter("shelf")
        app.requestSpace(activeSpace == .notes ? .scripture : .notes)
        unchangedAfter("space")
        expect(!app.openWorkspaceTab(.init(workspaceID: otherWorkspace, workspaceName: "other", tab: otherTab)),
               "opened a blocked workspace match")
        unchangedAfter("matched workspace tab")
        app.newWorkspace()
        unchangedAfter("new workspace")
        if let item = app.currentWorkspace {
            app.duplicate(item)
            unchangedAfter("workspace duplicate")
        }
        if let active = protectedID {
            app.duplicate(active)
            unchangedAfter("duplicate")
            expect(app.moveTabs([active, neighbor], toSession: otherWorkspace) == 0, "reported moving protected batch")
            unchangedAfter("move")
            expect(app.archive([neighbor, active]) == nil, "reported archiving protected batch")
            unchangedAfter("archive")
            app.closeOthers(neighbor)
            unchangedAfter("close others")
            app.close(active)
            unchangedAfter("close")
        }
        expect(!app.deleteSession(workspace), "deleted protected workspace")
        unchangedAfter("workspace removal")
        app.visitScripture(passage)
        app.goBack()
        app.openTags()
        app.openSearch("please do not overwrite a draft")
        app.openLexicon("G3056")
        app.openNotesHome()
        expect(place() == frozen && app.session.allTabs.count == count, "draft veto")
        app.paneDeparture[gate] = nil
        expect(app.stepTab(delta), "dock stayed blocked after successful save")
        expect(app.requestTab(target.id), "shelf stayed blocked after successful save")
        expect(app.switchSession(otherWorkspace), "workspace stayed blocked after successful save")
        app.switchSession(workspace)
        app.deleteSession(otherWorkspace)
        expect(app.activeTab?.id == target.id && app.orderedTabs.map(\.id) == beforeGuard,
               "approved departure and return lost source or order")
        for kind in AppModel.TabKind.allCases {
            let before = place()
            app.switchTab(target.id, to:kind)
            expect(app.activeTab?.id == target.id && app.activeTab?.isPinned == true, "switch \(kind)")
            app.goBack()
            expect(place() == before, "undo type \(kind)")
        }
        // Warm multiple return paths per scratch tab. The live sibling must
        // survive memory pressure, closing other tabs and deleting a workspace.
        func warmVisits(_ id: String, count: Int) {
            for index in 0..<count {
                let text = "QA-\(index)"
                let location = NotesFolderScrollContext(location: text, sort: "modified", grouping: "none",
                                                        layout: "list", type: "all", status: "")
                var options = NotesHomeView.BrowseOptions()
                options.query = text
                let key = NotesHomeView.SearchPosition(folder: nil, options: options, sort: "modified")
                app.notesSearchOffsets[id, default: [:]][key] = CGFloat(index)
                app.notesSearchReturnRows[id, default: [:]][key] = text
                app.notesFolderPositions[id, default: [:]][location] = text
                app.lexiconSearchPositions[id, default: [:]][.init(query: text, lang: "all")] = CGFloat(index)
                app.lexiconScrollOffsets[id, default: [:]][text] = CGFloat(index)
                app.compareScrollOffsets[id, default: [:]][text] = CGFloat(index)
                app.scriptureReadingPositions[id, default: [:]][text] = ScriptureReadingPosition(offset: CGFloat(index), verse: 3)
            }
            app.lexiconSearches[id] = ("word", "all")
            app.notesBrowseOptions[id] = NotesHomeView.BrowseOptions()
            app.historyBrowseOptions[id] = HistoryView.BrowseOptions()
            app.historyReturnRows[id] = "row"
        }
        func visitCount(_ id: String) -> Int {
            let totals = [app.notesSearchOffsets[id]?.count, app.notesSearchReturnRows[id]?.count,
                          app.notesFolderPositions[id]?.count, app.lexiconSearchPositions[id]?.count,
                          app.lexiconScrollOffsets[id]?.count, app.compareScrollOffsets[id]?.count,
                          app.scriptureReadingPositions[id]?.count]
            let flags = [app.lexiconSearches[id] != nil, app.notesBrowseOptions[id] != nil,
                         app.historyBrowseOptions[id] != nil, app.historyReturnRows[id] != nil]
            return totals.compactMap { $0 }.reduce(0, +) + flags.filter { $0 }.count
        }
        warmVisits(sibling.id, count: 2)
        let survivingVisits = visitCount(sibling.id)
        app.releaseInactiveCaches()
        expect(survivingVisits == 18 && visitCount(sibling.id) == survivingVisits,
               "memory trim lost a live tab's return state")
        for (label, open) in routes {
            open()
            let origin = place()
            app.visitScripture(passage, intent: .newTab)
            guard let added = app.activeTab, added.id != target.id else { expect(false, "explicit new from \(label)"); continue }
            expect(app.session.allTabs.count == count + 1 && !app.canGoBack, "new tab history \(label)")
            warmVisits(added.id, count: 128)
            expect(visitCount(added.id) == 900, "did not seed visits for \(label)")
            app.close(added.id)
            expect(visitCount(added.id) == 0 && visitCount(sibling.id) == survivingVisits, "leaked closed visits for \(label)")
            expect(app.activeTab?.id == target.id && place() == origin, "close returns to \(label)")
        }
        let originalWorkspace = app.currentSessionId
        let beforeScratchWorkspace = app.tabNavEntryCount
        app.newSession(named: "QA disposable return history")
        if let scratch = app.activeTab, app.currentSessionId != originalWorkspace {
            let disposable = app.currentSessionId
            app.openSearch("scratch history", intent: .currentTab)
            app.openLexicon("G3056", intent: .currentTab)
            warmVisits(scratch.id, count: 128)
            expect(app.tabNavEntryCount > beforeScratchWorkspace && visitCount(scratch.id) == 900,
                   "fixture did not warm detached workspace")
            // Exercise archive projection, search aliases, stable identity and
            // partial restore on real app records in the disposable workspace.
            let micah = BibleState(bookId: "MIC", chapter: 7)
            let location = ChapterEdition(micah)
            let saved = ReaderViewports.updating(micah.object, chapter: location.key,
                                                   position: ReaderViewport(offset: 950, verse: 13))
            let first = app.openTab(.bible, in: .scripture, title: "Micah 7", state: saved)
            expect(app.matchingOpenTabs("Micah 7:13", space: .scripture).map(\.id) == [first],
                   "tab filter failed to find saved reading position")
            app.saveScripturePosition(tabId: first, edition: location,
                                      position: ScriptureReadingPosition(offset: 1620, verse: 19))
            let unfiltered = app.orderedTabs
            expect(app.matchingOpenTabs("Micah 7:13").isEmpty &&
                   app.matchingOpenTabs("Micah 7:19", space: .scripture).map(\.id) == [first] &&
                   app.matchingOpenTabs("Micah 7:19", space: .notes).isEmpty,
                   "tab search mixed stale and live positions or ignored its space")
            expect(app.matchingWorkspaceTabs("Micah 7:19").contains { $0.tab.id == first && $0.isCurrent } &&
                   !app.matchingWorkspaceTabs("Micah 7:19", excludingCurrent: true).contains { $0.tab.id == first },
                   "other-workspaces section repeated the active tab")
            expect(app.orderedTabs == unfiltered && app.activeTab?.id == first,
                   "filtering changed tab order, state or selection")
            var searchState = JSObject()
            searchState["query"] = "Mercy test"
            let second = app.openTab(.search, in: .search, title: "Mercy test", state: searchState)
            app.select(scratch.id, in: .lexicon)
            if let group = app.archive([first, second]) {
                func displayed(_ query: String) -> ArchivedTabsDisplay.Group? {
                    app.archivedTabsDisplay(query: query).groups.first { $0.id == group.id }
                }
                expect(displayed("")?.tabs.map(\.id) == [first, second] && displayed(" ")?.sourceName == nil,
                       "archive lost original identity/order or offered restore to the current workspace")
                expect(displayed("mercy")?.tabs.map(\.id) == [second] && displayed("mercy")?.restorableCount == 2,
                       "archive search changed the restore count")
                expect(displayed("QA disposable")?.tabs.count == 2 && displayed("no_such_match") == nil,
                       "archive search ignored the source name or showed unrelated rows")
                expect(app.matchingArchivedTabs("Mercy test").first?.tab.id == second &&
                       app.archivedGroups.first(where: { $0.id == group.id }) == group,
                       "archive ranking changed the stored group")
                let restoreGate = UUID()
                let activeBeforeRestore = app.activeTab?.id
                app.paneDeparture[restoreGate] = { false }
                app.restoreArchivedTab(second, from: group.id)
                expect(app.archivedGroups.first(where: { $0.id == group.id }) == group &&
                       app.findTab(second) == nil && app.activeTab?.id == activeBeforeRestore,
                       "blocked restore consumed the archived tab")
                app.paneDeparture.removeValue(forKey: restoreGate)
                var saves = 0
                app.paneDeparture[restoreGate] = { saves += 1; return true }
                app.restoreArchivedTab(second, from: group.id)
                app.paneDeparture.removeValue(forKey: restoreGate)
                expect(saves == 1 && app.activeTab?.id == second, "restore needs one successful departure")
                expect(displayed("")?.tabs.map(\.id) == [first] && app.findTab(second)?.tabType == .search,
                       "restoring one match lost the other tab")
                app.restoreArchived(group.id)
                expect(displayed("") == nil && app.findTab(first)?.tabType == .bible,
                       "restore all left stale archive contents")
            } else { expect(false, "missing QA archive") }
            app.switchSession(originalWorkspace)
            expect(app.matchingWorkspaceTabs("Micah 7:19", excludingCurrent: true).contains {
                $0.workspaceID == disposable && $0.tab.id == first && !$0.isCurrent
            }, "restoring or switching workspaces lost the saved address")
            let live = Array(zip(app.sessions, app.liveWorkspaceItems))
            let activeID = app.activeTab?.id
            let expected: [String] = app.recentTabIDs.filter { $0 != activeID }.compactMap { id in
                guard let (workspace, item) = live.first(where: { $0.0.allTabs.contains(where: { $0.id == id }) })
                else { return nil }
                return "\(workspace.id)/\(id) · \(item.tabDestinationName)"
            }
            let actual = app.recentWorkspaceTabs().map { $0.id + " · " + $0.workspaceName }
            expect(!expected.isEmpty && actual == expected, "lightweight recent labels lost order or workspace identity")
            let other = app.recentWorkspaceTabs(excludingCurrent: true, limit: 3)
            expect(other.map(\.id) == app.recentWorkspaceTabs().filter { $0.workspaceID != originalWorkspace }
                .prefix(3).map(\.id), "shelf limit changed the three recent tabs outside the workspace")
            expect(visitCount(scratch.id) == 900, "switching workspace released open tabs")
            app.deleteSession(disposable)
            expect(visitCount(scratch.id) == 0 && app.tabNavEntryCount == beforeScratchWorkspace,
                   "deleted workspace retained a tab's navigation history or return keys")
            expect(visitCount(sibling.id) == survivingVisits && app.session.allTabs.count == count,
                   "workspace cleanup touched surviving tabs")
        } else { expect(false, "missing disposable QA workspace") }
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

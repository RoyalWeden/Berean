// Staged into a disposable Mac build by prepare.py. The enclosing pane
// fixture validates the profile and removes this workspace when we return.
#if DEBUG && os(macOS)
import AppKit
import BereanCore
import BereanWorkspace

@MainActor
enum ReaderVisitCheck {
    private struct Visit {
        let title: String
        let offset: CGFloat
        let reader: BibleState
        let selection: Set<Int>

        init(_ title: String, _ offset: CGFloat, book: String = "PSA", chapter: Int = 119,
             selected: ClosedRange<Int>? = nil, adjust: (inout BibleState) -> Void = { _ in }) {
            self.title = title
            self.offset = offset
            var reader = BibleState(bookId: book, chapter: chapter)
            reader.verse = selected?.lowerBound
            if let selected, selected.count > 1 { reader.endVerse = selected.upperBound }
            adjust(&reader)
            self.reader = reader
            self.selection = selected.map(Set.init) ?? []
        }
    }

    private static func mounted(in root: NSView?) -> ChapterTextView.Coordinator? {
        guard let root else { return nil }
        if let coordinator = (root as? NSTextView)?.delegate as? ChapterTextView.Coordinator {
            return coordinator
        }
        for child in root.subviews {
            if let result = mounted(in: child) { return result }
        }
        return nil
    }

    private static func reader(in root: NSView?) -> ChapterTextView? {
        mounted(in: root)?.parent
    }

    static func run(_ app: AppModel, window: NSWindow, log: @MainActor (String) -> Void) async {
        func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
        let workspace = app.currentSessionId
        let visits: [Visit] = [
            Visit("First", 345, selected: 12...14),
            Visit("Second", 1710, selected: 12...14),
            Visit("Third", 725, selected: 16...16),
            Visit("Strong's", 515, book: "JHN", chapter: 3, selected: 16...16) { $0.showStrongs = true },
            Visit("Notes", 135) { $0.scriptureLayout = "notes-bottom" },
            Visit("Study", 115) { $0.rightPanelOpen = true },
            Visit("Compare", 0) { $0.compareMode = true },
            Visit("Mandate", 0, book: "HER_MAN", chapter: 9) { $0.translation = "hermas" },
            Visit("Plain", 0),
            Visit("Reading", 655, selected: 24...25) { $0.scriptureLayout = "reading" },
            Visit("Focus", 1035, selected: 13...15) { $0.scriptureLayout = "scripture-focus" },
        ]
        app.openScripture(bookId: "PSA", chapter: 119, textId: "kjva", intent: .currentTab)
        guard let seed = app.activeTab, seed.tabType == .bible else { log("FAIL reader setup"); return }
        for visit in visits { _ = await app.readerChapter(ChapterEdition(visit.reader)) }
        guard !Task.isCancelled, app.currentSessionId == workspace else { log("FAIL workspace changed"); return }
        let tabs = visits.map { visit in
            var copy = seed
            copy.id = UUID().uuidString
            copy.title = visit.title
            copy.state = visit.reader.merged(into: JSObject())
            return copy
        }
        let all = tabs + [seed]
        app.sessions[app.sessionIndex].tabs = [.scripture: all]
        app.displayOrders[workspace] = all.map(\.id)
        for (visit, tab) in zip(visits, tabs) {
            app.saveScripturePosition(tabId: tab.id, edition: ChapterEdition(visit.reader),
                position: .init(offset: visit.offset, verse: nil, selectedVerses: visit.selection))
        }
        await pause(600)
        var switches = 0
        func check(_ index: Int) async -> Bool {
            let visit = visits[index], id = tabs[index].id
            let saved = app.savedScripturePosition(tabId: id, edition: ChapterEdition(visit.reader))
            log("Visit \(switches + 1) · \(visit.title) · stored offset \(saved?.offset ?? -1)")
            guard app.requestTab(id) else { log("FAIL could not switch to \(visit.title)"); return false }
            var last = "no native reader"
            for _ in 0..<40 {
                await pause(75)
                guard !Task.isCancelled, app.currentSessionId == workspace, app.activeTab?.id == id,
                      app.session.allTabs.count == all.count else {
                    log("FAIL focus or tab count changed for \(visit.title)")
                    return false
                }
                window.contentView?.layoutSubtreeIfNeeded()
                let current = reader(in: window.contentView)
                if visit.reader.compareMode {
                    if current == nil, app.activeReaderState?.compareMode == true { switches += 1; return true }
                } else if let current, let position = current.positionReader.capture(nil) {
                    let state = visit.reader
                    let place = "\(state.translation)|\(state.bookId)|\(state.chapter)"
                    let own = current.presenterScrollVisit?.tabID == id
                    last = "passage=\(current.passageId) own=\(own) selected=\(current.selectedVerses.sorted()) y=\(position.offset)"
                    if own, current.passageId == place, current.selectedVerses == visit.selection,
                       abs(position.offset - visit.offset) < 3 {
                        switches += 1
                        return true
                    }
                }
            }
            log("FAIL \(visit.title) expected \(visit.selection.sorted()) at \(visit.offset), got \(last)")
            return false
        }

        for index in [0, 1, 0, 1, 2, 0, 3, 2, 5, 1, 4, 0, 6, 1, 7, 0, 8, 1, 9, 10, 9, 1, 5, 0, 6, 3, 0] {
            guard await check(index) else { return }
        }
        guard let old = mounted(in: window.contentView), let scroll = old.textView?.enclosingScrollView,
              let outgoing = old.parent, await check(1), let current = mounted(in: window.contentView),
              current !== old else {
            log("FAIL same-passage switch did not replace the outgoing document")
            return
        }
        // Even the same chapter and selection are distinct visits.
        let before = app.findTab(tabs[0].id).map { BibleState($0.state) }
        outgoing.onVerseClick(18, true)
        // Simulate a late layout from the detached reader. A checkpoint must
        // never overwrite either position, even after its idle interval.
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 53))
        scroll.reflectScrolledClipView(scroll.contentView)
        await pause(750)
        for index in [0, 1] {
            let visit = visits[index]
            guard let position = app.savedScripturePosition(tabId: tabs[index].id, edition: ChapterEdition(visit.reader)),
                  abs(position.offset - visit.offset) < 3 else {
                log("FAIL a detached clip changed the saved position for \(visit.title)")
                return
            }
        }
        guard let first = app.findTab(tabs[0].id), before == BibleState(first.state), app.activeTab?.id == tabs[1].id,
              reader(in: window.contentView)?.selectedVerses == visits[1].selection else {
            log("FAIL a stale verse action crossed visits")
            return
        }
        log("BURST")
        for i in 0..<16 {
            guard app.requestTab(tabs[i % 4].id) else { log("FAIL rapid tab change"); return }
            await pause(i.isMultiple(of: 2) ? 8 : 20)
        }
        await pause(500)
        for i in 0..<4 { guard await check(i) else { return } }
        log("VISITS \(switches) checked switches · 16 rapid changes · ignored late verse and scroll events")
    }
}
#endif

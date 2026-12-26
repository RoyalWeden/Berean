// Disposable debug host only. The simulator must be explicitly identified.
// Exercise UIKit's live view between a scroll and its end-of-drag checkpoint.
#if DEBUG && targetEnvironment(simulator)
import UIKit

@MainActor
enum LiveViewportCheck {
    static func run(_ app: AppModel, log: (String) -> Void) async {
        guard let sim = ProcessInfo.processInfo.environment["SIMULATOR_UDID"],
              ProcessInfo.processInfo.arguments.contains("--study-simulator=" + sim),
              Bundle.main.bundleIdentifier == "com.berean.native.ios.dev",
              let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first
        else { log("FAIL simulator or window missing"); return }
        func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
        typealias Coordinator = IOSChapterTextView.Coordinator
        func find(_ root: UIView) -> (UITextView, Coordinator)? {
            if let textView = root as? UITextView, let reader = textView.delegate as? Coordinator,
               !textView.isHidden, textView.window === window { return (textView, reader) }
            for child in root.subviews { if let result = find(child) { return result } }
            return nil
        }
        func mounted(_ edition: ChapterEdition) async -> (UITextView, Coordinator)? {
            for _ in 0..<150 {
                guard !Task.isCancelled else { return nil }
                if let (view, reader) = find(window), reader.passageId == edition.key,
                   reader.parent.navigationVisit == app.navigationGestureVisit, reader.viewportReady,
                   app.scriptureHistoryRestore == nil, reader.readingPosition(in: view) != nil { return (view, reader) }
                await pause(20)
            }
            return nil
        }
        app.completeOnboarding()
        let initial = app.currentSessionId
        app.newSession(named: "Disposable live viewport")
        let scratch = app.currentSessionId
        guard scratch != initial else { log("FAIL could not create test workspace"); return }
        defer {
            app.switchSession(initial)
            if app.currentSessionId == initial { app.deleteSession(scratch) }
        }
        app.openScripture(bookId: "PSA", chapter: 117, textId: "kjva", intent: .currentTab)
        let a = ChapterEdition(book: "PSA", chapter: 117, text: "kjva")
        let b = ChapterEdition(book: "PSA", chapter: 119, text: "kjva")
        guard await mounted(a) != nil else { log("FAIL no A"); return }
        let owner = app.activeTab?.id
        let count = app.session.allTabs.count
        app.openScripture(bookId: "PSA", chapter: 119, textId: "kjva", intent: .currentTab)
        var passes = 0
        for (index, fraction) in [0.58, 0.37, 0.83, 0.0, 1.0].enumerated() {
            guard let (view, reader) = await mounted(b), let owner else { log("FAIL no B at \(index)"); return }
            await pause(110)
            let extent = view.contentSize.height - view.bounds.height + view.adjustedContentInset.bottom
            guard extent > 2000 else { log("FAIL chapter too short"); return }
            let y = extent * CGFloat(fraction) - view.adjustedContentInset.top * CGFloat(1 - fraction)
            let saved = app.savedScripturePosition(tabId: owner, edition: b)
            // Deliberately do not send didEndDragging or didEndDecelerating.
            view.setContentOffset(.init(x: 0, y: y), animated: false)
            guard let outgoing = reader.readingPosition(in: view) else { log("FAIL no outgoing position"); return }
            if index == 1 { app.openSearch("mercy", intent: .currentTab) }
            else if index == 2 { app.openScripture(bookId: "PSA", chapter: 116, textId: "kjva", intent: .currentTab) }
            else { app.goBack() }
            if index == 1 || index == 2 {
                await pause(300)
                app.goBack()
            } else {
                guard await mounted(a) != nil else { log("FAIL no Back at \(index)"); return }
                app.goForward()
            }
            guard let (target, returned) = await mounted(b) else { log("FAIL no restored reader at \(index)"); return }
            await pause(130)
            guard let arrival = returned.readingPosition(in: target) else { log("FAIL no incoming position"); return }
            let aligned = abs(outgoing.offset - arrival.offset) < 2 && arrival.verse == outgoing.verse && arrival.atEnd == outgoing.atEnd
            let stable = app.activeTab?.id == owner && app.session.allTabs.count == count
            log("VISIT \(index) saved \(Int(saved?.offset ?? -1)) live \(Int(outgoing.offset)) verse \(outgoing.verse ?? -1) restored \(Int(arrival.offset)) verse \(arrival.verse ?? -1) sameTab \(stable)")
            if aligned && stable { passes += 1 } else { log("FAIL viewport or tab changed at \(index)") }
        }
        log("LIVE \(passes)/5 visits")
        // Return before UIKit can render the intermediate chapter. Every old
        // coordinator is still alive at this point and must refuse that visit.
        guard let (live, reader) = await mounted(b) else { log("FAIL no live reader"); return }
        live.setContentOffset(.init(x: 0, y: 3270), animated: false)
        guard let original = reader.readingPosition(in: live) else { log("FAIL no burst source"); return }
        for _ in 0..<8 { app.goBack(); app.goForward() }
        guard let (result, after) = await mounted(b) else { log("FAIL burst did not settle"); return }
        await pause(150)
        if let final = after.readingPosition(in: result), final.verse == original.verse,
           abs(final.offset - original.offset) < 2, app.activeTab?.id == owner && app.session.allTabs.count == count {
            log("BURST 8 reversals at \(Int(final.offset))")
        } else { log("FAIL stale reader after eight reversals") }

        app.openScripture(bookId: b.book, chapter: b.chapter, verse: 43, endVerse: 45, textId: b.text, intent: .currentTab)
        await pause(360)
        guard let (selected, windowReader) = await mounted(b), windowReader.parent.selectedVerses == [43, 44, 45]
        else { log("FAIL selected source not mounted"); return }
        selected.setContentOffset(.init(x: 0, y: 1600), animated: false)
        guard let here = windowReader.readingPosition(in: selected) else { log("FAIL selected source"); return }
        app.openLexicon("G3056", intent: .currentTab)
        await pause(320)
        app.goBack()
        guard let (back, again) = await mounted(b) else { log("FAIL no return from lexicon"); return }
        await pause(140)
        if let position = again.readingPosition(in: back), position.selectedVerses == here.selectedVerses,
           abs(position.offset - here.offset) < 2, app.activeTab?.id == owner, app.session.allTabs.count == count {
            log("SELECTED 43-45 offset \(Int(position.offset))")
        } else {
            log("FAIL selected return \(again.parent.selectedVerses.sorted()) at \(Int(back.contentOffset.y)) expected \(Int(here.offset))")
        }
        guard let old = app.navigationPageCapture else { log("FAIL no page capture"); return }
        var drawings = 0
        app.navigationPageCapture = (old.owner, { drawings += 1; return old.capture() }, old.beginChapter, old.rendered)
        defer {
            if app.navigationPageCapture?.owner == old.owner { app.navigationPageCapture = old }
        }
        // Drop the neighbor and hold the coalesced read until the swipe
        // settles. A second screenshot here is a second full UI render.
        let next = ChapterEdition(book: "PSA", chapter: 120, text: "kjva")
        let prepared = await app.readerChapter(next)
        app.trimReaderChapters(to: 0)
        guard app.readerChapterCache[next] == nil, let (_, current) = await mounted(b),
              current.parent.canSwipeChapter(1) else { log("FAIL cold neighbor setup"); return }
        app.readerChapterLoads[next] = Task {
            await pause(450)
            return prepared
        }
        current.parent.onChapterSwipe?(.init(direction: 1, progress: 1))
        let hadImage = app.chapterSwipePreview?.sourceFrame != nil
        current.parent.onChapterSwipeCommit?(1)
        await pause(100)
        if app.chapterSwipePreview?.cue?.direction != 1 || app.chapterSwipePreview?.completing != true {
            log("FAIL lost destination cue during delayed read")
        }
        guard await mounted(next) != nil else { log("FAIL cold chapter commit"); return }
        await pause(160)
        let snapshot = app.historyPagePreview(forward: false)
        log("COLD captures \(drawings) outgoing \(hadImage) backImage \(snapshot?.image != nil) label \(snapshot?.title ?? "none")")
        if drawings != 1 || !hadImage || snapshot?.image == nil { log("FAIL cold chapter captured an extra or missing frame") }
        if app.activeTab?.id != owner || app.session.allTabs.count != count { log("FAIL cold chapter changed tab") }
        app.goBack()
        guard let (returnedPage, returnedReader) = await mounted(b) else { log("FAIL cold chapter return"); return }
        await pause(110)
        if let returned = returnedReader.readingPosition(in: returnedPage), returned.selectedVerses == here.selectedVerses,
           abs(returned.offset - here.offset) < 2 {
            log("COLD restored \(Int(returned.offset))")
        } else { log("FAIL cold chapter lost selection or viewport") }

        // A settled gesture can still outlive a decelerating scroll. A changed
        // viewport needs a fresh frame and a different position on return.
        app.trimReaderChapters(to: 0)
        drawings = 0
        app.readerChapterLoads[next] = Task {
            await pause(400)
            return prepared
        }
        returnedReader.parent.onChapterSwipe?(.init(direction: 1, progress: 1))
        returnedReader.parent.onChapterSwipeCommit?(1)
        await pause(100)
        returnedPage.setContentOffset(.init(x: 0, y: 4300), animated: false)
        guard let latest = returnedReader.readingPosition(in: returnedPage), abs(latest.offset - here.offset) > 500,
              await mounted(next) != nil else { log("FAIL no changed viewport"); return }
        await pause(120)
        if drawings != 2 || app.historyPagePreview(forward: false)?.image == nil {
            log("FAIL stale image captured \(drawings) times")
        }
        app.goBack()
        guard let (revised, revisedReader) = await mounted(b) else { log("FAIL revised return"); return }
        await pause(110)
        if let returned = revisedReader.readingPosition(in: revised),
           abs(returned.offset - latest.offset) < 2 && returned.selectedVerses == latest.selectedVerses {
            log("MOVED captured fresh and restored \(Int(returned.offset))")
        } else { log("FAIL stale image or history after scrolling mid-load") }

        // A cancelled card must not transfer any image or consume a Back step.
        let visit = app.navigationGestureVisit
        let label = app.historyPagePreview(forward: false)?.title
        revisedReader.parent.onChapterSwipe?(.init(direction: 1, progress: 0.23))
        revisedReader.parent.onChapterSwipe?(nil)
        await pause(300)
        let deck = app.chapterSwipePreview
        if deck?.sourceFrame == nil, deck?.historySource == nil, deck?.cue == nil,
           app.navigationGestureVisit == visit, app.historyPagePreview(forward: false)?.title == label,
           app.activeTab?.id == owner, app.session.allTabs.count == count { log("CANCEL released card") }
        else { log("FAIL cancelled card retained image or navigated") }

        // The root view resets the deck on suspension and low memory.
        // A delayed release must not navigate after that boundary.
        app.trimReaderChapters(to: 0)
        app.readerChapterLoads[next] = Task {
            await pause(350)
            return prepared
        }
        revisedReader.parent.onChapterSwipe?(.init(direction: 1, progress: 1))
        revisedReader.parent.onChapterSwipeCommit?(1)
        await pause(40)
        guard app.chapterSwipePreview?.completing == true else { log("FAIL no delayed commit"); return }
        app.chapterSwipePreview?.reset()
        await pause(490)
        if app.navigationGestureVisit == visit, deck?.sourceFrame == nil, deck?.cue == nil,
           deck?.completing == false, app.activeTab?.id == owner, app.session.allTabs.count == count {
            log("SUSPEND discarded delayed release")
        } else { log("FAIL delayed navigation survived suspension") }
    }
}
#endif

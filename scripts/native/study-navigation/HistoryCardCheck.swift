// The disposable simulator host appends this file to IOSRootView.swift.
// Drive the actual recognizer callbacks, then inspect the mounted reader.
#if DEBUG && targetEnvironment(simulator)
import UIKit

extension IOSRootView {
    @MainActor func runHistoryCardCheck(log: @MainActor (String) -> Void) async {
        StudyNavigationDebugHost.requireSimulator()
        guard ProcessInfo.processInfo.arguments.contains("--cards-74") else { log("FAIL missing flag"); return }
        app.completeOnboarding()
        let initial = app.currentSessionId
        guard app.newSession(named: "History card testing"), app.currentSessionId != initial else {
            log("FAIL scratch workspace")
            return
        }
        let scratch = app.currentSessionId
        defer {
            clearHistorySwipe()
            app.switchSession(initial)
            if app.currentSessionId == initial { app.deleteSession(scratch) }
        }
        func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
        func mounted(_ expected: String) async -> Bool {
            for _ in 0..<150 {
                await pause(25)
                guard !Task.isCancelled, app.currentSessionId == scratch else { return false }
                if historySwipe == nil, !completingHistorySwipe, historySnapshotSource.frozenOutgoing == nil,
                   app.activeTab?.navigationLabel == expected, app.scriptureHistoryRestore == nil,
                   app.liveScriptureReader?.mountedVisit == app.navigationGestureVisit,
                   app.liveScriptureReader?.capture(nil) != nil {
                    await pause(120)
                    return true
                }
            }
            return false
        }
        app.openScripture(bookId: "PSA", chapter: 119, verse: 103, endVerse: 105,
                          textId: "kjva", intent: .currentTab)
        guard let first = app.activeTab, await mounted(first.navigationLabel) else { log("FAIL first reader"); return }
        let order = app.orderedTabs.map(\.id)
        app.openScripture(bookId: "JHN", chapter: 3, verse: 16, endVerse: 18,
                          textId: "kjva", intent: .currentTab)
        guard let second = app.activeTab, second.id == first.id, second.navigationLabel != first.navigationLabel,
              await mounted(second.navigationLabel) else { log("FAIL second reader"); return }

        func start(forward: Bool) -> UUID? {
            guard beginHistorySwipe() else { return nil }
            updateHistoryPreview(forward, 0.08)
            guard let preview = historySwipe, preview.forward == forward,
                  preview.outgoing != nil, preview.destination != nil,
                  preview.outgoing === historySnapshotSource.frozenOutgoing else { return nil }
            return preview.id
        }

        // A cancellation's delayed completion must never dismiss a newer drag.
        let origin = app.navigationGestureVisit
        guard let cancelled = start(forward: false) else { log("FAIL initial card"); return }
        await pause(65)
        cancelHistorySwipe()
        guard let replacement = start(forward: false), cancelled != replacement else { log("FAIL restart"); return }
        await pause(300)
        guard historySwipe?.id == replacement, app.navigationGestureVisit == origin else { log("FAIL late cancel"); return }
        cancelHistorySwipe()
        guard await mounted(second.navigationLabel), app.navigationGestureVisit == origin else { log("FAIL cancel"); return }
        log("CANCEL replacement retained its own visit")

        for turn in 0..<8 {
            let forward = !turn.isMultiple(of: 2)
            let target = forward ? second.navigationLabel : first.navigationLabel
            let visit = app.navigationGestureVisit
            guard let id = start(forward: forward), historySwipe?.title == target else {
                log("FAIL starting turn \(turn)")
                return
            }
            for step in 1...16 {
                let amount = CGFloat(step) / 20
                updateHistoryPreview(forward, amount)
                await pause(17)
                guard app.navigationGestureVisit == visit, historySwipe?.progress == amount, historySwipe?.id == id,
                      app.orderedTabs.map(\.id) == order else { log("FAIL early change \(turn) \(step)"); return }
            }
            finishHistorySwipe(forward: forward, expectedVisit: visit)
            finishHistorySwipe(forward: forward, expectedVisit: visit)
            guard await mounted(target), app.activeTab?.id == first.id, app.orderedTabs.map(\.id) == order,
                  app.navigationGestureVisit != visit else {
                log("FAIL release \(turn)")
                return
            }
        }
        log("CARDS 8 alternating releases · 128 updates · no early movement or extra tabs")

        let pressureVisit = app.navigationGestureVisit
        guard start(forward: false) != nil else { log("FAIL pressure setup"); return }
        await pause(45)
        NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        await pause(100)
        guard historySwipe == nil, historySnapshotSource.frozenOutgoing == nil else { log("FAIL held pressure frames"); return }
        finishHistorySwipe(forward: false, expectedVisit: pressureVisit)
        guard await mounted(second.navigationLabel), app.navigationGestureVisit == pressureVisit else {
            log("FAIL late release after pressure")
            return
        }
        guard start(forward: false) != nil else { log("FAIL after pressure"); return }
        finishHistorySwipe(forward: false, expectedVisit: pressureVisit)
        guard await mounted(first.navigationLabel), app.activeTab?.id == first.id,
              app.orderedTabs.map(\.id) == order else { log("FAIL retry after pressure"); return }
        log("PRESSURE released both images · ignored old release · retry restored the range")
    }
}
#endif

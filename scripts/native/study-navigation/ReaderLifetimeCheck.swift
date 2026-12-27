// Staged only in the dedicated study-navigation QA apps. Keep weak identities
// so the diagnostic cannot itself retain an outgoing TextKit document.
#if DEBUG && (os(macOS) || targetEnvironment(simulator))
import BereanWorkspace
#if os(macOS)
import AppKit
#else
import UIKit
#endif

@MainActor
private final class ReaderLifetimeWitness {
    weak var view: AnyObject?
    weak var coordinator: AnyObject?
    weak var storage: NSTextStorage?
    weak var manager: NSLayoutManager?
    weak var container: NSTextContainer?

    init(_ view: AnyObject, _ coordinator: AnyObject, _ storage: NSTextStorage,
         _ manager: NSLayoutManager, _ container: NSTextContainer) {
        self.view = view
        self.coordinator = coordinator
        self.storage = storage
        self.manager = manager
        self.container = container
    }
}

@MainActor
private final class ReaderLifetimeSample {
    // Weak pointer identity only. Distinct copies of a passage can have equal bodies.
    // Reading the counters must never materialize a strong array of survivors.
    private var witnesses: [ReaderLifetimeWitness] = []

    func record(_ view: AnyObject, _ coordinator: AnyObject, _ storage: NSTextStorage,
                _ manager: NSLayoutManager, _ container: NSTextContainer) {
        guard !witnesses.contains(where: { $0.view === view }) else { return }
        witnesses.append(ReaderLifetimeWitness(view, coordinator, storage, manager, container))
    }

    var released: Bool {
        !witnesses.isEmpty && witnesses.allSatisfy {
            $0.view == nil && $0.coordinator == nil && $0.storage == nil && $0.manager == nil && $0.container == nil
        }
    }

    var counts: String {
        let live = "views=\(witnesses.count { $0.view != nil }) coordinators=\(witnesses.count { $0.coordinator != nil })"
        let backing = "storage=\(witnesses.count { $0.storage != nil }) layout=\(witnesses.count { $0.manager != nil }) containers=\(witnesses.count { $0.container != nil })"
        return "sampled=\(witnesses.count) " + live + " " + backing
    }

    func memory() -> String {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.stride)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return "memory unavailable" }
        return "footprintKiB=\(info.phys_footprint / 1024) residentKiB=\(info.resident_size / 1024)"
    }

    #if os(macOS)
    func visit(_ view: NSView, tab: String) -> ScriptureReadingPosition? {
        if let text = view as? NSTextView, let owner = text.delegate as? ChapterTextView.Coordinator,
           owner.parent?.presenterScrollVisit?.tabID == tab,
           let position = owner.parent?.positionReader.capture(nil),
           let storage = text.textStorage, let layout = text.layoutManager, let container = text.textContainer {
            record(text, owner, storage, layout, container)
            return position
        }
        for child in view.subviews {
            if let result = visit(child, tab: tab) { return result }
        }
        return nil
    }
    #else
    func visit(_ view: UIView, tab: String) -> ScriptureReadingPosition? {
        if let text = view as? UITextView, let owner = text.delegate as? IOSChapterTextView.Coordinator,
           owner.parent.navigationVisit?.tabID == tab, let position = owner.parent.positionReader.capture(nil) {
            record(text, owner, text.textStorage, text.layoutManager, text.textContainer)
            return position
        }
        for child in view.subviews {
            if let result = visit(child, tab: tab) { return result }
        }
        return nil
    }
    #endif
}

@MainActor
enum ReaderLifetimeCheck {
    static func run(_ app: AppModel, log: @MainActor (String) -> Void) async {
        // The debug host has already pinned the identity, Mac profile or simulator.
        guard ProcessInfo.processInfo.arguments.contains("--reader-lifetime-74") else { log("FAIL missing fixture"); return }
        #if os(macOS)
        guard let root = NSApp.windows.first(where: { $0.isVisible && $0.frame.width > 650 })?.contentView
        else { log("FAIL missing Mac study window"); return }
        #else
        guard let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first
        else { log("FAIL missing simulator study window"); return }
        #endif
        func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
        let sample = ReaderLifetimeSample()
        func measure(_ name: String) {
            log("\(name) \(sample.memory()) \(sample.counts) chapters=\(app.readerChapterCache.count)")
        }

        // Programmatic tab changes can run entirely between two AppKit
        // events. Let the isolated process drain its event autorelease pool
        // before measuring survivors. No synthetic mouse or keyboard input.
        func settle() async {
            #if os(macOS)
            guard let window = root.window else { return }
            for _ in 0..<2 {
                guard let idle = NSEvent.otherEvent(with: .applicationDefined, location: .zero,
                        modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, subtype: 74,
                        data1: 0, data2: 0) else { return }
                NSApp.postEvent(idle, atStart: false)
                await pause(230)
            }
            #endif
        }

        app.completeOnboarding()
        let previous = app.currentSessionId
        guard app.newSession(named: "Reader retention"), app.currentSessionId != previous else {
            log("FAIL no disposable workspace")
            return
        }
        let workspace = app.currentSessionId
        defer {
            if app.currentSessionId == workspace { app.switchSession(previous) }
            if app.currentSessionId == previous { app.deleteSession(workspace) }
        }

        let offsets: [Double] = [345, 1710, 725, 515, 670]
        let selections: [Set<Int>] = [[12, 13, 14], [12, 13, 14], [16], [16], []]
        let editions = [("PSA", 119), ("PSA", 119), ("PSA", 119), ("JHN", 3), ("ROM", 8)]
        var tabs: [String] = []
        for (i, (book, chapter)) in editions.enumerated() {
            var state = BibleState(bookId: book, chapter: chapter)
            state.verse = selections[i].min()
            if selections[i].count > 1 { state.endVerse = selections[i].max() }
            state.showStrongs = i == 3
            let edition = ChapterEdition(state)
            _ = await app.readerChapter(edition)
            guard !Task.isCancelled, app.currentSessionId == workspace,
                  let position = ReaderViewport(offset: offsets[i], verse: nil, selectedVerses: selections[i]) else {
                log("FAIL setup interrupted")
                return
            }
            let content = ReaderViewports.updating(state.object, chapter: edition.key, position: position)
            tabs.append(app.openTab(.bible, in: .scripture, title: "Reader \(i)", state: content))
        }

        let order = app.orderedTabs.map(\.id)
        var checks = 0
        func check(_ i: Int, changeTab: Bool = true) async -> Bool {
            let id = tabs[i]
            guard !changeTab || app.requestTab(id) else { log("FAIL tab change"); return false }
            var last: CGFloat?
            for _ in 0..<40 {
                await pause(65)
                guard !Task.isCancelled, app.currentSessionId == workspace, app.activeTab?.id == id,
                      app.orderedTabs.map(\.id) == order else { log("FAIL focus or order changed"); return false }
                guard let position = sample.visit(root, tab: id) else { continue }
                last = position.offset
                if abs(position.offset - CGFloat(offsets[i])) < 3, position.selectedVerses == selections[i] {
                    checks += 1
                    return true
                }
            }
            log("FAIL tab \(i), expected \(offsets[i]) and \(selections[i].sorted()), observed \(last ?? -1)")
            return false
        }

        await pause(1000)
        measure("READY")
        for cycle in 1...5 {
            for index in [0, 1, 2, 1, 3, 4, 0, 2, 0, 4, 3, 1] {
                guard await check(index) else { return }
            }
            for i in 0..<12 {
                guard !Task.isCancelled, app.currentSessionId == workspace, app.requestTab(tabs[i % 4]) else {
                    log("FAIL burst interrupted")
                    return
                }
                await pause(i.isMultiple(of: 2) ? 6 : 15)
            }
            await pause(750)
            await settle()
            // Sample the last rapid destination in place. Requesting the tab
            // again here could hide a lost gesture or a late viewport write.
            guard await check(3, changeTab: false) else { return }
            measure("CYCLE \(cycle)")
            if cycle == 3 {
                #if os(macOS)
                app.releaseInactiveCaches()
                #else
                NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
                #endif
                await pause(350)
                measure("PRESSURE")
            }
        }
        for i in tabs.indices { guard await check(i) else { return } }
        app.openNotesHome(intent: .currentTab)
        await pause(1500)
        #if os(macOS)
        measure("BEFORE EVENT")
        #endif
        await settle()
        for _ in 0..<5 where !sample.released {
            await pause(500)
            await settle()
        }
        measure("LEFT")
        guard !Task.isCancelled, app.currentSessionId == workspace,
              app.activeTab?.tabType == .note, app.activeTab?.id == tabs.last,
              app.orderedTabs.map(\.id) == order, sample.released else {
            log("FAIL reader retained or Notes changed tabs")
            return
        }
        log("LIFETIME \(checks) mounted positions · 60 rapid requests · released sampled readers, coordinators and text objects")
    }
}
#endif

// Appended only to the disposable QA targets by prepare.py.
#if !DEBUG || !(os(macOS) || (os(iOS) && targetEnvironment(simulator)))
#error("Study-navigation fixtures require a Debug macOS or iOS Simulator build.")
#else
import Foundation

@MainActor
enum StudyNavigationDebugHost {
    private static let profile = "__QA_PROFILE__"
    private static var started = false

    private enum Fixture: String {
        case routes, markers, draft, panes, drops, scale, visits, lifetime, pairs, cards, live, verseNested = "verse-nested", verseDirect = "verse-direct"

        static func requested(in arguments: [String]) -> Self {
            let markers = arguments.contains("--markers-74")
            let draft = arguments.contains("--draft-74")
            let live = arguments.contains("--live-74")
            let verse = arguments.contains("--note-return-74")
            let direct = arguments.contains("--direct-74")
            let panes = arguments.contains("--panes-74")
            let drops = arguments.contains("--drops-74")
            let pairs = arguments.contains("--pairs-74")
            let cards = arguments.contains("--cards-74")
            let visits = arguments.contains("--reader-visits-74")
            let lifetime = arguments.contains("--reader-lifetime-74")
            let scale = arguments.contains("--pane-scale-74")
            guard [markers, live, verse, draft, panes, drops, scale, visits, lifetime, pairs, cards].filter({ $0 }).count <= 1, !direct || verse else {
                fatalError("Select one study-navigation fixture. --direct-74 requires --note-return-74.")
            }
            if pairs { return .pairs }
            if cards { return .cards }
            if panes { return .panes }
            if drops { return .drops }
            if lifetime { return .lifetime }
            if visits { return .visits }
            if scale { return .scale }
            if draft { return .draft }
            if markers { return .markers }
            if live { return .live }
            if verse { return direct ? .verseDirect : .verseNested }
            return .routes
        }
    }

    #if targetEnvironment(simulator)
    // Called by the staged UserLibrary before opening preferences or the database.
    nonisolated static func requireSimulator() {
        let allowed = "__QA_SIMULATOR__"
        let process = ProcessInfo.processInfo
        guard !allowed.isEmpty,
              Bundle.main.bundleIdentifier == "com.berean.native.ios.dev",
              process.environment["SIMULATOR_UDID"] == allowed,
              process.arguments.contains("--study-73"),
              process.arguments.filter({ $0.hasPrefix("--study-simulator=") }) == ["--study-simulator=" + allowed]
        else { fatalError("Study-navigation QA requires the pinned simulator and explicit launch arguments.") }
    }
    #endif

    #if targetEnvironment(simulator)
    static func start(_ app: AppModel, phone: IOSRootView) async {
        await start(app, split: { log in await phone.runStudyPairs(log: log) },
                    cards: { log in await phone.runHistoryCardCheck(log: log) })
    }
    #endif

    #if os(macOS)
    static func start(_ app: AppModel, panes: MacStudyPanes) async {
        await start(app, split: { log in await StudyPaneCheck.run(app, panes: panes, log: log) })
    }
    #endif

    typealias WindowCheck = @MainActor (@MainActor (String) -> Void) async -> Void

    static func start(_ app: AppModel, split: WindowCheck? = nil, cards: WindowCheck? = nil) async {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--study-73"), !started else { return }
        let fixture = Fixture.requested(in: arguments)
        #if os(macOS)
        guard Bundle.main.bundleIdentifier == "com.berean.native.mac.dev",
              UserLibrary.directory.lastPathComponent == "BereanNativeQA-" + profile else {
            fatalError("Study-navigation QA requires the pinned Mac profile.")
        }
        guard fixture == .routes || fixture == .markers || fixture == .draft || fixture == .panes || fixture == .drops || fixture == .scale || fixture == .visits || fixture == .lifetime else {
            fatalError("Live viewport and verse-editor checks require the pinned simulator.")
        }
        let directory = UserLibrary.directory
        #else
        requireSimulator()
        let directory = URL.documentsDirectory
        #endif

        started = true
        let file = directory.appendingPathComponent("study-navigation-\(profile)-\(fixture.rawValue).txt")
        var report = ""
        func log(_ line: String) {
            report += line + "\n"
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try report.write(to: file, atomically: true, encoding: .utf8)
            } catch { fatalError("Could not write study-navigation report: \(error)") }
        }

        log("START")
        try? await Task.sleep(for: .milliseconds(800))
        guard !Task.isCancelled else { log("FAIL cancelled"); return }
        switch fixture {
        case .routes:
            for _ in 0..<100 where app.bookCatalog.isEmpty || app.explicitKJVBooks == nil {
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled else { log("FAIL cancelled"); return }
            }
            if StudyRouteCheck.run(app, log: log) == nil { log("FAIL no route") }
        case .lifetime:
            await ReaderLifetimeCheck.run(app, log: log)
        case .markers:
            await ReaderMarkerCheck.run(app, log: log)
        case .panes, .drops, .scale, .visits, .pairs:
            #if targetEnvironment(simulator)
            guard fixture == .pairs else { fatalError("Split checks require a Mac window.") }
            #endif
            guard let split else { fatalError("A study window is required.") }
            await split(log)
        case .cards:
            guard let cards else { fatalError("History card checks require the pinned simulator.") }
            await cards(log)
        case .draft:
            await DraftDepartureCheck.run(app, log: log)
        case .live, .verseNested, .verseDirect:
            #if targetEnvironment(simulator)
            if fixture == .live {
                await LiveViewportCheck.run(app, log: log)
            } else {
                await VerseNoteCheck.run(app, direct: fixture == .verseDirect, log: log)
            }
            #else
            fatalError("This fixture requires the pinned simulator.")
            #endif
        }
        log("DONE")
        #if os(macOS)
        try? await Task.sleep(for: .milliseconds(400))
        NSApplication.shared.terminate(nil)
        #endif
    }
}
#endif

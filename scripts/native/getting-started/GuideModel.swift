import Foundation
import Observation
import BereanCore
import BereanBible
import BereanSQLite
import BereanWorkspace

/// Exercise the real guide against an isolated, in-memory replacement for
/// the app shell. No settings store, window, user notes or network are opened.
@MainActor final class AppModel: Observable {
    enum Intent { case currentTab }
    struct MemoryLibrary { let connection: SQLiteConnection }
    let bible = BibleService { _ in nil }
    var database: MemoryLibrary?
    var theme = "system"
    var defaultText = "kjva"
    var gettingStartedShown = false
    var gettingStartedRevision = 0
    var canGoBack = false
    var recentPassages: [ResolvedPassage] = []
    var session = Session(id: "test", name: "Test")
    var sessions: [Session] { [session] }
    var settings: [String: JSValue] = [:]
    var notes: Bool? = true
    var permitsDeparture = true
    var noteCreationSucceeds = true
    var created = 0
    var visits: [String] = []
    func mayChangePane() -> Bool { permitsDeparture }
    func settingValue(_ key: String) -> JSValue? { settings[key] }
    func saveSetting(_ key: String, _ value: JSValue) { settings[key] = value }
    func completeOnboarding() { settings["onboardingCompleted"] = .bool(true) }
    func visitScripture(_ passage: ResolvedPassage, intent: Intent) {
        visits.append(passage.textId)
        recentPassages.append(passage)
    }
    func openSearch(_ query: String, intent: Intent) { visits.append(query) }
    func newNote(openEditor: Bool) -> String? {
        precondition(!openEditor)
        guard noteCreationSucceeds else { return nil }
        created += 1
        return "note-\(created)"
    }
    func openNote(_ id: String, intent: Intent) { visits.append(id) }
}

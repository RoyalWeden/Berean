import Foundation
import BereanNotes
import BereanSQLite
import BereanStore

// Test the shared app route with an in-memory library and a stand-in for navigation.
@MainActor final class AppModel {
    var notes: NotesService?
    var userMessage: String?
    var allowDeparture = true
    var saveDraft: (() -> Void)?
    var visits: [String] = []
    var source: String?
    var disposition: TabOpeningIntent.Disposition?

    func mayChangePane() -> Bool {
        guard allowDeparture else { return false }
        let pending = saveDraft
        saveDraft = nil
        pending?()
        return true
    }

    func openNote(_ id: String, newTab: Bool, fromList: String?, preferActiveTab: Bool, intent: TabOpeningIntent) {
        guard mayChangePane() else { return }
        visits.append(id)
        source = fromList
        disposition = intent.disposition(legacyNewTab: newTab, legacyPrefersCurrent: preferActiveTab)
    }
}

let title = "Journal — January 9, 2026"
precondition(NotesService.dailyDateKey(title) == "2026-01-09")
precondition(NotesService.dailyDateKey("Daily — February 29, 2024") == "2024-02-29")
precondition(NotesService.dailyDisplayTitle("2026-11-14") == "Sabbath, November 14, 2026")
precondition(NotesService.dailyDateKey("Daily — 2026-02-30") == "2026-02-30")
precondition(NotesService.isValidDailyDateKey("2024-02-29"))
let invalid = ["2026-02-30", "2026-02-29", "2026-00-02", "2026-1-09", "0000-01-01", "2026-01-09x"]
for key in invalid {
    precondition(!NotesService.isValidDailyDateKey(key))
    precondition(NotesService.dailyDisplayTitle(key) == nil)
}

let cal = DailyNotePreferences.calendar
precondition(cal.identifier == .gregorian && DailyNotePreferences.dateStyle.calendar.identifier == .gregorian)
precondition(cal.firstWeekday == Calendar.current.firstWeekday)
let labels = DailyNotePreferences.weekdays
for month in 1...12 {
    for day in 1...7 {
        let date = cal.date(from: DateComponents(year: 2026, month: month, day: day))!
        let column = DailyNotePreferences.weekOffset(date, in: cal)
        precondition(labels[column] == cal.veryShortStandaloneWeekdaySymbols[cal.component(.weekday, from: date) - 1])
        precondition((column + cal.firstWeekday - 1) % 7 + 1 == cal.component(.weekday, from: date))
    }
}

// Local sunrise, including a daylight-saving change, must still determine Today.
var local = cal
local.timeZone = TimeZone(identifier: "America/Los_Angeles")!
let morning = local.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 5))!
let place = DailyNoteDay.Location(latitude: 37.77, longitude: -122.4)!
let sunrise = DailyNoteDay.sunrise(on: morning, at: place, calendar: local)!
precondition(DailyNoteDay.dateKey(DailyNoteDay.anchor(morning, location: nil, calendar: local), calendar: local) == "2026-03-08")
precondition(DailyNoteDay.dateKey(DailyNoteDay.anchor(morning, location: place, calendar: local), calendar: local) == "2026-03-07")
precondition(DailyNoteDay.dateKey(DailyNoteDay.anchor(sunrise, location: place, calendar: local), calendar: local) == "2026-03-08")

let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
try Migrator.migrate(db)
let notes = NotesService(db: db)
let folder = try notes.createFolder("Fixture")
let legacy = try notes.create(.init(id: "old", type: "journal", title: title, content: "Longest live entry", folderId: folder)).note
_ = try notes.create(.init(type: "daily", title: "Daily — 2026-01-09", content: "Short"))
_ = try notes.create(.init(id: "gone", type: "journal", title: title, content: "This longer entry was moved to Trash."))
try notes.delete("gone")
let fallback = try notes.create(.init(id: "fallback", type: "general", title: "Daily — January 8, 2026")).note
precondition(NotesService.systemFolder(fallback) == "daily")
let initial = try notes.all().sorted { $0.id < $1.id }
let app = AppModel()
app.notes = notes
app.openDailyNote("2026-01-09", fromCalendar: "calendar")
precondition(app.visits == [legacy.id] && app.source == "calendar" && app.disposition == .currentTab)
app.openDailyNote("2026-01-08", intent: .newTab)
precondition(app.visits.last == fallback.id && app.disposition == .newTab)
for key in invalid {
    app.userMessage = nil
    app.openDailyNote(key)
    precondition(app.userMessage != nil)
}
app.allowDeparture = false
app.openDailyNote("2026-01-10")
let unchanged = try notes.all().sorted { $0.id < $1.id }
precondition(unchanged == initial && app.visits.count == 2)
app.allowDeparture = true
app.saveDraft = {
    _ = try! notes.create(.init(id: "pending", type: "journal", title: "Journal — January 11, 2026"))
}
app.openDailyNote("2026-01-11")
precondition(app.visits.last == "pending")

// Creating after trashing a day must leave the original recoverable.
app.openDailyNote("2026-01-10")
let original = "daily-2026-01-10"
precondition(app.visits.last == original)
try notes.delete(original)
app.openDailyNote("2026-01-10")
let fresh = app.visits.last!
precondition(fresh != original)
app.openDailyNote("2026-01-10")
precondition(app.visits.last == fresh)
let deleted = try notes.one(original)
precondition(deleted?.deletedAt != nil)
let restored = try notes.restore(original)
let finalNotes = try notes.all()
precondition(restored && finalNotes.count == initial.count + 3)
print("Daily Notes passed for \(Calendar.current.identifier), first weekday \(cal.firstWeekday), \(cal.timeZone.identifier)")

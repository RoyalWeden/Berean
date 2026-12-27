import Foundation
import Testing
import BereanNotes
import BereanSQLite
import BereanStore

struct DailyNoteDayTests {
    @Test func sunriseOnDaylightSavingTransitionAndMonthBoundary() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let sanFrancisco = try #require(DailyNoteDay.Location(latitude: 37.7749, longitude: -122.4194))
        let formatter = ISO8601DateFormatter()

        // March 8 switches to PDT. Compare the native approximation with SunCalc 2.0.1.
        let marchMorning = try #require(formatter.date(from: "2026-03-08T14:00:00Z"))
        let sunrise = try #require(DailyNoteDay.sunrise(on: marchMorning, at: sanFrancisco, calendar: calendar))
        let approximateSunrise = try #require(formatter.date(from: "2026-03-08T14:30:53Z"))
        #expect(abs(sunrise.timeIntervalSince(approximateSunrise)) < 2 * 60)
        #expect(DailyNoteDay.dateKey(DailyNoteDay.anchor(sunrise.addingTimeInterval(-1), location: sanFrancisco, calendar: calendar), calendar: calendar) == "2026-03-07")
        #expect(DailyNoteDay.dateKey(DailyNoteDay.anchor(sunrise, location: sanFrancisco, calendar: calendar), calendar: calendar) == "2026-03-08")

        let mayFirst = try #require(formatter.date(from: "2026-05-01T07:15:00Z"))
        #expect(DailyNoteDay.dateKey(DailyNoteDay.anchor(mayFirst, location: sanFrancisco, calendar: calendar), calendar: calendar) == "2026-04-30")
    }

    @Test func missingLocationAndPolarDayUseMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Oslo"))
        let date = try #require(ISO8601DateFormatter().date(from: "2026-06-21T00:15:00Z"))
        let tromso = try #require(DailyNoteDay.Location(latitude: 69.65, longitude: 18.96))
        #expect(DailyNoteDay.sunrise(on: date, at: tromso, calendar: calendar) == nil)
        #expect(DailyNoteDay.anchor(date, location: tromso, calendar: calendar) == date)
        #expect(DailyNoteDay.anchor(date, location: nil, calendar: calendar) == date)
        #expect(DailyNoteDay.Location(latitude: 91, longitude: 0) == nil)
        #expect(DailyNoteDay.Location(latitude: 0, longitude: .nan) == nil)
    }
}

@Suite("daily note display title") struct DailyDisplayTitleTests {
    @Test func calendarKeysAreCivilDaysAndInvalidDatesNeverRollForward() {
        let day = "2024-02-29"
        #expect(NotesService.dailyDateKey("Daily — February 29, 2024") == day)
        #expect(NotesService.dailyDateKey("Journal — February 29, 2024") == day)
        #expect(NotesService.isValidDailyDateKey(day))
        #expect(NotesService.dailyDisplayTitle(day) == "Thursday, February 29, 2024")
        for bad in ["0000-01-01", "2024-02-30", "2023-02-29", "2025-06-31", "2025-13-01", "2026-01-01x"] {
            #expect(!NotesService.isValidDailyDateKey(bad))
            #expect(NotesService.dailyDisplayTitle(bad) == nil)
        }
        // Keep the original library identity even for a malformed old key.
        #expect(NotesService.dailyDateKey("Daily — 2023-02-29") == "2023-02-29")
    }

    @Test func staleTimelineCellCannotRevealAnotherDayOrTrashedText() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let notes = NotesService(db: db)
        let item = try notes.create(.init(type: "general", title: "Journal — January 9, 2026", content: "Day nine")).note
        #expect(try notes.dailyNote(id: item.id, on: "2026-01-09")?.content == "Day nine")
        #expect(try notes.dailyNote(id: item.id, on: "2026-01-08") == nil)
        try notes.delete(item.id)
        #expect(try notes.dailyNote(id: item.id, on: "2026-01-09") == nil)
        #expect(try notes.restore(item.id))
        #expect(try notes.dailyNote(id: item.id, on: "2026-01-09")?.id == item.id)
        try db.run("UPDATE notes SET title = '2026-01-09' WHERE id = ?", [.text(item.id)])
        #expect(try notes.dailyNote(id: item.id, on: "2026-01-09") == nil)
    }

    @Test func weekdayAndSabbath() {
        #expect(NotesService.dailyDisplayTitle("2026-11-13") == "Friday, November 13, 2026")
        #expect(NotesService.dailyDisplayTitle("2026-11-14") == "Sabbath, November 14, 2026")
        #expect(NotesService.dailyDisplayTitle("nope") == nil)
    }
}

@Suite("auto em dash") struct NoteAutoEmDashTests {
    func dash(_ text: String) -> NSRange? {
        NoteAutoEmDash.dashRange(in: text as NSString, range: NSRange(location: (text as NSString).length, length: 0), replacement: "-")
    }
    @Test func convertsSecondDashMidLine() {
        #expect(dash("a-") == NSRange(location: 1, length: 1))
        #expect(dash("line\nword-") == NSRange(location: 9, length: 1))
    }
    @Test func preservesMarkdownTableRulesWhileTyping() {
        #expect(dash("| Column | Value |\n| -") == nil)
        #expect(dash("| :--") == nil)
        #expect(dash("| --- |\t:-") == nil)
        #expect(dash(":--") == nil)
        #expect(dash("| prose-") == NSRange(location: 7, length: 1))
    }

    @Test func skipsLineStartCodeAndSingles() {
        #expect(dash("-") == nil)          // "--" at line start (divider in progress)
        #expect(dash("x\n--") == nil)      // "---" at line start
        #expect(dash("`a-") == nil)        // inside inline code
        #expect(dash("a") == nil)          // previous char isn't "-"
    }
}

import SwiftUI
import BereanCore
import BereanNotes
import BereanReference

/// Calendar tabs read and write the legacy local-date "month" and "selected" keys.
struct DailyNoteCalendar: View {
    @Environment(AppModel.self) private var app
    let tabId: String
    @State private var notes: [String: DailyEntry] = [:]

    private struct DailyEntry {
        let noteId: String
        let length: Int
    }
    @State private var indexError = false
    @State private var showLocation = false
    @State private var showMonthPicker = false
    @State private var retryIndex = 0
    enum Page: Equatable {
        case week(Date), timeline(Date)
    }

    private enum Display: String, CaseIterable, Identifiable {
        case month = "Month", week = "Week", timeline = "Timeline"
        var id: Self { self }
    }
    @State private var timelineStart: Date?
    @State private var weekAnchor: Date?
    @AppStorage(DailyNotePreferences.locationKey) private var storedLocation = ""

    private static var calendar: Calendar { DailyNotePreferences.calendar }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    private func month(for today: Date) -> Date {
        if let key = app.findTab(tabId)?.state["month"]?.stringValue?.string,
           key.utf8.count == 7 {
            let parts = key.split(separator: "-", omittingEmptySubsequences: false)
            if parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]),
               (1...9999).contains(year), (1...12).contains(month),
               let date = Self.calendar.date(from: DateComponents(year: year, month: month, day: 1)) {
                return date
            }
        }
        return Self.calendar.dateInterval(of: .month, for: today)?.start ?? today
    }

    private func days(in month: Date) -> [Date] {
        let calendar = Self.calendar
        let leading = DailyNotePreferences.weekOffset(month, in: calendar)
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 0
        let cells = ((leading + count + 6) / 7) * 7
        return (0..<cells).compactMap { calendar.date(byAdding: .day, value: $0 - leading, to: month) }
    }

    private func days(inWeekOf date: Date) -> [Date] {
        let calendar = Self.calendar
        let day = calendar.startOfDay(for: date)
        let leading = DailyNotePreferences.weekOffset(day, in: calendar)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0 - leading, to: day) }
    }

    private func periodTitle(month: Date, week: [Date]) -> String {
        guard let first = week.first, let last = week.last else {
            return month.formatted(DailyNotePreferences.dateStyle.month(.wide).year())
        }
        let style = DailyNotePreferences.dateStyle.month(.abbreviated).day()
        if Self.calendar.isDate(first, equalTo: last, toGranularity: .year) {
            return "\(first.formatted(style)) – \(last.formatted(style.year()))"
        }
        return "\(first.formatted(style.year())) – \(last.formatted(style.year()))"
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let today = DailyNoteDay.anchor(context.date, location: DailyNotePreferences.location(storedLocation))
            VStack(spacing: 4) {
                displayBar(today: today)
                if let timelineStart {
                    dailyTimeline(start: timelineStart, today: today)
                } else {
                    calendarContent(today: today)
                }
            }
        }
        .onAppear {
            switch app.dailyCalendarPages[tabId] {
            case let .timeline(start): timelineStart = start
            case let .week(day): weekAnchor = day
            case nil: break
            }
        }
        .onChange(of: weekAnchor) { _, day in
            guard timelineStart == nil, app.findTab(tabId)?.tabType == .calendar else { return }
            app.dailyCalendarPages[tabId] = day.map(Page.week)
        }
        .sheet(isPresented: $showLocation) { DailyNoteLocationSettings(storedLocation: $storedLocation) }
        .navigationTitle("Calendar")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task(id: [app.notesRevision, retryIndex]) {
            do {
                let dates = try app.notes?.dailyDates() ?? []
                notes = Dictionary(uniqueKeysWithValues: dates.map { ($0.dateKey, DailyEntry(noteId: $0.noteId, length: $0.length)) })
                indexError = app.notes == nil
            } catch {
                notes = [:]
                indexError = true
            }
        }
    }

    private var display: Display {
        if timelineStart != nil { return .timeline }
        return weekAnchor == nil ? .month : .week
    }

    /// Carry the day in view between presentations. Week mode should never
    /// return to today just because it was entered from a different month.
    private func changeDisplay(to next: Display, today: Date) {
        guard next != display else { return }
        let day: Date
        if case let .timeline(visible) = app.dailyCalendarPages[tabId] {
            day = visible
        } else {
            day = timelineDate(today: today, month: month(for: today))
        }
        if next == .timeline {
            app.dailyCalendarPages[tabId] = .timeline(day)
            timelineStart = day
        } else {
            app.dailyCalendarPages[tabId] = next == .week ? .week(day) : nil
            timelineStart = nil
            weekAnchor = next == .week ? day : nil
            saveMonth(day)
        }
    }

    private func displayBar(today: Date) -> some View {
        HStack(spacing: 10) {
            Picker("Calendar view", selection: Binding(get: { display }, set: { changeDisplay(to: $0, today: today) })) {
                ForEach(Display.allCases) { Text($0.rawValue).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(maxWidth: 360)
            Button { showLocation = true } label: {
                Label("Sunrise Settings", systemImage: "sunrise")
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
                    .contentShape(.circle)
            }
            .buttonStyle(.interactivePlain)
            .glassEffectCompat(interactive: true)
            .help("Sunrise Settings")
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private func arrow(_ delta: Int, period: String, month: Date) -> some View {
        Button { step(delta, from: month) } label: {
            Label(delta < 0 ? "Previous \(period)" : "Next \(period)", systemImage: delta < 0 ? "chevron.left" : "chevron.right")
                .labelStyle(.iconOnly)
                .font(.body.weight(.medium))
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .buttonStyle(.interactivePlain)
        .glassEffectCompat(interactive: true)
    }

    private func todayActions(today: Date, inPeriod: Bool) -> some View {
        HStack(spacing: 12) {
            if !inPeriod {
                Button {
                    if weekAnchor == nil { saveMonth(today) }
                    else { weekAnchor = today }
                } label: {
                    Text("Today")
                        .padding(.horizontal, 18).frame(minHeight: 44).contentShape(.capsule)
                }
                .buttonStyle(.interactivePlain)
                .glassEffectCompat(interactive: true)
            }
            Button {
                selectDate(today, key: DailyNoteDay.dateKey(today))
            } label: {
                Label("Today’s Note", systemImage: "square.and.pencil")
                    .font(.body.weight(.medium))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18).frame(minHeight: 44).contentShape(.capsule)
            }
            .buttonStyle(.interactivePlain)
            .glassEffectCompat(interactive: true)
            .disabled(indexError)
        }
        .padding(.top, 4)
    }

    private func calendarContent(today: Date) -> some View {
        let month = month(for: today)
        let week = weekAnchor.map { days(inWeekOf: $0) } ?? []
        let period = weekAnchor == nil ? "Month" : "Week"
        let dates = week.isEmpty ? days(in: month) : week
        let inPeriod = week.isEmpty ? Self.calendar.isDate(today, equalTo: month, toGranularity: .month)
            : week.contains { Self.calendar.isDate(today, inSameDayAs: $0) }
        return ScrollView {
            VStack(spacing: 12) {
                HStack {
                    arrow(-1, period: period, month: month)
                    Spacer()
                    periodHeader(month: month, week: week)
                    Spacer()
                    arrow(1, period: period, month: month)
                }
                LazyVGrid(columns: columns, spacing: 4) {
                    ForEach(Array(DailyNotePreferences.weekdays.enumerated()), id: \.offset) { _, symbol in
                        Text(symbol).font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                    ForEach(dates, id: \.self) { day in
                        dayButton(day, isInPeriod: !week.isEmpty || Self.calendar.isDate(day, equalTo: month, toGranularity: .month),
                                  today: today)
                    }
                }
                if indexError {
                    HStack {
                        Text("Couldn’t load daily notes.").foregroundStyle(.secondary)
                        Button("Try Again") { retryIndex += 1 }
                    }
                }
                todayActions(today: today, inPeriod: inPeriod)
                if !week.isEmpty && !indexError {
                    ForEach(week.filter { notes[DailyNoteDay.dateKey($0)] != nil }, id: \.self) { date in
                        dailyRow(date: date, today: today, inTimeline: false)
                    }
                }
            }
            .frame(maxWidth: 420)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            #if os(iOS)
            .padding(.bottom, 80)
            #endif
        }
    }

    private func timelineDate(today: Date, month: Date) -> Date {
        if let weekAnchor { return weekAnchor }
        let calendar = Self.calendar
        if let key = app.findTab(tabId)?.state["selected"]?.stringValue?.string {
            let parts = key.split(separator: "-").compactMap { Int($0) }
            if parts.count == 3,
               let selected = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
               DailyNoteDay.dateKey(selected) == key,
               calendar.isDate(selected, equalTo: month, toGranularity: .month) {
                return selected
            }
        }
        return calendar.isDate(today, equalTo: month, toGranularity: .month) ? today : month
    }

    private func dailyTimeline(start: Date, today: Date) -> some View {
        DailyNotesTimeline(start: start, today: today, calendar: Self.calendar,
                           positionChanged: { day in
            guard timelineStart != nil, app.findTab(tabId)?.tabType == .calendar else { return }
            app.dailyCalendarPages[tabId] = .timeline(day)
        }) { date in
            dailyRow(date: date, today: today, inTimeline: true)
        }
    }

    private func dailyRow(date: Date, today: Date, inTimeline: Bool) -> some View {
        let key = DailyNoteDay.dateKey(date)
        let entry = notes[key]
        return DailyTimelineRow(date: date, isToday: Self.calendar.isDate(date, inSameDayAs: today),
                                noteId: entry?.noteId, indexError: indexError, calendarTabID: tabId, inTimeline: inTimeline,
                                retry: { retryIndex += 1 }) {
            app.dailyCalendarPages[tabId] = inTimeline ? .timeline(date) : .week(date)
            saveMonth(date, selected: key)
            app.openDailyNote(key, fromCalendar: tabId)
        }
    }

    @ViewBuilder private func periodHeader(month: Date, week: [Date]) -> some View {
        let title = Text(periodTitle(month: month, week: week))
            .font(.title2.weight(.semibold))
            .multilineTextAlignment(.center)
        if weekAnchor == nil {
            Button {
                showMonthPicker = true
            } label: {
                title
                    .padding(.horizontal, 6)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.interactivePlain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint("Choose a month and year")
            .help("Jump to Month and Year")
            .popover(isPresented: $showMonthPicker) {
                CalendarMonthPicker(date: month, calendar: Self.calendar) { saveMonth($0) }
            }
        } else {
            title.accessibilityAddTraits(.isHeader)
        }
    }

    private func dayButton(_ date: Date, isInPeriod: Bool, today anchor: Date) -> some View {
        let key = DailyNoteDay.dateKey(date)
        let selected = app.findTab(tabId)?.state["selected"]?.stringValue?.string == key
        let today = Self.calendar.isDate(date, inSameDayAs: anchor)
        return Button {
            selectDate(date, key: key)
        } label: {
            VStack(spacing: 2) {
                // Today: white number on an accent circle (as in Calendar); other days plain.
                Text(Self.calendar.component(.day, from: date), format: .number)
                    .fontWeight(today || selected ? .semibold : .regular)
                    .foregroundStyle(today ? AnyShapeStyle(.white) : isInPeriod ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .frame(width: 30, height: 30)
                    .background(today ? Color.accentColor : Color.clear, in: .circle)
                Circle()
                    .fill(notes[key] == nil ? Color.clear : Color.accentColor.opacity(notes[key]?.length == 0 ? 0.45 : 1))
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(selected ? Color.accentColor.opacity(0.16) : Color.clear, in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .accessibilityLabel(date.formatted(DailyNotePreferences.dateStyle.weekday(.wide).month(.wide).day().year()))
        .accessibilityValue([today ? "Today" : nil, notes[key] == nil ? "No note" : "Daily note"].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func step(_ delta: Int, from month: Date) {
        if let weekAnchor {
            self.weekAnchor = Self.calendar.date(byAdding: .day, value: delta * 7, to: weekAnchor) ?? weekAnchor
        } else if let date = Self.calendar.date(byAdding: .month, value: delta, to: month) {
            saveMonth(date)
        }
    }

    private func selectDate(_ date: Date, key: String) {
        if weekAnchor != nil {
            weekAnchor = date
            app.dailyCalendarPages[tabId] = .week(date)
        }
        saveMonth(date, selected: key)
        app.openDailyNote(key, fromCalendar: tabId)
    }

    private func saveMonth(_ date: Date?, selected: String? = nil) {
        app.update(tabId, recordHistory: false) { tab in
            if let date { tab.state["month"] = .string(JSString(String(DailyNoteDay.dateKey(date).prefix(7)))) }
            if let selected { tab.state["selected"] = .string(JSString(selected)) }
        }
    }
}

/// Newer dates are an explicit action. A visibility callback at the top
/// used to prepend a week before the starting date had even been laid out.
private struct DailyNotesTimeline<Row: View>: View {
    let today: Date
    let calendar: Calendar
    let positionChanged: (Date) -> Void
    @ViewBuilder let row: (Date) -> Row
    @State private var days: [Date]
    @State private var position: ScrollPosition

    init(start: Date, today: Date, calendar: Calendar,
         positionChanged: @escaping (Date) -> Void, @ViewBuilder row: @escaping (Date) -> Row) {
        self.today = today
        self.calendar = calendar
        self.positionChanged = positionChanged
        self.row = row
        let first = calendar.startOfDay(for: start)
        _days = State(initialValue: DailyNotePreferences.timelineDays(from: first, calendar: calendar))
        _position = State(initialValue: ScrollPosition(id: first, anchor: .top))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { showLaterDays() } label: {
                    Label("Later Days", systemImage: "chevron.up").frame(minHeight: 44).contentShape(.rect)
                }
                .help("Show the following week")
                Spacer()
                Button { jump(to: today) } label: {
                    Text("Today").frame(minHeight: 44).contentShape(.rect)
                }
                .help("Return to today")
            }
            .font(.body.weight(.medium))
            .buttonStyle(.interactivePlain)
            .foregroundStyle(Color.accentColor)
            .frame(maxWidth: 608)
            .padding(.horizontal, 16)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    // Use one identity for ForEach, scroll targeting and return
                    // navigation. An integer offset cannot restore a Date.
                    ForEach(days, id: \.self) { date in row(date) }
                    Button("Show Earlier Days") { earlier() }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .onScrollVisibilityChange(threshold: 0.8) { visible in
                            if visible && days.count < 105 { earlier() }
                        }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
                #if os(iOS)
                .padding(.bottom, 80)
                #endif
            }
            .scrollPosition($position, anchor: .top)
            .onChange(of: position.viewID(type: Date.self)) { _, day in
                if let day { positionChanged(day) }
            }
        }
    }

    private func earlier() {
        guard let last = days.last, let next = calendar.date(byAdding: .day, value: -1, to: last) else { return }
        if days.count >= 105 {
            jump(to: next)
        } else {
            days += DailyNotePreferences.timelineDays(from: next, calendar: calendar)
        }
    }

    private func showLaterDays() {
        let current = position.viewID(type: Date.self) ?? days.first ?? today
        if let date = calendar.date(byAdding: .day, value: 7, to: current) { jump(to: date) }
    }

    private func jump(to date: Date) {
        let day = calendar.startOfDay(for: date)
        days = DailyNotePreferences.timelineDays(from: day, calendar: calendar)
        position.scrollTo(id: day, anchor: .top)
        positionChanged(day)
    }
}

private struct DailyTimelineRow: View {
    @Environment(AppModel.self) private var app
    let date: Date
    let isToday: Bool
    let noteId: String?
    let indexError: Bool
    let calendarTabID: String
    let inTimeline: Bool
    let retry: () -> Void
    let open: () -> Void
    @State private var note: Note?
    @State private var failed = false
    @State private var loaded: Request?

    private struct Request: Equatable {
        let key: String
        let id: String?
        let revision: Int
        let indexError: Bool
    }

    var body: some View {
        let dateLabel = date.formatted(DailyNotePreferences.dateStyle.weekday(.wide).month(.wide).day().year())
            .replacingOccurrences(of: "Saturday", with: "Sabbath")
        let request = Request(key: DailyNoteDay.dateKey(date), id: noteId,
                              revision: app.notesRevision, indexError: indexError)
        let action = noteId == nil ? "Create Daily Note" : "Open Daily Note"
        VStack(alignment: .leading, spacing: 10) {
            Button(action: open) {
                HStack(spacing: 8) {
                    if noteId != nil {
                        Circle().fill(Color.accentColor).frame(width: 6, height: 6).accessibilityHidden(true)
                    }
                    Text(dateLabel)
                        .font(noteId != nil || isToday ? .headline : .body)
                        .foregroundStyle(isToday ? Color.accentColor : Color.primary)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: noteId == nil ? "plus" : "square.and.pencil")
                        .foregroundStyle(.secondary)
                        .frame(width: 36, height: 44)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.interactivePlain)
            .accessibilityLabel(isToday ? "Today, \(dateLabel)" : dateLabel)
            .accessibilityValue(noteId == nil ? "No note" : "Daily note")
            .accessibilityHint(Text(action))
            .accessibilityAddTraits(.isHeader)
            .help(action)
            .disabled(indexError)
            if indexError || (loaded == request && failed) {
                HStack {
                    Text("Couldn’t load this day.").foregroundStyle(.secondary)
                    Button("Try Again") {
                        retry()
                        loadNote(request)
                    }
                }
            } else if noteId != nil && loaded != request {
                ProgressView().controlSize(.small)
            } else if noteId != nil, let note, !note.content.isEmpty {
                RichNotePreview(source: note.content, textId: note.textId, identity: note.id)
                    .textSelection(.enabled)
                    .environment(\.openURL, OpenURLAction { url in
                        let route = DeepLink.parse(url.absoluteString, hermas: app.hermasEdition)
                        guard route != nil || AppModel.isBereanLink(url) else { return .systemAction }
                        app.dailyCalendarPages[calendarTabID] = inTimeline ? .timeline(date) : .week(date)
                        app.openBereanLink(route, returningTo: calendarTabID)
                        return .handled
                    })
            } else if noteId != nil {
                Text("Empty note").foregroundStyle(.secondary)
            }
            Divider()
        }
        .task(id: request) {
            guard !Task.isCancelled else { return }
            loadNote(request)
        }
    }

    private func loadNote(_ request: Request) {
        loaded = request
        guard let id = request.id, !request.indexError else {
            note = nil
            failed = false
            return
        }
        do {
            note = try app.notes?.dailyNote(id: id, on: request.key)
            failed = note == nil
        } catch {
            note = nil
            failed = true
        }
    }
}

private struct CalendarMonthPicker: View {
    @Environment(\.dismiss) private var dismiss
    @State private var month: Int
    @State private var year: String
    let calendar: Calendar
    let onChoose: (Date) -> Void

    init(date: Date, calendar: Calendar, onChoose: @escaping (Date) -> Void) {
        self.calendar = calendar
        self.onChoose = onChoose
        _month = State(initialValue: calendar.component(.month, from: date))
        _year = State(initialValue: String(calendar.component(.year, from: date)))
    }

    private var destination: Date? {
        guard let year = Int(year.trimmingCharacters(in: .whitespacesAndNewlines)),
              (1...9999).contains(year) else { return nil }
        return calendar.date(from: DateComponents(year: year, month: month, day: 1))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Jump to Month").font(.headline).accessibilityAddTraits(.isHeader)
            Picker("Month", selection: $month) {
                ForEach(Array(calendar.standaloneMonthSymbols.enumerated()), id: \.offset) { offset, name in
                    Text(name).tag(offset + 1)
                }
            }
            .pickerStyle(.menu)
            TextField("Year", text: $year)
                .accessibilityLabel("Year")
                .textFieldStyle(.roundedBorder)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
                .onSubmit(choose)
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Go", action: choose)
                    .keyboardShortcut(.defaultAction)
                    .disabled(destination == nil)
            }
        }
        .padding(20)
        .frame(idealWidth: 300)
    }

    private func choose() {
        guard let destination else { return }
        onChoose(destination)
        dismiss()
    }
}

enum DailyNotePreferences {
    static let locationKey = "dailyNoteSunriseCoordinates"

    /// Both calendar surfaces use Gregorian day numbers and localized names.
    /// Keep their headings, first weekday and accessibility dates in agreement.
    static var calendar: Calendar {
        var calendar = DailyNoteDay.localCalendar
        calendar.locale = .autoupdatingCurrent
        calendar.firstWeekday = Calendar.autoupdatingCurrent.firstWeekday
        return calendar
    }

    static var dateStyle: Date.FormatStyle {
        var style: Date.FormatStyle = .dateTime
        style.calendar = calendar
        return style
    }

    static var weekdays: [String] {
        let calendar = Self.calendar
        let labels = calendar.veryShortStandaloneWeekdaySymbols
        return (0..<7).map { labels[($0 + calendar.firstWeekday - 1) % 7] }
    }

    static func weekOffset(_ date: Date, in calendar: Calendar) -> Int {
        (calendar.component(.weekday, from: date) - calendar.firstWeekday + 7) % 7
    }

    private static func entryKey(_ note: some DatedNoteEntry) -> String? {
        guard let key = NotesService.dailyDateKey(note.title),
              NotesService.isValidDailyDateKey(key) else { return nil }
        return key
    }

    static func orderedByDay<Entry: DatedNoteEntry>(_ notes: [Entry]) -> [Entry] {
        // Parse legacy month names once per entry, never in the comparator.
        notes.map { (key: entryKey($0) ?? "", note: $0) }.sorted {
            if $0.key != $1.key { return $0.key > $1.key }
            if $0.note.updatedAt != $1.note.updatedAt { return $0.note.updatedAt > $1.note.updatedAt }
            return $0.note.id < $1.note.id
        }.map(\.note)
    }

    static func monthSection(_ note: some DatedNoteEntry) -> (String, String) {
        guard let key = entryKey(note),
              let year = Int(key.prefix(4)), let month = Int(key.dropFirst(5).prefix(2)),
              let day = calendar.date(from: DateComponents(year: year, month: month, day: 1)) else {
            return ("undated", "Undated")
        }
        return ("entry-" + key.prefix(7), day.formatted(dateStyle.month(.wide).year()))
    }

    static func timelineDays(from start: Date, calendar: Calendar) -> [Date] {
        let first = calendar.startOfDay(for: start)
        return (0..<21).compactMap { calendar.date(byAdding: .day, value: -$0, to: first) }
    }

    static func location(_ stored: String) -> DailyNoteDay.Location? {
        let fields = stored.split(separator: ",")
        guard fields.count == 2, let latitude = Double(fields[0]), let longitude = Double(fields[1]) else { return nil }
        return DailyNoteDay.Location(latitude: latitude, longitude: longitude)
    }

    @MainActor static func today() -> Date {
        let stored = UserLibrary.defaults.string(forKey: locationKey) ?? ""
        return DailyNoteDay.anchor(Date(), location: location(stored))
    }
}

private struct DailyNoteLocationSettings: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var storedLocation: String
    @State private var latitude = ""
    @State private var longitude = ""

    private var location: DailyNoteDay.Location? {
        let separator = Locale.current.decimalSeparator ?? "."
        guard let latitude = Double(latitude.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: separator, with: ".")),
              let longitude = Double(longitude.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: separator, with: ".")) else { return nil }
        return DailyNoteDay.Location(latitude: latitude, longitude: longitude)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Daily Note Sunrise").font(.headline)
            Text("Set coordinates to start each daily note at local sunrise.")
                .foregroundStyle(.secondary)
            Group {
                TextField("Latitude (−90 to 90)", text: $latitude)
                TextField("Longitude (−180 to 180)", text: $longitude)
            }
            #if os(iOS)
            .keyboardType(.numbersAndPunctuation)
            #endif
            HStack {
                Button("Use Midnight") { save("") }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    if let location { save("\(location.latitude),\(location.longitude)") }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(location == nil)
            }
        }
        .padding(20)
        #if os(macOS)
        .frame(width: 390)
        #endif
        .onAppear {
            if let saved = DailyNotePreferences.location(storedLocation) {
                latitude = saved.latitude.formatted(.number.grouping(.never).precision(.fractionLength(0...8)))
                longitude = saved.longitude.formatted(.number.grouping(.never).precision(.fractionLength(0...8)))
            }
        }
    }

    private func save(_ value: String) {
        storedLocation = value
        dismiss()
    }
}

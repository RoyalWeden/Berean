import SwiftUI
import BereanNotes

/// Date discovery inside the Daily Notes folder. Opening a day uses the same
/// existing-note identity/reuse path as the standalone calendar.
struct DailyNotesMonth: View {
    @Binding var displayedDate: Date?
    let noteDates: Set<String>
    let chooseDate: (Date) -> Void
    let openDay: (Date) -> Void

    private var calendar: Calendar { DailyNotePreferences.calendar }

    var body: some View {
        let today = DailyNotePreferences.today()
        let displayed = displayedDate ?? today
        let month = calendar.dateInterval(of: .month, for: displayed)?.start ?? displayed
        let leading = DailyNotePreferences.weekOffset(month, in: calendar)
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 0
        let weekdays = DailyNotePreferences.weekdays
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                arrow(-1, from: month)
                Button { chooseDate(displayed) } label: {
                    Text(month.formatted(DailyNotePreferences.dateStyle.month(.wide).year())).font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .accessibilityHint("Choose a date")
                arrow(1, from: month)
            }
            .buttonStyle(.interactivePlain)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                ForEach(0..<7, id: \.self) { index in
                    Text(weekdays[index])
                        .font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                }
                ForEach(0..<(leading + count), id: \.self) { index in
                    if index < leading {
                        Color.clear.frame(height: 44).accessibilityHidden(true)
                    } else if let day = calendar.date(byAdding: .day, value: index - leading, to: month) {
                        dayButton(day, today: calendar.isDate(day, inSameDayAs: today))
                    }
                }
            }
            HStack {
                Label("Days with notes", systemImage: "circle.fill")
                    .font(.caption).foregroundStyle(.secondary)
                    .labelStyle(DailyNoteDotLabelStyle())
                Spacer()
                Button { withAnimation(.snappy) { displayedDate = nil } } label: {
                    Text("Today").frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.interactivePlain)
            }
        }
        .frame(maxWidth: 420)
        .padding(.bottom, 12)
    }

    private func arrow(_ amount: Int, from month: Date) -> some View {
        Button {
            guard let next = calendar.date(byAdding: .month, value: amount, to: month) else { return }
            withAnimation(.snappy) { displayedDate = next }
        } label: {
            Label(amount < 0 ? "Previous Month" : "Next Month", systemImage: amount < 0 ? "chevron.left" : "chevron.right")
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .glassEffectCompat(interactive: true)
    }

    private func dayButton(_ day: Date, today: Bool) -> some View {
        let hasNote = noteDates.contains(DailyNoteDay.dateKey(day))
        return Button { openDay(day) } label: {
            VStack(spacing: 3) {
                Text(String(calendar.component(.day, from: day)))
                    .font(.body.weight(today ? .semibold : .regular))
                    .foregroundStyle(today ? Color.accentColor : Color.primary)
                Circle().fill(Color.accentColor).frame(width: 4, height: 4).opacity(hasNote ? 1 : 0)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(today ? Color.accentColor.opacity(0.09) : Color.clear, in: .rect(cornerRadius: 10))
            .contentShape(.rect(cornerRadius: 10))
        }
        .buttonStyle(.interactivePlain)
        .accessibilityLabel(day.formatted(DailyNotePreferences.dateStyle.weekday(.wide).month(.wide).day().year()))
        .accessibilityHint(hasNote ? "Open existing daily note" : "Create daily note")
    }
}

private struct DailyNoteDotLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.font(.system(size: 4)).foregroundStyle(Color.accentColor)
            configuration.title
        }
    }
}

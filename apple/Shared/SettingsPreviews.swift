import SwiftUI
import BereanBible

/// A fixed, tagged KJVA sample. Use the same renderer as Compare, including
/// red letters and the user's actual rules. Never open a tab or load a note.
struct SettingsReaderSample: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @AppStorage("showVerseNumbers") private var numbers = true
    @AppStorage("scriptureWidth") private var width = ScriptureWidth.normal
    #if os(iOS)
    @ScaledMetric(relativeTo: .body) private var typeScale = 1.0
    #endif
    let theme: ReaderTheme?

    static let verse = ChapterVerseRow(
        bookId: "JHN", chapter: 14, verseNum: 6,
        text: "Jesus saith unto him, I am the way, the truth, and the life: no man cometh unto the Father, but by me.",
        textTagged: "Jesus{G2424} saith{G3004} unto{} him,{G846} !I{G1473} !am{G1510} !the{G3588} !way,{G3598} !the{G3588} !truth,{G225} !and{G2532} !the{G3588} !life:{G2222} !no{} !man{G3762} !cometh{G2064} !unto{G4314} !the{G3588} !Father,{G3962} !but{G1508} !by{G1223} !me.{G1700}",
        title: nil, hasTaggedColumn: true
    )

    var body: some View {
        let palette = theme?.palette(dark: scheme == .dark)
        #if os(iOS)
        let size = app.fontSize * typeScale
        let inset = width.phoneInset
        let numberSize = max(13, size * 0.75)
        let background = Color(uiColor: .systemBackground)
        #else
        let size = app.fontSize
        let inset: CGFloat = 14
        let numberSize = max(10, size * 0.62)
        let background = Color(nsColor: .textBackgroundColor)
        #endif
        VStack(alignment: .leading, spacing: 6) {
            Text("John 14 · KJVA").font(.subheadline.weight(.semibold))
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if numbers {
                    Text(Self.verse.readerVerseLabel)
                        .font(.system(size: numberSize, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(palette.map { ReaderTheme.color($0.accent) } ?? Color.accentColor)
                }
                VerseRowView(row: Self.verse, textId: "kjva", showStrongs: false,
                             fontSize: size, lineSpacing: app.lineSpacing, replacer: app.wordReplacerEnabled,
                             rules: app.wordReplacerRules, family: app.scriptureFontFamily)
                    .lineLimit(5)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .padding(.horizontal, inset)
        .foregroundStyle(palette.map { ReaderTheme.color($0.text) } ?? Color.primary)
        .background(palette.map { ReaderTheme.color($0.bg) } ?? background, in: .rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.secondary.opacity(0.17)).allowsHitTesting(false) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settings.readerSample")
    }
}

struct SettingsThemeSection: View {
    @Environment(AppModel.self) private var app
    @State private var trial: String?
    @State private var showCurrent = false

    var body: some View {
        let custom = app.customThemes
        let stored = app.activeReaderTheme
        // Keep legacy light/dark aliases intact. Only a deliberate Apply
        // writes a new value, even when an older preset is unavailable.
        let savedID = stored?.id ?? app.themePreset
        let chosen = trial ?? savedID
        let theme = chosen.hasPrefix(CustomReaderTheme.prefix)
            ? custom.first { CustomReaderTheme.prefix + $0.id == chosen }?.asReaderTheme
            : ReaderTheme.find(chosen)
        let savedName = stored?.label ?? (savedID.isEmpty ? "Default" : "Unavailable theme")
        Section {
            Picker("Reading Theme", selection: Binding(
                get: { chosen },
                set: { value in trial = value == savedID ? nil : value; showCurrent = false }
            )) {
                Text("Default").tag("")
                if !custom.isEmpty {
                    Section("Custom") {
                        ForEach(custom) { t in Text(t.name).tag(CustomReaderTheme.prefix + t.id) }
                    }
                }
                if !chosen.isEmpty, theme == nil, !custom.contains(where: { CustomReaderTheme.prefix + $0.id == chosen }) {
                    Text("Unavailable theme").tag(chosen)
                }
                ForEach(ReaderTheme.families, id: \.self) { family in
                    Section(family) {
                        ForEach(ReaderTheme.presets.filter { $0.family == family && !$0.id.isEmpty }) { theme in
                            Text(theme.label).tag(theme.id)
                        }
                    }
                }
            }
            .clickableCursor()
            .id(SettingsTopic.palette)
            if trial != nil {
                Picker("Preview", selection: $showCurrent) {
                    Text("Current").tag(true)
                    Text("Preview").tag(false)
                }
                .pickerStyle(.segmented)
            }
            SettingsReaderSample(theme: showCurrent ? stored : theme)
            if !chosen.isEmpty, theme == nil {
                Text("This theme is unavailable. Choose Default or another theme to continue.")
                    .foregroundStyle(.secondary)
            }
            if trial != nil {
                HStack {
                    Button("Cancel", role: .cancel) { trial = nil; showCurrent = false }
                    Spacer()
                    Button("Apply Theme") {
                        guard chosen.isEmpty || theme != nil else { return }
                        app.themePreset = chosen
                        trial = nil
                        showCurrent = false
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!chosen.isEmpty && theme == nil)
                }
                .buttonStyle(.borderless)
            }
        } header: {
            Text("Scripture pages")
        } footer: {
            Text("Current theme · \(savedName). Try a theme here, then apply it to Scripture. Notes and print keep their own styling.")
        }
        .onChange(of: app.themePreset) { trial = nil; showCurrent = false }
    }
}

struct SettingsNoteSample: View {
    @Environment(AppModel.self) private var app
    #if os(iOS)
    @ScaledMetric(relativeTo: .body) private var bodySize = 17.0
    #else
    private let bodySize = NSFont.systemFontSize
    #endif

    var body: some View {
        let reference = app.noteVerseRefsEnabled ? "[John 14:6](berean:sample)" : "John 14:6"
        let number = app.noteLexiconRefsEnabled ? "[G225](strongs:G225)" : "G225"
        // The read-only preview removes link actions and keeps inline styling.
        VStack(alignment: .leading, spacing: 6) {
            Text("Word study")
                .font(ScriptureFont.font(app.notesFontFamily, size: bodySize * NoteTypography.headingScale(3)).weight(.semibold))
            Text(notePreviewExcerpt("==Truth== · ἀλήθεια · אֱמֶת\n\(reference) · \(number)"))
                .font(ScriptureFont.font(app.notesFontFamily, size: bodySize))
                .lineSpacing(NoteTypography.lineSpacing(bodySize))
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settings.noteSample")
    }
}

struct SettingsPrintSummary: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        let _ = app.printSettingsRevision
        let settings = PrintPreferences.current
        let family = settings.fontFamily == "serif" ? "Serif" : settings.fontFamily == "sansserif" ? "Sans-serif" : "System"
        let title = settings.includeTitle ? "With title" : "Without title"
        let ink = settings.colorMode == "grayscale" ? "Grayscale" : "Color"
        Section {
            Label("\(family) · \(Int(settings.fontSizePt)) pt · \(ink) · \(title)", systemImage: "printer")
                .fixedSize(horizontal: false, vertical: true)
        } header: {
            Text("Print output")
        } footer: {
            Text("These settings affect printed notes and the idiom reference book. Reading and editing keep their own fonts.")
        }
    }
}

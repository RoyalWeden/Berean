import SwiftUI
import BereanWorkspace
import BereanReference
import BereanText
import BereanCore

/// Native Settings (Mac Settings window / iPhone sheet): reading preferences stored in the settings table.
struct SettingsView: View {
    @Environment(AppModel.self) private var app
    enum Guide { case welcome, checklist }
    /// The phone presents Settings itself as a sheet. The presenting root
    /// defers a second presentation until Settings has finished dismissing.
    var presentGuide: ((Guide) -> Void)? = nil

    private func showGuide(_ guide: Guide) {
        if let presentGuide { presentGuide(guide); return }
        switch guide {
        case .welcome: app.replayOnboarding()
        case .checklist: app.gettingStartedShown = true
        }
    }

    /// Same key as the original iPhone app's haptics switch (device-local).
    @AppStorage("berean.haptics.enabled") private var hapticsEnabled = true
    @AppStorage("berean.notes.autoEmDash") private var autoEmDash = true
    @AppStorage("defaultScriptureLayout") private var defaultLayout = "standard"
    @State private var shortcutQuery = ""
    @State private var showsWordReplacer = false

    var body: some View {
        settingsContent.sheet(isPresented: $showsWordReplacer) {
            WordReplacerSettingsView()
        }
    }

    @State private var selectedPage = SettingsPage.reading
    @State private var query = ""
    @State private var destination: SettingsTopic?
    @State private var selection: SettingsTopic?
    @FocusState private var focusedSearch: SettingsPage?

    private var searching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var results: [SettingsTopic] {
        SettingsTopic.matching(query, themeNames: ReaderTheme.presets.map(\.label),
                               textNames: availableTexts.flatMap { [$0.name, $0.short] })
    }

    @ViewBuilder private var settingsContent: some View {
        #if os(macOS)
        // Keep Settings' native toolbar. Search is reachable from every pane.
        TabView(selection: $selectedPage) {
            ForEach(SettingsPage.allCases) { page in
                Tab(page == .printing ? "Print" : page.rawValue, systemImage: page.symbol, value: page) {
                    VStack(spacing: 0) {
                        searchField(on: page)
                            .padding(.horizontal, 12)
                            .background(.quaternary.opacity(0.45), in: .capsule)
                            .padding(.horizontal, 20).padding(.top, 12)
                        if searching && selectedPage == page {
                            ScrollViewReader { proxy in
                                Form { searchResults }
                                    .formStyle(.grouped).scrollContentBackground(.hidden)
                                    .onChange(of: selection) { _, topic in
                                        if let topic { proxy.scrollTo(topic) }
                                    }
                            }
                        } else {
                            pane(page, target: destination)
                        }
                    }
                }
            }
        }
        .frame(width: 560)
        .frame(minHeight: 560)
        .onChange(of: selectedPage) { _, _ in query = ""; selection = nil }
        #else
        Form {
            Section { searchField(on: .reading) }
            if searching {
                searchResults
            } else {
                Section {
                    pageLink(.reading)
                    pageLink(.appearance)
                    pageLink(.notes)
                }
                Section {
                    pageLink(.workspaces)
                    pageLink(.history)
                    pageLink(.printing)
                    pageLink(.shortcuts)
                    pageLink(.about)
                }
            }
        }
        .formStyle(.grouped)
        .scrollDismissesKeyboard(.interactively)
        .navigationDestination(item: $destination) { topic in
            pane(topic.page, target: topic).navigationTitle(topic.page.rawValue)
        }
        #endif
    }

    #if os(iOS)
    private func pageLink(_ page: SettingsPage) -> some View {
        NavigationLink { pane(page).navigationTitle(page.rawValue) } label: {
            Label(page.rawValue, systemImage: page.symbol)
        }
    }
    #endif

    private func searchField(on page: SettingsPage) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("Search settings and shortcuts", text: $query)
                .textFieldStyle(.plain).autocorrectionDisabled()
                .focused($focusedSearch, equals: page)
                .onChange(of: query) { _, _ in selection = nil }
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                #else
                .onKeyPress(.escape) {
                    guard searching else { return .ignored }
                    query = ""
                    return .handled
                }
                .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { key in
                    guard key.modifiers.intersection([.shift, .command, .option, .control]).isEmpty, searching else { return .ignored }
                    let hits = results
                    guard !hits.isEmpty else { return .ignored }
                    let index = selection.flatMap { hits.firstIndex(of: $0) } ?? -1
                    let next = index + (key.key == .downArrow ? 1 : -1)
                    selection = next < 0 ? nil : hits[min(next, hits.count - 1)]
                    return .handled
                }
                #endif
                .onSubmit {
                    if let topic = selection ?? results.first { open(topic) }
                    else { focusedSearch = nil }
                }
            if !query.isEmpty {
                Button {
                    query = ""
                    focusedSearch = page
                } label: {
                    Label("Clear settings search", systemImage: "xmark.circle.fill").labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                        #if os(iOS)
                        .frame(width: 44, height: 44)
                        #else
                        .frame(width: 26, height: 30)
                        #endif
                        .contentShape(.rect)
                }
                .buttonStyle(.interactivePlain)
                .clickableCursor()
            }
        }
        #if os(iOS)
        .frame(minHeight: 44)
        #else
        .frame(minHeight: 32)
        #endif
    }

    private func open(_ topic: SettingsTopic) {
        focusedSearch = nil
        #if os(macOS)
        selectedPage = topic.page
        query = ""
        #endif
        destination = topic
    }

    private func resultButton(_ topic: SettingsTopic) -> some View {
        let symbol: String = topic.page.symbol
        let selected = selection == topic
        return Button { open(topic) } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).foregroundStyle(Color.accentColor).frame(width: 24)
                VStack(alignment: .leading, spacing: 3) {
                    Text(topic.title).fixedSize(horizontal: false, vertical: true)
                    Text(topic.page.rawValue).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 4)
            .frame(minHeight: 44)
            .contentShape(.rect)
            .background(selected ? Color.accentColor.opacity(0.14) : .clear,
                        in: .rect(cornerRadius: 7))
        }
        .buttonStyle(.interactivePlain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .id(topic)
    }

    @ViewBuilder private var searchResults: some View {
        let topics = results
        let commands = SettingsTopic.shortcuts(Self.shortcuts, matching: query)
        if !topics.isEmpty {
            Section("Settings") {
                ForEach(topics) { topic in
                    resultButton(topic)
                }
            }
        }
        if !commands.isEmpty { shortcutRows(commands) }
        if topics.isEmpty && commands.isEmpty {
            ContentUnavailableView {
                Label("No matching settings", systemImage: "magnifyingglass")
            } description: {
                Text("Try “red letters”, “replacement”, “history” or a shortcut like ⌘T.")
            } actions: {
                Button("Clear Search") { query = "" }
            }
        }
    }

    private func pane(_ page: SettingsPage, target: SettingsTopic? = nil) -> some View {
        ScrollViewReader { proxy in
            Form {
                switch page {
                case .reading: readingSection
                case .appearance: appearanceSection
                case .notes: notesSection
                case .workspaces: WorkspacesSettingsSection().id(SettingsTopic.snapshots)
                case .history: HistorySettingsSection()
                case .printing:
                    SettingsPrintSummary().id(SettingsTopic.printing)
                    PrintSettingsSection()
                case .shortcuts: shortcutsSection
                case .about: aboutSections
                }
            }
            .formStyle(.grouped)
            #if os(macOS)
            .scrollContentBackground(.hidden)
            #endif
            .scrollDismissesKeyboard(.interactively)
            .task(id: target) {
                guard let target, target.page == page else { return }
                await Task.yield()
                guard !Task.isCancelled else { return }
                let withSample = [SettingsTopic.typography, .verseStyle, .references, .notesFont].contains(target)
                proxy.scrollTo(target, anchor: withSample ? .center : .top)
                #if os(macOS)
                if destination == target { destination = nil }
                #endif
            }
        }
    }

    @ViewBuilder private var readingSection: some View {
        @Bindable var app = app
        Section {
            Picker("Default text", selection: $app.defaultText) {
                ForEach(availableTexts) { Text($0.name).tag($0.id) }
                if !availableTexts.contains(where: { $0.id == app.defaultText }) {
                    Text(textInfo(app.defaultText).name).tag(app.defaultText)
                }
            }
            .id(SettingsTopic.edition)
            Picker("Shepherd of Hermas edition", selection: $app.hermasEdition) {
                Text("Charles Taylor (1903)").tag(HermasText.taylor)
                Text("Roberts–Donaldson").tag(HermasText.robertsDonaldson)
            }
        } header: { Text("Reading defaults") }
        Section {
            SettingsReaderSample(theme: app.activeReaderTheme)
            ScriptureDisplayOptions(showDefaults: true)
            Toggle("Copy Verses When Highlighting", isOn: $app.autoCopyOnHighlight)
            #if os(macOS)
            Toggle("Underline Idioms in Scripture", isOn: $app.idiomHighlightEnabled)
                .help("Hover for the meaning or click to open the idiom note")
            Picker("Layout for new Scripture tabs", selection: $defaultLayout) {
                ForEach(ScriptureLayout.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .clickableCursor()
            #endif
        } header: { Text("Scripture display") } footer: {
            Text("Text size, font, spacing and colors apply to Scripture across tabs. Notes and print have separate settings.")
        }
        Section {
            Toggle("Word Replacer", isOn: $app.wordReplacerEnabled)
                .id(SettingsTopic.replacement)
            Button {
                showsWordReplacer = true
            } label: {
                HStack {
                    Text("Replacement Rules")
                    Spacer()
                    Image(systemName: "chevron.right").imageScale(.small).foregroundStyle(.secondary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.interactivePlain)
            .help("Browse name replacements and Strong’s-based rules")
        } header: {
            Text("Names and phrases")
        } footer: {
            Text("Replacements affect reading, search and copied verses. The source text stays intact.")
        }
    }

    @ViewBuilder private var appearanceSection: some View {
        @Bindable var app = app
        Section("App appearance") {
            Picker("Theme", selection: $app.theme) {
                Text("System").tag("system")
                Text("Light").tag("light")
                Text("Dark").tag("dark")
            }
            .pickerStyle(.segmented)
            .clickableCursor()
            .id(SettingsTopic.appearance)
        }
        SettingsThemeSection()
        CustomThemesSection().id(SettingsTopic.customThemes)
        #if os(iOS)
        Section {
            Toggle("Haptic Feedback", isOn: $hapticsEnabled)
                .id(SettingsTopic.haptics)
        } footer: {
            Text("A light tap when you select verses or turn the chapter.")
        }
        #endif
    }

    @ViewBuilder private var notesSection: some View {
        @Bindable var app = app
        Section {
            SettingsNoteSample()
            Picker("Notes Font", selection: $app.notesFontFamily) {
                ForEach(ScriptureFont.options, id: \.id) { Text($0.label).tag($0.id) }
                if !ScriptureFont.options.contains(where: { $0.id == app.notesFontFamily }) {
                    Text(app.notesFontFamily.capitalized).tag(app.notesFontFamily)
                }
            }
            .id(SettingsTopic.notesFont)
        } header: { Text("Note preview") } footer: {
            Text("The sample shows the font and reference colors used in your notes.")
        }
        Section {
            Toggle("Detect Scripture References", isOn: $app.noteVerseRefsEnabled)
                .id(SettingsTopic.references)
            Toggle("Detect Strong’s References", isOn: $app.noteLexiconRefsEnabled)
            Toggle("Suggest Scripture Blocks", isOn: $app.noteVerseBlockSuggest)
            Toggle("Suggest Strong’s Blocks", isOn: $app.noteStrongsBlockSuggest)
            Toggle("Format Scripture Blocks", isOn: $app.noteScriptureBlock)
                .id(SettingsTopic.recognition)
                .help("Recognize pasted passages without changing their saved text")
            if app.noteScriptureBlock {
                LabeledContent("Text Match") {
                    Slider(value: $app.noteScriptureBlockThreshold, in: 0...1, step: 0.05)
                        .frame(maxWidth: 180)
                        .accessibilityLabel("Scripture block text match")
                    Text(app.noteScriptureBlockThreshold, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit().foregroundStyle(.secondary)
                        .frame(minWidth: 40, alignment: .trailing)
                }
            }
        } header: { Text("References and blocks") } footer: {
            Text(app.noteScriptureBlock
                 ? "Text Match controls how closely a pasted passage must match Scripture. The default is 90%."
                 : "Turn on Format Scripture Blocks to recognize pasted passages without changing the saved text.")
        }
        Section("Editing") {
            Toggle("Check Spelling", isOn: $app.noteSpellCheck)
                .id(SettingsTopic.editing)
            Toggle("Confirm Before Moving Notes to Trash", isOn: $app.confirmNoteDelete)
            Toggle("Typing -- makes an em dash (—)", isOn: $autoEmDash)
            Picker("Default Status for New Notes", selection: $app.defaultNoteStatus) {
                Text("No Status").tag("none")
                ForEach(NotesHomeView.statuses, id: \.id) { status in
                    Text(status.label).tag(status.id)
                }
                if app.defaultNoteStatus != "none",
                   !NotesHomeView.statuses.contains(where: { $0.id == app.defaultNoteStatus }) {
                    Text(app.defaultNoteStatus).tag(app.defaultNoteStatus)
                }
            }
        }
    }

    @ViewBuilder private var shortcutsSection: some View {
        #if os(iOS)
        Section {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("Search shortcuts", text: $shortcutQuery)
                    .textFieldStyle(.plain)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if !shortcutQuery.isEmpty {
                    Button { shortcutQuery = "" } label: {
                        Label("Clear Search", systemImage: "xmark.circle.fill")
                            .labelStyle(.iconOnly).foregroundStyle(.secondary)
                            .frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .buttonStyle(.interactivePlain)
                }
            }
        }
        #endif
        let matches = SettingsTopic.shortcuts(Self.shortcuts, matching: shortcutQuery)
        if matches.isEmpty {
            ContentUnavailableView {
                Label("No matching shortcuts", systemImage: "keyboard")
            } description: {
                Text("Try a command name or keys like “cmd t”.")
            } actions: {
                Button("Clear Search") { shortcutQuery = "" }
            }
        } else {
            shortcutRows(matches).id(SettingsTopic.shortcuts)
        }
    }

    private func shortcutRows(_ commands: [(String, String)]) -> some View {
        Section {
            ForEach(commands, id: \.0) { keys, title in
                let shortcut = Text(keys).font(.body.monospaced()).foregroundStyle(.secondary)
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text(title).fixedSize()
                        Spacer(minLength: 12)
                        shortcut.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text(title)
                        shortcut
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        } header: { Text("Keyboard shortcuts") } footer: {
            Text("Mac shortcuts depend on the active window, tab and text selection.")
        }
    }

    @ViewBuilder private var aboutSections: some View {
        Section {
            LabeledContent("Version", value: (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–") + " (native development build)")
                .id(SettingsTopic.library)
            let indexed = Set(app.bookCatalog.map(\.textId))
            DisclosureGroup("Texts in the passage picker (\(availableTexts.count))") {
                ForEach(availableTexts) { text in
                    HStack {
                        Text(text.name)
                        Spacer()
                        if indexed.contains(text.id) {
                            Image(systemName: "checkmark").foregroundStyle(.secondary)
                                .accessibilityLabel("Books available")
                        } else {
                            Text(indexed.isEmpty ? "Not checked" : "No books found").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        Section("Getting Started") {
            Button("Resume Getting Started") { showGuide(.welcome) }
                .id(SettingsTopic.help)
            Button("Getting Started Checklist…") { showGuide(.checklist) }
            Button("Reset Hints") {
                BereanTips.reset()
                app.userMessage = "Hints will show again the next time Berean opens."
            }
        }
        Section("Library") {
            #if os(macOS)
            LabeledContent("Location", value: UserLibrary.directory.path).textSelection(.enabled)
            #else
            // A sandbox path means nothing on iPhone.
            LabeledContent("Location", value: "On this iPhone")
            #endif
            Text("Development build — this library is separate from your Berean data and does not sync yet.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct ScriptureDisplayOptions: View {
    @Environment(AppModel.self) private var app
    @AppStorage("scriptureWidth") private var scriptureWidth = ScriptureWidth.normal
    @AppStorage("showVerseNumbers") private var showVerseNumbers = true
    @AppStorage("showRedLetters") private var showRedLetters = true

    @AppStorage("chapterPullNavigation") private var chapterPullNavigation = true
    var showDefaults = false

    var body: some View {
        @Bindable var app = app
        LabeledContent("Text size") {
            HStack {
                Slider(value: $app.fontSize, in: ScriptureTextSize.range, step: 1) {
                    Text("Text size")
                }
                .labelsHidden()
                Text("\(Int(app.fontSize)) pt")
                    .monospacedDigit()
                    .fixedSize()
            }
        }
        .id(SettingsTopic.typography)
        if showDefaults, app.fontSize != ScriptureTextSize.standard {
            Button("Restore default size (\(Int(ScriptureTextSize.standard)) pt)") {
                app.fontSize = ScriptureTextSize.standard
            }
        }
        Picker("Scripture font", selection: $app.scriptureFontFamily) {
            ForEach(ScriptureFont.options, id: \.id) { Text($0.label).tag($0.id) }
            if !ScriptureFont.options.contains(where: { $0.id == app.scriptureFontFamily }) {
                Text(app.scriptureFontFamily.capitalized).tag(app.scriptureFontFamily)
            }
        }
        Picker("Line spacing", selection: $app.lineHeight) {
            Text("Compact").tag("compact")
            Text("Comfortable").tag("comfortable")
            Text("Spacious").tag("spacious")
        }
        Picker("Text width", selection: $scriptureWidth) {
            ForEach(ScriptureWidth.allCases, id: \.self) { Text($0.label).tag($0) }
        }
        Toggle("Verse numbers", isOn: $showVerseNumbers)
            .id(SettingsTopic.verseStyle)
        Toggle("Words of Yeshua in red", isOn: $showRedLetters)
        Toggle("Pull to Change Chapters", isOn: $chapterPullNavigation)
            .id(SettingsTopic.interaction)
    }
}

/// The current reader tab's annotation key with Hide toggles (original: BiblePanel annotation key / Settings → Display).
struct ScriptureAnnotationOptions: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if let tab = app.activeTab, tab.tabType == .bible {
            let state = BibleState(tab.state)
            let editions = state.compareMode ? CompareColumn.resolved(in: tab.state).map(\.text) : [state.translation]
            let annotatedEditions = Array(Set(editions)).sorted().filter { AnnotationFilters.keys[$0] != nil }
            let hidden = Set((tab.state["hiddenAnnotations"]?.arrayValue ?? []).compactMap { $0.stringValue?.string })
            ForEach(annotatedEditions, id: \.self) { textId in
                let keys = AnnotationFilters.keys[textId] ?? []
                Section {
                    ForEach(keys) { key in
                        Toggle(isOn: Binding(get: { !hidden.contains(key.id) }, set: { show in
                            var next = hidden
                            if show { next.remove(key.id) } else { next.insert(key.id) }
                            app.update(tab.id, recordHistory: false) {
                                $0.state["hiddenAnnotations"] = .array(next.sorted().map { .string(JSString($0)) })
                            }
                        })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(key.symbol).font(.body.monospaced())
                                Text(key.meaning).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .clickableCursor()
                    }
                } header: {
                    Text("Annotations · \(textInfo(textId).short)")
                } footer: {
                    Text("Turn a marker off to hide it in this tab.")
                }
            }
        }
    }
}

/// Saved workspaces: open, rename, delete (saving happens from the session menu).
struct WorkspacesSettingsSection: View {
    @Environment(AppModel.self) private var app
    @State private var renaming: SavedWorkspace?
    @State private var name = ""
    @State private var deleting: SavedWorkspace?

    var body: some View {
        Section("Workspaces") {
            if app.savedWorkspaces.isEmpty {
                #if os(iOS)
                Text("No snapshots yet. Open Tabs, tap your workspace, then touch and hold the current workspace and choose Save Snapshot.").foregroundStyle(.secondary)
                #else
                Text("No snapshots yet. Open the workspace menu at the top of the sidebar, right-click a workspace and choose Save Snapshot.").foregroundStyle(.secondary)
                #endif
            }
            ForEach(app.savedWorkspaces) { w in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(w.name)
                        Text(Date(timeIntervalSince1970: Double(w.createdAt) / 1000), format: .dateTime.year().month().day())
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Open") { app.openWorkspace(w.id) }
                    Menu {
                        Button("Rename…") { name = w.name; renaming = w }
                        Button("Delete…", role: .destructive) { deleting = w }
                    } label: { Image(systemName: "ellipsis.circle") }
                        .menuStyle(.borderlessButton).fixedSize().accessibilityLabel("More for \(w.name)").clickableCursor()
                }
            }
        }
        .alert("Rename Workspace", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $name)
            Button("Rename") { if let w = renaming { app.renameWorkspace(w.id, to: name) }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .confirmationDialog("Delete \(deleting?.name ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Delete Workspace", role: .destructive) { if let w = deleting { app.deleteWorkspace(w.id) }; deleting = nil }
        } message: { Text("Open workspaces are not affected.") }
    }
}

extension SettingsView {
    static let shortcuts: [(String, String)] = [
        ("⌘T", "New tab"), ("⌘K", "Search Berean"), ("⌘L", "Change current tab"), ("⌘W", "Close tab"), ("⌘[  ⌘]", "Back · Forward"),
        ("⌥⌘←  ⌥⌘→", "Previous · next chapter"), ("⌘F  ⌘G", "Find in chapter · next match"), ("⌘C  ⇧⌘C", "Copy with reference · plain text"),
        ("⌥⌘C", "Compare texts"), ("⌥⌘I", "Study panel"), ("⇧⌘N", "New note"), ("⇧⌘D", "Today's note"), ("⌘Y", "History"),
        ("⇧⌘0", "New workspace"), ("⌃⌘S", "Show / hide sidebar"), ("⌘1 … ⌘5", "Spaces"), ("⌃Tab", "Next tab"),
        ("⌘B  ⌘I  ⌘U", "Bold · italic · underline (notes)"), ("⇧⌘X", "Strikethrough (notes)"), ("⇧⌘H", "Highlight (notes)"),
        ("⌥⌘1 … ⌥⌘3  ⌥⌘0", "Heading level · body text (notes)"), ("⇧⌘E", "Export note as Markdown"),
        ("⌥⇧⌘C", "Copy note text without formatting"), ("⌘=  ⌘−  ⌘0", "Scripture text size · reset"),
        ("⇧⌘B", "Presenter window"), ("⇧⌘P", "YouTube Picture in Picture"), ("⌃⌘C", "Messages"), ("⌘↩", "Send message"), ("⇧⌃Tab", "Previous tab"),
    ]
}

extension AppModel {
    var colorScheme: ColorScheme? { theme == "light" ? .light : theme == "dark" ? .dark : nil }
}

/// A searchable reference for the reader’s current bundled substitutions.
/// Per-rule switches persist to `wordReplacerRules` (the original apps' array; unknown fields and
/// custom rules are preserved) and every reader/search/preview/copy consumer reads that one set.
private struct WordReplacerSettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var matchingRules: [WordReplacerRule] {
        let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
        return app.wordReplacerRules.filter { rule in
            let searchable = ([rule.replacement, rule.strongsNum ?? ""] + rule.queries).joined(separator: " ")
            return terms.allSatisfy { searchable.localizedStandardContains($0) }
        }
    }

    var body: some View {
        @Bindable var app = app
        NavigationStack {
            Form {
                Section {
                    Toggle("Word Replacer", isOn: $app.wordReplacerEnabled)
                } footer: {
                    Text(app.wordReplacerEnabled
                         ? "Only rules matching this passage change the sample. Original text stays intact."
                         : "Turn on Word Replacer to adjust individual rules.")
                }
                Section {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Find a name or Strong’s number", text: $query)
                            .textFieldStyle(.plain).autocorrectionDisabled()
                        if !query.isEmpty {
                            Button { query = "" } label: {
                                Label("Clear Search", systemImage: "xmark.circle.fill")
                                    .labelStyle(.iconOnly).foregroundStyle(.secondary)
                                    #if os(iOS)
                                    .frame(width: 44, height: 44)
                                    #endif
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.interactivePlain)
                        }
                    }
                }
                if query.isEmpty {
                    Section("Reading sample") { SettingsReaderSample(theme: app.activeReaderTheme) }
                }
                let rules = matchingRules
                if app.wordReplacerRules.isEmpty {
                    Text("No replacement rules are available. Scripture uses the original names.").foregroundStyle(.secondary)
                } else if rules.isEmpty {
                    ContentUnavailableView {
                        Label("No matching rules", systemImage: "magnifyingglass")
                    } description: {
                        Text("Try a name or a Strong’s number such as H3068.")
                    } actions: {
                        Button("Clear Search") { query = "" }
                    }
                } else {
                    ruleSection("Divine Names", rules: rules.filter { $0.strongsNum != nil })
                    ruleSection("Names and Phrases", rules: rules.filter { $0.strongsNum == nil })
                }
            }
            .formStyle(.grouped)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Word Replacer")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Turn All On") { app.wordReplacerRuleSet.enableAll() }
                        .disabled(!app.wordReplacerEnabled || app.wordReplacerRules.allSatisfy(\.enabled))
                }
            }
        }
        #if os(macOS)
        .frame(width: 550, height: 620)
        #endif
    }

    @ViewBuilder private func ruleSection(_ title: String, rules: [WordReplacerRule]) -> some View {
        if !rules.isEmpty {
            Section(title) {
                ForEach(rules) { rule in
                    Toggle(isOn: Binding(get: { rule.enabled },
                                         set: { app.wordReplacerRuleSet.setEnabled(rule.id, $0) })) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(rule.strongsNum ?? rule.queries.joined(separator: " / "))
                                .foregroundStyle(.secondary)
                            Image(systemName: "arrow.right").font(.caption).foregroundStyle(.tertiary)
                            Text(rule.replacement).fontWeight(.medium)
                        }
                        if rule.strongsNum != nil {
                            Text("KJV + Apocrypha · matched by Strong’s number")
                                .font(.caption).foregroundStyle(.secondary)
                        } else if rule.wholeWord {
                            Text("Whole words").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .opacity(rule.enabled && app.wordReplacerEnabled ? 1 : 0.55)
                    }
                    .disabled(!app.wordReplacerEnabled)
                    .accessibilityLabel("\(rule.strongsNum ?? rule.queries.joined(separator: ", ")) to \(rule.replacement)")
                }
            }
        }
    }
}


/// Original HistorySection + the history half of DangerSection: per-tab back/forward depth, the
/// history log size, and clearing either. Notes and highlights are never touched.
private struct HistorySettingsSection: View {
    @Environment(AppModel.self) private var app
    @State private var confirmClearLog = false
    @State private var confirmClearNavigation = false

    var body: some View {
        @Bindable var app = app
        Section {
            Stepper(value: Binding(get: { app.tabNavMaxStack }, set: { app.tabNavMaxStack = $0 }), in: 10...1000, step: 10) {
                LabeledContent("Pages per tab", value: "\(app.tabNavMaxStack)")
            }
            .id(SettingsTopic.navigation)
        } header: { Text("Back and Forward") } footer: {
            Text("How many pages each tab remembers for Back and Forward. \(app.tabNavEntryCount) stored now.")
        }
        Section {
            Stepper(value: Binding(get: { app.historyMaxEntries }, set: { app.historyMaxEntries = $0 }), in: 50...10_000, step: 50) {
                LabeledContent("Entries kept", value: app.historyMaxEntries.formatted())
            }
            .id(SettingsTopic.retention)
        } header: { Text("History Log") } footer: {
            Text("Older entries are removed automatically when the limit is reached. Your notes and highlights are not affected.")
        }
        Section("Clear history") {
            if app.tabNavEntryCount > 0 {
                Button("Clear Back and Forward History…", role: .destructive) { confirmClearNavigation = true }
                    .confirmationDialog("Clear Back and Forward for all tabs?", isPresented: $confirmClearNavigation,
                                        titleVisibility: .visible) {
                        Button("Clear Navigation History", role: .destructive) { app.clearAllTabNavigation() }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("You’ll lose the previous and next pages for every tab. The History log will stay intact.")
                    }
            } else {
                Text("Back and Forward history is empty.").foregroundStyle(.secondary)
            }
            if app.historyService != nil {
                Button("Clear History Log…", role: .destructive) { confirmClearLog = true }
                    .confirmationDialog("Clear the entire history log?", isPresented: $confirmClearLog, titleVisibility: .visible) {
                        Button("Clear History Log", role: .destructive) {
                            guard app.historyService != nil else { return }
                            app.attempt("Couldn’t clear history") { try app.clearHistory() }
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Removes visits from History. Back and Forward, notes and highlights stay intact.")
                    }
            } else {
                Text("The history log is unavailable. Check that the library is open.").foregroundStyle(.secondary)
            }
        }
    }
}

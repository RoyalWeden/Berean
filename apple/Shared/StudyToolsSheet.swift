import SwiftUI
import BereanCore
import BereanNotes
import BereanWorkspace

extension View {
    func studyToolsSheet(app: AppModel) -> some View {
        modifier(StudyToolsPresentation(app: app))
    }
}

private extension AppModel {
    var toolsPassage: StudyToolsPassage? {
        guard let tab = activeTab, tab.tabType == .bible else { return nil }
        let reader = BibleState(tab.state)
        let edition: ChapterEdition
        let verses: Set<Int>
        if reader.compareMode {
            // A selected column may have a different chapter and raw verse
            // numbers than the parent tab. Never substitute the anchor.
            let columns = CompareColumn.resolved(in: tab.state)
            guard let saved = compareSelections[tab.id],
                  saved.passage == CompareColumn.passageKey(reader, columns),
                  saved.readerVerse == reader.verse,
                  saved.readerSavedSelection == tab.state["nativeSelectedVerses"],
                  saved.manualSavedSelection == tab.state[CompareVerseSelectionBookmark.field],
                  let target = saved.target, saved.selection.scope == target.scope,
                  !saved.selection.verses.isEmpty,
                  columns.contains(where: { $0.id == target.column && $0.historyKey == target.destination }) else { return nil }
            edition = target.edition
            verses = saved.selection.verses
        } else {
            guard tab.state["endChapter"]?.numberValue == nil else { return nil }
            edition = ChapterEdition(reader)
            let selected = readerSelectedVerses(in: tab.id, state: reader)
            verses = Set(selected.isEmpty ? reader.verse.map { [$0] } ?? [] : selected)
        }
        return StudyToolsPassage(textID: edition.text, book: edition.book, chapter: edition.chapter,
                                 verses: verses, edition: textInfo(edition.text).short)
    }
}

private struct StudyToolsDestination {
    let tool: StudyTool
    var trailID: String?
}

private struct StudyToolsPresentation: ViewModifier {
    let app: AppModel
    @AppStorage("studyTools.recent") private var recent = ""
    @State private var pending: (destination: StudyToolsDestination, workspace: String, generation: UInt64)?

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(get: { app.showStudyTools }, set: { app.showStudyTools = $0 }),
                      onDismiss: openDestination) {
            StudyToolsSheet(recent: $recent) { destination in
                guard app.showStudyTools, pending == nil else { return }
                pending = (destination, app.currentSessionId, app.navigationGestureGeneration)
                app.showStudyTools = false
            }
            .environment(app)
            #if os(macOS)
            .frame(minWidth: 440, idealWidth: 500, minHeight: 430, idealHeight: 560)
            #endif
        }
    }

    // Wait for the tools sheet to close before opening Trail, Messages or Help.
    private func openDestination() {
        guard let request = pending else { return }
        pending = nil
        guard app.currentSessionId == request.workspace, app.navigationGestureGeneration == request.generation,
              !app.showStudyTools, !app.showStudyTrail, !app.chatShown, !app.gettingStartedShown else { return }
        let destination = request.destination
        switch destination.tool {
        case .trail:
            app.studyTrailOpenRequest = destination.trailID
            app.showStudyTrail = true
        case .messages: app.openBereanLink(.chat())
        case .tags: app.openTags(intent: .currentTab)
        case .scripture: app.openSearch("", intent: .currentTab)
        case .lexicon: app.openLexiconSearch(intent: .currentTab)
        case .notes: app.openNotesHome(intent: .currentTab)
        case .history: app.openHistory(intent: .currentTab)
        case .calendar: app.openCalendar(intent: .currentTab)
        case .gettingStarted: app.gettingStartedShown = true
        }
        recent = destination.tool.remembered(in: recent)
    }
}

private struct StudyToolsSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Binding var recent: String
    let open: (StudyToolsDestination) -> Void
    @State private var query = ""
    @State private var naming: StudyToolsPassage?
    @State private var trailName = ""
    @State private var tagging = false
    @State private var failure: String?
    @State private var partialTrail: String?
    @State private var highlighted: StudyTool?
    #if os(iOS)
    private var metrics = IOSBrowserSearchDockMetrics()
    #else
    @State private var keyboardTarget: StudyTool?
    @FocusState private var focused: Bool
    #endif

    // Keep the phone's private dock metrics out of the caller's initializer
    // on toolchains that include defaulted DynamicProperty members.
    init(recent: Binding<String>, open: @escaping (StudyToolsDestination) -> Void) {
        self._recent = recent
        self.open = open
    }

    private var tools: [StudyTool] { StudyTool.matches(query, recent: recent) }
    private var searching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                VStack(spacing: 0) {
                    #if os(macOS)
                    searchBar
                    #endif
                    browser
                        .onChange(of: query) { _, _ in
                            highlighted = searching ? tools.first : nil
                            scroll.scrollTo("tools-top", anchor: .top)
                        }
                        #if os(macOS)
                        .onChange(of: keyboardTarget) { _, item in
                            if let item { scroll.scrollTo(item) }
                        }
                        #endif
                }
            }
            .navigationTitle("Study Tools")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            }
        }
        .alert("Start a Study Trail", isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } }),
               presenting: naming) { passage in
            TextField("Name", text: $trailName)
            Button("Cancel", role: .cancel) {}
            Button("Start") { startTrail(from: passage) }
                .disabled(trailName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: { passage in
            Text("Start with \(passage.label). You can turn on automatic chapter recording in the trail.")
        }
        .alert("Study Trail", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            if let id = partialTrail {
                Button("Open Trail") { open(.init(tool: .trail, trailID: id)) }
            } else { Button("OK", role: .cancel) {} }
        } message: { Text(failure ?? "") }
    }

    private var browser: some View {
        let choices = tools
        let recentCount = searching ? 0 : StudyTool.recent(recent).count
        return ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                Color.clear.frame(height: 1).id("tools-top")
                if !searching, let passage = app.toolsPassage {
                    sourceActions(passage).padding(.bottom, 10)
                }
                if choices.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    if recentCount > 0 {
                        heading("Recently Used")
                        rows(Array(choices.prefix(recentCount)))
                        heading("More Tools").padding(.top, 8)
                    }
                    rows(Array(choices.dropFirst(recentCount)))
                }
            }
            .padding(.horizontal, 12).padding(.bottom, 12)
        }
        #if os(iOS)
        .contentMargins(.bottom, metrics.clearance, for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
        .overlay(alignment: .bottom) {
            IOSModalSearchDock(prompt: "Find a study tool", query: $query, metrics: metrics, onSubmit: submit)
        }
        #endif
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func sourceActions(_ passage: StudyToolsPassage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(passage.label, systemImage: "book")
                .font(.headline).lineLimit(2).accessibilityAddTraits(.isHeader)
            FlowLayout(spacing: 8) {
                Button("New Trail", systemImage: "point.topleft.down.to.point.bottomright.curvepath") {
                    trailName = passage.label
                    naming = passage
                }
                .accessibilityHint("Start a trail with this passage")
                Button("Message", systemImage: "bubble.left") {
                    guard app.toolsPassage == passage else { return }
                    var drafts = app.studyMessageDraft ?? StudyMessageDraft()
                    drafts.offer(passage, in: app.currentSessionId)
                    app.studyMessageDraft = drafts
                    open(.init(tool: .messages))
                }
                .help("Prepare a reference for a local conversation")
                .accessibilityHint("Choose a conversation to insert this reference. Nothing is sent.")
                Button("Tag", systemImage: "tag") {
                    tagging = true
                    recent = StudyTool.tags.remembered(in: recent)
                }
                .accessibilityHint("Choose one or more tags for this passage")
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            #if os(iOS)
            .controlSize(.large)
            // Keep all three short actions on a standard phone row. At
            // accessibility sizes FlowLayout can still give each its own row.
            .labelStyle(.titleOnly)
            .font(.subheadline)
            #endif
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.065), in: .rect(cornerRadius: 18))
        .sheet(isPresented: $tagging) {
            let ranges = passage.ranges
            let target = TagRange(bookId: passage.book, chapter: Double(passage.chapter),
                                  spans: ranges.isEmpty ? nil : ranges.map { (Double($0.lowerBound), Double($0.upperBound)) },
                                  whole: ranges.isEmpty ? true : nil)
            TagPickerView(ranges: [target], label: passage.label, kind: ranges.isEmpty ? "chapter" : "verses")
                .environment(app)
        }
    }

    private func startTrail(from passage: StudyToolsPassage) {
        partialTrail = nil
        guard app.toolsPassage == passage, let service = app.studyTrailService else {
            failure = "Reopen Study Tools from the passage you want to collect."
            return
        }
        do {
            let created = try passage.startTrail(in: service, name: trailName,
                at: Int64(Date().timeIntervalSince1970 * 1000), makeID: AppModel.newId)
            if created.complete {
                open(.init(tool: .trail, trailID: created.id))
            } else {
                partialTrail = created.id
                failure = "Your trail was created, but some references could not be saved."
            }
        } catch { failure = "Your study trail could not be created." }
    }

    private func rows(_ tools: [StudyTool]) -> some View {
        ForEach(tools) { tool in
            let info = tool.details
            Button { open(.init(tool: tool)) } label: {
                HStack(spacing: 12) {
                    Image(systemName: info.symbol)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.tint).frame(width: 24)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(info.title).font(.body.weight(.medium))
                        Text(summary(tool)).font(.subheadline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if tool == .messages {
                        Image(systemName: "lock").foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 9)
                .contentShape(.rect)
                .background(Color.accentColor.opacity(highlighted == tool ? 0.10 : 0), in: .rect(cornerRadius: 12))
            }
            .buttonStyle(.interactivePlain)
            .id(tool)
            #if os(macOS)
            .onHover { inside in
                if inside { keyboardTarget = nil; highlighted = tool }
                else if highlighted == tool { highlighted = nil }
            }
            #endif
        }
    }

    private func summary(_ tool: StudyTool) -> String {
        if tool == .trail, let recording = app.studyTrailRecording {
            return recording.isPaused ? "Recording paused. Browse saved trails." : "Recording chapters as you read."
        }
        if tool == .messages, let offers = app.studyMessageDraft?.pending(in: app.currentSessionId), !offers.isEmpty {
            return offers.count == 1 ? "One reference waiting on this device." : "\(offers.count) references waiting on this device."
        }
        return tool.details.summary
    }

    private func submit() {
        if let choice = highlighted ?? (searching ? tools.first : nil) { open(.init(tool: choice)) }
    }

    #if os(macOS)
    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Find a study tool", text: $query).textFieldStyle(.plain)
                .focused($focused).onAppear { focused = true }
                .onSubmit(submit)
                .onKeyPress(.upArrow) { step(-1) }
                .onKeyPress(.downArrow) { step(1) }
            if !query.isEmpty {
                Button("Clear search", systemImage: "xmark.circle.fill") { query = ""; focused = true }
                    .buttonStyle(.interactivePlain).labelStyle(.iconOnly).foregroundStyle(.secondary)
            }
        }
        .font(.body)
        .padding(.horizontal, 12).frame(minHeight: 36)
        .glassEffectCompat(interactive: true)
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    private func step(_ direction: Int) -> KeyPress.Result {
        let items = tools
        guard !items.isEmpty else { return .ignored }
        let index = highlighted.flatMap { items.firstIndex(of: $0) } ?? (direction < 0 ? items.count : -1)
        highlighted = items[min(max(0, index + direction), items.count - 1)]
        keyboardTarget = highlighted
        return .handled
    }
    #endif
}

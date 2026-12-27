import SwiftUI
import BereanCore
import BereanNotes
import BereanWorkspace
import BereanReference
import BereanText

/// Transient per-reader state. Only IDs, query and passage details travel
/// in Back/Forward history. A note body or a result list never does.
struct StudyPaneVisit: Equatable {
    var held: StudyPassage?
    var query = ""
    var allNotes = false
    var chapterScope: String?
    var sort: StudyNoteSort?
    var openedNote: String?
    var references = ReferenceDisclosure()
}

@MainActor @Observable
final class StudyPaneState {
    var visit = StudyPaneVisit()
}

private extension InspectorTool {
    var title: String {
        switch self {
        case .notes: "Notes"
        #if os(macOS)
        case .lexicon: "Words"
        case .crossrefs: "References"
        #else
        case .lexicon: "Lexicon"
        case .crossrefs: "Cross Refs"
        #endif
        }
    }
}

extension StudyPanelSlots {
    /// Route actions from the Scripture reader to the pane that owns the tool.
    static func focus(_ panel: InspectorTool, in state: inout JSObject) {
        #if os(macOS)
        var slots = Self(state)
        if usesSplitPane(in: state), slots.secondaryTabs.contains(panel) {
            slots.focusSecondary(panel)
            slots.write(to: &state)
            return
        }
        #endif
        state["rightPanelTab"] = .string(JSString(panel.rawValue))
    }

    private static func usesSplitPane(in state: JSObject) -> Bool {
        #if os(macOS)
        switch ScriptureLayout(rawValue: BibleState(state).scriptureLayout) ?? .standard {
        case .standard, .panelBottom, .panelLeft, .notesWide, .scriptureWide: true
        default: false
        }
        #else
        false
        #endif
    }

    static func lexiconKey(in state: JSObject) -> JSString {
        #if os(macOS)
        if usesSplitPane(in: state), Self(state).secondaryTabs.contains(.lexicon) { return "rightPanelLexiconEntryB" }
        #endif
        return "rightPanelLexiconEntry"
    }
}

/// Snapshot the *passage* only. A held inspector can still navigate between
/// words without writing an old verse selection into the current chapter.
struct StudyPassage: Equatable {
    struct Owner: Hashable {
        let workspace: String
        let tab: String
    }

    let owner: Owner
    let book: String
    let chapter: Int
    let text: String
    var verse: Int?
    var selected: [Int]

    @MainActor init(_ app: AppModel, tab: String, reader: BibleState) {
        owner = Owner(workspace: app.currentSessionId, tab: tab)
        let source = app.studyEdition(in: tab, state: reader)
        book = source.book
        chapter = source.chapter
        text = source.text
        verse = app.studyVerse(in: tab, state: reader)
        selected = app.studySelectedVerses(in: tab, state: reader)
    }

    var words: [Int] { selected.isEmpty ? (verse.map { [$0] } ?? []) : selected }

    var passage: ResolvedPassage {
        let focus = verse.flatMap { selected.isEmpty || selected.contains($0) ? $0 : nil } ?? selected.min()
        return ResolvedPassage(textId: text, bookId: book, chapter: chapter, verse: focus,
                               verseGroups: consecutiveVerseRuns(Set(selected)))
    }

    @MainActor func isCurrent(in app: AppModel) -> Bool {
        guard app.currentSessionId == owner.workspace, let tab = app.activeTab,
              tab.id == owner.tab, tab.tabType == .bible else { return false }
        return self == StudyPassage(app, tab: tab.id, reader: BibleState(tab.state))
    }
}

/// A window inspector survives tab changes. Retire a previous word lookup
/// only for a fresh selection in the same reader, never for a newly focused tab.
struct StudyWordSelection: Equatable {
    let source: StudyPassage
    let slot: JSString
    let entry: String?
    let lookup: UUID?

    init(source: StudyPassage, state: JSObject, lookup: UUID? = nil) {
        self.source = source
        self.lookup = lookup
        slot = StudyPanelSlots.lexiconKey(in: state)
        entry = state[slot]?.stringValue?.string
    }

    @MainActor func clearPreviousEntry(after old: Self, in app: AppModel) {
        let changedPassage = source.book != old.source.book || source.chapter != old.source.chapter
            || source.text != old.source.text || source.words != old.source.words
        // Tapping the very same Strong’s number in a different passage is
        // a new lookup. Only an ordinary change of selection retires the entry.
        guard lookup == nil || lookup == old.lookup,
              source.owner == old.source.owner, changedPassage, !source.words.isEmpty,
              slot == old.slot, let entry, entry == old.entry, source.isCurrent(in: app),
              let state = app.activeTab?.state, StudyPanelSlots.lexiconKey(in: state) == slot,
              state[slot]?.stringValue?.string == entry else { return }
        app.clearLexiconEntry(in: source.owner.tab, key: slot)
    }
}

/// The Scripture tab's study panel for Notes, Lexicon, and Cross References.
struct StudyInspector: View {
    #if os(iOS)
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    #endif
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(AppModel.self) private var app
    let tabId: String
    var performStudyDestination: ((@escaping () -> Void) -> Void)?
    @AppStorage("crossrefSource") private var crossRefSource = "tske"

    #if os(macOS)
    @Environment(MacStudyPanes.self) private var panes: MacStudyPanes?
    private var held: StudyPassage? {
        get { app.studyPaneState(for: tabId).visit.held }
        nonmutating set { app.studyPaneState(for: tabId).visit.held = newValue }
    }
    @State private var dragToken = UUID()
    @State private var dropOnSecondary: Bool?
    #endif

    var body: some View {
        let state = app.findTab(tabId)?.state ?? JSObject()
        let reader = BibleState(state)
        let live = StudyPassage(app, tab: tabId, reader: reader)
        #if os(macOS)
        let slots = StudyPanelSlots(state)
        let source = displayed(live)
        #else
        let source = live
        #endif
        let selection = StudyWordSelection(source: source, state: state, lookup: app.studyLookupID(in: tabId, state: reader))
        Group {
            #if os(macOS)
            VStack(spacing: 0) {
                passageHeader(source, live: live, word: visibleWord(in: state, slots: slots))
                if let secondary = slots.secondary {
                    VSplitView {
                        pane(slots.primary, tabs: slots.primaryTabs, reader: reader, selection: selection, secondary: false)
                            .frame(minHeight: 120)
                        pane(secondary, tabs: slots.secondaryTabs, reader: reader, selection: selection, secondary: true)
                            .frame(minHeight: 120)
                    }
                } else {
                    pane(slots.primary, tabs: InspectorTool.allCases, reader: reader, selection: selection, secondary: false)
                }
            }
            #else
            pane(InspectorTool(rawValue: reader.rightPanelTab) ?? .lexicon, tabs: InspectorTool.allCases,
                 reader: reader, selection: selection, secondary: false)
            #endif
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .onChange(of: selection) { old, current in
            current.clearPreviousEntry(after: old, in: app)
        }
    }

    private func pane(_ panel: InspectorTool, tabs: [InspectorTool], reader: BibleState, selection: StudyWordSelection, secondary: Bool) -> some View {
        VStack(spacing: 0) {
            #if os(macOS)
            macPaneHeader(panel, tabs: tabs, secondary: secondary)
            #else
            HStack(spacing: 8) {
                if dynamicTypeSize.isAccessibilitySize {
                    Menu {
                        ForEach(tabs) { tool in
                            Button { focusTool(tool) } label: {
                                if tool == panel { Label(tool.title, systemImage: "checkmark") }
                                else { Text(tool.title) }
                            }
                        }
                    } label: {
                        Label(panel.title, systemImage: "chevron.up.chevron.down")
                            .font(.headline).frame(minHeight: 44)
                    }
                    .accessibilityLabel("Study pane, " + panel.title)
                    Spacer(minLength: 0)
                } else {
                    Picker("Study pane", selection: Binding(get: { panel }, set: { focusTool($0) })) {
                        ForEach(tabs) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                Button {
                    guard app.activeTab?.id == tabId else { return }
                    app.update(tabId, recordHistory: false) { $0.state["rightPanelOpen"] = .bool(false) }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(.quaternary, in: .circle)
                        .frame(width: 44, height: 44)
                        .contentShape(.circle)
                }
                .buttonStyle(.interactivePlain)
                .accessibilityLabel("Close Study Panel")
            }
            .padding(.horizontal, 10)
            // Clear the sheet's grab handle: its tap toggles the detent, and it sat over the
            // middle ("Lexicon") segment, so tapping Lexicon only resized the sheet.
            .padding(.top, 14)
            .padding(.bottom, 4)
            .background(Color(uiColor: .systemBackground).opacity(reduceTransparency ? 1 : 0.50))
            #endif
            Divider()
            panelContent(panel, st: reader, selection: selection)
                #if os(iOS)
                // The compact sheet floats above high-contrast verses. Keep the
                // toolbar translucent but put a stable surface behind long text.
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(Color(uiColor: .systemBackground).opacity(reduceTransparency ? 1 : 0.9).ignoresSafeArea())
                #else
                .frame(maxHeight: .infinity, alignment: .top)
                #endif
        }
    }

    private var ownsReader: Bool {
        app.activeTab?.id == tabId && app.activeTab?.tabType == .bible
    }

    private func focusTool(_ tool: InspectorTool) {
        guard ownsReader else { return }
        app.update(tabId, recordHistory: false) { StudyPanelSlots.focus(tool, in: &$0.state) }
    }

    #if os(macOS)
    private func displayed(_ live: StudyPassage) -> StudyPassage {
        guard let held, held.owner == live.owner else { return live }
        return held
    }

    private func passageHeader(_ source: StudyPassage, live: StudyPassage, word: String?) -> some View {
        let holding = held?.owner == live.owner
        let passage = source.passage
        let title = passage.label + (source.text == "lxx" ? " LXX" : "")
        let description = "\(passage.label) · \(textInfo(source.text).name)"
        let beside = "Open \(word ?? title) Beside"
        return HStack(spacing: 8) {
            Text(title)
                .font(.callout.weight(.semibold))
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(description)
                .accessibilityAddTraits(.isHeader)
                .help(description)
            Picker("Study passage", selection: Binding(get: { holding }, set: { hold in
                guard live.isCurrent(in: app), displayed(live) == source else { return }
                if hold { held = live }
                else { app.resumeStudyFollowing(live, displaying: source) }
            })) {
                Text("Follow").tag(false)
                Text("Hold").tag(true)
            }
            .labelsHidden().pickerStyle(.segmented).fixedSize()
            .help(holding ? "Holding \(description). Choose Follow to return to the reader." : "Follow the reader, or hold this passage while you read elsewhere.")
            if let panes {
                Button {
                    guard live.isCurrent(in: app), displayed(live) == source,
                          let state = app.activeTab?.state else { return }
                    let slots = StudyPanelSlots(state)
                    guard word == visibleWord(in: state, slots: slots) else { return }
                    panes.openBeside(app, readerID: tabId, passage: passage, word: word)
                } label: {
                    Label(beside, systemImage: "rectangle.split.2x1")
                        .labelStyle(.iconOnly).frame(width: 28, height: 28).optionHover()
                }
                .buttonStyle(.interactivePlain)
                .help(beside)
                .accessibilityIdentifier("Study.OpenBeside")
            }
        }
        .padding(.horizontal, 12).padding(.top, 9)
    }

    private func visibleWord(in state: JSObject, slots: StudyPanelSlots) -> String? {
        guard slots.primary == .lexicon || slots.secondary == .lexicon,
              let entry = state[StudyPanelSlots.lexiconKey(in: state)]?.stringValue?.string,
              !entry.isEmpty else { return nil }
        return entry
    }

    private func macPaneHeader(_ panel: InspectorTool, tabs: [InspectorTool], secondary: Bool) -> some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(tabs) { tool in
                    Button { focusTool(tool) } label: {
                        Text(tool.title)
                            .font(.callout.weight(tool == panel ? .semibold : .regular))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(tool == panel ? Color.accentColor.opacity(0.16) : .clear, in: .rect(cornerRadius: 6))
                            .contentShape(.rect)
                    }
                    .buttonStyle(.interactivePlain)
                    .accessibilityAddTraits(tool == panel ? .isSelected : [])
                    .draggable(dragPayload(tool)) {
                        Text(tool.title).font(.callout.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(.regularMaterial, in: .capsule)
                    }
                }
            }
            .padding(2)
            .background(.quaternary.opacity(0.55), in: .rect(cornerRadius: 8))
            paneActions(secondary: secondary)
        }
        .padding(10)
        .background(dropOnSecondary == secondary ? Color.accentColor.opacity(0.13) : .clear)
        .contentShape(.rect)
        .dropDestination(for: String.self) { items, _ in
            guard ownsReader, let payload = items.first,
                  let tool = InspectorTool.allCases.first(where: { dragPayload($0) == payload }) else { return false }
            let slots = StudyPanelSlots(app.findTab(tabId)?.state ?? JSObject())
            if secondary {
                guard slots.primaryTabs.contains(tool), slots.primaryTabs.count > 1 else { return false }
            } else {
                guard slots.secondaryTabs.contains(tool) else { return false }
            }
            changeSlots { $0.move(tool, toSecondary: secondary) }
            return true
        } isTargeted: { targeted in
            if targeted { dropOnSecondary = secondary }
            else if dropOnSecondary == secondary { dropOnSecondary = nil }
        }
    }

    private func dragPayload(_ tool: InspectorTool) -> String {
        "\(dragToken)|\(tabId)|\(tool.rawValue)"
    }

    private func paneActions(secondary: Bool) -> some View {
        let slots = StudyPanelSlots(app.findTab(tabId)?.state ?? JSObject())
        return Menu {
            if secondary {
                ForEach(slots.secondaryTabs) { panel in
                    Button("Move \(panel.title) to Main Pane") { changeSlots { $0.move(panel, toSecondary: false) } }
                }
                Button("Close Second Pane") { changeSlots { $0.closeSecondary() } }
            } else {
                ForEach(slots.primaryTabs) { panel in
                    Button("Move \(panel.title) to Second Pane") { changeSlots { $0.move(panel, toSecondary: true) } }
                        .disabled(slots.primaryTabs.count < 2)
                }
            }
        } label: {
            Label(secondary ? "Second Pane Actions" : "Study Pane Actions", systemImage: "ellipsis.circle")
                .labelStyle(.iconOnly)
                .frame(width: 28, height: 28)
                .optionHover()
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().clickableCursor()
    }

    private func changeSlots(_ change: (inout StudyPanelSlots) -> Void) {
        guard ownsReader else { return }
        app.changeStudyLayout(in: tabId) { state in
            var slots = StudyPanelSlots(state)
            change(&slots)
            slots.write(to: &state)
        }
    }
    #endif

    @ViewBuilder private func panelContent(_ panel: InspectorTool, st: BibleState, selection: StudyWordSelection) -> some View {
        let source = selection.source
        if panel == .notes {
            VerseNotesView(bookId: source.book, chapter: source.chapter, verse: source.verse,
                           textId: source.text, selectedVerses: Set(source.selected),
                           allowsChapterScope: true, embeddedInInspector: true, studyState: app.studyPaneState(for: tabId),
                           editInSheet: performStudyDestination.map { route in
                               { noteID, query in
                                   route { app.openNote(noteID, fromList: tabId, intent: .currentTab, matching: query) }
                               }
                           },
                           showNoteCrossReferences: { verse, selected in
                               showReferences(for: source, verse: verse, selected: selected.sorted())
                           })
                .id(source.owner)
        } else if panel == .crossrefs {
            CrossRefsView(bookId: source.book, chapter: source.chapter, verse: source.verse,
                          textId: source.text, selectedVerses: source.selected,
                          sourceTabID: tabId, performDestination: performStudyDestination,
                          studyState: app.studyPaneState(for: tabId))
        } else {
            StudyLexiconContent(tabId: tabId, reader: st, lexiconKey: selection.slot,
                                performDestination: performStudyDestination, passage: source)
        }
    }

    private func showReferences(for source: StudyPassage, verse: Int?, selected: [Int]) {
        guard ownsReader, app.currentSessionId == source.owner.workspace else { return }
        #if os(macOS)
        if var snapshot = held, snapshot.owner == source.owner {
            guard snapshot == source else { return }
            snapshot.verse = verse
            snapshot.selected = selected
            held = snapshot
        } else {
            guard source.isCurrent(in: app) else { return }
            app.focusStudyVerse(verse, in: tabId, selectedVerses: selected)
        }
        #else
        guard source.isCurrent(in: app) else { return }
        app.focusStudyVerse(verse, in: tabId, selectedVerses: selected)
        #endif
        crossRefSource = "notes"
        let pane = app.studyPaneState(for: tabId)
        pane.visit.references.followSelection()
        pane.visit.references.source = "notes"
        focusTool(.crossrefs)
    }
}

extension AppModel {
    func resetPassageNoteScope(in tabID: String) {
        let pane = studyPaneState(for: tabID)
        guard pane.visit.held == nil else { return }
        pane.visit.query = ""
        pane.visit.openedNote = nil
        pane.visit.chapterScope = nil
        pane.visit.allNotes = false
    }

    /// Rows and their links can outlive the selection while a query completes.
    /// Accept only a word in the currently displayed passage and inspector slot.
    func openStudyWord(_ number: String, verse: Int, from source: StudyPassage, slot: JSString) {
        let id = source.owner.tab
        guard !number.isEmpty, source.owner.workspace == currentSessionId, source.words.contains(verse),
              let tab = activeTab, tab.id == id, tab.tabType == .bible,
              StudyPanelSlots.lexiconKey(in: tab.state) == slot, tab.state[slot]?.stringValue == nil else { return }
        if var held = studyPaneVisit(in: id)?.held {
            guard held == source else { return }
            held.verse = verse
            studyPaneState(for: id).visit.held = held
        } else {
            guard source.isCurrent(in: self) else { return }
            focusStudyVerse(verse, in: id, selectedVerses: source.selected, lookup: UUID())
        }
        let chapter = ChapterEdition(book: source.book, chapter: source.chapter, text: source.text)
        recordStudyStrongsLookup(number, from: chapter, verse: verse)
        navigateLexicon(number, in: id)
    }

    /// Reader and Compare use the same inspector. An explicit study action
    /// should show the passage requested, even after searching All Notes.
    func showPassageStudy(_ tool: InspectorTool, in tabID: String, source: ChapterEdition,
                          verse: Int?, selected: [Int], column: CompareBookmarkColumn? = nil) {
        guard let tab = activeTab, tab.id == tabID, tab.tabType == .bible,
              studyPaneVisit(in: tabID)?.held == nil else { return }
        let reader = BibleState(tab.state)
        guard reader.compareMode || ChapterEdition(reader) == source else { return }
        focusStudyVerse(verse, in: tabID, selectedVerses: selected, source: source, column: column)
        if tool == .notes { resetPassageNoteScope(in: tabID) }
        if tool == .crossrefs { studyPaneState(for: tabID).visit.references.followSelection() }
        if tool == .lexicon {
            let key = StudyPanelSlots.lexiconKey(in: tab.state)
            if tab.state[key] != nil { clearLexiconEntry(in: tabID, key: key) }
        }
        update(tabID, recordHistory: false) { tab in
            tab.state["rightPanelOpen"] = .bool(true)
            StudyPanelSlots.focus(tool, in: &tab.state)
        }
    }
}

#if os(macOS)
/// A reader action may target a different passage from a held inspector, or
/// a tool the current layout deliberately omits. Keep the layout and inspector
/// intact. Package the first definition with the item shown by the sheet.
@Observable final class PassageStudyPreview: Identifiable {
    let id = UUID()
    let visit: NavigationGestureVisit
    let tool: InspectorTool
    let source: ChapterEdition
    let verse: Int?
    let selected: [Int]
    var word: (number: String, verse: Int?)?
    var referenceSource: String?

    init(visit: NavigationGestureVisit, tool: InspectorTool, source: ChapterEdition,
         verse: Int?, selected: [Int], word: String?) {
        self.visit = visit
        self.tool = tool
        self.source = source
        self.verse = verse
        self.selected = selected
        self.word = word.map { ($0, verse) }
    }

    var passage: ResolvedPassage {
        ResolvedPassage(textId: source.text, bookId: source.book, chapter: source.chapter,
                        verse: verse, verseGroups: consecutiveVerseRuns(Set(selected)))
    }
}

extension AppModel {
    func studyPreviewIfNeeded(_ tool: InspectorTool, in tabID: String, source: ChapterEdition,
                              verse: Int?, selected: [Int], word: String? = nil) -> PassageStudyPreview? {
        guard let tab = activeTab, tab.id == tabID, tab.tabType == .bible else { return nil }
        let reader = BibleState(tab.state)
        guard reader.compareMode || ChapterEdition(reader) == source else { return nil }
        let layout = ScriptureLayout(rawValue: reader.scriptureLayout) ?? .standard
        let supportsTool = switch tool {
        case .notes: layout.showsNotes
        case .lexicon: layout.showsLexicon
        case .crossrefs: layout.showsReferences
        }
        guard !supportsTool || studyPaneVisit(in: tabID)?.held != nil else { return nil }
        return PassageStudyPreview(visit: navigationGestureVisit, tool: tool, source: source,
                                   verse: verse, selected: selected, word: word)
    }

    func resumeStudyFollowing(_ live: StudyPassage, displaying held: StudyPassage) {
        let id = live.owner.tab
        guard live.isCurrent(in: self), studyPaneVisit(in: id)?.held == held,
              let tab = activeTab else { return }
        studyPaneState(for: id).visit.held = nil
        if live != held {
            // Releasing Hold onto an empty chapter selection also retires
            // the old word. No future view update should have to infer it.
            clearLexiconEntry(in: id, key: StudyPanelSlots.lexiconKey(in: tab.state))
        }
    }
}

struct PassageStudySheet: ViewModifier {
    @Environment(AppModel.self) private var app
    let tabID: String
    @Binding var presented: PassageStudyPreview?
    @State private var pending = DeferredTabDestination()

    func body(content: Content) -> some View {
        content.sheet(item: $presented, onDismiss: {
            let action = pending.take(at: app.navigationGestureVisit)
            action?()
        }) { detail in
            preview(detail)
                .onChange(of: app.navigationGestureVisit) { _, visit in
                    if visit != detail.visit, presented?.id == detail.id { presented = nil }
                }
        }
    }

    private func preview(_ detail: PassageStudyPreview) -> some View {
        let source = detail.source
        let title = switch detail.tool {
        case .notes: "Verse Notes"
        case .lexicon: "Study Words"
        case .crossrefs: "Cross References"
        }
        let description = detail.passage.label + (source.text == "kjva" ? "" : " · " + textInfo(source.text).short)
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    if detail.tool == .lexicon {
                        Text(description).font(.callout).foregroundStyle(.secondary)
                            .lineLimit(2).truncationMode(.middle).help(description)
                    } else if source.text != "kjva" && source.text != "lxx" {
                        Text(textInfo(source.text).name).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                Button("Done") { presented = nil }
                    .controlSize(.large).keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            Divider()
            if detail.tool == .notes {
                VerseNotesView(bookId: source.book, chapter: source.chapter, verse: detail.verse, textId: source.text,
                               selectedVerses: Set(detail.selected), allowsChapterScope: true,
                               editInSheet: { id, query in
                                   finish(detail) { app.openNote(id, fromList: tabID, intent: .currentTab, matching: query) }
                               })
            } else if detail.tool == .lexicon {
                if let word = detail.word {
                    let passage = ResolvedPassage(textId: source.text, bookId: source.book, chapter: source.chapter,
                                                  verse: word.verse)
                    ReaderWordDefinition(word: passage.label, numbers: [word.number], open: { id in
                        finish(detail) { app.openLexicon(id, intent: .currentTab) }
                    }, done: { detail.word = nil }, doneTitle: "Back to Words", studySheet: true)
                    .id(word.number)
                    .padding(.horizontal, 18).padding(.vertical, 14)
                    Divider()
                }
                SelectedVersesStrongsView(bookId: source.book, chapter: source.chapter,
                    textId: source.text, verses: detail.selected, openWord: { number, verse in
                        guard presented?.id == detail.id, app.navigationGestureVisit == detail.visit else { return }
                        app.recordStudyStrongsLookup(number, from: source, verse: verse)
                        detail.word = (number, verse)
                    }, openSearch: {
                        finish(detail) { app.openLexiconSearch(intent: .currentTab) }
                    }, inPreview: true, emphasizedNumber: detail.word?.number, emphasizedVerse: detail.word?.verse)
            } else {
                CrossRefsView(bookId: source.book, chapter: source.chapter, verse: detail.verse, textId: source.text,
                              selectedVerses: detail.selected, sourceTabID: tabID,
                              performDestination: { action in finish(detail, action) },
                              previewSource: detail.referenceSource ?? UserLibrary.defaults.string(forKey: "crossrefSource") ?? "tske")
            }
        }
        .frame(minWidth: 396, idealWidth: 470, minHeight: 380,
               idealHeight: detail.tool == .lexicon && detail.selected.count <= 1 ? 430 : 540, alignment: .top)
        .accessibilityIdentifier("Study.Preview")
    }

    private func finish(_ detail: PassageStudyPreview, _ action: @escaping () -> Void) {
        guard presented?.id == detail.id, detail.visit == app.navigationGestureVisit,
              pending.enqueue(from: tabID, visit: detail.visit, action: action) else { return }
        presented = nil
    }
}
#endif

struct StudyLexiconContent: View {
    @Environment(AppModel.self) private var app
    let tabId: String
    let reader: BibleState
    let lexiconKey: JSString
    var performDestination: ((@escaping () -> Void) -> Void)?

    var passage: StudyPassage?

    var body: some View {
        let source = passage ?? StudyPassage(app, tab: tabId, reader: reader)
        let verses = source.words
        if let id = app.findTab(tabId)?.state[lexiconKey]?.stringValue?.string {
            let canGoBack = app.canGoBackInLexicon(tabId: tabId, key: lexiconKey)
            LexiconEntryView(strongsId: id, tabId: tabId, model: app, compact: true,
                             inspectorKey: lexiconKey, inspectorEdition: ChapterEdition(reader),
                             performDestination: performDestination,
                             compactBack: canGoBack || !verses.isEmpty ? (!canGoBack || app.lexiconBackReturnsToVerses(tabId: tabId, key: lexiconKey), {
                                 app.goBackInLexicon(tabId: tabId, key: lexiconKey)
                             }) : nil)
                .id(tabId + "|" + lexiconKey.string + "|" + ChapterEdition(reader).key + "|" + id)
        } else if !verses.isEmpty {
            SelectedVersesStrongsView(bookId: source.book, chapter: source.chapter,
                                      textId: source.text, verses: verses, openWord: { number, verse in
                app.openStudyWord(number, verse: verse, from: source, slot: lexiconKey)
            }, openSearch: openSearch)
        } else {
            let edition = ChapterEdition(book: source.book, chapter: source.chapter, text: source.text)
            StudyWordPrompt(edition: edition, openSearch: openSearch)
                .id(edition)
        }
    }

    private func openSearch() {
        let action = {
            guard app.activeTab?.id == tabId, app.activeTab?.tabType == .bible else { return }
            app.openLexiconSearch(intent: .currentTab)
        }
        if let performDestination { performDestination(action) } else { action() }
    }
}

private struct StudyWordPrompt: View {
    @Environment(AppModel.self) private var app
    let edition: ChapterEdition
    let openSearch: () -> Void
    @State private var indexed: Bool?

    var body: some View {
        Group {
            if let indexed {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(Reference.readerChapterLabel(edition.book, edition.chapter, textId: edition.text)
                             + (edition.text == "lxx" ? " LXX" : ""))
                            .font(.headline)
                        Text(indexed
                             ? "Select a verse to see its words, or open a Strong’s number."
                             : "This chapter of \(textInfo(edition.text).name) has no Strong’s numbers. You can still look up a word or number.")
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Button("Search Lexicon", systemImage: "magnifyingglass", action: openSearch)
                            .buttonStyle(.bordered)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                }
            } else {
                ProgressView("Checking word index…")
            }
        }
        .task(id: edition) {
            let chapter = await app.readerChapter(edition)
            guard !Task.isCancelled else { return }
            indexed = chapter.hasStrongs
        }
    }
}

#if os(macOS)
import BereanBible

/// An app-owned field editor can apply a location selection when it actually
/// becomes first responder, rather than guessing when SwiftUI has mounted it.
private struct PaletteQueryField: NSViewRepresentable {
    @Binding var text: String
    @Binding var focused: Bool
    let selectionRequest: UUID?
    let focusRequest: UUID?
    let browseID: UUID?
    let placeholder: String
    let submit: (Bool) -> Void
    let fullSearch: () -> Bool
    let move: (Int) -> Void
    let browse: () -> Bool
    let back: () -> Bool
    let cancel: () -> Void
    let ready: (NSTextField) -> Void

    final class Field: NSTextField {
        var attached: (() -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { attached?() }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.isEditable = true
        field.isSelectable = true
        field.isBezeled = false
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 18)
        field.cell?.usesSingleLineMode = true
        field.lineBreakMode = .byClipping
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.stringValue = text
        field.placeholderString = placeholder
        field.delegate = context.coordinator
        field.attached = { [weak field, weak coordinator = context.coordinator] in
            guard let field else { return }
            coordinator?.focus(field)
        }
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        field.placeholderString = placeholder
        field.setAccessibilityLabel(placeholder)
        coordinator.updateText(field)
        coordinator.updateFocus(field)
    }

    @MainActor final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: PaletteQueryField
        private var selectedRequest: UUID?
        private var handledFocusRequest: UUID?
        private var browseID: UUID?
        private var rootTextSelection: NSRange?
        private var wantedFocus = false
        private var focusQueued = false
        init(_ parent: PaletteQueryField) { self.parent = parent }

        func updateText(_ field: Field) {
            let editor = field.currentEditor() as? NSTextView
            let changedLevel = browseID != parent.browseID
            // SwiftUI may update with an earlier value while AppKit is replaying
            // keystrokes. At the same level the field editor already owns those edits.
            guard changedLevel || editor == nil else { return }
            if changedLevel, parent.browseID != nil { rootTextSelection = editor?.selectedRange() }
            if let editor {
                if editor.string != parent.text { editor.string = parent.text }
            } else if field.stringValue != parent.text {
                field.stringValue = parent.text
            }
            browseID = parent.browseID
        }

        func updateFocus(_ field: Field) {
            let requested = parent.focused
            if requested && (!wantedFocus || handledFocusRequest != parent.focusRequest) {
                handledFocusRequest = parent.focusRequest
                focus(field)
            }
            else { applySelection(field) }
            wantedFocus = requested
        }

        func focus(_ field: Field) {
            guard field.window != nil, !focusQueued else { return }
            focusQueued = true
            // Complete SwiftUI's attachment transaction before claiming the
            // field editor. This is a lifecycle pass, not a timed retry.
            DispatchQueue.main.async { [weak self, weak field] in
                guard let self else { return }
                self.focusQueued = false
                guard self.parent.focused, let field, let window = field.window else { return }
                if field.currentEditor() == nil { window.makeFirstResponder(field) }
                self.applySelection(field)
                self.parent.ready(field)
            }
        }

        private func applySelection(_ field: NSTextField) {
            guard let editor = field.currentEditor() as? NSTextView else { return }
            let length = (editor.string as NSString).length
            if parent.browseID == nil, let selection = rootTextSelection {
                let location = min(selection.location, length)
                editor.setSelectedRange(NSRange(location: location, length: min(selection.length, length - location)))
                rootTextSelection = nil
                return
            }
            guard let request = parent.selectionRequest, selectedRequest != request else { return }
            editor.setSelectedRange(NSRange(location: 0, length: length))
            selectedRequest = request
        }

        func controlTextDidBeginEditing(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            applySelection(field)
            DispatchQueue.main.async { [weak self] in self?.parent.focused = true }
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            publishText(field.currentEditor()?.string ?? field.stringValue)
        }

        private func publishText(_ value: String) {
            // Never apply a delayed initial selection over real user input.
            selectedRequest = parent.selectionRequest
            if parent.text != value { parent.text = value }
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            let request = parent.focusRequest
            DispatchQueue.main.async { [weak self, weak field] in
                guard let self, let field, field.currentEditor() == nil, self.parent.focusRequest == request else { return }
                self.parent.focused = false
            }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            switch command {
            case #selector(NSResponder.moveDown(_:)): parent.move(1)
            case #selector(NSResponder.moveUp(_:)): parent.move(-1)
            case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
                let modifiers = NSApp.currentEvent?.modifierFlags.intersection([.command, .shift, .control, .option]) ?? []
                if modifiers == .command {
                    publishText(textView.string)
                    return parent.fullSearch()
                }
                guard command == #selector(NSResponder.insertNewline(_:)), !modifiers.contains(.command) else { return false }
                publishText(textView.string)
                parent.submit(modifiers.contains(.shift))
            case #selector(NSResponder.insertTab(_:)):
                publishText(textView.string)
                return parent.browse()
            case #selector(NSResponder.insertBacktab(_:)): return parent.back()
            case #selector(NSResponder.cancelOperation(_:)): parent.cancel()
            default: return false
            }
            return true
        }
    }
}

/// The Mac palette uses the same results for routine navigation and explicit New Tab.
private struct PaletteFooterButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false
    var active = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.primary.opacity(enabled ? (configuration.isPressed ? 0.12 : hovered || active ? 0.07 : 0) : 0), in: .capsule)
            .contentShape(.capsule)
            .opacity(enabled ? 1 : 0.45)
            .clickableCursor(enabled)
            .onHover { hovered = $0 }
            .animation(.easeOut(duration: 0.10), value: hovered)
    }
}

struct CommandPalette: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openWindow) private var openWindow
    let newTab: Bool
    let resultsHeight: CGFloat
    let close: () -> Void
    @State private var text = ""
    @State private var samples: ScriptureDiscovery.Samples?
    @State private var resultSelection: (query: String, id: Item.ID)?
    @State private var strongsPreview: (id: String, text: String)?
    @State private var passagePreview: (passage: ResolvedPassage, text: String)?
    @State private var noteRetry = 0
    @State private var noteResults: (query: String, hits: [QuickNoteHit], excerpts: [String: AttributedString], unavailable: Bool, revision: Int)?
    private var rootNoteRequest: NoteLookupRequest {
        NoteLookupRequest(query: trimmed, revision: app.notesRevision, retry: noteRetry)
    }
    @State private var videoHits: (query: String, hits: [TranscriptService.SearchHit]) = ("", [])
    @State private var actionsShown = false
    @State private var focused = true
    @State private var focusRequest: UUID?
    @State private var browseMode: BrowseMode?
    @State private var browseText = ""
    @State private var browseSelection: Item.ID?
    @State private var browseResponse: BrowseResponse?
    @State private var browseRetryRevision = 0
    @State private var unavailableNoteID: String?

    private enum BrowseKind: String {
        case scripture = "Texts"
        case notes = "Notes"
    }

    private struct BrowseMode {
        let id = UUID()
        let kind: BrowseKind
        let newTab: Bool
        let currentTab: Bool
        let sourceTabID: String?
        let workspaceID: String
    }

    private struct BrowseRequest: Equatable {
        let id: UUID
        let kind: BrowseKind
        let query: String
        let discovery: ScriptureDiscovery?
        var keyword: String { discovery?.keyword ?? query }
        let notesRevision: Int?
        let retryRevision: Int
    }

    private struct BrowseResponse {
        let request: BrowseRequest
        var notes: [QuickNoteHit] = []
        var verses: [ScriptureDiscovery.Verse] = []
        var snippets: [String: NoteSearchSnippet] = [:]
        var hasMore = false
        var unavailable = false
    }

    private static let browseLimit = 20

    init(newTab: Bool, location: AppModel.LocationRequest?, resultsHeight: CGFloat, close: @escaping () -> Void) {
        self.newTab = newTab
        self.resultsHeight = resultsHeight
        self.close = close
        let initial = location?.text ?? ""
        _text = State(initialValue: initial)
    }

    private struct Item: Identifiable {
        let id: String
        let group: String
        let title: String
        let detail: String
        let symbol: String
        var excerpt: String? = nil
        var richExcerpt: AttributedString? = nil
        var offersOpenMenu = false
        var browseKind: BrowseKind? = nil
        var notePreview: QuickNoteHit? = nil
        var hasNoteTitle = false
        var opensNewTab = false
        var actionLabel: String? = nil
        var sourceRestore: (name: String, run: () -> Void)?
        var hasActions: Bool { offersOpenMenu || sourceRestore != nil }
        let run: (_ inNewTab: Bool) -> Void
    }

    var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var prefersActiveTab: Bool { !newTab && app.canChangeCurrentTab }

    private var browseRequest: BrowseRequest? {
        guard let browseMode else { return nil }
        let query = browseText.trimmingCharacters(in: .whitespacesAndNewlines)
        return BrowseRequest(id: browseMode.id, kind: browseMode.kind, query: query,
                             discovery: browseMode.kind == .scripture ? ScriptureDiscovery(query, app: app) : nil,
                             notesRevision: browseMode.kind == .notes ? app.notesRevision : nil,
                             retryRevision: browseRetryRevision)
    }

    private var currentBrowseResponse: BrowseResponse? {
        guard let browseResponse, browseResponse.request == browseRequest else { return nil }
        return browseResponse
    }

    private func browseKind(for item: Item, query: String) -> BrowseKind? {
        guard let kind = item.browseKind else { return nil }
        let keyword = kind == .scripture ? app.editionQualifiedQuery(query)?.query ?? query : query
        return keyword.utf16.count >= 2 ? kind : nil
    }

    private func beginBrowse(_ item: Item) -> Bool {
        guard browseMode == nil, !actionsShown, let kind = browseKind(for: item, query: trimmed) else { return false }
        resultSelection = (trimmed, item.id)
        browseText = text
        browseSelection = nil
        browseResponse = nil
        unavailableNoteID = nil
        browseMode = BrowseMode(kind: kind, newTab: newTab, currentTab: prefersActiveTab,
                                sourceTabID: app.activeTab?.id, workspaceID: app.currentSessionId)
        requestFocus()
        return true
    }

    private func endBrowse() -> Bool {
        guard browseMode != nil, !actionsShown else { return false }
        browseMode = nil
        browseResponse = nil
        browseSelection = nil
        unavailableNoteID = nil
        requestFocus()
        return true
    }

    private func requestFocus() {
        focused = true
        focusRequest = UUID()
    }

    private func exitLevel() {
        if actionsShown { actionsShown = false }
        else if !endBrowse() { close() }
    }

    private func loadBrowseResults(_ request: BrowseRequest) async {
        guard request.keyword.utf16.count >= 2 else { return }
        // Coalesce typing and discard completions from older browse sessions.
        do { try await Task.sleep(for: .milliseconds(160)) } catch { return }
        guard !Task.isCancelled, request == browseRequest else { return }
        var response = BrowseResponse(request: request)
        switch request.kind {
        case .notes:
            if let reader = app.studyNoteReader,
               let matches = try? await reader.quickNotes(request.keyword, limit: Self.browseLimit + 1, detail: .browse) {
                guard !Task.isCancelled, request == browseRequest else { return }
                response.notes = Array(matches.prefix(Self.browseLimit))
                response.hasMore = matches.count > Self.browseLimit
                for note in response.notes {
                    guard let preview = note.preview else { continue }
                    response.snippets[note.id] = NoteSearchSnippet(preview, title: note.title, query: request.keyword)
                }
            } else {
                response.unavailable = true
            }
        case .scripture:
            guard let discovery = request.discovery,
                  let result = try? await discovery.verses(limit: Self.browseLimit, bible: app.bible, lexicon: app.lexicon),
                  !Task.isCancelled, request == browseRequest else { return }
            response.hasMore = result.hasMore
            response.verses = discovery.rows(result.hits)
        }
        guard !Task.isCancelled, request == browseRequest else { return }
        unavailableNoteID = nil
        browseResponse = response
    }

    private func sourceTabIsCurrent(_ mode: BrowseMode) -> Bool {
        mode.currentTab && mode.sourceTabID != nil && app.activeTab?.id == mode.sourceTabID
            && app.currentSessionId == mode.workspaceID
    }

    private func browseItems(_ mode: BrowseMode, response: BrowseResponse?) -> [Item] {
        guard let response else { return [] }
        let current = sourceTabIsCurrent(mode)
        let needsNew = mode.newTab
        if mode.kind == .notes {
            return response.notes.filter { $0.id != unavailableNoteID }.map { note in
                if note.pinned {
                    return Item(id: "browse-note-\(note.id)", group: "", title: note.rowTitle,
                                detail: NotesHomeView.dateLabel(note.updatedAt), symbol: "pin.fill",
                                richExcerpt: response.snippets[note.id]?.row, notePreview: note,
                                actionLabel: "Open Sticky Note") { _ in openWindow.sticky(app, noteID: note.id) }
                }
                return Item(id: "browse-note-\(note.id)", group: "", title: note.rowTitle,
                     detail: NotesHomeView.dateLabel(note.updatedAt), symbol: "note.text",
                     richExcerpt: response.snippets[note.id]?.row, offersOpenMenu: true, notePreview: note,
                     opensNewTab: needsNew, actionLabel: needsNew ? "Open in New Tab" : current ? "Change Current Tab" : "Open Note") { inNewTab in
                    app.openNote(note.id, newTab: needsNew || inNewTab, preferActiveTab: sourceTabIsCurrent(mode),
                                 matching: response.request.keyword)
                }
            }
        }
        return response.verses.map { verse in
            let passage = verse.passage
            return Item(id: "browse-verse-\(passage.textId)|\(passage.bookId)|\(passage.chapter)|\(passage.verse ?? 0)",
                        group: "", title: passage.label, detail: textInfo(passage.textId).short, symbol: "text.quote",
                        richExcerpt: verse.excerpt, offersOpenMenu: true, opensNewTab: needsNew,
                        actionLabel: needsNew ? "Open in New Tab" : "Change Current Tab") { inNewTab in
                app.visitScripture(passage, intent: (mode.newTab || inNewTab) ? .newTab : .currentTab)
            }
        }
    }

    private func fullSearchItem(_ mode: BrowseMode, request: BrowseRequest?) -> Item? {
        guard let request, request.keyword.utf16.count >= 2 else { return nil }
        let current = sourceTabIsCurrent(mode)
        let needsNew = mode.newTab
        return Item(id: "browse-full-search", group: "", title: "Open Full Search", detail: "", symbol: "arrow.up.forward",
                    offersOpenMenu: true, opensNewTab: needsNew,
                    actionLabel: needsNew ? "Search in New Tab" : current ? "Search in Current Tab" : "Open Full Search") { inNewTab in
            let current = sourceTabIsCurrent(mode)
            let opensNew = inNewTab || needsNew
            switch mode.kind {
            case .notes: app.openNotesSearch(request.query, newTab: opensNew, preferActiveTab: current)
            case .scripture: app.openSearch(request.query, reuseTab: !opensNew, preferActiveTab: current)
            }
        }
    }

    private func resolvePassage(_ query: String) -> ResolvedPassage? {
        let currentText = app.activeTab.flatMap { $0.tabType == .bible ? BibleState($0.state).translation : nil }
        return query.isEmpty ? nil : app.resolvePassage(query, preferring: currentText)
    }

    private var sampleRequest: ScriptureDiscovery? {
        guard trimmed.count >= 3, StickyQuery.filter(trimmed) == nil, resolvePassage(trimmed) == nil,
              StrongsId.normalize(trimmed) == nil else { return nil }
        let request = ScriptureDiscovery(trimmed, app: app)
        return request.offersSamples ? request : nil
    }

    private func sampleItems(_ samples: ScriptureDiscovery.Samples, preferActiveTab: Bool) -> [Item] {
        let verses = samples.verses.map { verse in
            Item(id: "sample-verse-" + verse.id, group: "Scripture", title: verse.passage.label,
                 detail: textInfo(verse.hit.textId).short, symbol: "text.quote", richExcerpt: verse.excerpt,
                 offersOpenMenu: true) { inNewTab in
                app.goToScripture(verse.passage, newTab: inNewTab, preferActiveTab: preferActiveTab)
            }
        }
        let words = samples.words.map { word in
            Item(id: "sample-word-" + word.strongsNum, group: "Lexicon", title: word.lemma,
                 detail: word.transliteration + " · " + word.strongsNum, symbol: "character.book.closed",
                 excerpt: word.gloss, offersOpenMenu: true) { inNewTab in
                app.openLexicon(word.strongsNum, reuseTab: !inNewTab, preferActiveTab: preferActiveTab)
            }
        }
        return verses + words
    }

    private func items(for trimmed: String, noteHits: [QuickNoteHit]) -> [Item] {
        var out: [Item] = []
        let preferActiveTab = prefersActiveTab
        if trimmed.isEmpty {
            for r in app.recentPassages.prefix(5) {
                let passage = ResolvedPassage(textId: r.textId, bookId: r.bookId, chapter: r.chapter,
                                              verse: r.verse, endVerse: r.endVerse, verseGroups: r.verseGroups ?? [])
                out.append(Item(id: "recent-\(r.id)", group: "Recent", title: r.label, detail: textInfo(r.textId).short,
                                symbol: "clock.arrow.circlepath", offersOpenMenu: true) { inNewTab in
                    app.goToScripture(passage, newTab: inNewTab, preferActiveTab: preferActiveTab)
                })
            }
        }
        if let ref = resolvePassage(trimmed) {
            let excerpt = passagePreview.flatMap { $0.passage == ref ? $0.text : nil }
            out.append(Item(id: "go", group: "Go to", title: ref.label,
                            detail: textInfo(ref.textId).name, symbol: "book", excerpt: excerpt, offersOpenMenu: true) { inNewTab in
                app.goToScripture(ref, newTab: inNewTab, preferActiveTab: preferActiveTab)
            })
            if !newTab { out.append(contentsOf: openTabs(for: ref)) }
        }
        if let id = StrongsId.normalize(trimmed) {
            let excerpt = strongsPreview.flatMap { $0.id == id ? $0.text : nil }
            out.append(Item(id: "lex", group: "Lexicon", title: "Look up \(id)", detail: "Strong's lexicon entry", symbol: "character.book.closed", excerpt: excerpt, offersOpenMenu: true) { inNewTab in app.openLexicon(id, reuseTab: !inNewTab, preferActiveTab: preferActiveTab) })
            out.append(Item(id: "strongs", group: "Lexicon", title: "Verses with \(id)", detail: "Search all tagged texts", symbol: "number", offersOpenMenu: true, browseKind: .scripture) { inNewTab in app.openSearch(id, reuseTab: !inNewTab, preferActiveTab: preferActiveTab) })
        }
        let excerpts = noteResults.flatMap { $0.query == trimmed ? $0.excerpts : nil } ?? [:]
        func noteItem(_ note: QuickNoteHit, group: String) -> Item {
            if note.pinned {
                return Item(id: "note-\(note.id)", group: "Sticky Notes", title: note.rowTitle,
                            detail: NotesHomeView.dateLabel(note.updatedAt), symbol: "pin.fill",
                            richExcerpt: excerpts[note.id], notePreview: note, actionLabel: "Open Sticky Note") { _ in
                    openWindow.sticky(app, noteID: note.id)
                }
            }
            return Item(id: "note-\(note.id)", group: group, title: note.rowTitle,
                 detail: NotesHomeView.dateLabel(note.updatedAt), symbol: "note.text",
                 richExcerpt: excerpts[note.id], offersOpenMenu: true, hasNoteTitle: true) { inNewTab in
                app.openNote(note.id, newTab: inNewTab, preferActiveTab: preferActiveTab, matching: trimmed)
            }
        }
        // A note whose title is exactly what was typed comes before the word search, so Return opens it.
        let stickyFilter = StickyQuery.filter(trimmed)
        if stickyFilter == "" || (trimmed.count > 4 && CommandSearch.isPreferred(trimmed, title: "New Sticky Note")) || trimmed.lowercased() == "sticky note" {
            out.insert(Item(id: "new-sticky", group: "Sticky Notes", title: "New Sticky Note",
                            detail: "Floating window", symbol: "plus.square", actionLabel: "Create Sticky Note") { _ in
                openWindow.sticky(app)
            }, at: 0)
        }
        let exactNotes = stickyFilter != nil ? noteHits : noteHits.filter { $0.displayTitle.caseInsensitiveCompare(trimmed) == .orderedSame }
        for n in exactNotes.prefix(stickyFilter == nil ? 3 : 6) {
            out.append(noteItem(n, group: "Top Hit"))
        }
        let discovery = ScriptureDiscovery(trimmed, app: app)
        if !trimmed.isEmpty, StrongsId.normalize(trimmed) == nil {
            let scope = discovery.edition.map { textInfo($0).short } ?? "all texts"
            out.append(Item(id: "search", group: "Search", title: "Search \(scope) for \(ScriptureDisplayQuery.label(discovery.keyword))",
                            detail: discovery.parsed.matchTitle, symbol: "magnifyingglass", offersOpenMenu: true,
                            browseKind: .scripture) { inNewTab in
                app.openSearch(trimmed, reuseTab: !inNewTab, preferActiveTab: preferActiveTab)
            })
            out.append(Item(id: "notes-search", group: "Search", title: "Search Notes for \(ScriptureDisplayQuery.label(trimmed))", detail: "Titles and text",
                            symbol: "note.text", offersOpenMenu: true, browseKind: .notes) { inNewTab in app.openNotesSearch(trimmed, newTab: inNewTab, preferActiveTab: preferActiveTab) })
        }
        if let samples, samples.request == discovery, samples.request == sampleRequest {
            out.append(contentsOf: sampleItems(samples, preferActiveTab: preferActiveTab))
        }
        if discovery.offersLexicon {
            out.append(Item(id: "lexicon-search", group: "Lexicon", title: "Search Lexicon for \(ScriptureDisplayQuery.label(trimmed))", detail: "",
                            symbol: "character.book.closed", offersOpenMenu: true) { inNewTab in
                app.openLexiconSearch(trimmed, newTab: inNewTab, preferActiveTab: preferActiveTab)
            })
        }
        for n in noteHits.filter({ hit in !exactNotes.contains { $0.id == hit.id } }).prefix(6) {
            out.append(noteItem(n, group: "Notes"))
        }
        if !trimmed.isEmpty && !newTab {
            for match in app.matchingArchivedTabs(trimmed) {
                let restore = match.sourceName.map { name in
                    (name: name, run: { app.restoreArchivedTab(match.tab.id, from: match.groupID, toSource: true) })
                }
                out.append(Item(id: "archived-\(match.id)", group: "Archived Tabs", title: match.tab.navigationLabel,
                                detail: match.groupTitle, symbol: "archivebox", hasNoteTitle: match.tab.hasNoteDocumentTitle,
                                sourceRestore: restore) { _ in
                    app.restoreArchivedTab(match.tab.id, from: match.groupID)
                })
            }
            for workspace in app.workspaceItems.filter({ $0.matches(trimmed) }).prefix(6) {
                let preview = workspace.previewLabels(matching: trimmed).filter { $0 != workspace.displayName }
                let detail = ([workspace.displayDetail] + preview).joined(separator: " · ")
                out.append(Item(id: workspace.id, group: "Workspaces", title: workspace.displayName, detail: detail,
                                symbol: "square.stack") { _ in app.open(workspace) })
            }
        }
        if videoHits.query == trimmed {
            for hit in videoHits.hits {
                out.append(Item(id: "video-\(hit.videoId)", group: "Videos", title: hit.title,
                                detail: "\(TranscriptService.clock(hit.startMs)) · \(hit.snippet)", symbol: "play.rectangle") { inNewTab in
                    app.openYouTubeVideo(hit.videoId, startMs: hit.startMs, newTab: inNewTab, preferActiveTab: preferActiveTab)
                })
            }
        }
        var commands: [(String, String, (Bool) -> Void)] = [
            ("New Note", "square.and.pencil", { _ in app.newNote() }),
            ("Today's Note", "calendar", { inNewTab in app.openTodayDailyNote(newTab: inNewTab, preferActiveTab: preferActiveTab) }),
            ("Calendar", "calendar", { inNewTab in app.openCalendar(newTab: inNewTab, preferActiveTab: preferActiveTab) }),
            ("Notes", "tray.full", { inNewTab in app.openNotesHome(newTab: inNewTab, preferActiveTab: preferActiveTab) }),
            ("Study Tools", "books.vertical", { _ in app.showStudyTools = true }),
            ("Study Trail", "point.topleft.down.to.point.bottomright.curvepath", { _ in app.showStudyTrail = true }),
            ("History", "clock", { inNewTab in app.openHistory(newTab: inNewTab, preferActiveTab: preferActiveTab) }),
            ("Tags", "tag", { inNewTab in app.openTags(newTab: inNewTab, preferActiveTab: preferActiveTab) }),
            ("PDFs", "doc.richtext", { inNewTab in app.openPdfLibrary(newTab: inNewTab, preferActiveTab: preferActiveTab) }),
            ("YouTube", "play.rectangle", { inNewTab in app.openYouTube(newTab: inNewTab, preferActiveTab: preferActiveTab) }),
            ("Search Lexicon", "character.book.closed", { inNewTab in app.openLexiconSearch(newTab: inNewTab, preferActiveTab: preferActiveTab) }),
            ("New Workspace", "square.stack", { _ in app.newWorkspace() }),
        ]
        #if os(macOS)
        commands += [
            ("Messages", "bubble.left.and.text.bubble.right", { _ in openWindow(id: "chat") }),
            ("Show Presenter", "rectangle.on.rectangle", { _ in openWindow(id: "presenter") }),
        ]
        #endif
        if let tab = app.activeTab {
            commands += [
                ("Duplicate Tab", "plus.square.on.square", { _ in app.duplicate(tab.id) }),
                ("Close Other Tabs", "xmark.square", { _ in app.closeOthers(tab.id) }),
            ]
        }
        // Reader commands (original lib/commands.ts) when a Scripture tab is active.
        if let tab = app.activeTab, tab.tabType == .bible {
            let strongs = BibleState(tab.state).showStrongs
            commands += [
                ("Next Chapter", "chevron.forward", { _ in app.chapterStepRequest = .init(tabId: tab.id, delta: 1) }),
                ("Previous Chapter", "chevron.backward", { _ in app.chapterStepRequest = .init(tabId: tab.id, delta: -1) }),
                (strongs ? "Hide Strong's Numbers" : "Show Strong's Numbers", "number", { _ in
                    app.update(tab.id, recordHistory: false) { $0.state["showStrongs"] = .bool(!strongs) }
                }),
            ]
        }
        var leading: [Item] = []
        for (t, sym, run) in commands where CommandSearch.matches(trimmed, title: t) {
            let item = Item(id: "cmd-\(t)", group: "Commands", title: t, detail: "", symbol: sym, run: run)
            // Typing a command's name (or its start, 3+ letters) means the command: it goes first, so Return runs it
            // instead of searching Scripture for those words. A passage ("Go to") still wins over a command.
            if CommandSearch.isPreferred(trimmed, title: t) { leading.append(item) } else { out.append(item) }
        }
        if !leading.isEmpty {
            let at = out.firstIndex { $0.group != "Recent" && $0.group != "Go to" && $0.group != "Open in Other Workspaces" } ?? out.count
            out.insert(contentsOf: leading, at: at)
        }
        return out
    }

    private func openTabs(for ref: ResolvedPassage) -> [Item] {
        app.openPassageMatches(ref).map { match in
            Item(id: "open-\(match.id)", group: "Open in Other Workspaces",
                 title: match.workspaceName, detail: match.tab.navigationLabel, symbol: "book") { _ in
                app.openWorkspacePassage(ref, match: match)
            }
        }
    }

    private func actionTitle(_ item: Item) -> String {
        if let label = item.actionLabel { return label }
        switch item.group {
        case "Open in Other Workspaces": return "Switch to Tab"
        case "Workspaces": return "Open Workspace"
        case "Archived Tabs": return "Restore Tab"
        case "Commands": return "Run Command"
        default:
            if newTab && item.offersOpenMenu { return "Open in New Tab" }
            if prefersActiveTab && item.offersOpenMenu { return "Change Current Tab" }
            switch item.id {
            case "search", "strongs": return "Search Scripture"
            case "notes-search": return "Search Notes"
            case "lexicon-search": return "Search Lexicon"
            case "lex": return "Look Up"
            default: return "Open"
            }
        }
    }

    private func selectedIndex(in list: [Item], query: String) -> Int? {
        if let resultSelection, resultSelection.query == query,
           let index = list.firstIndex(where: { $0.id == resultSelection.id }) {
            return index
        }
        return list.indices.first
    }

    private func noteHits(for query: String) -> [QuickNoteHit] {
        guard let noteResults, noteResults.query == query, noteResults.revision == app.notesRevision else { return [] }
        return noteResults.hits
    }

    private func selectedRootItem() -> Item? {
        let query = trimmed
        let hits: [QuickNoteHit]
        if noteResults?.query == query, noteResults?.revision == app.notesRevision {
            hits = noteHits(for: query)
        } else {
            hits = NoteLookupResult(query: query, service: app.notes, revision: app.notesRevision).notes
        }
        // A selected note may have disappeared while results were in flight.
        // Never redirect that Return to the new first result.
        if let selection = resultSelection, selection.query == query, selection.id.hasPrefix("note-"),
           !hits.contains(where: { "note-\($0.id)" == selection.id }) { return nil }
        let current = items(for: query, noteHits: hits)
        return selectedIndex(in: current, query: query).map { current[$0] }
    }

    private func selectedBrowseIndex(in items: [Item]) -> Int? {
        items.firstIndex { $0.id == browseSelection } ?? items.indices.first
    }

    private func submit(shift: Bool) {
        if let mode = browseMode {
            let items = browseItems(mode, response: currentBrowseResponse)
            let selected = selectedBrowseIndex(in: items).map { items[$0] } ?? fullSearchItem(mode, request: browseRequest)
            if let selected { activate(selected, inNewTab: shift) }
        } else if let selected = selectedRootItem() {
            activate(selected, inNewTab: newTab || shift)
        }
    }

    private func openFullSearch() -> Bool {
        guard let mode = browseMode, !actionsShown else { return false }
        if let item = fullSearchItem(mode, request: browseRequest) { activate(item, inNewTab: mode.newTab) }
        return true
    }

    private func moveSelection(_ delta: Int, in list: [Item], query: String, browsing: Bool, proxy: ScrollViewProxy) {
        guard query == (browsing ? browseRequest?.query : trimmed) else { return }
        guard let current = browsing ? selectedBrowseIndex(in: list) : selectedIndex(in: list, query: query) else { return }
        let index = min(max(current + delta, 0), list.count - 1)
        selectResult(list[index], query: query, browsing: browsing)
        if index == 0 { proxy.scrollTo("paletteResultsStart", anchor: .top) }
        else { proxy.scrollTo(list[index].id) }
    }

    private func selectResult(_ item: Item, query: String, browsing: Bool) {
        if browsing, query == browseRequest?.query { browseSelection = item.id }
        else if !browsing, browseMode == nil, query == trimmed { resultSelection = (query, item.id) }
    }

    var body: some View {
        let locationRequestID = app.commandPaletteLocationRequest?.id
        let rootQuery = trimmed
        let mode = browseMode
        let request = browseRequest
        let response = currentBrowseResponse
        let query = request?.query ?? rootQuery
        // Rendering never performs SQLite reads. Submit refreshes a stale query/revision before activation.
        let hits = mode == nil ? noteHits(for: rootQuery) : []
        let list = mode.map { browseItems($0, response: response) } ?? items(for: rootQuery, noteHits: hits)
        let selection = mode == nil ? selectedIndex(in: list, query: rootQuery) : selectedBrowseIndex(in: list)
        let fullSearch = mode.flatMap { fullSearchItem($0, request: request) }
        let selected = selection.map { list[$0] } ?? fullSearch
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                    PaletteQueryField(text: Binding(get: { browseMode == nil ? text : browseText },
                                                    set: { if browseMode == nil { text = $0 } else { browseText = $0 } }),
                                      focused: Binding(get: { app.commandPaletteShown && focused && !actionsShown }, set: { focused = $0 }),
                                      selectionRequest: locationRequestID,
                                      focusRequest: focusRequest,
                                      browseID: mode?.id,
                                      placeholder: mode.map { "Search \($0.kind.rawValue)" }
                                          ?? (newTab ? "New tab: passage, Strong's number, note or words" : "Passage, Strong's number, note or words"),
                                      submit: submit,
                                      fullSearch: openFullSearch,
                                      move: { moveSelection($0, in: list, query: query, browsing: mode != nil, proxy: proxy) },
                                      browse: {
                                          guard browseMode == nil, let item = selectedRootItem() else { return false }
                                          return beginBrowse(item)
                                      },
                                      back: endBrowse,
                                      cancel: exitLevel,
                                      ready: { app.paletteQueryEditorReady($0, request: locationRequestID) })
                }
                .padding(.horizontal, 20)
                .frame(height: 58)
                Divider()
                let status = request.map { browseStatus($0, response: response, count: list.count) }
                if mode?.kind == .notes {
                    GeometryReader { geometry in
                        let paneWidth = max(0, (geometry.size.width - 1) / 2)
                        HStack(spacing: 0) {
                            resultList(list, selection: selection, query: query, status: status)
                                .frame(width: paneWidth)
                            Divider()
                            notePreview(selected?.notePreview, response: response)
                                .frame(width: paneWidth)
                                .clipped()
                        }
                    }
                    .frame(height: resultsHeight)
                } else {
                    resultList(list, selection: selection, query: query, status: status)
                        .frame(height: resultsHeight)
                        .id(mode?.id)
                        .onAppear {
                            guard mode == nil, let resultSelection, resultSelection.query == rootQuery else { return }
                            proxy.scrollTo(resultSelection.id)
                        }
                }
                Divider()
                paletteFooter(selected: selected, fullSearch: fullSearch, mode: mode, rootQuery: rootQuery)
            }
            .onChange(of: rootQuery) {
                if resultSelection?.query != rootQuery { resultSelection = nil }
                proxy.scrollTo("paletteResultsStart", anchor: .top)
            }
            .onChange(of: request?.query) {
                guard request != nil else { return }
                browseSelection = nil
                proxy.scrollTo("paletteResultsStart", anchor: .top)
            }
        }
        .clipShape(.rect(cornerRadius: 20))
        .modifier(CommandPaletteSurface())
        .accessibilityElement(children: .contain)
        .onExitCommand(perform: exitLevel)
        .onChange(of: app.commandPaletteActionsRequest) {
            guard selected?.hasActions == true else { return }
            actionsShown.toggle()
        }
        .onChange(of: actionsShown) { if !actionsShown { requestFocus() } }
        .onChange(of: selected?.id) { actionsShown = false }
        .task(id: request) { if let request { await loadBrowseResults(request) } }
        .task(id: mode == nil ? sampleRequest : nil) {
            guard browseMode == nil, let request = sampleRequest else { return }
            guard request != samples?.request,
                  let result = try? await ScriptureDiscovery.Samples.load(request, app: app),
                  !Task.isCancelled, browseMode == nil, request == sampleRequest else { return }
            samples = result
        }
        // The location request owns this palette's identity. Its text and
        // native selection exist before the field is mounted/focused, so a
        // later timed selection cannot append to or overwrite the user's input.
        .task(id: StrongsId.normalize(rootQuery)) {
            guard let id = StrongsId.normalize(rootQuery) else {
                strongsPreview = nil
                return
            }
            let excerpt = await app.strongsExcerpt(id)
            guard !Task.isCancelled, StrongsId.normalize(trimmed) == id else { return }
            strongsPreview = excerpt.map { (id, $0) }
        }
        .task(id: resolvePassage(rootQuery)) {
            guard let passage = resolvePassage(rootQuery) else {
                passagePreview = nil
                return
            }
            let excerpt = await app.passageExcerpt(passage)
            guard !Task.isCancelled, passage == resolvePassage(trimmed) else { return }
            passagePreview = excerpt.map { (passage, $0) }
        }
        .task(id: rootQuery) {
            let q = rootQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            guard q.count >= 3, let searcher = app.transcriptSearcher else { videoHits = (q, []); return }
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            let hits = await searcher.search(q)
            if !Task.isCancelled { videoHits = (q, hits) }
        }
        .task(id: rootNoteRequest) {
            let request = rootNoteRequest
            guard let lookup = await request.load(using: app.studyNoteReader),
                  !Task.isCancelled, request == rootNoteRequest else { return }
            let term = StickyQuery.filter(request.query) ?? request.query
            let excerpts = lookup.notes.reduce(into: [String: AttributedString]()) { excerpts, note in
                excerpts[note.id] = noteSearchPreview(note, query: term)
            }
            noteResults = (request.query, lookup.notes, excerpts, lookup.unavailable, lookup.revision)
        }
    }

    private struct BrowseStatus {
        let title: String
        var loading = false
        var canRetry = false
    }

    private func browseStatus(_ request: BrowseRequest, response: BrowseResponse?, count: Int) -> BrowseStatus {
        if request.keyword.utf16.count < 2 { return BrowseStatus(title: "Enter at least two characters") }
        guard let response else { return BrowseStatus(title: "Searching \(request.kind.rawValue.lowercased())…", loading: true) }
        if response.unavailable { return BrowseStatus(title: "Couldn’t search Notes", canRetry: true) }
        if unavailableNoteID != nil { return BrowseStatus(title: "That note is no longer available") }
        if count == 0 { return BrowseStatus(title: request.kind == .notes ? "No matching notes" : "No matching verses") }
        let noun = request.kind == .notes ? (count == 1 ? "note" : "notes") : (count == 1 ? "verse" : "verses")
        return BrowseStatus(title: response.hasMore ? "First \(count) \(noun)" : "\(count) \(noun)")
    }

    private func resultList(_ list: [Item], selection: Int?, query: String, status: BrowseStatus?) -> some View {
        let mode = browseMode
        let notesUnavailable = mode == nil && noteResults?.query == query
            && noteResults?.revision == app.notesRevision && noteResults?.unavailable == true
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                if let status {
                    HStack(spacing: 7) {
                        if status.loading { ProgressView().controlSize(.small).accessibilityHidden(true) }
                        Text(status.title)
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        if status.canRetry {
                            Spacer(minLength: 4)
                            Button("Retry") { browseRetryRevision &+= 1 }.buttonStyle(.bordered)
                        }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 5)
                }
                if notesUnavailable {
                    NoteLookupRetryNotice { noteRetry &+= 1 }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                }
                ForEach(Array(list.enumerated()), id: \.element.id) { i, item in
                    if mode == nil && (i == 0 || list[i - 1].group != item.group) {
                        Text(item.group).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            .padding(.horizontal, 10).padding(.top, i == 0 ? 4 : 10)
                    }
                    resultRow(item, selected: i == selection, mode: mode)
                        .onHover { inside in
                            if inside, browseMode?.id == mode?.id { selectResult(item, query: query, browsing: mode != nil) }
                        }
                        .id(item.id)
                }
                if status == nil, list.isEmpty, !notesUnavailable { Text("No matches").foregroundStyle(.secondary).padding(10) }
            }
            .padding(8)
            .id("paletteResultsStart")
        }
    }

    private func resultRow(_ item: Item, selected: Bool, mode: BrowseMode?) -> some View {
        Button { activate(item, inNewTab: mode?.newTab ?? newTab) } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 10) {
                    Image(systemName: item.symbol).frame(width: 20).foregroundStyle(.secondary).accessibilityHidden(true)
                    let title = item.hasNoteTitle || item.notePreview != nil
                        ? Text(notePreviewTitle(item.title)) : Text(item.title)
                    title.font(.system(size: 14)).lineLimit(1)
                    if !item.detail.isEmpty {
                        Text(item.detail).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if mode == nil, selected || item.group == "Open in Other Workspaces" {
                        Text(actionTitle(item)).font(.callout).foregroundStyle(.secondary)
                            .lineLimit(1).layoutPriority(1)
                    }
                }
                if let excerpt = item.richExcerpt, !excerpt.characters.isEmpty {
                    Text(excerpt).font(.callout).foregroundStyle(.secondary)
                        .lineLimit(mode == nil ? 1 : 2)
                        .padding(.leading, 30)
                } else if let excerpt = item.excerpt, !excerpt.isEmpty {
                    Text(excerpt).font(.callout).foregroundStyle(.secondary)
                        .lineLimit(mode == nil ? 1 : 2)
                        .padding(.leading, 30)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .foregroundStyle(.primary)
            .background(selected ? Color.primary.opacity(0.09) : .clear, in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .contextMenu { resultActions(item) }
    }

    @ViewBuilder private func notePreview(_ note: QuickNoteHit?, response: BrowseResponse?) -> some View {
        if let note {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(notePreviewTitle(note.rowTitle)).font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(NotesHomeView.dateLabel(note.updatedAt)).font(.caption).foregroundStyle(.secondary)
                    if let context = response?.snippets[note.id]?.context {
                        Text(context)
                            .font(ScriptureFont.font(app.notesFontFamily, size: 14))
                            .lineSpacing(2)
                            .padding(.leading, 10)
                            .overlay(alignment: .leading) {
                                Capsule().fill(.tint.opacity(0.55)).frame(width: 3)
                            }
                            .accessibilityLabel(Text("Match. \(Text(context))"))
                        HStack(spacing: 8) {
                            Text("Beginning of note").font(.caption).foregroundStyle(.secondary)
                            Rectangle().fill(.quaternary).frame(height: 1)
                        }
                        .padding(.top, 4)
                    }
                    ForEach(Array((note.preview?.sections ?? []).enumerated()), id: \.offset) { index, source in
                        RichNotePreview(source: source, textId: note.textId, identity: "\(note.id)-\(index)", maxBlocks: 32, interactive: false)
                            .environment(\.openURL, OpenURLAction { _ in .discarded })
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
            }
            .id(note.id)
            .id(response?.request.keyword)
            .accessibilityLabel("Note preview")
        } else {
            Text("Note preview").font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func paletteFooter(selected: Item?, fullSearch: Item?, mode: BrowseMode?, rootQuery: String) -> some View {
        HStack(spacing: 8) {
            if mode != nil {
                Button { _ = endBrowse() } label: {
                    HStack(spacing: 5) {
                        Label("Back", systemImage: "chevron.left")
                        shortcutKey("Esc", width: 33)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .contentShape(.capsule)
                }
                .buttonStyle(PaletteFooterButtonStyle())
                .help("Back to floating search (Esc or Shift-Tab)")
                .accessibilityHint("Returns to floating search. Use Escape or Shift-Tab.")
                .glassEffectCompat(interactive: true)
            }
            Spacer(minLength: 4)
            if let selected {
                HStack(spacing: 4) {
                    if mode == nil, browseKind(for: selected, query: rootQuery) != nil {
                        Button { _ = beginBrowse(selected) } label: {
                            HStack(spacing: 5) {
                                Text("Browse Results")
                                shortcutKey("⇥")
                            }
                            .padding(.horizontal, 11).padding(.vertical, 8)
                            .contentShape(.capsule)
                        }
                        .buttonStyle(PaletteFooterButtonStyle())
                        .help("Browse results in this panel (Tab)")
                        .accessibilityHint("Use Tab to browse results in this panel.")
                    }
                    if let fullSearch {
                        Button { _ = openFullSearch() } label: {
                            HStack(spacing: 4) {
                                Text("Full Search").lineLimit(1)
                                shortcutKey("⌘")
                                returnKey
                            }
                            .padding(.horizontal, 11).padding(.vertical, 8)
                            .contentShape(.capsule)
                        }
                        .buttonStyle(PaletteFooterButtonStyle())
                        .keyboardShortcut(.return, modifiers: .command)
                        .help("\(actionTitle(fullSearch)) (⌘Return)")
                        .accessibilityHint("Use Command-Return to open the full search.")
                    }
                    if selected.id != fullSearch?.id {
                        Button { activate(selected, inNewTab: mode?.newTab ?? newTab) } label: {
                            HStack(spacing: 6) {
                                Text(actionTitle(selected)).lineLimit(1)
                                returnKey
                            }
                            .padding(.horizontal, 11).padding(.vertical, 8)
                            .contentShape(.capsule)
                        }
                        .buttonStyle(PaletteFooterButtonStyle())
                    }

                    if selected.hasActions { actionsButton(selected) }
                }
                .fixedSize(horizontal: true, vertical: false)
                .glassEffectCompat(interactive: true)
            }
        }
        .font(.system(size: 14))
        .padding(.horizontal, 10)
        .frame(height: 58)
    }

    private func actionsButton(_ item: Item) -> some View {
        Button { actionsShown.toggle() } label: {
            HStack(spacing: 4) {
                Text("Actions").lineLimit(1)
                shortcutKey("⌘")
                shortcutKey("K")
            }
            .padding(.horizontal, 11).padding(.vertical, 8)
            .contentShape(.capsule)
        }
        .buttonStyle(PaletteFooterButtonStyle(active: actionsShown))
        .help("Search result actions (⌘K)")
        .popover(isPresented: $actionsShown, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 6) { resultActions(item) }
                .controlSize(.large)
                .padding(8)
                .onExitCommand { actionsShown = false }
        }
    }

    private var returnKey: some View {
        Image(systemName: "return").font(.system(size: 13, weight: .regular))
            .frame(width: 23, height: 23)
            .background(.quaternary, in: .rect(cornerRadius: 5))
            .accessibilityHidden(true)
    }

    private func shortcutKey(_ label: String, width: CGFloat = 23) -> some View {
        Text(label).font(.system(size: 14, weight: .regular))
            .frame(width: width, height: 23)
            .background(.quaternary, in: .rect(cornerRadius: 5))
            .accessibilityHidden(true)
    }

    @ViewBuilder private func resultActions(_ item: Item) -> some View {
        if item.offersOpenMenu {
            if !item.opensNewTab { Button("Open", systemImage: "arrow.right") { activate(item, inNewTab: false) } }
            Button("Open in New Tab", systemImage: "plus.square") { activate(item, inNewTab: true) }
        }
        if let source = item.sourceRestore {
            Button("Restore to \(source.name)", systemImage: "square.stack") {
                performNavigation(source.run)
            }
        }
    }

    private func activate(_ item: Item, inNewTab: Bool) {
        if let mode = browseMode, mode.currentTab, !inNewTab, !sourceTabIsCurrent(mode) {
            app.userMessage = "The active tab changed. Open search again to choose a destination."
            close()
            return
        }
        if let noteID = item.notePreview?.id {
            guard let note = try? app.notes?.one(noteID), note.deletedAt == nil else {
                unavailableNoteID = noteID
                actionsShown = false
                requestFocus()
                return
            }
        }
        performNavigation { item.run(inNewTab) }
    }

    private func performNavigation(_ action: () -> Void) {
        guard app.mayChangePane() else { return }
        action()
        close()
    }
}

private struct CommandPaletteSurface: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20)
        if #available(macOS 26.0, *) {
            content
                .glassEffect(.regular, in: shape)
                .shadow(color: .black.opacity(0.22), radius: 24, y: 10)
        } else {
            content
                .background(.thinMaterial, in: shape)
                .overlay { shape.strokeBorder(.primary.opacity(0.14)).allowsHitTesting(false) }
                .shadow(color: .black.opacity(0.24), radius: 22, y: 8)
        }
    }
}

#endif

import BereanReference

/// Selected verses with inline Strong's links, shown in the Lexicon pane until an entry is open.
struct SelectedVersesStrongsView: View {
    @Environment(AppModel.self) private var app
    let bookId: String
    let chapter: Int
    let textId: String
    let verses: [Int]
    let openWord: (String, Int) -> Void
    let openSearch: () -> Void
    var inPreview = false
    var emphasizedNumber: String?
    var emphasizedVerse: Int?
    @State private var rows: [(verse: Int, tokens: [StudyToken])] = []
    @State private var loaded: String?
    static let limit = 60

    var body: some View {
        let edition = ChapterEdition(book: bookId, chapter: chapter, text: textId)
        let key = "\(edition.key)|\(verses)|\(app.wordReplacerKey)"
        ScrollView {
            if loaded != key {
                ProgressView("Loading words…").padding()
            } else {
                selectedWords
            }
        }
        .task(id: key) {
            // Consume the chapter the reader already prepared. Reuse raw row
            // identities even where printed Psalm numbers differ from storage.
            let prepared = await app.readerChapter(edition)
            guard !Task.isCancelled else { return }
            let selected = Set(verses.sorted().prefix(Self.limit))
            let enabled = app.wordReplacerEnabled
            let rules = app.wordReplacerRules
            rows = prepared.rawRows.filter { selected.contains($0.verseNum) }.map { row in
                (verse: row.verseNum, tokens: VerseDisplay.studyTokens(row.text, tagged: row.textTagged, textId: textId,
                                                                     replacerEnabled: enabled, rules: rules))
            }
            loaded = key
        }
    }

    private var selectedWords: some View {
        let indexed = rows.contains { $0.tokens.contains { !$0.strongs.isEmpty } }
        return LazyVStack(alignment: .leading, spacing: 12) {
            if !indexed {
                Text(rows.isEmpty
                     ? "Selected verses unavailable in \(textInfo(textId).name)."
                     : "This selection in \(textInfo(textId).name) has no Strong’s numbers.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Search Lexicon", systemImage: "magnifyingglass", action: openSearch)
                    .buttonStyle(.bordered)
            }
            ForEach(rows, id: \.verse) { row in
                VStack(alignment: .leading, spacing: 6) {
                    if !inPreview || verses.count > 1 {
                        Text(ResolvedPassage(textId: textId, bookId: bookId, chapter: chapter, verse: row.verse).label
                             + (textId == "lxx" ? " LXX" : ""))
                            .font(.subheadline.weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                    }
                    verseText(row.tokens, verse: row.verse)
                    if indexed && !row.tokens.contains(where: { !$0.strongs.isEmpty }) {
                        Text("No Strong’s numbers for this verse.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Divider()
            }
            if verses.count > Self.limit {
                Text("+\(verses.count - Self.limit) more selected — narrow the selection to see them here.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(inPreview ? 18 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func verseText(_ tokens: [StudyToken], verse: Int) -> some View {
        let text = attributed(tokens, emphasis: verse == emphasizedVerse ? emphasizedNumber : nil)
        return Group {
            #if os(macOS)
            if text.runs.contains(where: { $0.link != nil }) {
                ReferenceLinkText(text: text, highlightsLinksOnHover: true)
            } else {
                Text(text)
            }
            #else
            Text(text)
            #endif
        }
        .font(.body)
        .lineSpacing(5)
        .fixedSize(horizontal: false, vertical: true)
        .environment(\.openURL, OpenURLAction { url in
            guard url.scheme == "berean-lexicon" else { return .systemAction }
            let id = String(url.absoluteString.dropFirst("berean-lexicon:".count))
            openWord(id, verse)
            return .handled
        })
    }

    private func attributed(_ tokens: [StudyToken], emphasis: String?) -> AttributedString {
        var out = AttributedString()
        for t in tokens {
            var word = AttributedString(t.word)
            if t.isRedLetter { word.foregroundColor = .red }
            if t.isItalic { word.font = .body.italic() }
            if let emphasis, t.strongs.contains(where: { $0 == emphasis || $0 == "(" + emphasis + ")" }) {
                word.backgroundColor = Color.yellow.opacity(0.26)
                word.font = t.isItalic ? .body.italic().weight(.semibold) : .body.weight(.semibold)
            }
            out += word
            for (index, n) in t.strongs.enumerated() {
                let num = n.replacingOccurrences(of: "(", with: "").replacingOccurrences(of: ")", with: "")
                out += AttributedString(index == 0 ? "\u{202F}" : " ")
                var chip = AttributedString(num)
                chip.font = .body.monospaced().weight(.semibold)
                chip.baselineOffset = 2
                chip.foregroundColor = n.hasPrefix("(") ? .secondary : .accentColor
                chip.link = URL(string: "berean-lexicon:" + num)
                out += chip
            }
            out += AttributedString(" ")
        }
        return out
    }
}

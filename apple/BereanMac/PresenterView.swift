import AppKit
import QuartzCore
import SwiftUI
import BereanCore
import BereanBible
import BereanText
import BereanNotes
import BereanWorkspace
import BereanReference

private enum PresenterCoverageContext: Hashable {
    case scripture(String?, ChapterEdition)
    case comparison(AppModel.ComparePresentationVisit, AppModel.ComparePresentationColumn, UUID)
}

private struct PresenterViewportReport {
    let range: PresenterVisibleRange
    let pages: PresenterPageControl?
}

private struct PresenterScriptureFollow: Equatable {
    let position: AppModel.PresenterAnchor.Position
    var tracksMotion = false
    var comparisonScope: ComparePresenterMotionScope?
    var restoringComparison = false
    var reveal: PresenterSelectionTarget?

    var nearEnd: Bool {
        switch position {
        case .end: true
        case .verse(_, _, let blend): blend > 0
        case .opening: false
        }
    }
}

/// A calm audience view. Pausing retains the rendered document as well as its
/// focus, so subsequent edits/navigation never leak onto a paused display.
struct PresenterView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("showVerseNumbers") private var showVerseNumbers = true
    @AppStorage("presenter.scale") private var scale = 1.6
    private static let controlSize: CGFloat = 36
    private let session = PresenterSession.shared
    private var paused: Bool { session.held }
    private var outputHidden: Bool { session.blank }
    private var mirrorsSelection: Bool { session.mirrors }
    private var pinned: Bool { session.onTop }
    private var noteTarget: PresenterNoteTarget? { PresenterSession.noteTarget(app) }
    private var privateNote: Bool { !paused && source == .privateNote }
    private var canHold: Bool {
        guard !loading, !outputHidden, loadedSource == source else { return false }
        switch source {
        case .comparison(_, let columns): return !columns.isEmpty
        case .scripture, .note, .lexicon: return true
        case .privateNote, .idle, .comparisonPending: return false
        }
    }
    @State private var windowHost = PresenterWindowHost()
    @State private var frozenText: [Int: PresenterTextRange] = [:]
    @State private var snapshot: Snapshot = .idle
    @State private var loadedSource: Source = .idle
    @State private var loadedRequest: Request?
    @State private var loading = false
    @State private var coverageRevision: UInt64 = 0
    @State private var renderedComparisonConfiguration: ComparisonIdentity?
    @State private var retainedCompareSelection: [UUID: Set<Int>] = [:]
    @State private var selectionFocus: (visit: UInt64, target: PresenterSelectionTarget, isText: Bool)?
    @State private var renderedAppearance = Appearance.standard

    private struct Appearance: Equatable {
        var family = "system"
        var spacing = 5.0
        var numbers = true
        var palette: ReaderTheme.Palette?
        var scheme: ColorScheme?
        static let standard = Appearance()
    }

    private enum Source: Hashable {
        case scripture(tabID: String, edition: ChapterEdition)
        case comparison(AppModel.ComparePresentationVisit, [AppModel.ComparePresentationColumn])
        case comparisonPending
        case note(UUID)
        case privateNote
        case lexicon(String)
        case idle

        var rendersScripture: Bool {
            switch self {
            case .scripture, .comparison, .comparisonPending: return true
            default: return false
            }
        }
    }
    private struct PresentedVerse {
        let id: Int
        let number: String
        let displayNumbers: ClosedRange<Int>
        let title: String?
        let text: String
    }
    private struct PresentedColumn: Identifiable {
        let column: AppModel.ComparePresentationColumn
        let verses: [PresentedVerse]
        var id: UUID { column.id }
    }

    private struct ComparisonContent: Hashable {
        let edition: ChapterEdition
        let destination: String
    }
    private typealias ComparisonIdentity = PresenterComparisonIdentity<ComparisonContent>

    private func comparisonIdentity(_ source: Source) -> ComparisonIdentity? {
        guard case .comparison(let visit, let columns) = source else { return nil }
        return ComparisonIdentity(workspaceID: visit.workspaceID, tabID: visit.tabID, owner: visit.owner,
            columns: columns.map { .init(id: $0.id, destination: ComparisonContent(edition: $0.edition, destination: $0.destination)) })
    }

    private var audienceMountIdentity: AnyHashable {
        comparisonIdentity(loadedSource).map { AnyHashable($0.mount) } ?? AnyHashable(loadedSource)
    }

    /// The comparison can temporarily withdraw its live publication during
    /// reconfiguration. Never take that gap as permission to remove a sibling
    /// viewport or to leave the retargeted pane's old text on the screen.
    private var retainedComparisonPanes: Set<UUID> {
        guard let loaded = comparisonIdentity(loadedSource) else { return [] }
        if let next = comparisonIdentity(source) { return loaded.unchangedColumns(in: next) }
        guard case .comparisonPending = source, let rendered = renderedComparisonConfiguration,
              rendered.mount == loaded.mount,
              let configured = configuredComparisonIdentity(owner: loaded.mount.owner) else { return [] }
        return rendered.unchangedColumns(in: configured)
    }

    private var retainsComparisonAudience: Bool { !retainedComparisonPanes.isEmpty }

    private func configuredComparisonIdentity(owner: UUID) -> ComparisonIdentity? {
        guard let tab = app.activeTab, tab.tabType == .bible, BibleState(tab.state).compareMode else { return nil }
        let columns = CompareColumn.resolved(in: tab.state)
        let members = columns.compactMap { column -> ComparisonIdentity.Column? in
            guard let id = column.bookmarkColumn?.id else { return nil }
            return .init(id: id, destination: ComparisonContent(
                edition: ChapterEdition(book: column.book, chapter: column.chapter, text: column.text),
                destination: column.historyKey))
        }
        guard members.count == columns.count else { return nil }
        return ComparisonIdentity(workspaceID: app.currentSessionId, tabID: tab.id, owner: owner, columns: members)
    }

    private var requestedComparisonConfiguration: ComparisonIdentity? {
        if let current = comparisonIdentity(source) { return configuredComparisonIdentity(owner: current.mount.owner) }
        if case .comparisonPending = source, let loaded = comparisonIdentity(loadedSource) {
            return configuredComparisonIdentity(owner: loaded.mount.owner)
        }
        return nil
    }

    private enum Snapshot {
        case scripture(ChapterEdition, [PresentedVerse])
        case comparison(AppModel.ComparePresentationVisit, [PresentedColumn])
        case note(Note, RichNotePreviewConfiguration, [BereanNotes.NoteReferencePreview.Segment])
        case lexicon(LexiconEntry)
        case missing(String)
        case preparingComparison
        case idle
    }
    private struct Request: Equatable {
        let source: Source
        let comparisonConfiguration: ComparisonIdentity?
        let replacer: Bool
        let rules: [WordReplacerRule]
        let hiddenAnnotations: Set<String>
        let paused: Bool
        let appearance: Appearance
    }

    private var comparison: AppModel.ComparePresentation? {
        guard let tab = app.activeTab, tab.tabType == .bible, BibleState(tab.state).compareMode,
              let comparison = app.comparePresentation else { return nil }
        let visit = comparison.visit
        let columns = CompareColumn.resolved(in: tab.state)
        guard visit.tabID == tab.id, visit.workspaceID == app.currentSessionId,
              visit.generation == app.navigationGestureGeneration,
              visit.configuration == ComparePresentationConfiguration(state: tab.state, columns: columns) else { return nil }
        let descriptors = comparison.panes.map(\.column)
        let byID = Dictionary(grouping: descriptors, by: \.id)
        let matching = columns.compactMap { column -> AppModel.ComparePresentationColumn? in
            guard let id = column.bookmarkColumn?.id, let matches = byID[id], matches.count == 1,
                  let descriptor = matches.first, descriptor.columnID == column.id,
                  descriptor.destination == column.historyKey, descriptor.edition.book == column.book,
                  descriptor.edition.text == column.text else { return nil }
            return descriptor
        }
        guard matching == descriptors else { return nil }
        return comparison
    }

    private var source: Source {
        guard let tab = app.activeTab else { return .idle }
        switch tab.tabType {
        case .bible:
            let reader = BibleState(tab.state)
            if reader.compareMode {
                guard let comparison else { return .comparisonPending }
                return .comparison(comparison.visit, comparison.panes.map(\.column))
            }
            return .scripture(tabID: tab.id, edition: ChapterEdition(reader))
        case .note:
            guard let target = noteTarget else { return .idle }
            guard let approved = session.approved, approved.matches(target) else { return .privateNote }
            return .note(approved.id)
        case .lexicon: return tab.state["strongsNum"]?.stringValue.map { .lexicon($0.string) } ?? .idle
        default: return .idle
        }
    }
    private var selected: Set<Int> {
        guard case .scripture(let tabID, let edition) = source, let tab = app.activeTab else { return [] }
        if let mirror = app.presenterSelection, mirror.tabId == tabID, mirror.edition == edition,
           mirror.generation == app.navigationGestureGeneration { return mirror.verses }
        return Set(app.studySelectedVerses(in: tabID, state: BibleState(tab.state)))
    }
    private func matchesReader(_ anchor: AppModel.PresenterAnchor) -> Bool {
        guard case .scripture(let tabID, let edition) = source else { return false }
        return anchor.tabId == tabID && anchor.edition == edition
    }

    private var liveReaderAnchor: AppModel.PresenterAnchor? {
        guard let anchor = app.presenterAnchor, matchesReader(anchor) else { return nil }
        return anchor
    }

    private var scriptureFollow: PresenterScriptureFollow? {
        guard !paused, !outputHidden else { return nil }
        guard case .scripture(let tabID, let edition) = source, let tab = app.activeTab else { return nil }
        if let jump = app.scriptureJumpRequest, jump.tabID == tabID, jump.chapter == edition,
           let verse = BibleState(tab.state).verse {
            return PresenterScriptureFollow(position: .verse(verse, fraction: 0))
        }
        if mirrorsSelection, let focus = selectionFocus, focus.visit == app.navigationGestureGeneration {
            return PresenterScriptureFollow(position: .verse(focus.target.verse, fraction: focus.target.fraction),
                                           reveal: focus.target)
        }
        if let liveReaderAnchor {
            return PresenterScriptureFollow(position: liveReaderAnchor.position, tracksMotion: true)
        }
        // Until the native viewport reports, use the retained reading position.
        let saved = app.scriptureReadingPositions[tabID]?[edition.key]?.persisted
            ?? ReaderViewports.position(in: tab.state, chapter: edition.key)
        if let saved {
            if saved.atEnd { return PresenterScriptureFollow(position: .end) }
            if saved.offset <= 1 { return PresenterScriptureFollow(position: .opening) }
            if let verse = saved.verse { return PresenterScriptureFollow(position: .verse(verse, fraction: 0)) }
        }
        let verse = (mirrorsSelection ? selected.min() : nil) ?? BibleState(tab.state).verse
        return PresenterScriptureFollow(position: verse.map { .verse($0, fraction: 0) } ?? .opening)
    }

    @State private var frozenSelection: Set<Int> = []
    @State private var frozenCompareSelection: [UUID: Set<Int>] = [:]

    private var selectedText: [Int: PresenterTextRange] {
        guard case .scripture(let tabID, let edition) = source,
              let selection = app.presenterTextSelection, selection.tabID == tabID,
              selection.edition == edition, selection.generation == app.navigationGestureGeneration else { return [:] }
        return selection.ranges
    }

    private func followNativeSelection(from previous: AppModel.PresenterTextSelection?) {
        guard mirrorsSelection, source == loadedSource,
              case .scripture(_, let rows) = snapshot else { return }
        let generation = app.navigationGestureGeneration
        let old = previous?.generation == generation ? previous?.ranges : nil
        guard let target = PresenterSelectionTarget.text(from: old ?? [:], to: selectedText, displayed: { id in
            rows.first { $0.id == id }?.text
        }) else {
            if selectionFocus?.isText == true { selectionFocus = nil }
            return
        }
        selectionFocus = (generation, target, true)
    }

    private func freezeSelection() {
        guard loadedSource == source else { return }
        frozenSelection = selected
        frozenText = selectedText
        frozenCompareSelection = Dictionary(uniqueKeysWithValues:
            (comparison?.panes ?? []).map { ($0.column.id, $0.verses) })
    }

    private var request: Request {
        Request(source: source, comparisonConfiguration: requestedComparisonConfiguration,
                replacer: source.rendersScripture && app.wordReplacerEnabled,
                rules: source.rendersScripture ? app.wordReplacerRules : [],
                hiddenAnnotations: Set((app.activeTab?.state["hiddenAnnotations"]?.arrayValue ?? []).compactMap { $0.stringValue?.string }),
                paused: paused || outputHidden,
                appearance: {
                    guard source.rendersScripture else { return Appearance(scheme: colorScheme) }
                    return Appearance(family: app.scriptureFontFamily, spacing: Double(app.lineSpacing), numbers: showVerseNumbers,
                                      palette: app.activeReaderTheme?.palette(dark: colorScheme == .dark), scheme: colorScheme)
                }())
    }

    var body: some View {
        ZStack {
            (outputHidden || privateNote ? Color.black : pageBackground).ignoresSafeArea()
            if privateNote {
                Color.black.ignoresSafeArea()
            } else if !paused && !outputHidden && loadedSource != source && !retainsComparisonAudience {
                // Keep transitions quiet for the audience. Never show a
                // previous note, or claim a chapter is missing during a read.
                switch source {
                case .comparison, .comparisonPending: comparisonBackdrop
                default: ProgressView().controlSize(.small)
                }
            } else {
                audienceContent
                    .id(audienceMountIdentity)
                    .presenterClearScrollEdge()
                    .opacity(outputHidden ? 0 : 1)
                    .allowsHitTesting(!outputHidden)
                    .accessibilityHidden(outputHidden)
            }
        }
        .overlay(alignment: .top) {
            WindowDragArea()
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .padding(.leading, 80)
                .padding(.trailing, 8)
                .frame(maxHeight: .infinity, alignment: .top)
                .ignoresSafeArea(edges: .top)
                .accessibilityHidden(true)
        }
        .background(PresenterWindowProbe(host: windowHost, pinned: pinned).frame(width: 0, height: 0))
        .overlay(alignment: .bottomTrailing) {
            PresenterControlTray(quiet: outputHidden || privateNote) { presenterControls }
        }
        .environment(\.colorScheme, renderedAppearance.scheme ?? colorScheme)
        .onAppear {
            scale = scale.isFinite ? min(4, max(0.8, scale)) : 1.6
            selectionFocus = nil
            app.presenterOpen = true
        }
        .onChange(of: canHold, initial: true) { _, allowed in session.canHold = allowed }
        .onChange(of: paused || outputHidden) { _, suspended in
            if suspended { freezeSelection() }
        }
        .onChange(of: noteTarget, initial: true) { _, target in
            session.retainNote(onlyFor: target)
        }
        .onDisappear {
            session.end()
            loadedRequest = nil
            app.presenterOpen = false
            app.presenterCoverage = nil
            app.comparePresenterCoverage = [:]
            app.compareScrollRoutes.removeAll()
            app.presenterAnchor = nil
            app.presenterNoteViewport = nil
            app.presenterSelection = nil
            app.presenterTextSelection = nil
        }
        .task(id: request) { await load(request) }
        // Reveal the active verse or text endpoint once. Reader movement takes
        // over again, and a different visit cannot revive this selection.
        .onChange(of: source) { _, _ in selectionFocus = nil }
        .onChange(of: comparison, initial: true) { _, value in
            if let value {
                retainedCompareSelection = Dictionary(uniqueKeysWithValues: value.panes.map { ($0.column.id, $0.verses) })
            }
        }
        .onChange(of: liveReaderAnchor) { _, _ in selectionFocus = nil }
        .onChange(of: mirrorsSelection) { _, enabled in if !enabled { selectionFocus = nil } }
        .onChange(of: app.presenterSelection) { _, selection in
            // Track the latest request during Hold/Blank too. The audience stays
            // frozen because scriptureFollow returns nil until Follow resumes.
            guard mirrorsSelection, let selection, selection.requestsFocus,
                  case .scripture(let tabID, let edition) = source,
                  selection.tabId == tabID, selection.edition == edition,
                  selection.generation == app.navigationGestureGeneration else { return }
            selectionFocus = PresenterSelectionTarget.verse(in: selection.verses, focus: selection.focus)
                .map { (selection.generation, $0, false) }
        }
        .onChange(of: app.presenterTextSelection) { old, _ in followNativeSelection(from: old) }
        .onChange(of: loadedSource) { _, _ in followNativeSelection(from: nil) }
        // The menu calls this outside the view graph: write through the $scale binding (a
        // captured struct copy didn't update the view, nor did a raw UserDefaults write).
        .focusedSceneValue(\.presenterZoom, PresenterZoom(scale: scale, set: { [binding = $scale] v in
            binding.wrappedValue = PresenterZoom.clamped(v)
        }))
    }

    private var presenterControls: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                Button { setScale(scale - 0.2) } label: {
                    Image(systemName: "textformat.size.smaller")
                        .frame(width: 32, height: Self.controlSize)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Decrease text size")
                .disabled(scale <= PresenterZoom.range.lowerBound)
                .help("Smaller text (⌘−)")
                Button { setScale(PresenterZoom.standard) } label: {
                    Text("\(Int((scale * 100).rounded()))%")
                        .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                        .frame(minWidth: 42, minHeight: Self.controlSize)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Reset text size")
                .accessibilityValue("\(Int((scale * 100).rounded())) percent")
                .help("Reset text size (⌘0)")
                Button { setScale(scale + 0.2) } label: {
                    Image(systemName: "textformat.size.larger")
                        .frame(width: 32, height: Self.controlSize)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Increase text size")
                .disabled(scale >= PresenterZoom.range.upperBound)
                .help("Larger text (⌘=)")
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 4)
            .frame(height: Self.controlSize)
            .glassEffectCompat(interactive: true)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Presenter text size")

            Button {
                if !outputHidden && !paused { freezeSelection() }
                session.blank.toggle()
            } label: {
                Image(systemName: outputHidden ? "eye.slash" : "eye")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: Self.controlSize, height: Self.controlSize)
                    .contentShape(.circle)
                    .modifier(PresenterCircularGlass(interactive: true))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(outputHidden ? "Show output" : "Hide output")
            .help(outputHidden ? "Show the current document" : "Temporarily hide the audience document")

            Button {
                if !paused && !outputHidden { freezeSelection() }
                session.held.toggle()
            } label: {
                Label(paused ? "Resume" : "Pause", systemImage: paused ? "play.fill" : "pause.fill")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: Self.controlSize, height: Self.controlSize)
                    .contentShape(.circle)
                    .modifier(PresenterCircularGlass(interactive: true))
            }
            .buttonStyle(.plain)
            .accessibilityValue(paused ? "Paused" : "Following main window")
            .disabled(!paused && !canHold)
            .help(paused ? "Follow the main window again" : "Keep this document and reading position on screen")

            Button { session.onTop.toggle() } label: {
                Image(systemName: pinned ? "pin.fill" : "pin")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(pinned ? Color.accentColor : Color.primary)
                    .frame(width: Self.controlSize, height: Self.controlSize)
                    .contentShape(.circle)
                    .modifier(PresenterCircularGlass(interactive: true))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Keep Presenter on Top")
            .accessibilityValue(pinned ? "On" : "Off")
            .help(pinned ? "Stop keeping Presenter on top" : "Keep Presenter on top")

            Menu {
                Toggle("Mirror selected verses and text", isOn: Bindable(session).mirrors)
                Divider()
                Button("Enter or Exit Full Screen", systemImage: "arrow.up.left.and.arrow.down.right") {
                    windowHost.window?.toggleFullScreen(nil)
                }
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: Self.controlSize, height: Self.controlSize)
                    .contentShape(.circle)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden)
            .frame(width: Self.controlSize, height: Self.controlSize)
            .modifier(PresenterCircularGlass(interactive: true))
            .accessibilityLabel("Presenter options")
            .help("Selection mirror and full screen")
        }
    }

    private var pageBackground: Color {
        renderedAppearance.palette.map { ReaderTheme.color($0.bg) } ?? Color(nsColor: .textBackgroundColor)
    }
    private var pageText: Color { renderedAppearance.palette.map { ReaderTheme.color($0.text) } ?? .primary }
    private var pageAccent: Color { renderedAppearance.palette.map { ReaderTheme.color($0.accent) } ?? .accentColor }

    private func setScale(_ value: Double) { scale = PresenterZoom.clamped(value) }

    @ViewBuilder private var audienceContent: some View {
        switch snapshot {
        case .scripture(let edition, let verses):
            let highlights = mirrorsSelection ? (paused || outputHidden ? frozenSelection : selected) : []
            let renderedSource = loadedSource
            let tabID: String? = { if case .scripture(let tab, _) = renderedSource { return tab }; return nil }()
            scripture(edition, verses: verses, highlights: highlights, follow: scriptureFollow,
                      readerTabID: tabID, label: nil,
                      textSelection: mirrorsSelection ? (paused || outputHidden ? frozenText : selectedText) : [:]) { publishCoverage($0, source: renderedSource) }
        case .comparison(let visit, let panes):
            comparisonAudience(visit, panes: panes)
        case .note(let note, let configuration, let segments):
            let viewport = app.presenterNoteViewport
            let fraction = !paused && !outputHidden && viewport?.noteId == note.id ? viewport?.fraction : nil
            PresenterNoteScroll(fraction: fraction) {
                VStack(alignment: .leading, spacing: 24) {
                    Text(note.title.isEmpty ? "Untitled" : note.title)
                        .font(ScriptureFont.font(configuration.fontFamily, size: 22 * scale).weight(.semibold))
                    RichNotePreview(source: note.content, textId: note.textId, identity: note.id,
                                    interactive: false, configuration: configuration, bodySize: 18 * scale,
                                    preparedSegments: segments)
                        .lineSpacing(5 * scale)
                        .textSelection(.enabled)
                }
                .padding(40).padding(.bottom, 16)
                .frame(maxWidth: 1100, alignment: .leading).frame(maxWidth: .infinity)
            }
        case .lexicon(let entry):
            ScrollView {
                VStack(alignment: .leading, spacing: 18 * scale) {
                    Text(entry.strongsNum).font(.system(size: 13 * scale, weight: .medium)).foregroundStyle(.secondary)
                    Text(entry.lemma).font(.system(size: 34 * scale))
                    if !entry.transliteration.isEmpty {
                        Text(entry.transliteration).font(.system(size: 18 * scale)).italic().foregroundStyle(.secondary)
                    }
                    if !entry.gloss.isEmpty { Text(entry.gloss).font(.system(size: 20 * scale, weight: .medium)) }
                    if !entry.definition.isEmpty { Text(entry.definition).font(.system(size: 17 * scale)).lineSpacing(4 * scale) }
                    if !entry.derivation.isEmpty { Text(entry.derivation).font(.system(size: 15 * scale)).foregroundStyle(.secondary) }
                }
                .padding(40).padding(.bottom, 16)
                .frame(maxWidth: 1100, alignment: .leading).frame(maxWidth: .infinity)
            }
        case .preparingComparison:
            comparisonBackdrop
        case .missing(let message):
            ContentUnavailableView("Nothing to Present", systemImage: "rectangle.on.rectangle", description: Text(message))
        case .idle:
            ContentUnavailableView("Ready to Present", systemImage: "rectangle.on.rectangle",
                                   description: Text("Choose Scripture, a note or a lexicon entry in the main window."))
        }
    }

    private var comparisonBackdrop: some View {
        Color.clear.accessibilityElement().accessibilityLabel("Preparing comparison")
    }

    private func comparisonAudience(_ visit: AppModel.ComparePresentationVisit, panes: [PresentedColumn]) -> some View {
        let live = comparison
        let follows = !paused && !outputHidden && live?.visit == visit && loadedSource == source
        // Hold and Blank own their frozen snapshot, independent of any change
        // the operator makes in the reader while the audience is suspended.
        let retained = !paused && !outputHidden && loadedSource != source ? retainedComparisonPanes : nil
        return GeometryReader { geometry in
            let frames = presenterPaneFrames(in: geometry.size, count: panes.count,
                                             minimumWidth: max(260, min(360, 190 * scale)))
            ZStack(alignment: .topLeading) {
                ForEach(Array(panes.enumerated()), id: \.element.id) { index, pane in
                    let frame = index < frames.count ? frames[index] : .zero
                    let active = follows ? live?.panes.first { $0.column == pane.column } : nil
                    let highlights = mirrorsSelection
                        ? (paused || outputHidden ? frozenCompareSelection[pane.id] : active?.verses ?? retainedCompareSelection[pane.id]) ?? [] : []
                    Group {
                        if let retained, !retained.contains(pane.id) {
                            comparisonBackdrop
                        } else {
                            CompareAudienceFollow(visit: visit, column: pane.column, active: follows,
                                                  explicitFocus: mirrorsSelection ? active?.explicitFocus : nil) { follow, reporter in
                                scripture(pane.column.edition, verses: pane.verses, highlights: highlights, follow: follow,
                                          readerTabID: nil, label: pane.column.label,
                                          coverageContext: .comparison(visit, pane.column, reporter)) { range in
                                    publishCompareCoverage(range, visit: visit, column: pane.column, reporter: reporter)
                                }
                            }
                        }
                    }
                    .id(ComparisonContent(edition: pane.column.edition, destination: pane.column.destination))
                    .frame(width: frame.width, height: frame.height)
                    .clipShape(.rect(cornerRadius: 12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(.secondary.opacity(0.22), lineWidth: 1)
                            .allowsHitTesting(false)
                    }
                    .position(x: frame.midX, y: frame.midY)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func audienceText(_ verse: PresentedVerse, selection: PresenterTextRange?) -> Text {
        guard let range = selection?.range(in: verse.text) else { return Text(verbatim: verse.text) }
        var value = AttributedString(verse.text)
        guard let start = AttributedString.Index(range.lowerBound, within: value),
              let end = AttributedString.Index(range.upperBound, within: value) else { return Text(verbatim: verse.text) }
        value[start..<end].backgroundColor = pageAccent.opacity(0.24)
        return Text(value)
    }

    private func scripture(_ edition: ChapterEdition, verses: [PresentedVerse], highlights: Set<Int>,
                           follow: PresenterScriptureFollow?, readerTabID: String?, label: String?,
                           textSelection: [Int: PresenterTextRange] = [:],
                           coverageContext: PresenterCoverageContext? = nil,
                           onCoverage: @escaping (PresenterViewportReport?) -> Void) -> some View {
        let typography = PresenterScriptureTypography(scale: scale, family: renderedAppearance.family,
            spacing: renderedAppearance.spacing, numbers: renderedAppearance.numbers)
        return PresenterScriptureViewport(edition: edition, readerTabID: readerTabID, follow: follow, typography: typography,
            isHeld: paused, isVisible: !outputHidden, chapterLabel: label, pageBackground: pageBackground,
            coverageRevision: coverageRevision,
            coverageContext: coverageContext ?? .scripture(readerTabID, edition), onCoverage: onCoverage) {
            VStack(alignment: .leading, spacing: 7 * scale) {
                ForEach(verses, id: \.id) { verse in
                    HStack(alignment: .firstTextBaseline, spacing: 12 * scale) {
                        if renderedAppearance.numbers {
                            Text(verse.number).font(.system(size: 10 * scale, weight: .medium))
                                .foregroundStyle(pageText.opacity(0.45)).frame(minWidth: 22 * scale, alignment: .trailing)
                        }
                        VStack(alignment: .leading, spacing: 6 * scale) {
                            if let title = verse.title, !title.isEmpty {
                                Text(title).font(ScriptureFont.font(renderedAppearance.family, size: 15 * scale)).italic().foregroundStyle(.secondary)
                            }
                            audienceText(verse, selection: textSelection[verse.id]).font(ScriptureFont.font(renderedAppearance.family, size: 20 * scale))
                                .lineSpacing(CGFloat(renderedAppearance.spacing) * scale).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 4 * scale).padding(.horizontal, 10 * scale)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(highlights.contains(verse.id) ? pageAccent.opacity(0.07) : .clear,
                                in: .rect(cornerRadius: 12 * scale))
                    .background {
                        GeometryReader { geometry in
                            Color.clear.preference(key: PresenterVerseFrames.self, value: .init(frames: [
                                verse.id: geometry.frame(in: .named(PresenterVerseFrames.coordinateSpace))
                            ]))
                        }
                        .allowsHitTesting(false)
                    }
                }
            }
            .foregroundStyle(pageText)
            .padding(.horizontal, label == nil ? 36 : 12).padding(.top, 64).padding(.bottom, 64)
            .frame(maxWidth: 1040, alignment: .leading).frame(maxWidth: .infinity)
        }
    }

    /// Only the passage in view reaches the operator preview. Never include a
    /// draft, a private note, or content from an earlier source or column.
    private func previewRange(_ report: PresenterViewportReport, column: UUID? = nil) {
        let range = report.range
        guard let index = session.preview.firstIndex(where: { $0.column == column }) else { return }
        let rows: [PresentedVerse]
        switch snapshot {
        case .scripture(_, let verses) where column == nil: rows = verses
        case .comparison(_, let panes):
            guard let pane = panes.first(where: { $0.id == column }) else { return }
            rows = pane.verses
        default: return
        }
        guard let first = rows.first(where: { $0.id == range.first.verse }),
              let last = rows.first(where: { $0.id == range.last.verse }) else { return }
        let label = PresenterPreviewLabel.verses(first: first.displayNumbers, last: last.displayNumbers)
        guard session.preview[index].range != label || session.preview[index].pages != report.pages else { return }
        let text = first.text
        var next = session.preview[index]
        next.range = label
        next.pages = report.pages
        next.excerpt = String(text.prefix(160))
        session.preview[index] = next
    }

    private func publishCoverage(_ report: PresenterViewportReport?, source: Source) {
        guard app.presenterOpen, case .scripture(let tabID, let edition) = source else { return }
        if let report, !outputHidden, !loading, source == loadedSource {
            previewRange(report)
            let range = report.range
            let coverage = AppModel.PresenterCoverage(tabId: tabID, edition: edition,
                columnID: nil, columnIdentity: nil, range: range, paused: paused)
            if app.presenterCoverage != coverage { app.presenterCoverage = coverage }
        } else if let old = app.presenterCoverage, old.tabId == tabID, old.edition == edition {
            app.presenterCoverage = nil
        }
    }

    private func publishCompareCoverage(_ report: PresenterViewportReport?, visit: AppModel.ComparePresentationVisit,
                                        column: AppModel.ComparePresentationColumn, reporter: UUID) {
        guard app.presenterOpen else { return }
        if let report, !outputHidden, case .comparison(let renderedVisit, let panes) = snapshot,
           renderedVisit == visit, panes.contains(where: { $0.column == column }) {
            previewRange(report, column: column.id)
        }
        if let range = report?.range, !outputHidden, let comparison, comparison.visit == visit,
           comparison.panes.contains(where: { $0.column == column }) {
            let coverage = AppModel.ComparePresenterCoverage(visit: visit, column: column, range: range,
                paused: paused, reporter: reporter)
            if app.comparePresenterCoverage[column.id] != coverage { app.comparePresenterCoverage[column.id] = coverage }
        } else if app.comparePresenterCoverage[column.id]?.reporter == reporter {
            app.comparePresenterCoverage.removeValue(forKey: column.id)
        }
    }

    @MainActor private func presentVerses(_ edition: ChapterEdition, request: Request) async -> [PresentedVerse] {
        let chapter = await app.readerChapter(edition)
        return chapter.rows.filter { $0.verseNum > 0 || $0.title == nil }.map { row in
            let visible = row.hidingTextAnnotations(request.hiddenAnnotations, textId: edition.text)
            return PresentedVerse(id: row.verseNum, number: row.readerVerseLabel,
                           displayNumbers: row.readerVerseNumbers, title: visible.title,
                           text: VerseDisplay.text(visible.text, tagged: visible.textTagged, textId: edition.text,
                               replacerEnabled: request.replacer, rules: request.rules,
                               hideSuppliedWords: request.hiddenAnnotations.contains(AnnotationFilters.kjvaSuppliedWords)))
        }
    }

    @MainActor private func load(_ request: Request) async {
        guard !request.paused, !Task.isCancelled else { return }
        if case .comparisonPending = request.source {
            let retained = retainedComparisonPanes
            if !retained.isEmpty {
                // Mirror the visible panes in the operator controls too. An
                // unloaded sibling no longer owns a usable Page button.
                session.preview.removeAll { $0.column.map { !retained.contains($0) } ?? true }
                return
            }
        }
        // Resuming an unchanged document needs only a new follow position.
        // Re-fetching it can erase the audience page controls after the last
        // viewport measurement, particularly on short, stationary chapters.
        if loadedRequest == request {
            // A cancelled refresh may already have withdrawn coverage.
            if case .comparison(_, let panes) = snapshot, session.preview.count != panes.count {
                // An aborted change can restore the previously loaded request.
                session.preview = panes.map { .init(column: $0.id, title: $0.column.label) }
                coverageRevision &+= 1
            } else if loading {
                coverageRevision &+= 1
            }
            loading = false
            return
        }
        loading = true
        app.presenterCoverage = nil
        let result: Snapshot
        switch request.source {
        case .scripture(_, let edition):
            result = .scripture(edition, await presentVerses(edition, request: request))
        case .comparison(let visit, let columns):
            guard !columns.isEmpty else {
                result = .missing("Choose an available passage in Compare.")
                break
            }
            var panes: [PresentedColumn] = []
            var editions: [ChapterEdition: [PresentedVerse]] = [:]
            // Reuse immutable displayed text only across a verified sibling
            // change. Appearance can reflow those rows, but different wording
            // or annotation filters always require freshly prepared verses.
            if let previous = loadedRequest, previous.replacer == request.replacer,
               previous.rules == request.rules, previous.hiddenAnnotations == request.hiddenAnnotations,
               case .comparison(_, let loaded) = snapshot,
               let before = comparisonIdentity(previous.source), let after = comparisonIdentity(request.source) {
                let stable = before.unchangedColumns(in: after)
                for pane in loaded where stable.contains(pane.id) && !pane.verses.isEmpty {
                    editions[pane.column.edition] = pane.verses
                }
            }
            for column in columns {
                guard !Task.isCancelled else { return }
                if editions[column.edition] == nil {
                    editions[column.edition] = await presentVerses(column.edition, request: request)
                }
                panes.append(PresentedColumn(column: column, verses: editions[column.edition] ?? []))
            }
            result = .comparison(visit, panes)
        case .note(let id):
            guard let copy = session.approved, copy.id == id, copy.matches(noteTarget) else { return }
            let note = copy.snapshot.note, configuration = copy.snapshot.configuration
            guard let segments = await RichNotePreview.prepareSegments(source: note.content, textId: note.textId,
                identity: note.id, configuration: configuration, app: app) else { return }
            result = .note(note, configuration, segments)
        case .privateNote: result = .idle
        case .lexicon(let id):
            result = await app.lexicon.entry(id).map(Snapshot.lexicon) ?? .missing("This lexicon entry is not available.")
        case .comparisonPending: result = .preparingComparison
        case .idle: result = .idle
        }
        guard !Task.isCancelled, self.request == request else { return }
        snapshot = result
        switch result {
        case .scripture(let edition, _):
            let ref = Reference.readerChapterLabel(edition.book, edition.chapter, textId: edition.text)
            session.preview = [.init(column: nil, title: ref + (edition.text == "lxx" ? " · LXX" : ""))]
        case .comparison(_, let panes):
            let preserveLabels = loadedRequest?.rules == request.rules && loadedRequest?.replacer == request.replacer
                && loadedRequest?.hiddenAnnotations == request.hiddenAnnotations
            let retained = preserveLabels ? retainedComparisonPanes : []
            let previous = session.preview
            session.preview = panes.map { pane in
                if retained.contains(pane.id), let live = previous.first(where: { $0.column == pane.id && $0.title == pane.column.label }) {
                    return live
                }
                return .init(column: pane.id, title: pane.column.label)
            }
        case .lexicon(let entry):
            session.preview = [.init(column: nil, title: entry.strongsNum + " · " + entry.lemma)]
        case .note, .idle, .missing, .preparingComparison: session.preview = []
        }
        renderedComparisonConfiguration = request.comparisonConfiguration
        renderedAppearance = request.appearance
        loadedSource = request.source
        loadedRequest = request
        loading = false
        // The reader may not move or reflow after a theme or wording change.
        // Re-publish even then so the relay and per-pane page controls survive.
        coverageRevision &+= 1
    }
}

/// Observe transient motion at the audience pane so source geometry does not
/// invalidate the document loader or the controls.
private struct CompareAudienceFollow<Content: View>: View {
    @Environment(AppModel.self) private var app
    @State private var reporter = UUID()
    let visit: AppModel.ComparePresentationVisit
    let column: AppModel.ComparePresentationColumn
    let active: Bool
    let explicitFocus: Int?
    @ViewBuilder let content: (PresenterScriptureFollow?, UUID) -> Content

    var body: some View { content(follow, reporter) }

    private var follow: PresenterScriptureFollow? {
        guard active else { return nil }
        if let explicitFocus {
            return PresenterScriptureFollow(position: .verse(explicitFocus, fraction: 0))
        }
        let motion = app.comparePresenterMotion
        guard let scope = motion.scopes[column.id], scope.workspaceID == visit.workspaceID,
              scope.tabID == visit.tabID, scope.owner == visit.owner, scope.navigationGeneration == visit.generation,
              scope.configuration == visit.configuration, scope.columnIdentity == column.id,
              scope.columnDestination == column.destination, scope.edition == column.edition,
              let sample = motion.samples[column.id], sample.scope == scope else { return nil }
        let position: AppModel.PresenterAnchor.Position
        switch sample.position {
        case .opening: position = .opening
        case .verse(let verse, let fraction, let blend):
            position = .verse(verse, fraction: fraction, endBlend: blend)
        case .end: position = .end
        }
        return PresenterScriptureFollow(position: position, tracksMotion: true, comparisonScope: scope,
                                        restoringComparison: sample.restoring)
    }
}

private struct PresenterNoteScroll<Content: View>: View {
    let fraction: Double?
    @ViewBuilder let content: Content
    @State private var position = ScrollPosition(edge: .top)
    @State private var scrollRange: CGFloat = 0

    var body: some View {
        ScrollView { content }
            .scrollPosition($position)
            .onChange(of: fraction, initial: true) { _, fraction in
                if let fraction { position.scrollTo(y: fraction * scrollRange) }
            }
            .onScrollGeometryChange(for: CGFloat.self) {
                max(0, $0.contentSize.height - $0.containerSize.height)
            } action: { _, range in
                scrollRange = range
                if let fraction { position.scrollTo(y: fraction * range) }
            }
    }
}

private struct PresenterScriptureTypography: Equatable {
    let scale: Double
    let family: String
    let spacing: Double
    let numbers: Bool
}

private struct PresenterScriptureLayoutKey: Equatable {
    let typography: PresenterScriptureTypography
    let size: CGSize
}

private struct PresenterVerseFrames: PreferenceKey {
    struct Measurement: Equatable {
        var layout: PresenterScriptureLayoutKey?
        var frames: [Int: CGRect] = [:]
    }

    static let coordinateSpace = "presenterVerseContent"
    static let defaultValue = Measurement()

    static func reduce(value: inout Measurement, nextValue: () -> Measurement) {
        let next = nextValue()
        if let layout = next.layout { value.layout = layout }
        value.frames.merge(next.frames, uniquingKeysWith: { _, frame in frame })
    }
}

private struct PresenterScriptureViewport<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppModel.self) private var app
    let edition: ChapterEdition
    let readerTabID: String?
    let follow: PresenterScriptureFollow?
    let typography: PresenterScriptureTypography
    let isHeld: Bool
    let isVisible: Bool
    let chapterLabel: String?
    let pageBackground: Color
    let coverageRevision: UInt64
    private var isPaused: Bool { isHeld || !isVisible }
    let coverageContext: PresenterCoverageContext
    let onCoverage: (PresenterViewportReport?) -> Void
    @ViewBuilder let content: Content
    @State private var position = ScrollPosition(edge: .top)
    @State private var viewportID = UUID()
    @State private var measuredRows = PresenterVerseFrames.Measurement()
    @State private var verseSpans: [Int: CGFloat] = [:]
    @State private var viewport: ViewportSample?
    @State private var isAtChapterOpening = false
    @State private var reportingTask: Task<Void, Never>?
    @State private var lastCommand: PresenterScrollCommand?
    @State private var motion = PresenterScrollMotion()
    @State private var localOwnership = false
    @State private var blankReturn = PresenterBlankReturn<PresenterScriptureFollow>()
    @State private var observedComparisonFollow: PresenterScriptureFollow?
    @State private var lastNonNilFollow: PresenterScriptureFollow?
    @State private var lastCoverageContext: PresenterCoverageContext?
    @State private var pendingSiblingContext: PresenterCoverageContext?
    @State private var awaitingResumeFollow = false
    @State private var localReflow: LocalReflow?
    @State private var localScrollPhase = false
    @State private var deferredFollow = PresenterDeferredFollow<PresenterScriptureFollow>()

    private static var readingLine: CGFloat { 40 }
    private var isUserScrolling: Bool { localScrollPhase || motion.isUserScrolling }

    private struct ViewportSample: Equatable {
        let layout: PresenterScriptureLayoutKey
        let visible: CGRect
        let offset: CGFloat
        let end: CGFloat

        init(layout: PresenterScriptureLayoutKey, geometry: ScrollGeometry) {
            self.layout = layout
            visible = geometry.visibleRect
            offset = geometry.contentOffset.y + geometry.contentInsets.top
            end = ReaderScrollRange.extent(content: geometry.contentSize.height, container: geometry.containerSize.height)
        }
    }

    private enum LocalAnchor {
        case position(AppModel.PresenterAnchor.Position)
        case offset(CGFloat)
    }

    private struct LocalReflow {
        var layout: PresenterScriptureLayoutKey
        let anchor: LocalAnchor
        var destination: CGFloat?
    }

    var body: some View {
        GeometryReader { geometry in
            scrollView(layout: PresenterScriptureLayoutKey(typography: typography, size: geometry.size))
                .overlay(alignment: .top) {
                    // Keep the header legible over partial lines without
                    // compositing a blur across the entire scrolling document.
                    LinearGradient(stops: [.init(color: pageBackground, location: 0),
                                           .init(color: pageBackground, location: 0.58),
                                           .init(color: pageBackground.opacity(0), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: Self.readingLine + 12)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
        }
        .overlay(alignment: .top) {
            chapterCapsule
                .frame(maxHeight: .infinity, alignment: .top)
                .ignoresSafeArea(.container, edges: .top)
                .allowsHitTesting(false)
        }
    }

    private func scrollView(layout: PresenterScriptureLayoutKey) -> some View {
        ScrollView {
            content.coordinateSpace(.named(PresenterVerseFrames.coordinateSpace))
                .background {
                    PresenterScrollProbe(motion: motion, onUserScroll: claimLocalViewport,
                                         onUserScrollEnd: resumeDeferredFollow)
                        .frame(width: 0, height: 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .transformPreference(PresenterVerseFrames.self) { $0.layout = layout }
        }
        .scrollPosition($position)
        .onChange(of: follow, initial: true) { old, next in
            deferredFollow.intent = nil
            let changedSiblings = lastCoverageContext.map { preservesComparedPane(coverageContext, previous: $0) } ?? false
            if changedSiblings && !isPaused && !awaitingResumeFollow {
                pendingSiblingContext = coverageContext
                lastCoverageContext = coverageContext
            }
            // The surviving pane can receive nil, an estimated row, the
            // opening edge and then a precise crop. Keep its local page
            // through that entire restore, until the operator actually moves.
            let pendingSiblingUpdate = pendingSiblingContext == coverageContext
            let keptSibling = !isPaused && !awaitingResumeFollow && pendingSiblingUpdate &&
                (next?.restoringComparison == true || (next != nil && next?.position == lastNonNilFollow?.position))
            if let next, !next.restoringComparison { pendingSiblingContext = nil }
            if let next { lastNonNilFollow = next; awaitingResumeFollow = false }
            let returning = blankReturn.keepsLocalPosition(from: old, to: next,
                local: localOwnership, held: isHeld, visible: isVisible)
            let keepsLocalPosition = returning || keptSibling || (localOwnership && !isPaused
                && isScopeRefresh(atSamePosition: next, previous: observedComparisonFollow))
            if let next { observedComparisonFollow = next.comparisonScope == nil ? nil : next }
            if keepsLocalPosition {
                // Keep this viewport across sibling changes, including
                // mouse-wheel / VoiceOver scrolling without a live phase.
                if keptSibling { claimLocalViewport() }
                motion.cancel()
                lastCommand = nil
                return
            }
            if next != nil {
                if isUserScrolling {
                    deferredFollow.intent = next
                    return
                }
                releaseLocalViewport()
            }
            let interpolate = old?.tracksMotion == true && next?.tracksMotion == true
                && old?.comparisonScope == next?.comparisonScope
            if old?.tracksMotion == true, !interpolate, motion.isMoving {
                lastCommand = nil
            }
            apply(next, interpolate: interpolate, leavingEnd: old?.nearEnd == true)
        }
        .onScrollPhaseChange { _, phase in
            if phase == .interacting || phase == .decelerating {
                localScrollPhase = true
                claimLocalViewport()
            } else if phase == .idle {
                localScrollPhase = false
                resumeDeferredFollow()
            }
        }
        .onPreferenceChange(PresenterVerseFrames.self) { next in
            guard next.layout == layout else { return }
            stageLocalReflow(to: layout)
            measuredRows = next
            // Adjacent row starts include the inter-verse gap, as in the source.
            let ordered = next.frames.sorted { $0.value.minY < $1.value.minY }
            verseSpans = Dictionary(uniqueKeysWithValues: zip(ordered, ordered.dropFirst()).map { current, following in
                (current.key, following.value.minY - current.value.minY)
            })
            if isPaused || localOwnership {
                placeLocalReflow(in: layout)
            } else {
                apply(follow, interpolate: false)
            }
            scheduleCoverage()
        }
        .onScrollGeometryChange(for: ViewportSample.self) {
            ViewportSample(layout: layout, geometry: $0)
        } action: { old, next in
            guard next.layout == layout else { return }
            stageLocalReflow(to: layout)
            viewport = next
            if isPaused || localOwnership {
                placeLocalReflow(in: layout)
            } else if old.layout.size != next.layout.size || old.end != next.end {
                apply(follow, interpolate: false)
            }
            let atOpening = next.offset <= 1
            if isAtChapterOpening != atOpening { isAtChapterOpening = atOpening }
            scheduleCoverage()
        }
        .onChange(of: PresenterSession.shared.pageRequest) { _, step in
            guard isVisible, !isUserScrolling, let viewport, viewport.layout == layout,
                  let y = step?.destination(in: viewportID, offset: viewport.offset,
                      extent: viewport.end, height: viewport.visible.height) else { return }
            // A manual step is local to this audience pane. It must not change
            // the saved study position or move the other comparison columns.
            claimLocalViewport()
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                position.scrollTo(y: y)
            }
        }
        .onChange(of: reduceMotion) { _, enabled in
            guard enabled, motion.isMoving else { return }
            lastCommand = nil
            apply(follow, interpolate: false)
        }
        .onAppear { updateSourceScrollRoute() }
        .onChange(of: isPaused) { _, paused in
            if paused {
                observedComparisonFollow = nil
                awaitingResumeFollow = true
                pendingSiblingContext = nil
            }
            updateSourceScrollRoute()
            restartCoverage()
        }
        .onChange(of: coverageRevision) { _, _ in restartCoverage() }
        .onChange(of: coverageContext, initial: true) { old, next in
            if !isPaused && !awaitingResumeFollow && preservesComparedPane(next, previous: old) {
                if lastCoverageContext != next {
                    claimLocalViewport()
                    pendingSiblingContext = next
                }
            } else if pendingSiblingContext != next {
                pendingSiblingContext = nil
            }
            lastCoverageContext = next
            updateSourceScrollRoute()
            restartCoverage()
        }
        .onChange(of: isVisible) { _, visible in
            updateSourceScrollRoute()
            reportingTask?.cancel()
            reportingTask = nil
            if visible { scheduleCoverage() } else { onCoverage(nil) }
        }
        .onDisappear {
            if app.presenterScrollRoute?.receiver === motion { app.presenterScrollRoute = nil }
            if case .comparison(_, let column, _) = coverageContext,
               app.compareScrollRoutes[column.id]?.receiver === motion {
                app.compareScrollRoutes.removeValue(forKey: column.id)
            }
            motion.sourceScrollEnabled = false
            motion.detach()
            motion.onUserScroll = nil
            motion.onUserScrollEnd = nil
            localScrollPhase = false
            deferredFollow.intent = nil
            reportingTask?.cancel()
            reportingTask = nil
            onCoverage(nil)
        }
    }

    private func updateSourceScrollRoute() {
        motion.sourceScrollEnabled = !isPaused && isVisible
        if case .comparison(let visit, let column, let reporter) = coverageContext {
            if motion.sourceScrollEnabled {
                app.compareScrollRoutes[column.id] = .init(visit: visit, column: column, reporter: reporter, receiver: motion)
            } else if app.compareScrollRoutes[column.id]?.receiver === motion {
                app.compareScrollRoutes.removeValue(forKey: column.id)
            }
        }
        if let readerTabID, motion.sourceScrollEnabled {
            app.presenterScrollRoute = PresenterScrollRoute(tabID: readerTabID, edition: edition, receiver: motion)
        } else if app.presenterScrollRoute?.receiver === motion {
            app.presenterScrollRoute = nil
        }
    }

    private func claimLocalViewport() {
        motion.cancel()
        if !localOwnership { localOwnership = true }
        if localReflow != nil { localReflow = nil }
    }

    private func releaseLocalViewport() {
        if localOwnership { lastCommand = nil }
        localOwnership = false
        localReflow = nil
    }

    private func resumeDeferredFollow() {
        let current = isPaused || !isVisible ? nil : follow
        guard let request = deferredFollow.take(ifCurrent: current, isUserScrolling: isUserScrolling) else { return }
        releaseLocalViewport()
        apply(request, interpolate: false)
    }

    private func stageLocalReflow(to layout: PresenterScriptureLayoutKey) {
        guard isPaused || localOwnership else { return }
        if var pending = localReflow {
            if pending.layout != layout {
                pending.layout = layout
                pending.destination = nil
                localReflow = pending
            }
        } else if let viewport, measuredRows.layout == viewport.layout, viewport.layout != layout,
                  let anchor = localAnchor(at: viewport) {
            localReflow = LocalReflow(layout: layout, anchor: anchor)
        }
    }

    private func localAnchor(at viewport: ViewportSample) -> LocalAnchor? {
        guard !measuredRows.frames.isEmpty, viewport.visible.height > 0, viewport.offset.isFinite else { return nil }
        if viewport.offset <= 1 { return .position(.opening) }
        if viewport.end > 1, viewport.offset >= viewport.end - 1 { return .position(.end) }
        let y = viewport.visible.minY + Self.readingLine
        let row = measuredRows.frames.lazy.filter { $0.value.minY <= y }.max { $0.value.minY < $1.value.minY }
        guard let row else { return .offset(viewport.offset) }
        let span = verseSpans[row.key] ?? row.value.height
        // Keep an anchor in the trailing padding when a short viewport is
        // already beyond the last line without being at the scroll edge.
        if y > row.value.minY + span { return .offset(viewport.offset) }
        let fraction = PresenterFollowSpan.fraction(at: y, start: row.value.minY, end: row.value.minY + span)
        return .position(.verse(row.key, fraction: fraction))
    }

    private func placeLocalReflow(in layout: PresenterScriptureLayoutKey) {
        guard isPaused || localOwnership, var pending = localReflow, pending.layout == layout,
              let viewport, viewport.layout == layout, measuredRows.layout == layout else { return }
        if let destination = pending.destination {
            if abs(viewport.offset - destination) <= 1 { localReflow = nil }
            return
        }
        let command: PresenterScrollCommand?
        switch pending.anchor {
        case .position(let anchor): command = scrollCommand(for: anchor)
        case .offset(let offset): command = .offset(offset)
        }
        guard let command else { return }
        let destination: CGFloat
        switch command {
        case .top: destination = 0
        case .bottom: destination = viewport.end
        case .offset(let y): destination = min(viewport.end, max(0, y))
        }
        if abs(viewport.offset - destination) <= 1 {
            localReflow = nil
            return
        }
        pending.destination = destination
        localReflow = pending
        // The two observations agree on the rendered layout. A local correction
        // writes only this ScrollPosition and does not enter the follow driver.
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) { move(command) }
    }

    private var chapterCapsule: some View {
        HStack(spacing: 8) {
            Text(chapterLabel ?? Reference.readerChapterLabel(edition.book, edition.chapter, textId: edition.text))
                .lineLimit(1).minimumScaleFactor(0.86).truncationMode(.middle)
            if chapterLabel == nil && edition.text == "lxx" {
                Text("LXX").font(.caption).foregroundStyle(.secondary)
            }
        }
        .font(.system(size: chapterLabel == nil ? 15 : 14, weight: .medium))
        .padding(.horizontal, 15).padding(.vertical, 8)
        .background(.secondary.opacity(0.07), in: Capsule())
        .glassEffectCompat()
        // Scale the overlay only so the viewport and verse measurements stay fixed.
        .scaleEffect(isAtChapterOpening ? 1.12 : 1, anchor: .top)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: isAtChapterOpening)
        .padding(.horizontal, chapterLabel == nil ? 100 : 12).padding(.top, 4)
        .accessibilityAddTraits(.isHeader)
    }

    private func preservesComparedPane(_ next: PresenterCoverageContext, previous: PresenterCoverageContext) -> Bool {
        guard case .comparison(let newVisit, let newColumn, _) = next,
              case .comparison(let oldVisit, let oldColumn, _) = previous,
              newVisit.workspaceID == oldVisit.workspaceID, newVisit.tabID == oldVisit.tabID,
              newVisit.owner == oldVisit.owner, newColumn.id == oldColumn.id,
              newColumn.destination == oldColumn.destination, newColumn.edition == oldColumn.edition,
              newVisit.configuration.syncScrolling == oldVisit.configuration.syncScrolling,
              newVisit.configuration != oldVisit.configuration else { return false }
        // Inserting, removing or reordering a sibling can change the frame
        // without expressing any intent to move this audience pane.
        return true
    }

    private func isScopeRefresh(atSamePosition next: PresenterScriptureFollow?, previous: PresenterScriptureFollow?) -> Bool {
        guard let next, let previous, next.tracksMotion, previous.tracksMotion,
              next.position == previous.position,
              let new = next.comparisonScope, let old = previous.comparisonScope, new != old else { return false }
        return new.workspaceID == old.workspaceID && new.tabID == old.tabID && new.owner == old.owner
            && new.columnIdentity == old.columnIdentity && new.columnDestination == old.columnDestination
            && new.edition == old.edition
    }

    private func restartCoverage() {
        reportingTask?.cancel()
        reportingTask = nil
        scheduleCoverage()
    }

    private func scheduleCoverage() {
        guard isVisible else { return }
        guard reportingTask == nil else { return }
        // Coalesce live audience measurements without waiting for scrolling to
        // stop, and without publishing every subpixel into the main view tree.
        reportingTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            if let viewport, measuredRows.layout == viewport.layout {
                var readable = viewport.visible
                let covered = min(Self.readingLine, max(0, readable.height - 1))
                readable.origin.y += covered
                readable.size.height -= covered
                let range = PresenterVisibleRange.measure(frames: measuredRows.frames, viewport: readable)
                let pages = PresenterPageControl(viewport: viewportID, offset: viewport.offset, extent: viewport.end)
                onCoverage(range.map { PresenterViewportReport(range: $0, pages: pages) })
            }
            reportingTask = nil
        }
    }

    private func scrollCommand(for anchor: AppModel.PresenterAnchor.Position) -> PresenterScrollCommand? {
        switch anchor {
        case .opening: return .top
        case .end: return .bottom
        case .verse(let verse, let fraction, let blend):
            if let frame = measuredRows.frames[verse] {
                let span = verseSpans[verse] ?? frame.height
                let semantic = max(0, PresenterFollowSpan.offset(start: frame.minY, span: span, fraction: fraction) - Self.readingLine)
                guard blend > 0, let viewport, viewport.layout == measuredRows.layout else { return .offset(semantic) }
                return .offset(PresenterFollowSpan.destination(semantic: semantic, end: viewport.end, blend: blend))
            }
            if let first = measuredRows.frames.keys.min(), verse < first { return .top }
            return nil
        }
    }

    private func apply(_ follow: PresenterScriptureFollow?, interpolate: Bool, leavingEnd: Bool = false) {
        guard let follow else {
            lastCommand = nil
            motion.cancel()
            return
        }
        guard !isUserScrolling else { return }
        // A short reader can show a verse that is well below the audience
        // window. Use this pane's measured geometry, without moving the study
        // window or restarting an animation on every drag-selection update.
        if let target = follow.reveal {
            motion.cancel()
            lastCommand = nil
            guard let viewport, viewport.layout == measuredRows.layout,
                  let frame = measuredRows.frames[target.verse],
                  let y = target.destination(row: frame, offset: viewport.offset,
                      height: viewport.visible.height, extent: viewport.end, header: Self.readingLine) else { return }
            move(.offset(y))
            return
        }
        // Geometry observations must not restart motion at the same target.
        guard let command = scrollCommand(for: follow.position), command != lastCommand else { return }
        lastCommand = command
        // On short sources the reverse step can leave the final screen
        // altogether. Apply the same timing in both directions.
        if interpolate && !reduceMotion,
           motion.follow(command, approachingEnd: leavingEnd || follow.nearEnd) { return }
        motion.cancel()
        move(command)
    }

    private func move(_ command: PresenterScrollCommand) {
        switch command {
        case .top: position.scrollTo(edge: .top)
        case .bottom: position.scrollTo(edge: .bottom)
        case .offset(let y): position.scrollTo(y: y)
        }
    }

}

private enum PresenterScrollCommand: Equatable {
    case top, bottom, offset(CGFloat)
}

/// Locate the native audience scroll view without replacing the SwiftUI scroll
/// host and its normal input handling.
private struct PresenterScrollProbe: NSViewRepresentable {
    let motion: PresenterScrollMotion
    let onUserScroll: () -> Void
    let onUserScrollEnd: () -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        motion.probe = view
        motion.onUserScroll = onUserScroll
        motion.onUserScrollEnd = onUserScrollEnd
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        motion.probe = nsView
        motion.onUserScroll = onUserScroll
        motion.onUserScrollEnd = onUserScrollEnd
    }
}

@MainActor
private final class PresenterScrollMotion: NSObject, PresenterScrollReceiving {
    weak var probe: NSView?
    var onUserScroll: (() -> Void)?
    var onUserScrollEnd: (() -> Void)?
    var sourceScrollEnabled = false
    private weak var scrollView: NSScrollView?
    private var displayLink: CADisplayLink?
    private var from: CGFloat = 0
    private var target: CGFloat = 0
    private var start: CFTimeInterval = 0
    private var duration = 1.0 / 24
    private(set) var isUserScrolling = false
    var isMoving: Bool { displayLink != nil }

    #if DEBUG
    private static let diagnosticsEnabled: Bool = {
        let arguments = ProcessInfo.processInfo.arguments
        return Bundle.main.bundleIdentifier == "com.berean.native.mac.dev"
            && arguments.contains("--qa-library") && arguments.contains("--qa-presenter-follow")
    }()
    private static var reportedHostMiss = false
    private var diagnostics = Diagnostics()

    private struct Diagnostics {
        var targets = 0
        var ticks = 0
        var hostHits = 0
        var hostMisses = 0
        var maxTickGap: CFTimeInterval = 0
        var largestClipDelta: CGFloat = 0
        private var previousTick: CFTimeInterval?

        mutating func recordTick(delta: CGFloat) {
            let now = CACurrentMediaTime()
            if let previousTick { maxTickGap = max(maxTickGap, now - previousTick) }
            previousTick = now
            ticks += 1
            largestClipDelta = max(largestClipDelta, delta)
        }
    }

    private func recordHostMiss() {
        guard Self.diagnosticsEnabled else { return }
        diagnostics.hostMisses += 1
        if !Self.reportedHostMiss {
            Self.reportedHostMiss = true
            Self.report("nativeHost=miss")
        }
    }

    private static func report(_ summary: String) {
        FileHandle.standardError.write(Data("[PresenterFollow] \(summary)\n".utf8))
    }
    #endif

    @discardableResult
    func scrollPresenter(_ input: PresenterRelativeScroll) -> Bool {
        guard sourceScrollEnabled, let scroll = probe?.enclosingScrollView, scroll.window != nil else { return false }
        let clip = scroll.contentView
        let document = clip.documentRect
        guard document.height > clip.bounds.height + 1 else { return false }
        let distance = input.distance(lineHeight: scroll.verticalLineScroll, pageHeight: clip.bounds.height * 0.85)
        cancel()
        onUserScroll?()
        var destination = clip.bounds
        destination.origin.y += clip.isFlipped ? distance : -distance
        let origin = clip.constrainBoundsRect(destination).origin
        if clip.bounds.origin != origin {
            clip.scroll(to: origin)
            scroll.reflectScrolledClipView(clip)
        }
        return true
    }

    func follow(_ command: PresenterScrollCommand, approachingEnd: Bool) -> Bool {
        guard let scroll = probe?.enclosingScrollView, scroll.window != nil else {
            #if DEBUG
            recordHostMiss()
            #endif
            return false
        }
        if scrollView !== scroll {
            detach()
            scrollView = scroll
            NotificationCenter.default.addObserver(self, selector: #selector(beginUserScroll),
                name: NSScrollView.willStartLiveScrollNotification, object: scroll)
            NotificationCenter.default.addObserver(self, selector: #selector(userDidScroll),
                name: NSScrollView.didLiveScrollNotification, object: scroll)
            NotificationCenter.default.addObserver(self, selector: #selector(endUserScroll),
                name: NSScrollView.didEndLiveScrollNotification, object: scroll)
        }
        #if DEBUG
        if Self.diagnosticsEnabled { diagnostics.hostHits += 1 }
        #endif
        if isUserScrolling { return true }
        let clip = scroll.contentView
        let document = clip.documentRect
        let opening = clip.isFlipped ? document.minY : document.maxY - clip.bounds.height
        let y: CGFloat
        switch command {
        case .top: y = opening
        case .bottom: y = clip.isFlipped ? document.maxY - clip.bounds.height : document.minY
        case .offset(let offset): y = opening + (clip.isFlipped ? offset : -offset)
        }
        var destination = clip.bounds
        destination.origin.y = y
        let next = clip.constrainBoundsRect(destination).minY
        let current = clip.bounds.minY
        guard let interval = PresenterFollowTiming.duration(distance: next - current,
            viewport: clip.bounds.height, approachingEnd: approachingEnd) else { return false }
        if next == current {
            cancel()
            return true
        }
        if isMoving, next == target { return true }
        #if DEBUG
        if Self.diagnosticsEnabled { diagnostics.targets += 1 }
        #endif
        from = current
        duration = interval
        target = next
        start = CACurrentMediaTime()
        if displayLink == nil {
            let link = scroll.displayLink(target: self, selector: #selector(tick(_:)))
            displayLink = link
            link.add(to: .main, forMode: .common)
        }
        return true
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard let scroll = scrollView, probe?.enclosingScrollView === scroll, scroll.window != nil else {
            #if DEBUG
            recordHostMiss()
            #endif
            detach()
            return
        }
        let fraction = min(1, max(0, (link.targetTimestamp - start) / duration))
        let clip = scroll.contentView
        let previousOrigin = clip.bounds.origin
        var destination = clip.bounds
        destination.origin.y = from + (target - from) * fraction
        let origin = clip.constrainBoundsRect(destination).origin
        if origin != previousOrigin {
            clip.scroll(to: origin)
            scroll.reflectScrolledClipView(clip)
        }
        #if DEBUG
        if Self.diagnosticsEnabled {
            diagnostics.recordTick(delta: abs(clip.bounds.minY - previousOrigin.y))
        }
        #endif
        if fraction >= 1 { cancel(reason: "complete") }
    }

    @objc private func beginUserScroll(_ notification: Notification) {
        isUserScrolling = true
        cancel()
        onUserScroll?()
    }

    @objc private func userDidScroll(_ notification: Notification) {
        // Discrete mouse-wheel events can arrive without a start/end pair.
        cancel()
        onUserScroll?()
    }

    @objc private func endUserScroll(_ notification: Notification) {
        isUserScrolling = false
        onUserScrollEnd?()
    }

    func cancel(reason: String = "cancel") {
        displayLink?.invalidate()
        displayLink = nil
        #if DEBUG
        if Self.diagnosticsEnabled {
            if diagnostics.targets > 0 {
                Self.report("reason=\(reason) targets=\(diagnostics.targets) ticks=\(diagnostics.ticks)"
                    + " maxTickGapMs=\(Int((diagnostics.maxTickGap * 1_000).rounded()))"
                    + " largestClipDeltaPt=\(Int(diagnostics.largestClipDelta.rounded()))"
                    + " nativeHostHits=\(diagnostics.hostHits) nativeHostMisses=\(diagnostics.hostMisses)")
            }
            diagnostics = Diagnostics()
        }
        #endif
    }

    func detach() {
        cancel(reason: "detach")
        NotificationCenter.default.removeObserver(self)
        scrollView = nil
        isUserScrolling = false
    }
}

private struct PresenterCircularGlass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let interactive: Bool

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(Color(nsColor: .windowBackgroundColor), in: .circle)
                .overlay {
                    Circle().strokeBorder(.primary.opacity(0.18))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
        } else if #available(macOS 26, *) {
            content.glassEffect(.regular.interactive(interactive), in: .circle)
        } else {
            content.background(.regularMaterial, in: .circle)
        }
    }
}

private extension View {
    @ViewBuilder
    func presenterClearScrollEdge() -> some View {
        if #available(macOS 26, *) {
            self.scrollEdgeEffectHidden(true, for: .top)
        } else {
            self
        }
    }
}

/// Window menu item that opens the presenter.
struct PresenterCommand: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(AppModel.self) private var app
    private let session = PresenterSession.shared
    var body: some View {
        Button(!app.presenterOpen && PresenterSession.noteTarget(app) != nil ? "Present Saved Note" : "Show Presenter") {
            if !app.presenterOpen { session.shareCurrentNote(app) }
            openWindow(id: "presenter")
        }
        .keyboardShortcut("b", modifiers: [.command, .shift])
        if app.presenterOpen {
            Menu("Presenter Controls") {
                Button(session.blank ? "Show Screen" : "Blank Screen") { session.blank.toggle() }
                    .keyboardShortcut("b", modifiers: [.command, .option])
                Button(session.held ? "Follow Main Window" : "Hold Current View") { session.held.toggle() }
                    .disabled(!session.held && !session.canHold)
                if let target = PresenterSession.noteTarget(app) {
                    Button(session.approved?.matches(target) == true ? "Refresh Saved Note" : "Show Saved Note") {
                        session.shareCurrentNote(app)
                    }
                    .disabled(session.held || session.blank)
                }
                Toggle("Keep Presenter on Top", isOn: Bindable(session).onTop)
                Toggle("Mirror selected verses and text", isOn: Bindable(session).mirrors)
            }
        }
        Button("Messages") { openWindow(id: "chat") }
            .keyboardShortcut("c", modifiers: [.command, .control])
        PiPCommand()
    }
}


/// ⇧⌘P — original "Toggle YouTube Picture-in-Picture".
private struct PiPCommand: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        Button("Toggle Picture in Picture") { app.pipToggleRequest += 1 }
            .keyboardShortcut("p", modifiers: [.command, .shift])
            .disabled(app.activeTab?.tabType != .youtube)
    }
}


/// Keep window operations bound to the audience window even when the reader is key.
@MainActor private final class PresenterWindowHost {
    weak var window: NSWindow?
}

private struct PresenterWindowProbe: NSViewRepresentable {
    let host: PresenterWindowHost
    let pinned: Bool

    final class Probe: NSView {
        weak var host: PresenterWindowHost?
        var pinned = false
        private var original: NSWindow.Level?

        override func viewWillMove(toWindow next: NSWindow?) {
            if let original { window?.level = original }
            original = nil
            super.viewWillMove(toWindow: next)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            host?.window = window
            original = window?.level
            apply()
        }

        func apply() {
            guard let window, let original else { return }
            let desired = pinned ? NSWindow.Level.floating : original
            if window.level != desired { window.level = desired }
        }
    }

    func makeNSView(context: Context) -> Probe {
        let view = Probe()
        view.host = host
        view.pinned = pinned
        return view
    }

    func updateNSView(_ view: Probe, context: Context) {
        view.pinned = pinned
        view.apply()
    }
}

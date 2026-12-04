import SwiftUI
import BereanCore
import BereanBible
import BereanText
import BereanNotes
import BereanWorkspace
import BereanReference

/// A calm audience view. Pausing retains the rendered document as well as its
/// focus, so subsequent edits/navigation never leak onto a paused display.
struct PresenterView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("showVerseNumbers") private var showVerseNumbers = true
    @AppStorage("presenter.scale") private var scale = 1.6
    private static let controlSize: CGFloat = 36
    @State private var paused = false
    @State private var outputHidden = false
    @State private var mirrorsSelection = true
    @State private var snapshot: Snapshot = .idle
    @State private var loadedSource: Source = .idle
    @State private var loading = false
    @State private var selectionFocus: AppModel.PresenterAnchor?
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
        case comparison(tabID: String, columnID: Int, identity: UUID?, edition: ChapterEdition)
        case comparisonUnavailable
        case note(String)
        case lexicon(String)
        case idle

        var edition: ChapterEdition? {
            switch self {
            case .scripture(_, let edition), .comparison(_, _, _, let edition): return edition
            default: return nil
            }
        }
    }
    private struct PresentedVerse {
        let id: Int
        let number: String
        let title: String?
        let text: String
    }
    private enum Snapshot {
        case scripture(ChapterEdition, [PresentedVerse])
        case note(Note, RichNotePreviewConfiguration, [BereanNotes.NoteReferencePreview.Segment])
        case lexicon(LexiconEntry)
        case missing(String)
        case idle
    }
    private struct Request: Equatable {
        let source: Source
        let notesRevision: Int
        let noteConfiguration: RichNotePreviewConfiguration?
        let replacer: Bool
        let rules: [WordReplacerRule]
        let hiddenAnnotations: Set<String>
        let paused: Bool
        let appearance: Appearance
    }

    private var comparison: AppModel.ComparePresentation? {
        guard let tab = app.activeTab, tab.tabType == .bible, BibleState(tab.state).compareMode,
              let comparison = app.comparePresentation, comparison.tabID == tab.id else { return nil }
        let columns = CompareColumn.resolved(in: tab.state)
        guard comparison.configuration == ComparePresentationConfiguration(state: tab.state, columns: columns),
              columns.contains(where: { $0.id == comparison.columnID && $0.historyKey == comparison.columnDestination }) else { return nil }
        return comparison
    }

    private var source: Source {
        guard let tab = app.activeTab else { return .idle }
        switch tab.tabType {
        case .bible:
            let reader = BibleState(tab.state)
            if reader.compareMode {
                guard let comparison else { return .comparisonUnavailable }
                return .comparison(tabID: tab.id, columnID: comparison.columnID,
                    identity: CompareColumn.resolved(in: tab.state).first { $0.id == comparison.columnID }?.bookmarkColumn?.id,
                    edition: comparison.edition)
            }
            return .scripture(tabID: tab.id, edition: ChapterEdition(reader))
        case .note: return tab.state["noteId"]?.stringValue.map { .note($0.string) } ?? .idle
        case .lexicon: return tab.state["strongsNum"]?.stringValue.map { .lexicon($0.string) } ?? .idle
        default: return .idle
        }
    }
    private var selected: Set<Int> {
        if let comparison { return comparison.verses }
        guard case .scripture(let tabID, let edition) = source, let tab = app.activeTab else { return [] }
        if let mirror = app.presenterSelection, mirror.tabId == tabID, mirror.edition == edition { return mirror.verses }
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

    private var scriptureFollow: AppModel.PresenterAnchor.Position? {
        guard !paused else { return nil }
        if let comparison { return comparison.focus.map { .verse($0, fraction: 0) } ?? .opening }
        guard case .scripture(let tabID, let edition) = source, let tab = app.activeTab else { return nil }
        if let jump = app.scriptureJumpRequest, jump.tabID == tabID, jump.chapter == edition,
           let verse = BibleState(tab.state).verse {
            return .verse(verse, fraction: 0)
        }
        if let selectionFocus, matchesReader(selectionFocus) { return selectionFocus.position }
        if let liveReaderAnchor { return liveReaderAnchor.position }
        // Until the native viewport reports, use the retained reading position.
        let saved = app.scriptureReadingPositions[tabID]?[edition.key]?.persisted
            ?? ReaderViewports.position(in: tab.state, chapter: edition.key)
        if let saved {
            if saved.atEnd { return .end }
            if saved.offset <= 1 { return .opening }
            if let verse = saved.verse { return .verse(verse, fraction: 0) }
        }
        let verse = selected.min() ?? BibleState(tab.state).verse
        return verse.map { .verse($0, fraction: 0) } ?? .opening
    }
    @State private var frozenSelection: Set<Int> = []

    private var request: Request {
        Request(source: source, notesRevision: { if case .note = source { return app.notesRevision }; return 0 }(),
                noteConfiguration: { if case .note = source { return RichNotePreviewConfiguration(app: app) }; return nil }(),
                replacer: source.edition != nil && app.wordReplacerEnabled,
                rules: source.edition == nil ? [] : app.wordReplacerRules,
                hiddenAnnotations: Set((app.activeTab?.state["hiddenAnnotations"]?.arrayValue ?? []).compactMap { $0.stringValue?.string }),
                paused: paused,
                appearance: {
                    guard source.edition != nil else { return Appearance(scheme: colorScheme) }
                    return Appearance(family: app.scriptureFontFamily, spacing: Double(app.lineSpacing), numbers: showVerseNumbers,
                                      palette: app.activeReaderTheme?.palette(dark: colorScheme == .dark), scheme: colorScheme)
                }())
    }

    var body: some View {
        ZStack {
            pageBackground.ignoresSafeArea()
            if !paused && loadedSource != source {
                ProgressView().controlSize(.small)
                    .opacity(outputHidden ? 0 : 1)
                    .accessibilityHidden(outputHidden)
            } else {
                audienceContent
                    .id(loadedSource)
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
        .overlay(alignment: .bottomTrailing) {
            presenterControls.padding(16)
        }
        .environment(\.colorScheme, renderedAppearance.scheme ?? colorScheme)
        .onAppear {
            scale = scale.isFinite ? min(4, max(0.8, scale)) : 1.6
            selectionFocus = nil
            app.presenterOpen = true
        }
        .onDisappear {
            app.presenterOpen = false
            app.presenterCoverage = nil
            app.presenterAnchor = nil
            app.presenterNoteViewport = nil
            app.presenterSelection = nil
        }
        .task(id: request) { await load(request) }
        // Follow the latest interaction: selection focuses its first verse;
        // subsequent reader scrolling must still move the audience view.
        .onChange(of: source) { _, _ in selectionFocus = nil }
        .onChange(of: liveReaderAnchor) { _, _ in selectionFocus = nil }
        .onChange(of: app.presenterSelection) { _, selection in
            guard let selection, selection.requestsFocus,
                  case .scripture(let tabID, let edition) = source,
                  selection.tabId == tabID, selection.edition == edition else { return }
            selectionFocus = selection.verses.min().map {
                AppModel.PresenterAnchor(tabId: tabID, edition: edition, position: .verse($0, fraction: 0))
            }
        }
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

            Button { outputHidden.toggle() } label: {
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
                if !paused { frozenSelection = selected }
                paused.toggle()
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
            .disabled(!paused && (loading || loadedSource != source))
            .help(paused ? "Follow the main window again" : "Keep this document and reading position on screen")

            Menu {
                Toggle("Mirror selected verses", isOn: $mirrorsSelection)
                Divider()
                Button("Enter or Exit Full Screen", systemImage: "arrow.up.left.and.arrow.down.right") {
                    NSApp.keyWindow?.toggleFullScreen(nil)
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
            scripture(edition, verses: verses)
        case .note(let note, let configuration, let segments):
            let viewport = app.presenterNoteViewport
            let fraction = !paused && viewport?.noteId == note.id ? viewport?.fraction : nil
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
        case .missing(let message):
            ContentUnavailableView("Nothing to Present", systemImage: "rectangle.on.rectangle", description: Text(message))
        case .idle:
            ContentUnavailableView("Ready to Present", systemImage: "rectangle.on.rectangle",
                                   description: Text("Choose Scripture, a note or a lexicon entry in the main window."))
        }
    }

    private func scripture(_ edition: ChapterEdition, verses: [PresentedVerse]) -> some View {
        let highlights: Set<Int> = mirrorsSelection ? (paused ? frozenSelection : selected) : []
        let renderedSource = loadedSource
        return PresenterScriptureViewport(edition: edition, follow: scriptureFollow, isPaused: paused, isVisible: !outputHidden,
            onCoverage: { publishCoverage($0, source: renderedSource) }) {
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
                            Text(verse.text).font(ScriptureFont.font(renderedAppearance.family, size: 20 * scale))
                                .lineSpacing(CGFloat(renderedAppearance.spacing) * scale).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 4 * scale).padding(.horizontal, 10 * scale)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(highlights.contains(verse.id) ? pageAccent.opacity(0.07) : .clear,
                                in: .rect(cornerRadius: 12 * scale))
                    .background {
                        GeometryReader { geometry in
                            Color.clear.preference(key: PresenterVerseFrames.self, value: [
                                verse.id: geometry.frame(in: .named(PresenterVerseFrames.coordinateSpace))
                            ])
                        }
                        .allowsHitTesting(false)
                    }
                }
            }
            .foregroundStyle(pageText)
            .padding(.horizontal, 36).padding(.top, 64).padding(.bottom, 64)
            .frame(maxWidth: 1040, alignment: .leading).frame(maxWidth: .infinity)
        }
    }

    private func publishCoverage(_ range: PresenterVisibleRange?, source: Source) {
        let target: (String, ChapterEdition, Int?, UUID?)
        switch source {
        case .scripture(let tab, let edition): target = (tab, edition, nil, nil)
        case .comparison(let tab, let column, let identity, let edition): target = (tab, edition, column, identity)
        default: return
        }
        guard app.presenterOpen else { return }
        if let range, !outputHidden, !loading, source == loadedSource {
            let coverage = AppModel.PresenterCoverage(tabId: target.0, edition: target.1,
                columnID: target.2, columnIdentity: target.3, range: range, paused: paused)
            if app.presenterCoverage != coverage { app.presenterCoverage = coverage }
        } else if let old = app.presenterCoverage, old.tabId == target.0,
                  old.edition == target.1, old.columnID == target.2, old.columnIdentity == target.3 {
            app.presenterCoverage = nil
        }
    }

    @MainActor private func load(_ request: Request) async {
        guard !request.paused else { return }
        loading = true
        app.presenterCoverage = nil
        let result: Snapshot
        switch request.source {
        case .scripture(_, let edition), .comparison(_, _, _, let edition):
            let chapter = await app.readerChapter(edition)
            result = .scripture(edition, chapter.rows.filter { $0.verseNum > 0 || $0.title == nil }.map { row in
                let visible = row.hidingTextAnnotations(request.hiddenAnnotations, textId: edition.text)
                return PresentedVerse(id: row.verseNum, number: row.readerVerseLabel, title: visible.title,
                               text: VerseDisplay.text(visible.text, tagged: visible.textTagged, textId: edition.text,
                                   replacerEnabled: request.replacer, rules: request.rules,
                                   hideSuppliedWords: request.hiddenAnnotations.contains(AnnotationFilters.kjvaSuppliedWords)))
            })
        case .note(let id):
            if let configuration = request.noteConfiguration, let note = try? app.notes?.one(id), note.deletedAt == nil {
                guard let segments = await RichNotePreview.prepareSegments(source: note.content, textId: note.textId,
                    identity: note.id, configuration: configuration, app: app) else { return }
                result = .note(note, configuration, segments)
            } else {
                result = .missing("This note is no longer available.")
            }
        case .lexicon(let id):
            result = await app.lexicon.entry(id).map(Snapshot.lexicon) ?? .missing("This lexicon entry is not available.")
        case .comparisonUnavailable: result = .missing("Choose an available passage in Compare.")
        case .idle: result = .idle
        }
        guard !Task.isCancelled, self.request == request else { return }
        snapshot = result
        renderedAppearance = request.appearance
        loadedSource = request.source
        loading = false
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

private struct PresenterVerseFrames: PreferenceKey {
    static let coordinateSpace = "presenter-scripture-content"
    static let defaultValue: [Int: CGRect] = [:]

    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, frame in frame })
    }
}

private struct PresenterScriptureViewport<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let edition: ChapterEdition
    let follow: AppModel.PresenterAnchor.Position?
    let isPaused: Bool
    let isVisible: Bool
    let onCoverage: (PresenterVisibleRange?) -> Void
    @ViewBuilder let content: Content
    @State private var position = ScrollPosition(edge: .top)
    @State private var frames: [Int: CGRect] = [:]
    @State private var viewport = CGRect.zero
    @State private var isAtChapterOpening = false
    @State private var pendingCoverage: PresenterVisibleRange?
    @State private var reportingTask: Task<Void, Never>?
    @State private var lastCommand: ScrollCommand?
    private enum ScrollCommand: Equatable {
        case top, bottom, offset(CGFloat)
    }

    var body: some View {
        ScrollView {
            content.coordinateSpace(.named(PresenterVerseFrames.coordinateSpace))
        }
        .scrollPosition($position)
        .onChange(of: follow, initial: true) { _, next in
            apply(next, frames: frames)
        }
        .onPreferenceChange(PresenterVerseFrames.self) { next in
            frames = next
            apply(follow, frames: next)
            scheduleCoverage()
        }
        .onScrollGeometryChange(for: CGSize.self) { $0.containerSize } action: { _, _ in
            apply(follow, frames: frames)
        }
        .onScrollGeometryChange(for: CGRect.self) { $0.visibleRect } action: { _, next in
            viewport = next
            scheduleCoverage()
        }
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top <= 1
        } action: { _, atOpening in
            isAtChapterOpening = atOpening
        }
        .onChange(of: isPaused) { _, _ in scheduleCoverage() }
        .onChange(of: isVisible) { _, visible in
            reportingTask?.cancel()
            reportingTask = nil
            if visible { scheduleCoverage() } else { onCoverage(nil) }
        }
        .onDisappear {
            reportingTask?.cancel()
            reportingTask = nil
            onCoverage(nil)
        }
        .overlay(alignment: .top) {
            chapterCapsule
                .frame(maxHeight: .infinity, alignment: .top)
                .ignoresSafeArea(.container, edges: .top)
                .allowsHitTesting(false)
        }
    }

    private var chapterCapsule: some View {
        HStack(spacing: 8) {
            Text(Reference.readerChapterLabel(edition.book, edition.chapter, textId: edition.text))
                .lineLimit(1).truncationMode(.middle)
            if edition.text == "lxx" {
                Text("LXX").font(.caption).foregroundStyle(.secondary)
            }
        }
        .font(.callout.weight(.medium))
        .padding(.horizontal, 16).padding(.vertical, 9)
        .glassEffectCompat()
        // Scale the overlay only so the viewport and verse measurements stay fixed.
        .scaleEffect(isAtChapterOpening ? 1.12 : 1, anchor: .top)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: isAtChapterOpening)
        .padding(.horizontal, 100).padding(.top, 4)
        .accessibilityAddTraits(.isHeader)
    }

    private func scheduleCoverage() {
        guard isVisible else { return }
        pendingCoverage = PresenterVisibleRange.measure(frames: frames, viewport: viewport)
        guard reportingTask == nil else { return }
        // Coalesce live audience measurements without waiting for scrolling to
        // stop, and without publishing every subpixel into the main view tree.
        reportingTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            onCoverage(pendingCoverage)
            reportingTask = nil
        }
    }

    private func apply(_ follow: AppModel.PresenterAnchor.Position?, frames: [Int: CGRect]) {
        let command: ScrollCommand?
        switch follow {
        case .opening: command = .top
        case .end: command = .bottom
        case .verse(let verse, let fraction):
            if let frame = frames[verse] {
                command = .offset(max(0, frame.minY + frame.height * fraction - 40))
            } else if let first = frames.keys.min(), verse < first {
                command = .top
            } else { command = nil }
        case nil:
            lastCommand = nil
            return
        }
        // Preferences can update while the audience scrolls. Reapplying an
        // unchanged source target interrupts that scroll and creates stutter.
        guard let command, command != lastCommand else { return }
        lastCommand = command
        switch command {
        case .top: position.scrollTo(edge: .top)
        case .bottom: position.scrollTo(edge: .bottom)
        case .offset(let y): position.scrollTo(y: y)
        }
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
    var body: some View {
        Button("Show Presenter") { openWindow(id: "presenter") }
            .keyboardShortcut("b", modifiers: [.command, .shift])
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

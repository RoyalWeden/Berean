import SwiftUI
import UIKit
import BereanBible
import BereanNotes
import BereanReference
import BereanText

struct IOSPresenterRequest: Identifiable {
    struct Origin: Equatable {
        enum Source: Equatable {
            case scripture(ChapterEdition)
            case note(String)
        }

        let workspaceID: String
        let tabID: String
        let source: Source
    }

    struct Scripture {
        let edition: ChapterEdition
        let selected: Set<Int>
        let hiddenAnnotations: Set<String>
        let replacerEnabled: Bool
        let rules: [WordReplacerRule]
        let fontFamily: String
        let fontSize: Double
        let lineSpacing: CGFloat
        let theme: ReaderTheme?
    }

    enum Content {
        case scripture(Scripture)
        case note(Note)
    }

    let id = UUID()
    let origin: Origin
    let content: Content
}

struct IOSPresenterView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("showVerseNumbers") private var showVerseNumbers = true
    @ScaledMetric(relativeTo: .body) private var scaledBodySize = 16.0
    @State private var verses: [PresentedVerse]?
    @State private var scripturePosition: ScriptureScrollTarget = .heading
    @State private var textSize: Double

    private enum ScriptureScrollTarget: Hashable {
        case heading
        case verse(Int)
    }

    private struct ScriptureViewportMetrics: Hashable {
        let width, height: CGFloat
        let fontSize: Double
    }

    private struct PresentedVerse: Identifiable {
        let id: Int
        let number: String
        let title: String?
        let text: String
    }

    let request: IOSPresenterRequest
    let isCurrent: () -> Bool

    init(request: IOSPresenterRequest, isCurrent: @escaping () -> Bool) {
        self.request = request
        self.isCurrent = isCurrent
        let initialSize: Double
        switch request.content {
        case .scripture(let source): initialSize = ScriptureTextSize.clamped(source.fontSize)
        case .note: initialSize = ScriptureTextSize.standard
        }
        _textSize = State(initialValue: initialSize)
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .presenterClearTopEdge()
            .background(pageBackground.ignoresSafeArea())
            .overlay(alignment: .bottomTrailing) { controls.padding(16) }
            .accessibilityAction(.escape) { dismiss() }
            .task(id: request.id) {
                if case .scripture(let source) = request.content { await prepareScripture(source) }
            }
    }

    private var palette: ReaderTheme.Palette? {
        guard case .scripture(let source) = request.content else { return nil }
        return source.theme?.palette(dark: colorScheme == .dark)
    }

    private var pageBackground: Color { palette.map { ReaderTheme.color($0.bg) } ?? Color(uiColor: .systemBackground) }
    private var pageText: Color { palette.map { ReaderTheme.color($0.text) } ?? .primary }
    private var pageAccent: Color { palette.map { ReaderTheme.color($0.accent) } ?? .accentColor }
    private var secondaryText: Color { palette == nil ? .secondary : pageText.opacity(0.7) }

    @ViewBuilder private var content: some View {
        switch request.content {
        case .scripture(let source): scripture(source)
        case .note(let note): savedNote(note)
        }
    }

    @ViewBuilder private func scripture(_ source: IOSPresenterRequest.Scripture) -> some View {
        if let verses {
            if verses.isEmpty {
                ContentUnavailableView("Chapter Unavailable", systemImage: "book")
            } else {
                loadedScripture(verses, source: source)
            }
        } else {
            ProgressView("Loading Chapter")
        }
    }

    private func loadedScripture(_ verses: [PresentedVerse], source: IOSPresenterRequest.Scripture) -> some View {
        GeometryReader { geometry in
            let metrics = ScriptureViewportMetrics(width: geometry.size.width.rounded(),
                                                    height: geometry.size.height.rounded(), fontSize: scriptureFontSize)
            ScriptureViewport(position: $scripturePosition, isCurrent: isCurrent) {
                LazyVStack(alignment: .leading, spacing: 10) {
                    scriptureHeader(source.edition).id(ScriptureScrollTarget.heading)
                    ForEach(verses) { verse in
                        scriptureVerse(verse, source: source).id(ScriptureScrollTarget.verse(verse.id))
                    }
                }
                .scrollTargetLayout()
                .foregroundStyle(pageText)
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 76)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .id(metrics)
        }
    }

    private struct ScriptureViewport<Content: View>: View {
        @Binding private var position: ScriptureScrollTarget
        @State private var openingPosition: ScriptureScrollTarget
        @State private var visiblePosition: ScriptureScrollTarget?
        @State private var isTracking = false
        private let isCurrent: () -> Bool
        private let content: Content

        init(position: Binding<ScriptureScrollTarget>, isCurrent: @escaping () -> Bool,
             @ViewBuilder content: () -> Content) {
            _position = position
            _openingPosition = State(initialValue: position.wrappedValue)
            self.isCurrent = isCurrent
            self.content = content()
        }

        var body: some View {
            ScrollViewReader { proxy in
                ScrollView { content }
                    .scrollPosition(id: $visiblePosition, anchor: .top)
                    .onChange(of: visiblePosition) { _, target in
                        guard isTracking, isCurrent(), let target else { return }
                        position = target
                    }
                    .task {
                        // The new viewport can report its default position before it has laid out the targets.
                        await Task.yield()
                        guard !Task.isCancelled, isCurrent(), !isTracking else { return }
                        if openingPosition != .heading { proxy.scrollTo(openingPosition, anchor: .top) }
                        visiblePosition = openingPosition
                        isTracking = true
                    }
            }
        }
    }

    private func scriptureHeader(_ edition: ChapterEdition) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(Reference.readerChapterLabel(edition.book, edition.chapter, textId: edition.text))
                .font(.headline)
            if edition.text == "lxx" {
                Text("LXX").font(.caption.weight(.medium)).foregroundStyle(secondaryText)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var scriptureFontSize: Double { scaledBodySize * textSize / ScriptureTextSize.standard }

    private func scriptureVerse(_ verse: PresentedVerse, source: IOSPresenterRequest.Scripture) -> some View {
        let selected = source.selected.contains(verse.id)
        let size = scriptureFontSize
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            if showVerseNumbers {
                Text(verse.number).font(.caption.monospacedDigit()).foregroundStyle(secondaryText)
                    .frame(minWidth: 24, alignment: .trailing)
            }
            VStack(alignment: .leading, spacing: 4) {
                if let title = verse.title, !title.isEmpty {
                    Text(title).font(ScriptureFont.font(source.fontFamily, size: size)).italic()
                        .foregroundStyle(secondaryText)
                }
                Text(verse.text)
                    .font(ScriptureFont.font(source.fontFamily, size: size))
                    .lineSpacing(source.lineSpacing)
            }
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? pageAccent.opacity(0.12) : .clear, in: .rect(cornerRadius: 8))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func savedNote(_ note: Note) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Saved note").font(.caption).foregroundStyle(.secondary)
                Text(notePreviewTitle(note.displayTitle))
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                RichNotePreview(source: note.content, textId: note.textId, identity: note.id, interactive: false)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 76)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            if case .scripture = request.content {
                control("Decrease Text Size", symbol: "textformat.size.smaller") {
                    textSize = ScriptureTextSize.clamped(textSize - 1)
                }
                .disabled(textSize <= ScriptureTextSize.range.lowerBound)
                control("Increase Text Size", symbol: "textformat.size.larger") {
                    textSize = ScriptureTextSize.clamped(textSize + 1)
                }
                .disabled(textSize >= ScriptureTextSize.range.upperBound)
            }
            control("Close Presenter", symbol: "xmark") { dismiss() }
        }
    }

    private func control(_ label: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: symbol)
                .labelStyle(.iconOnly)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffectCompat(interactive: true)
    }

    private func prepareScripture(_ source: IOSPresenterRequest.Scripture) async {
        guard isCurrent() else { return }
        let chapter = await app.readerChapter(source.edition)
        guard !Task.isCancelled, isCurrent() else { return }
        let rows = chapter.rows.filter { $0.verseNum > 0 || $0.title == nil }.map { row in
            let visible = row.hidingTextAnnotations(source.hiddenAnnotations, textId: source.edition.text)
            return PresentedVerse(id: row.verseNum, number: row.readerVerseLabel, title: visible.title,
                                  text: VerseDisplay.text(visible.text, tagged: visible.textTagged, textId: source.edition.text,
                                                          replacerEnabled: source.replacerEnabled, rules: source.rules,
                                                          hideSuppliedWords: source.hiddenAnnotations.contains(AnnotationFilters.kjvaSuppliedWords)))
        }
        if let first = rows.lazy.map(\.id).filter({ source.selected.contains($0) }).min() {
            scripturePosition = .verse(first)
        }
        verses = rows
    }
}

private extension View {
    @ViewBuilder func presenterClearTopEdge() -> some View {
        if #available(iOS 26.0, *) { self.scrollEdgeEffectHidden(true, for: .top) }
        else { self }
    }
}

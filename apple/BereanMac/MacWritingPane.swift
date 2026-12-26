import SwiftUI
import BereanBible
import BereanReference

@MainActor @Observable final class MacWritingWorkspace {
    var flow = MacWritingFlow()
    @ObservationIgnored weak var editor: NoteTextView?
    @ObservationIgnored var hasInsertionPoint = false
    @ObservationIgnored var followedLinks = 0

    func follow(_ source: MacWritingSource) -> Bool {
        guard flow.enabled else { return false }
        followedLinks &+= 1
        flow.follow(source)
        return true
    }

    /// The native text view retains the last body selection while the source
    /// field has focus. Read it synchronously, without retaining a second draft.
    func insert(_ value: String, block: Bool, in draft: String, noteID: String) -> Bool {
        guard let editor, editor.window != nil, editor.isEditable, !editor.hasMarkedText(),
              editor.coordinator?.parent.writing === self, editor.coordinator?.parent.referenceContext == noteID,
              editor.selectedRanges.count == 1, hasInsertionPoint || draft.isEmpty,
              let position = NoteEditorPosition(text: editor.string, selection: editor.selectedRange(), offsetY: 0),
              let edit = MacWritingInsertion(draft: draft, position: position, insert: value, block: block)
        else { return false }
        editor.replaceSource(edit.range, with: edit.replacement, select: edit.caret, actionName: "Insert Source")
        guard editor.selectedRange() == edit.caret else { return false }
        editor.scrollRangeToVisible(edit.caret)
        return true
    }
}

/// The editor keeps one structural identity as the column opens or the window
/// narrows. A compact sheet temporarily owns input and can return to that draft.
struct MacWritingLayout: ViewModifier {
    let writing: MacWritingWorkspace
    let available: Bool
    let preferredText: String?
    let insert: (String, Bool) -> Bool
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        let shown = available && writing.flow.visible
        let column = MacWritingFlow.paneWidth(in: width)
        content
            .padding(.trailing, shown ? column ?? 0 : 0)
            .overlay(alignment: .trailing) {
                if shown, let column {
                    MacWritingPane(writing: writing, preferredText: preferredText, compact: false, insert: insert)
                        .frame(width: column)
                        .background(.regularMaterial, in: .rect(cornerRadius: 16))
                        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.08)).allowsHitTesting(false) }
                        .padding(.vertical, 8)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .sheet(isPresented: Binding(get: { shown && column == nil }, set: { presented in
                if !presented, MacWritingFlow.paneWidth(in: width) == nil { writing.flow.returnToDraft() }
            })) {
                MacWritingPane(writing: writing, preferredText: preferredText, compact: true, insert: insert)
                    .frame(minWidth: 360, idealWidth: 430, minHeight: 340, idealHeight: 540)
            }
    }
}

private struct MacWritingPane: View {
    @Environment(AppModel.self) private var app
    let writing: MacWritingWorkspace
    let preferredText: String?
    let compact: Bool
    let insert: (String, Bool) -> Bool
    @State private var query = ""
    @State private var message: String?
    @FocusState private var searching: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                if compact {
                    Button("Return to Draft", systemImage: "chevron.backward") { writing.flow.returnToDraft() }
                        .buttonStyle(.interactivePlain)
                        .keyboardShortcut(.cancelAction)
                } else {
                    Text("Sources").font(.headline)
                }
                Spacer()
                if writing.flow.source != nil {
                    Toggle(isOn: Binding(get: { writing.flow.held }, set: { held in
                        if held != writing.flow.held { writing.flow.toggleHold() }
                    })) {
                        Label(writing.flow.held ? "Held" : "Hold", systemImage: "pause.fill")
                    }
                    .toggleStyle(.button)
                    .accessibilityLabel(writing.flow.held ? "Resume following note links" : "Hold this source")
                    .help(writing.flow.held ? "Follow links from the note again" : "Keep this source while opening links in the note")
                }
                Button("Close Sources", systemImage: "xmark") { writing.flow.close() }
                    .labelStyle(.iconOnly).help("Close Sources and open links in the current tab again")
            }
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Passage or Strong’s number", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searching)
                    .onSubmit(lookUp)
                if !query.isEmpty {
                    Button("Look Up", systemImage: "arrow.right.circle.fill", action: lookUp)
                        .labelStyle(.iconOnly).buttonStyle(.interactivePlain)
                }
            }
            .padding(.horizontal, 11).padding(.vertical, 8)
            .background(.quaternary, in: Capsule())
            if let waiting = writing.flow.waiting {
                Button("Resume with \(waiting.title)", systemImage: "arrow.right") { writing.flow.toggleHold() }
                    .buttonStyle(.link).lineLimit(2)
            }
            if let message {
                Text(message).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let source = writing.flow.source {
                MacWritingDocument(source: source, choose: { writing.flow.lookUp($0) }) { text, block in
                    guard writing.flow.visible, writing.flow.source == source else { return }
                    guard insert(text, block) else {
                        message = "Place the cursor in a plain paragraph of the note, then try again."
                        return
                    }
                    message = nil
                    if compact { writing.flow.returnToDraft() }
                }
                .id(source)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "book").font(.largeTitle).foregroundStyle(.secondary)
                    Text("Read beside your draft").font(.headline)
                    Text("Open a reference in the note or look up a passage or word here.")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Genesis 1:1") { query = "Genesis 1:1"; lookUp() }
                        Button("H7225") { query = "H7225"; lookUp() }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(16)
        .onAppear { if writing.flow.source == nil { searching = true } }
        .onChange(of: writing.flow.source) { message = nil; query = "" }
    }

    private func lookUp() {
        if let number = StrongsId.normalize(query) {
            writing.flow.lookUp(.word(number))
        } else if let passage = app.resolvePassage(query, preferring: preferredText) {
            writing.flow.lookUp(.passage(passage))
        } else {
            message = "Try a reference like John 1:1 or a number like G3056."
            return
        }
        query = ""
        message = nil
        searching = false
    }
}

private struct MacWritingDocument: View {
    @Environment(AppModel.self) private var app
    let source: MacWritingSource
    let choose: (MacWritingSource) -> Void
    let insert: (String, Bool) -> Void
    @State private var passage: MacWritingPassage?
    @State private var entry: LexiconEntry?
    @State private var loading = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(source.title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            if case .passage(let target) = source, let passage {
                let clipboard = app.verseClipboard(textId: target.textId)
                passageBody(passage, target: target, clipboard: clipboard)
                if let reference = source.linkedReference {
                    actions(reference: reference, title: target.verse == nil ? "Insert Chapter" : "Insert Quote") {
                        passage.quotation(reference: reference, clipboard: clipboard)
                    }
                }
            } else if let entry {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(entry.lemma).font(.title)
                        if !entry.transliteration.isEmpty { Text(entry.transliteration).italic().foregroundStyle(.secondary) }
                        if !entry.gloss.isEmpty { Text(entry.gloss).fontWeight(.medium) }
                        Text(entry.definition.isEmpty ? entry.extendedDef : entry.definition)
                        if !entry.derivation.isEmpty { Text(entry.derivation).foregroundStyle(.secondary) }
                    }
                    .font(.body).lineSpacing(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                }
                if let reference = source.linkedReference {
                    actions(reference: reference, title: "Insert Word Block") { entry.dictionaryCopyText }
                }
            } else if loading {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Text("This source is unavailable. Check the reference or edition.")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task {
            switch source {
            case .passage(let target):
                let rows = await app.bible.queryReaderChapter(target.bookId, target.chapter, textId: target.textId)
                guard !Task.isCancelled else { return }
                passage = MacWritingPassage(target, rows: rows)
            case .word(let number):
                let result = await app.lexicon.entry(number)
                guard !Task.isCancelled else { return }
                entry = result
            }
            loading = false
        }
    }

    private func passageBody(_ chapter: MacWritingPassage, target: ResolvedPassage, clipboard: VerseClipboard) -> some View {
        let selected = Set(chapter.selection.map(\.verseNum))
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(chapter.context, id: \.verseNum) { row in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Button(row.readerVerseLabel) {
                                choose(.passage(.init(textId: target.textId, bookId: row.bookId,
                                                      chapter: row.chapter, verse: row.verseNum)))
                            }
                            .buttonStyle(.interactivePlain).foregroundStyle(.tint)
                            .accessibilityLabel("Use verse \(row.readerVerseLabel)").help("Use this verse")
                            VStack(alignment: .leading, spacing: 4) {
                                if let title = row.title { Text(title).italic().foregroundStyle(.secondary) }
                                Text(clipboard.body(row))
                            }
                            .font(.body).lineSpacing(4).textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(target.verse != nil && selected.contains(row.verseNum)
                                    ? Color.accentColor.opacity(0.10) : .clear, in: .rect(cornerRadius: 8))
                    }
                }
            }
            .onAppear {
                if target.verse != nil, let first = chapter.selection.first { proxy.scrollTo(first.verseNum, anchor: .center) }
            }
        }
    }

    private func actions(reference: String, title: String, block: @escaping () -> String) -> some View {
        HStack {
            Button("Insert Reference") { insert(reference, false) }
            Button(title) { insert(block(), true) }.buttonStyle(.borderedProminent)
        }
        .help("Insert at the cursor or after the selected text in the note")
    }
}

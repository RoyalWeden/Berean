import SwiftUI
import BereanNotes
import BereanReference

/// Metadata is part of the parent note's guarded, recoverable draft. This view never writes a note.
struct IdiomHeader: View {
    let noteID: String
    @Binding var fields: NoteIdiomFields
    var saveError: String?
    var onRetry: () -> Void
    @State private var editingMeaning = false
    @State private var showingOptions = false
    @State private var newAlias = ""

    private var meaning: Binding<String> {
        Binding(get: { fields.meaning ?? "" }, set: { fields.meaning = $0.isEmpty ? nil : $0 })
    }
    private var aliases: [String] { fields.aliases ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Meaning").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Button(meaning.wrappedValue.isEmpty ? "Add Meaning" : "Edit Meaning", systemImage: "square.and.pencil") {
                    editingMeaning = true
                }
                .buttonStyle(.borderless)
                .help("Edit the formatted meaning")
            }
            if meaning.wrappedValue.isEmpty {
                Text("Explain this expression in your own words.").font(.callout).foregroundStyle(.tertiary)
            } else {
                RichNotePreview(source: meaning.wrappedValue, identity: noteID + "-meaning", maxBlocks: 6, interactive: false)
                    .frame(maxHeight: 160, alignment: .topLeading)
                    .fixedSize(horizontal: false, vertical: true).clipped()
            }
            DisclosureGroup("Matching Options", isExpanded: $showingOptions) {
                VStack(alignment: .leading, spacing: 12) {
                    if !aliases.isEmpty {
                        IdiomAliasChips(items: aliases) { alias in
                            let remaining = aliases.filter { $0 != alias }
                            fields.aliases = remaining.isEmpty ? nil : remaining
                        }
                    }
                    HStack(spacing: 8) {
                        TextField("Add another form", text: $newAlias)
                            .textFieldStyle(.roundedBorder).onSubmit(addAlias)
                        Button("Add Form", systemImage: "plus", action: addAlias)
                            .labelStyle(.iconOnly).buttonStyle(.bordered)
                            .disabled(newAlias.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    Toggle("Include plurals and possessives", isOn: $fields.automaticVariants)
                        .font(.callout)
                        .help("Also find common forms such as horns and horn’s")
                }
                .padding(.top, 10)
            }
            .font(.callout)
        }
        .padding(14)
        .background(.quaternary.opacity(0.35), in: .rect(cornerRadius: 14))
        .sheet(isPresented: $editingMeaning) {
            IdiomMeaningEditor(text: meaning, saveError: saveError, onRetry: onRetry)
        }
        .onChange(of: noteID) { editingMeaning = false; showingOptions = false; newAlias = "" }
    }

    private func addAlias() {
        let value = newAlias.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        if !aliases.contains(value) { fields.aliases = aliases + [value] }
        newAlias = ""
    }
}

/// Persistent feedback: retry does not discard the draft or replace its original save baseline.
struct NoteDraftSaveNotice: View {
    let message: String
    let onRetry: () -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(.secondary)
            Text(message).font(.callout).frame(maxWidth: .infinity, alignment: .leading)
            Button("Retry", action: onRetry).buttonStyle(.bordered)
        }
        .padding(12).background(.quaternary, in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .contain)
    }
}

private struct IdiomMeaningEditor: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Binding var text: String
    var saveError: String?
    let onRetry: () -> Void
    @State private var formatRequest: NoteFormatRequest?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if let saveError { NoteDraftSaveNotice(message: saveError, onRetry: onRetry) }
                #if os(macOS)
                HStack {
                    HStack(spacing: 2) { formattingButtons }
                        .buttonStyle(VerseActionButtonStyle(width: 32))
                        .padding(4).glassEffectCompat(interactive: true)
                        .fixedSize()
                    Spacer()
                }
                RichNoteEditor(text: $text, fontFamily: app.notesFontFamily,
                               detectVerseReferences: false, detectStrongsReferences: false,
                               spellCheck: app.noteSpellCheck, formatRequest: formatRequest, editorLabel: "Idiom meaning")
                #else
                RichNoteEditorIOS(text: $text, fontFamily: app.notesFontFamily,
                                  detectVerseReferences: false, detectStrongsReferences: false,
                                  spellCheck: app.noteSpellCheck, formatRequest: formatRequest, editorLabel: "Idiom meaning")
                #endif
            }
            .padding(20)
            .navigationTitle("Meaning")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                #if os(iOS)
                ToolbarItemGroup(placement: .primaryAction) { formattingButtons }
                #endif
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, idealWidth: 620, minHeight: 360, idealHeight: 480)
        #endif
    }

    @ViewBuilder private var formattingButtons: some View {
        Button("Bold", systemImage: "bold") { formatRequest = .init(action: .inline("**", "**")) }
            .help("Bold (⌘B)")
        Button("Italic", systemImage: "italic") { formatRequest = .init(action: .inline("*", "*")) }
            .help("Italic (⌘I)")
        Button("Highlight", systemImage: "highlighter") { formatRequest = .init(action: .highlight("yellow")) }
            .help("Highlight")
    }

}

/// Removable chips that wrap.
struct IdiomAliasChips: View {
    let items: [String]
    let onRemove: (String) -> Void
    var body: some View {
        FlowLayout(spacing: 6) { chips }
    }
    @ViewBuilder private var chips: some View {
        ForEach(items, id: \.self) { item in
            HStack(spacing: 4) {
                Text(item)
                Button("Remove \(item)", systemImage: "xmark.circle.fill") { onRemove(item) }
                    .labelStyle(.iconOnly).buttonStyle(.interactivePlain).foregroundStyle(.secondary)
            }
            .font(.callout).padding(.horizontal, 8).padding(.vertical, 3)
            .background(.quaternary, in: .capsule)
        }
    }
}

enum IdiomCreationError: LocalizedError {
    case emptyTerm, unavailable
    var errorDescription: String? {
        switch self {
        case .emptyTerm: "Enter an idiom term."
        case .unavailable: "The library is not open. Your entry is still here; try again."
        }
    }
}

/// Explicit creation keeps the form open on a failed database write.
struct NewIdiomSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State var term: String
    @State var meaning: String
    @State private var creationError: String?
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                TextField("Term", text: $term).font(.title2.weight(.semibold)).textFieldStyle(.plain)
                Divider()
                Text("Meaning").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                #if os(macOS)
                RichNoteEditor(text: $meaning, detectVerseReferences: false, detectStrongsReferences: false,
                               spellCheck: app.noteSpellCheck, editorLabel: "Idiom meaning")
                #else
                RichNoteEditorIOS(text: $meaning, detectVerseReferences: false, detectStrongsReferences: false,
                                  spellCheck: app.noteSpellCheck, editorLabel: "Idiom meaning")
                #endif
                if let creationError {
                    Label(creationError, systemImage: "exclamationmark.triangle")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(20)
            .navigationTitle("New Idiom")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        do { try app.createIdiom(term: term, meaning: meaning); dismiss() }
                        catch { creationError = "Couldn’t create idiom: " + error.localizedDescription }
                    }
                    .disabled(term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .interactiveDismissDisabled(creationError != nil)
        #if os(macOS)
        .frame(minWidth: 480, idealWidth: 560, minHeight: 360, idealHeight: 420)
        #endif
    }
}

/// Idioms reference book (original idiomsExport.ts, "grouped" organization): every idiom note,
/// alphabetical under letter headings — title-cased term in red, aliases, meaning, explanation,
/// related idioms (linked when in the book) and Scripture references — printed / saved as PDF.
enum IdiomReferenceBook {
    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }

    static func slug(_ term: String) -> String {
        "idiom-" + term.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    static func html(_ notes: [Note], hermas: HermasText) -> String {
        struct Entry { var term: String; var meaning: String; var aliases: [String]; var explanation: String; var compare: [String]; var verses: [String] }
        let entries: [Entry] = notes.filter { $0.type == "idiom" }.compactMap { n in
            let term = (n.idiomTerm ?? n.title).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !term.isEmpty else { return nil }
            let d = n.idiomData
            let explanation = d?["explanation"]?.stringValue?.string ?? ""
            let compare = d?["compare"]?.arrayValue?.compactMap { $0.stringValue?.string } ?? []
            let examples = d?["examples"]?.arrayValue?.compactMap { $0.stringValue?.string } ?? []
            var verses = d?["verses"]?.arrayValue?.compactMap { $0.stringValue?.string } ?? []
            let refText = (examples + [explanation, n.content]).joined(separator: "\n")
            for ref in NoteVerseRefs.linkSpans(content: refText, hermas: hermas) where !verses.contains(ref.reference) { verses.append(ref.reference) }
            let body = explanation.isEmpty ? MarkdownLiveSpans.plainText(n.content).trimmingCharacters(in: .whitespacesAndNewlines) : explanation
            return Entry(term: term, meaning: n.idiomMeaning ?? "", aliases: n.idiomAliases ?? [], explanation: body, compare: compare, verses: verses)
        }.sorted { $0.term.localizedCaseInsensitiveCompare($1.term) == .orderedAscending }
        let anchors = Dictionary(entries.flatMap { e in ([e.term] + e.aliases).map { ($0.lowercased(), slug(e.term)) } }, uniquingKeysWith: { a, _ in a })
        var out = """
        <html><head><meta charset="utf-8"><style>
        body { font-family: Georgia, serif; font-size: 13px; color: #222; }
        h1 { font-size: 22px; margin: 0 0 4px; } .sub { color: #888; margin-bottom: 18px; }
        h2 { font-size: 15px; color: #c0392b; border-bottom: 1px solid #e3e3e3; margin: 18px 0 8px; }
        .e { margin: 0 0 14px; } .t { font-size: 15px; font-weight: bold; color: #c0392b; }
        .a { color: #888; font-size: 11.5px; } .m { font-style: italic; font-size: 14px; margin: 2px 0; }
        .l { color: #888; font-size: 11.5px; }
        </style></head><body><h1>Idioms</h1><div class="sub">\(entries.count) entr\(entries.count == 1 ? "y" : "ies")</div>
        """
        var letter = ""
        for e in entries {
            let first = e.term.first(where: \.isLetter).map { String($0).uppercased() } ?? "#"
            if first != letter { letter = first; out += "<h2>\(esc(letter))</h2>" }
            out += "<div class=\"e\"><a name=\"\(slug(e.term))\"></a><div class=\"t\">\(esc(e.term.capitalized))</div>"
            if !e.aliases.isEmpty { out += "<div class=\"a\">Also: \(e.aliases.map(esc).joined(separator: ", "))</div>" }
            if !e.meaning.isEmpty { out += "<div class=\"m\">\(esc(e.meaning))</div>" }
            if !e.explanation.isEmpty { out += "<div>\(esc(e.explanation).replacingOccurrences(of: "\n", with: "<br>"))</div>" }
            if !e.compare.isEmpty {
                let refs = e.compare.map { c in anchors[c.lowercased()].map { "<a href=\"#\($0)\">\(esc(c))</a>" } ?? esc(c) }
                out += "<div class=\"l\">Compare to: \(refs.joined(separator: ", "))</div>"
            }
            if !e.verses.isEmpty { out += "<div class=\"l\">References: \(e.verses.map(esc).joined(separator: "; "))</div>" }
            out += "</div>"
        }
        return out + "</body></html>"
    }
}

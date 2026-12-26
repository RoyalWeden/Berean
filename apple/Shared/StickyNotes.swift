import SwiftUI

struct StickyEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var bodyText = ""
    @State private var failed = false
    @FocusState private var typing: Bool
    let save: (String, String) -> Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Sticky Note", systemImage: "note.text").font(.headline)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Save") {
                    failed = !save(title.trimmingCharacters(in: .whitespacesAndNewlines), bodyText)
                }
                .buttonStyle(.borderedProminent)
                .disabled((title + bodyText).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            TextField("Title", text: $title).font(.title3.weight(.medium)).textFieldStyle(.plain)
            TextEditor(text: $bodyText).focused($typing)
                .accessibilityLabel("Note text")
                .scrollContentBackground(.hidden)
                .padding(8).background(.yellow.opacity(0.13), in: .rect(cornerRadius: 14))
            if failed { Text("Couldn’t save. Your draft is still here.").foregroundStyle(.red) }
            Text("Unpin anytime to keep the note in All Notes.").font(.caption).foregroundStyle(.secondary)
        }
        .padding(20)
        #if os(macOS)
        .frame(width: 420, height: 300)
        #endif
        .interactiveDismissDisabled(!title.isEmpty || !bodyText.isEmpty)
        .onAppear { typing = true }
    }
}

#if os(macOS)
import AppKit
import BereanNotes

extension OpenWindowAction {
    @MainActor func sticky(_ app: AppModel, noteID: String? = nil) {
        guard let notes = app.notes else { app.libraryError = "The library is not open."; return }
        app.attempt("Couldn’t open Sticky Note") {
            let id: String
            if let noteID {
                guard let note = try notes.one(noteID), note.deletedAt == nil else {
                    app.userMessage = "This note is no longer available."
                    return
                }
                id = note.id
            } else {
                id = try notes.create(.init(type: "general"), pinned: true).note.id
            }
            self(id: "sticky-note", value: id)
        }
    }
}

struct MacStickyWindow: View {
    @Environment(\.colorScheme) private var scheme
    @State private var onTop = true
    let id: String

    var body: some View {
        NoteDetailView(noteId: id, sourceTabID: "", stickyOnTop: $onTop)
            .frame(minWidth: 300, minHeight: 215)
            .background {
                Color(nsColor: .windowBackgroundColor).ignoresSafeArea()
                LinearGradient(colors: [.yellow.opacity(scheme == .dark ? 0.14 : 0.23),
                                        .orange.opacity(0.07)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
            }
            .background { StickyLevel(onTop: onTop) }
    }
}

private struct StickyLevel: NSViewRepresentable {
    let onTop: Bool
    final class Anchor: NSView {
        var onTop = true { didSet { apply() } }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); apply() }
        func apply() {
            guard let window else { return }
            let level: NSWindow.Level = onTop ? .floating : .normal
            if window.level != level { window.level = level }
        }
    }
    func makeNSView(context: Context) -> Anchor { Anchor() }
    func updateNSView(_ view: Anchor, context: Context) { view.onTop = onTop }
}
#endif

#if os(macOS)
/// Do not hold editor content in the menu while it is closed.
struct StickyMenu: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openWindow) private var openWindow
    @State private var search = ""
    @State private var limit = 12
    @State private var rows: [Row] = []
    @State private var more = false
    @State private var failed = false
    @State private var visible = false

    private struct Row: Identifiable {
        let id: String
        let title: String
        let preview: AttributedString
    }

    private func reload() {
        guard visible else { return }
        guard let service = app.notes,
              let notes = try? service.stickyNotes(matching: search, limit: limit + 1) else {
            rows = []; failed = true; more = false
            return
        }
        failed = false
        more = notes.count > limit
        rows = notes.prefix(limit).map { note in
            let source = String(NoteBrowsePreview.source(for: note).prefix(1024))
            return Row(id: note.id, title: NotesHomeView.rowTitle(note),
                       preview: notePreviewExcerpt(source, limit: 90, singleLine: true, skippingFirstLineMatching: note.title))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Sticky Notes").font(.headline)
                Spacer()
                Button { openWindow.sticky(app) } label: {
                    Label("New Sticky Note", systemImage: "plus").labelStyle(.iconOnly)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.borderedProminent).buttonBorderShape(.circle)
                .help("New Sticky Note")
            }
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search sticky notes", text: $search)
                    .textFieldStyle(.plain)
                    .onSubmit { if let first = rows.first { openWindow.sticky(app, noteID: first.id) } }
                if !search.isEmpty {
                    Button("Clear", systemImage: "xmark.circle.fill") { search = "" }
                        .labelStyle(.iconOnly).buttonStyle(.interactivePlain)
                }
            }
            .padding(.horizontal, 10).frame(height: 32)
            .background(.quaternary, in: Capsule())
            if failed {
                NoteLookupRetryNotice { reload() }
            } else if rows.isEmpty {
                Text(search.isEmpty ? "Use + to create a floating note." : "No matching sticky notes.")
                    .foregroundStyle(.secondary).padding(.vertical, 12)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(rows) { row in
                            Button { openWindow.sticky(app, noteID: row.id) } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "note.text").foregroundStyle(.orange)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(row.title).fontWeight(.medium)
                                        if !row.preview.characters.isEmpty {
                                            Text(row.preview).font(.callout).foregroundStyle(.secondary)
                                        }
                                    }
                                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(8).contentShape(.rect)
                            }
                            .buttonStyle(.interactivePlain)
                        }
                        if more {
                            Button("Show More") { limit += 12; reload() }.buttonStyle(.borderless)
                        }
                    }
                }
                .frame(height: min(324, CGFloat(rows.count) * 56))
            }
        }
        .padding(14).frame(width: 316)
        .onAppear { visible = true; reload() }
        .onChange(of: app.notesRevision) { reload() }
        .onChange(of: search) { limit = 12; reload() }
        .onDisappear { visible = false; rows = []; search = ""; limit = 12 }
    }
}
#endif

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

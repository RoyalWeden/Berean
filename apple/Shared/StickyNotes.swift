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

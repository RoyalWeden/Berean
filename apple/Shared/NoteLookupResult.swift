import SwiftUI
import BereanNotes

/// Query-owned quick results. A failed read is distinct from a successful empty result.
struct NoteLookupResult {
    let query: String
    let revision: Int
    let notes: [Note]
    let unavailable: Bool

    @MainActor init(query: String, service: NotesService?, limit: Int = 6, revision: Int = 0) {
        self.query = query
        self.revision = revision
        guard query.count >= 2 else { notes = []; unavailable = false; return }
        guard let service else { notes = []; unavailable = true; return }
        do {
            if let filter = StickyQuery.filter(query) {
                notes = try service.stickyNotes(matching: filter, limit: limit)
            } else {
                notes = try service.searchNative(query, limit: limit)
            }
            unavailable = false
        } catch {
            notes = []
            unavailable = true
        }
    }
}

struct NoteLookupRetryNotice: View {
    let retry: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Label("Couldn’t search Notes", systemImage: "exclamationmark.triangle")
                .font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Retry", action: retry).buttonStyle(.bordered).fixedSize()
        }
        .accessibilityElement(children: .contain)
    }
}

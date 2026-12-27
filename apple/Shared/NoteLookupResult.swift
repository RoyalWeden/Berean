import SwiftUI
import BereanNotes

/// Query, database revision and retry own the work together. A previous
/// completion must not replace the currently visible results or error.
struct NoteLookupRequest: Equatable, Sendable {
    let query: String
    let revision: Int
    let retry: Int

    func load(using reader: StudyNoteReader?, limit: Int = 6) async -> NoteLookupResult? {
        guard query.count >= 2 else { return NoteLookupResult(self) }
        do {
            try await Task.sleep(for: .milliseconds(85))
            guard let reader else { return NoteLookupResult(self, unavailable: true) }
            let filter = StickyQuery.filter(query)
            let hits = try await reader.quickNotes(filter ?? query, sticky: filter != nil, limit: limit)
            try Task.checkCancellation()
            return NoteLookupResult(self, notes: hits)
        } catch is CancellationError {
            return nil
        } catch {
            return NoteLookupResult(self, unavailable: true)
        }
    }
}

struct NoteLookupResult: Sendable {
    let query: String
    let revision: Int
    let notes: [QuickNoteHit]
    let unavailable: Bool

    fileprivate init(_ request: NoteLookupRequest, notes: [QuickNoteHit] = [], unavailable: Bool = false) {
        query = request.query
        revision = request.revision
        self.notes = notes
        self.unavailable = unavailable
    }

    /// Return may arrive before the asynchronous task. Resolve just the
    /// destination, without waiting for previews or using the last query.
    @MainActor init(query: String, service: NotesService?, limit: Int = 6, revision: Int = 0) {
        let request = NoteLookupRequest(query: query, revision: revision, retry: 0)
        guard query.count >= 2 else { self.init(request); return }
        guard let service else { self.init(request, unavailable: true); return }
        let filter = StickyQuery.filter(query)
        do {
            let hits = try service.quickNotes(filter ?? query, sticky: filter != nil, limit: limit, detail: .title)
            self.init(request, notes: hits)
        } catch {
            self.init(request, unavailable: true)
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

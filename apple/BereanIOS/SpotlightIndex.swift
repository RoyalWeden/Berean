import CoreSpotlight
#if DEBUG
import os
#endif
import UniformTypeIdentifiers
import BereanReference
import BereanNotes

/// Core Spotlight (original src/platform/ios/spotlight.ts, iPhone only): notes, saved workspaces
/// and the books of the default text — not verses (Spotlight is for jumping; the app searches
/// Scripture). Each item's identifier is a native deep link; tapping a result routes it through
/// the same link router as App Intents and tapped links.
@MainActor enum SpotlightIndex {
    static let domainNotes = "notes", domainBooks = "books", domainWorkspaces = "workspaces", domainSessions = "sessions"
    private static var indexedBooksFor: String?
    private static var pending: Task<Void, Never>?
    private static var catalogRefresh: Task<Void, Never>?
    private static var catalogRequest = UUID()
    private static var noteRefresh: Task<Void, Never>?
    private static var noteFormatting: Task<[String]?, Never>?
    private static var noteRequest = UUID()
    private static weak var publishedLibrary: NotesService?
    private static var publishedRevision: Int?

    static func link(_ route: String) -> String { "\(DeepLink.nativeDevScheme)://\(route)" }

    static func item(_ url: String, title: String, text: String?, keywords: [String], domain: String) -> CSSearchableItem {
        let set = CSSearchableItemAttributeSet(contentType: .text)
        set.title = title
        set.contentDescription = text
        set.keywords = ["Berean"] + keywords
        return CSSearchableItem(uniqueIdentifier: url, domainIdentifier: domain, attributeSet: set)
    }

    /// Debounced full refresh (notes change often; one indexed batch after edits settle).
    static func scheduleRefresh(_ app: AppModel) {
        pending?.cancel()
        pending = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            refresh(app)
        }
    }

    static func refresh(_ app: AppModel) {
        guard CSSearchableIndex.isIndexingAvailable(), let notes = app.notes else { return }
        refreshNotes(notes, revision: app.notesRevision)
        let previous = catalogRefresh
        let request = UUID()
        catalogRequest = request
        catalogRefresh = Task { @MainActor [weak app] in
            await previous?.value
            guard request == catalogRequest, let app else { return }
            await refreshCatalog(app)
        }
    }

    private static func replace(_ domain: String, with items: [CSSearchableItem]) async -> Bool {
        let index = CSSearchableIndex.default()
        do {
            try await index.deleteSearchableItems(withDomainIdentifiers: [domain])
            if !items.isEmpty { try await index.indexSearchableItems(items) }
            return true
        } catch {
            NSLog("Berean could not refresh Spotlight domain %@", domain)
            return false
        }
    }

    private static func refreshCatalog(_ app: AppModel) async {
        let workspaces = app.savedWorkspaces.map { w in
            item(link("workspace?name=\(DeepLink.encodedQueryValue(w.name))"),
                 title: w.name, text: "Saved workspace", keywords: ["workspace", "layout"], domain: domainWorkspaces)
        }
        _ = await replace(domainWorkspaces, with: workspaces)
        // Tab sessions (original spotlight.ts indexSessions): name + the titles of its tabs.
        let sessions = app.sessions.map { s -> CSSearchableItem in
            let titles = Array(s.allTabs.map(\.title).filter { !$0.isEmpty }.prefix(12))
            return item(link("session/\(s.id)"), title: s.name.isEmpty ? "Session" : s.name,
                        text: titles.isEmpty ? "Tab session" : "Tabs: " + titles.joined(separator: " · "),
                        keywords: ["Berean", "session", "tabs"] + titles, domain: domainSessions)
        }
        _ = await replace(domainSessions, with: sessions)
        let text = app.defaultText
        if indexedBooksFor != text {
            let books = app.bookCatalog.filter { $0.textId == text }.map { b in
                item(link("verse/\(b.book.id)/1?text=\(text)"), title: b.book.name,
                     text: "\(b.book.chaptersCount) chapter\(b.book.chaptersCount == 1 ? "" : "s") · \(textInfo(text).name)",
                     keywords: ["Bible", "Scripture", b.book.shortName], domain: domainBooks)
            }
            if !books.isEmpty, await replace(domainBooks, with: books) { indexedBooksFor = text }
        }
    }

    /// Keep library reads on their owning actor. Formatting a large collection
    /// of rich notes must not block launch, typing or the first reader gesture.
    private static func refreshNotes(_ notes: NotesService, revision: Int) {
        let request = UUID()
        noteRequest = request
        noteFormatting?.cancel()
        let previous = noteRefresh
        noteRefresh = Task { @MainActor in
            // A replacement that already deleted its domain must finish indexing
            // before the next one starts. A failed read never means an empty library.
            await previous?.value
            guard request == noteRequest,
                  publishedLibrary !== notes || publishedRevision != revision,
                  let snapshot = try? notes.all(limit: 2000) else { return }
            let formatting = Task.detached(priority: .utility) { () -> [String]? in
                var previews: [String] = []
                for note in snapshot {
                    guard !Task.isCancelled else { return nil }
                    let text = MarkdownLiveSpans.plainText(note.content)
                    previews.append(String(text.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(600)))
                }
                return previews
            }
            noteFormatting = formatting
            guard let previews = await formatting.value, request == noteRequest else { return }
            noteFormatting = nil
            let items = zip(snapshot, previews).map { n, preview in
                item(link("note/\(n.id)"), title: n.title.isEmpty ? "Untitled note" : n.title,
                     text: preview, keywords: ["note"] + n.tags + (n.verseRef.map {
                         [$0.replacingOccurrences(of: ".", with: " ")]
                     } ?? []), domain: domainNotes)
            }
            publishedRevision = nil
            if await replace(domainNotes, with: items) {
                publishedLibrary = notes
                publishedRevision = revision
            }
        }
    }

    #if DEBUG
    /// Debug-only check (launch with `--spotlight-selftest`): queries this app's own index a few
    /// seconds after the launch refresh and logs what each domain contains — the simulator's
    /// system Spotlight UI doesn't reliably surface app results.
    static func selfTestIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("--spotlight-selftest") else { return }
        Task { @MainActor in
            await noteRefresh?.value
            await catalogRefresh?.value
            let context = CSSearchQueryContext()
            context.fetchAttributes = ["domainIdentifier"]
            let query = CSSearchQuery(queryString: "domainIdentifier == \"sessions\" || domainIdentifier == \"notes\"", queryContext: context)
            // Spotlight invokes both callbacks on its own queue. Do not inherit
            // MainActor isolation or capture note titles in diagnostics.
            let counts = OSAllocatedUnfairLock(initialState: (notes: 0, sessions: 0))
            query.foundItemsHandler = { @Sendable items in
                let notes = items.count { $0.domainIdentifier == "notes" }
                let sessions = items.count { $0.domainIdentifier == "sessions" }
                counts.withLock { totals in
                    totals.notes += notes
                    totals.sessions += sessions
                }
            }
            query.completionHandler = { @Sendable error in
                let totals = counts.withLock { $0 }
                NSLog("SPOTLIGHT-SELFTEST notes=%d sessions=%d %@", totals.notes, totals.sessions, error == nil ? "ok" : "failed")
            }
            query.start()
        }
    }
    #endif
}

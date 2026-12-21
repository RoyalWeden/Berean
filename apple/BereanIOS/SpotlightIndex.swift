import CoreSpotlight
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
        let index = CSSearchableIndex.default()
        refreshNotes(notes, revision: app.notesRevision)
        let workspaces = app.savedWorkspaces.map { w in
            item(link("workspace?name=\(w.name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? w.name)"),
                 title: w.name, text: "Saved workspace", keywords: ["workspace", "layout"], domain: domainWorkspaces)
        }
        index.deleteSearchableItems(withDomainIdentifiers: [domainWorkspaces]) { _ in index.indexSearchableItems(workspaces) { _ in } }
        // Tab sessions (original spotlight.ts indexSessions): name + the titles of its tabs.
        let sessions = app.sessions.map { s -> CSSearchableItem in
            let titles = Array(s.allTabs.map(\.title).filter { !$0.isEmpty }.prefix(12))
            return item(link("session/\(s.id)"), title: s.name.isEmpty ? "Session" : s.name,
                        text: titles.isEmpty ? "Tab session" : "Tabs: " + titles.joined(separator: " · "),
                        keywords: ["Berean", "session", "tabs"] + titles, domain: domainSessions)
        }
        index.deleteSearchableItems(withDomainIdentifiers: [domainSessions]) { _ in index.indexSearchableItems(sessions) { _ in } }
        let text = app.defaultText
        if indexedBooksFor != text {
            indexedBooksFor = text
            let books = app.bookCatalog.filter { $0.textId == text }.map { b in
                item(link("verse/\(b.book.id)/1?text=\(text)"), title: b.book.name,
                     text: "\(b.book.chaptersCount) chapter\(b.book.chaptersCount == 1 ? "" : "s") · \(textInfo(text).name)",
                     keywords: ["Bible", "Scripture", b.book.shortName], domain: domainBooks)
            }
            index.deleteSearchableItems(withDomainIdentifiers: [domainBooks]) { _ in index.indexSearchableItems(books) { _ in } }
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
            let index = CSSearchableIndex.default()
            publishedRevision = nil
            do {
                try await index.deleteSearchableItems(withDomainIdentifiers: [domainNotes])
                if !items.isEmpty { try await index.indexSearchableItems(items) }
                publishedLibrary = notes
                publishedRevision = revision
            } catch {
                // A later refresh may retry. Do not log note content or titles.
                NSLog("Berean could not refresh the Spotlight notes index.")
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
            try? await Task.sleep(for: .seconds(5))
            let context = CSSearchQueryContext()
            context.fetchAttributes = ["title", "contentDescription", "domainIdentifier"]
            let query = CSSearchQuery(queryString: "domainIdentifier == \"sessions\" || domainIdentifier == \"notes\"", queryContext: context)
            var found: [String] = []
            query.foundItemsHandler = { items in
                found += items.map { "\($0.domainIdentifier ?? "?") | \($0.attributeSet.title ?? "") | \($0.uniqueIdentifier)" }
            }
            query.completionHandler = { error in
                NSLog("SPOTLIGHT-SELFTEST %d items %@", found.count, error.map { "\($0)" } ?? "ok")
                for line in found { NSLog("SPOTLIGHT-SELFTEST %@", line) }
            }
            query.start()
        }
    }
    #endif
}

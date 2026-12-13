import BereanSQLite

/// Native-only supplement to the legacy title/body FTS. Confined with its owning NotesService.
/// Never changes the shared schema, triggers, note source, or sync data. Exact documents are
/// compared on every lookup so edits arriving through another connection cannot leave stale hits.
final class IdiomSearchIndex {
    private struct Document: Equatable {
        let id, title, content, term, meaning, aliases: String
        init(_ note: Note) {
            id = note.id; title = note.title; content = note.content
            term = note.idiomTerm ?? ""; meaning = note.idiomMeaning ?? ""
            aliases = (note.idiomAliases ?? []).joined(separator: "\n")
        }
    }
    private var documents: [Document] = []
    private var index: SQLiteConnection?

    func matchingIDs(notes: [Note], expressions: [String]) throws -> Set<String> {
        guard !expressions.isEmpty else { return [] }
        let current = notes.map(Document.init)
        guard !current.isEmpty else { documents = []; index = nil; return [] }
        if index == nil || current != documents {
            // Build off to the side. A failed rebuild must not mark stale documents current.
            let candidate = try SQLiteConnection(readWritePath: ":memory:", create: true)
            try candidate.exec("CREATE VIRTUAL TABLE idioms USING fts5(id UNINDEXED, title, content, term, meaning, aliases, tokenize='unicode61')")
            try candidate.exec("BEGIN")
            for doc in current {
                try candidate.run("INSERT INTO idioms (id,title,content,term,meaning,aliases) VALUES (?,?,?,?,?,?)",
                                  [.text(doc.id), .text(doc.title), .text(doc.content), .text(doc.term), .text(doc.meaning), .text(doc.aliases)])
            }
            try candidate.exec("COMMIT")
            index = candidate; documents = current
        }
        guard let index else { return [] }
        var ids = Set<String>()
        for expression in expressions {
            ids.formUnion(try index.query("SELECT id FROM idioms WHERE idioms MATCH ?", [.text(expression)]).compactMap { $0["id"]?.string })
        }
        return ids
    }
}

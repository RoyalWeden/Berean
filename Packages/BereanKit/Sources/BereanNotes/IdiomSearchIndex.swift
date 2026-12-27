import BereanSQLite

/// Native-only supplement to the legacy title/body FTS. Confined with its owning NotesService.
/// Never changes the shared schema, triggers, note source, or sync data. Exact documents are
/// compared on every lookup so edits arriving through another connection cannot leave stale hits.
final class IdiomSearchIndex {
    private struct Document: Equatable {
        let id, title, content, term, meaning: String
        let aliases: [String]
        init(_ note: Note) {
            id = note.id; title = note.title; content = note.content
            term = note.idiomTerm ?? ""; meaning = note.idiomMeaning ?? ""
            aliases = note.idiomAliases ?? []
        }

        static func == (lhs: Self, rhs: Self) -> Bool {
            // Swift String equality folds canonical Unicode forms; SQLite's tokenizer
            // need not produce the same tokens. Cache ownership follows actual source bytes.
            lhs.id.utf8.elementsEqual(rhs.id.utf8)
                && lhs.title.utf8.elementsEqual(rhs.title.utf8)
                && lhs.content.utf8.elementsEqual(rhs.content.utf8)
                && lhs.term.utf8.elementsEqual(rhs.term.utf8)
                && lhs.meaning.utf8.elementsEqual(rhs.meaning.utf8)
                && lhs.aliases.elementsEqual(rhs.aliases, by: { $0.utf8.elementsEqual($1.utf8) })
        }
    }
    private var documents: [Document] = []
    private var index: SQLiteConnection?

    func matchingIDs(notes: [Note], expressions: [String], phrase: Bool = false) throws -> Set<String> {
        guard !expressions.isEmpty else { return [] }
        let current = notes.map(Document.init)
        guard !current.isEmpty else { documents = []; index = nil; return [] }
        if index == nil || current != documents {
            // Build off to the side. A failed rebuild must not mark stale documents current.
            let candidate = try SQLiteConnection(readWritePath: ":memory:", create: true)
            try candidate.exec("CREATE VIRTUAL TABLE idioms USING fts5(id UNINDEXED, title, content, term, meaning, aliases, tokenize='unicode61')")
            // Individual rows keep phrase positions from crossing between alternate forms.
            // The combined aliases column still serves All/Any Words across the full document.
            try candidate.exec("CREATE VIRTUAL TABLE idiom_aliases USING fts5(id UNINDEXED, alias, tokenize='unicode61')")
            try candidate.exec("BEGIN")
            for doc in current {
                try candidate.run("INSERT INTO idioms (id,title,content,term,meaning,aliases) VALUES (?,?,?,?,?,?)",
                                  [.text(doc.id), .text(doc.title), .text(doc.content), .text(doc.term), .text(doc.meaning), .text(doc.aliases.joined(separator: "\n"))])
                for alias in doc.aliases {
                    try candidate.run("INSERT INTO idiom_aliases (id,alias) VALUES (?,?)", [.text(doc.id), .text(alias)])
                }
            }
            try candidate.exec("COMMIT")
            index = candidate; documents = current
        }
        guard let index else { return [] }
        var ids = Set<String>()
        for expression in expressions {
            let documentExpression = phrase ? "{title content term meaning} : (\(expression))" : expression
            ids.formUnion(try index.query("SELECT id FROM idioms WHERE idioms MATCH ?", [.text(documentExpression)]).compactMap { $0["id"]?.string })
            if phrase {
                ids.formUnion(try index.query("SELECT id FROM idiom_aliases WHERE idiom_aliases MATCH ?", [.text(expression)]).compactMap { $0["id"]?.string })
            }
        }
        return ids
    }
}

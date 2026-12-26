// Exercise the actual production snapshot initializer extracted by check.py.
@MainActor func checkLookupSnapshots() throws {
    let missing = NoteLookupResult(query: "mercy", service: nil, revision: 7)
    precondition(missing.unavailable && missing.notes.isEmpty && missing.query == "mercy" && missing.revision == 7)
    for query in ["", "m"] {
        let cleared = NoteLookupResult(query: query, service: nil, revision: 8)
        precondition(!cleared.unavailable && cleared.notes.isEmpty && cleared.query == query)
    }
    let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
    try Migrator.migrate(db)
    let service = NotesService(db: db, now: { 10 })
    _ = try service.create(.init(id: "ordinary", title: "Mercy", content: "Mercy brings hope"))
    _ = try service.create(.init(id: "idiom", type: "idiom", title: "Expression", idiomMeaning: "Mercy λόγος"))
    let originals = try service.all()
    func lookup(_ query: String = "mercy") -> NoteLookupResult {
        NoteLookupResult(query: query, service: service, revision: 9)
    }
    let empty = lookup("absent")
    precondition(!empty.unavailable && empty.notes.isEmpty)
    let found = lookup()
    precondition(!found.unavailable && Set(found.notes.map(\.id)) == ["ordinary", "idiom"])
    precondition(lookup("λόγος").notes.map(\.id) == ["idiom"])
    let schema = try db.query("SELECT sql FROM sqlite_master WHERE name='notes_fts'").first!["sql"]!.string!
    try db.exec("DROP TABLE notes_fts")
    let failed = lookup()
    precondition(failed.unavailable && failed.notes.isEmpty && failed.query == found.query && failed.revision == found.revision)
    let afterFailure = try service.all()
    precondition(afterFailure == originals)
    try db.exec(schema)
    try db.exec("INSERT INTO notes_fts(notes_fts) VALUES('rebuild')")
    let retried = lookup()
    precondition(!retried.unavailable && retried.query == failed.query && retried.revision == failed.revision)
    precondition(Set(retried.notes.map(\.id)) == ["ordinary", "idiom"])
    let afterRetry = try service.all()
    precondition(afterRetry == originals)
    print("Production Notes lookup: missing library, clear, empty, Unicode, complete read failure and same-query retry PASS")
}
try MainActor.assumeIsolated { try checkLookupSnapshots() }

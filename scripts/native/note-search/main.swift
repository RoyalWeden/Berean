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
    precondition(found.notes.allSatisfy { $0.preview == nil }, "Return must not wait for a preview")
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

@MainActor func checkAsynchronousLookups() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let path = directory.appendingPathComponent("lookup.sqlite").path
    let db = try SQLiteConnection(readWritePath: path, create: true)
    try Migrator.migrate(db)
    let service = NotesService(db: db, now: { 20 })
    _ = try service.create(.init(id: "other", title: "Other", content: "Mercy"))
    _ = try service.create(.init(id: "sticky", title: "Mercy", content: "A **morning** note"), pinned: true)
    let reader = StudyNoteReader(databasePath: path)
    var tasks: [Task<NoteLookupResult?, Never>] = []
    for term in ["me", "mer", "merc", "mercy", "sticky", "sticky m"] {
        let request = NoteLookupRequest(query: term, revision: 4, retry: 0)
        let old = Task { await request.load(using: reader) }
        tasks.append(old)
        old.cancel()
    }
    let latest = NoteLookupRequest(query: "sticky mercy", revision: 4, retry: 0)
    let result = await latest.load(using: reader)
    for old in tasks {
        let value = await old.value
        precondition(value == nil, "Cancelled results must not replace the current query")
    }
    precondition(result?.notes.map(\.id) == ["sticky"] && result?.query == latest.query)
    precondition(result?.notes.first?.preview?.lead == "A **morning** note")
    precondition(result?.notes.first?.preview?.sections == [])
    let immediate = NoteLookupResult(query: latest.query, service: service, revision: 4)
    precondition(immediate.notes.map(\.id) == ["sticky"] && immediate.notes[0].preview == nil)
    let missed = await latest.load(using: nil)
    precondition(missed?.unavailable == true && missed?.notes.isEmpty == true)
    let retry = NoteLookupRequest(query: latest.query, revision: 4, retry: 1)
    let after = await retry.load(using: reader)
    precondition(latest != retry && after?.unavailable == false && after?.notes == result?.notes)
    try service.setPinned("sticky", false)
    let revised = NoteLookupRequest(query: latest.query, revision: 5, retry: 1)
    let emptied = await revised.load(using: reader)
    precondition(revised != retry && emptied?.notes.isEmpty == true && emptied?.unavailable == false)
    let empty = await NoteLookupRequest(query: "m", revision: 6, retry: 0).load(using: nil)
    precondition(empty?.unavailable == false && empty?.notes.isEmpty == true)
    print("Async quick lookup, cancellation, sticky identity, immediate Return, retry and revision changes PASS")
}
try checkLookupSnapshots()
try await checkAsynchronousLookups()

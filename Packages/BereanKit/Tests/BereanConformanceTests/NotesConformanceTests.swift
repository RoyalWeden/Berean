import Foundation
import Testing
import BereanCore
import BereanSQLite
import BereanStore
import BereanNotes
import BereanWorkspace

func noteJSON(_ n: Note) -> JSValue {
    var o = JSObject()
    func num(_ x: Int64) -> JSValue { .number(Double(x)) }
    o["id"] = js(n.id); o["type"] = js(n.type); o["title"] = js(n.title); o["content"] = js(n.content); o["verseRef"] = n.verseRef.map(js) ?? .null
    o["color"] = js(n.color)
    if let x = n.icon { o["icon"] = js(x) }
    if let x = n.status { o["status"] = js(x) }
    o["createdAt"] = num(n.createdAt); o["updatedAt"] = num(n.updatedAt); o["tags"] = .array(n.tags.map(js))
    if let x = n.importedAt { o["importedAt"] = num(x) }
    o["folderId"] = n.folderId.map(js) ?? .null; o["textId"] = js(n.textId)
    if let x = n.idiomTerm { o["idiomTerm"] = js(x) }
    if let x = n.idiomMeaning { o["idiomMeaning"] = js(x) }
    if let x = n.idiomAliases { o["idiomAliases"] = .array(x.map(js)) }
    if n.idiomAutoVariants { o["idiomAutoVariants"] = .bool(true) }
    if let x = n.idiomData { o["idiomData"] = x }
    if let x = n.deletedAt { o["deletedAt"] = num(x) }
    o["pinned"] = .bool(n.pinned); o["aiExcluded"] = .bool(n.aiExcluded)
    return .object(o)
}

@Suite("notes golden") struct NotesConformanceTests {
    let g: JSObject
    let svc: NotesService
    init() throws {
        g = try Golden.load("notes")
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        for f in g.arr("folderRows") {
            let o = f.object
            try db.run("INSERT INTO note_folders (id, name, parent_id, created_at, ai_excluded) VALUES (?, ?, ?, ?, ?)",
                       [.text(o["id"]!.str), .text(o["name"]!.str), o["parent_id"]!.optionalString.map { .text($0) } ?? .null, .integer(Int64(o["created_at"]!.int)), .integer(Int64(o["ai_excluded"]!.int))])
        }
        for r in g.arr("rows") {
            let o = r.object
            let cols = o.keys.map(\.string)
            let vals: [SQLiteValue] = o.values.map { v in
                switch v { case .null: return .null; case .number(let d): return .integer(Int64(d)); case .string(let s): return .text(s.string); default: return .null }
            }
            try db.run("INSERT INTO notes (\(cols.joined(separator: ", "))) VALUES (\(cols.map { _ in "?" }.joined(separator: ", ")))", vals)
        }
        svc = NotesService(db: db)
    }

    @Test func strongsBacklinksCoverAllNotesAndRefreshWithoutChangingSource() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let service = NotesService(db: db, now: { 1 })
        for i in 0..<205 {
            _ = try service.create(.init(id: "ref-\(i)", title: "Mention \(i)", content: "**h00430** H430"))
        }
        _ = try service.create(.init(id: "explicit", title: "Named link", content: "[God](berean-native-dev://lexicon/H430)"))
        _ = try service.create(.init(id: "wiki", title: "H430", content: "[[H430]] `H430`"))
        let original = try service.all(limit: Int.max)
        let index = NoteStrongsIndex(notes: original)
        #expect(index.notes(citing: "H-00430").count == 206)
        #expect(Set(index.notes(citing: "H430").map(\.id)).count == 206)
        #expect(index.notes(citing: "H43").isEmpty)
        #expect(index.notes(citing: "G430").isEmpty)
        #expect(index.notes(citing: "H0").isEmpty)
        #expect(try service.all(limit: Int.max) == original)
        _ = try service.update("explicit", .init(content: "H43"))
        try service.delete("ref-0")
        let updated = NoteStrongsIndex(notes: try service.all(limit: Int.max))
        #expect(updated.notes(citing: "H430").count == 204)
        #expect(updated.notes(citing: "H43").map(\.id) == ["explicit"])
        let includingTrash = NoteStrongsIndex(notes: try service.all(limit: Int.max) + service.trash())
        #expect(includingTrash.notes(citing: "H430").count == 204)
        #expect(try service.restore("ref-0"))
        #expect(NoteStrongsIndex(notes: try service.all(limit: Int.max)).notes(citing: "H430").count == 205)
    }

    @Test func listsAndLookups() throws {
        #expect(JSValue.array(try svc.all().map(noteJSON)) == g["all"]!)
        #expect(try svc.all(limit: 3, offset: 2).map(\.id) == g.arr("page").map(\.str))
        #expect(try svc.one("n16").map(noteJSON) == g["one"]!)
        #expect(try svc.one("nope") == nil)
        #expect(try svc.trash().map(\.id) == g.arr("trash").map(\.str))
        let folders = JSValue.array(try svc.folders().map { f in
            var o = JSObject(); o["id"] = js(f.id); o["name"] = js(f.name); o["parentId"] = f.parentId.map(js) ?? .null; o["createdAt"] = .number(Double(f.createdAt)); o["aiExcluded"] = .bool(f.aiExcluded); return .object(o)
        })
        #expect(folders == g["folders"]!)
        let daily = JSValue.array(try svc.dailyDates().map { d in var o = JSObject(); o["dateKey"] = js(d.dateKey); o["noteId"] = js(d.noteId); o["length"] = .number(Double(d.length)); return .object(o) })
        #expect(daily == g["daily"]!)
    }

    @Test func search() throws {
        for c in g.arr("searches") {
            let got = try svc.search(c["query"]!.str, mode: NotesWordMode(rawValue: c["mode"]!.str)!).map(\.id)
            #expect(got == c["results"]!.array.map(\.str), "\(c["query"]!.str.debugDescription) \(c["mode"]!.str)")
        }
    }

    @Test func notesHomeMatchIDsCoverAllResultsAndRefreshAfterEdits() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let notes = NotesService(db: db, now: { 1 })
        let older = try notes.create(.init(id: "z", title: "Olive branch")).note
        for i in 0..<201 {
            _ = try notes.create(.init(id: "a-\(i)", title: "Olive orchard branch"))
        }
        _ = try notes.create(.init(id: "untitled", content: "sycamore"))
        #expect(try !notes.search("olive", limit: 200).contains { $0.id == older.id })
        #expect(try notes.matchingNoteIDs("oliv branch").count == 202)
        #expect(try notes.matchingNoteIDs("olive branch", mode: .phrase) == [older.id])
        #expect(try notes.matchingNoteIDs("oliv sycam", mode: .any).count == 203)
        #expect(try notes.matchingNoteIDs("untitled") == ["untitled"])
        #expect(try notes.matchingNoteIDs("  !?\n").isEmpty)

        _ = try notes.update(older.id, .init(title: "Fig tree"))
        #expect(try notes.matchingNoteIDs("olive branch", mode: .phrase).isEmpty)
        #expect(try notes.matchingNoteIDs("fig") == [older.id])
        try notes.delete(older.id)
        #expect(try notes.matchingNoteIDs("fig").isEmpty)
        _ = try notes.restore(older.id)
        #expect(try notes.matchingNoteIDs("fig") == [older.id])
    }

    @Test func noteCrossReferencesKeepRangesEditionsAndIndirectMentions() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let notes = NotesService(db: db, now: { 1 })
        _ = try notes.create(.init(id: "direct", type: "verse", title: "Direct",
                                  content: "Isaiah 6:4 LXX. Isaiah 6:4 LXX. John 3:16.",
                                  verseRef: "JHN.3.16-17", textId: "kjva"))
        _ = try notes.create(.init(id: "reverse", type: "verse", title: "Backlink",
                                  content: "Jn 3:16–17 and Romans 5:8.",
                                  verseRef: "ROM.8.28", textId: "kjva"))
        _ = try notes.create(.init(id: "general", title: "Indirect", content: "John 3:17"))
        _ = try notes.create(.init(id: "other", title: "Different verse", content: "John 3:18"))
        _ = try notes.create(.init(id: "trash", title: "Deleted", content: "John 3:17"))
        try notes.delete("trash")

        let scoped = try notes.crossReferences(bookId: "JHN", chapter: 3, textId: "kjva", selected: [17, 19])
        #expect(scoped.byVerse.keys.sorted() == [17])
        let links = scoped.byVerse[17] ?? []
        #expect(links.filter { $0.bookId == "ISA" && $0.textId == "lxx" }.count == 1)
        #expect(links.contains { $0.bookId == "ROM" && $0.chapter == 8 && $0.verse == 28 && $0.note.id == "reverse" })
        #expect(links.contains { $0.bookId == "ROM" && $0.chapter == 5 && $0.verse == 8 })
        #expect(scoped.indirect.map(\.id) == ["general"])
        #expect(scoped.indirectByVerse.keys.sorted() == [17])
        #expect(scoped.indirectByVerse[17]?.map(\.id) == ["general"])

        let chapter = try notes.crossReferences(bookId: "JHN", chapter: 3, textId: "kjva")
        #expect(Set(chapter.indirect.map(\.id)) == ["general", "other"])
        #expect(chapter.indirectByVerse.keys.sorted() == [17, 18])
        #expect(chapter.indirectByVerse[18]?.map(\.id) == ["other"])
        #expect(chapter.byVerse[16]?.contains { $0.bookId == "JHN" && $0.verse == 16 && $0.endVerse == nil } == false)
    }

    @Test func ordinaryNoteIndicatorsRespectRangesChapterScopeAndTrash() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let notes = NotesService(db: db, now: { 1 })
        _ = try notes.create(.init(id: "range", title: "Study", content: "John 3:16–18; John 3:17."))
        _ = try notes.create(.init(id: "chapter", title: "Chapter overview", content: "John 3"))
        _ = try notes.create(.init(id: "title-only", title: "John 3", content: "A title is not a body citation"))
        _ = try notes.create(.init(id: "attached", type: "verse", content: "John 3:17", verseRef: "ROM.8.1"))
        _ = try notes.create(.init(id: "deleted", content: "John 3:17"))
        try notes.delete("deleted")

        let whole = try notes.crossReferences(bookId: "JHN", chapter: 3, textId: "kjva")
        #expect(whole.indirectByVerse.keys.sorted() == [0, 16, 17, 18])
        #expect(whole.indirectByVerse[0]?.map(\.id) == ["chapter"])
        #expect(whole.indirectByVerse[17]?.map(\.id) == ["range"])
        #expect(whole.byVerse[17]?.contains { $0.note.id == "attached" } == true)

        let selected = try notes.crossReferences(bookId: "JHN", chapter: 3, textId: "kjva", selected: [17, 19])
        #expect(selected.indirectByVerse.keys.sorted() == [17, 19])
        #expect(Set(selected.indirectByVerse[17]?.map(\.id) ?? []) == ["chapter", "range"])
        #expect(selected.indirectByVerse[19]?.map(\.id) == ["chapter"])
        #expect(Set(selected.indirect.map(\.id)) == ["chapter", "range"])
    }

    @Test func ordinaryCitationsIncludeAliasesAndAreNotLimitedToSearchPageSize() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let notes = NotesService(db: db, now: { 1 })
        _ = try notes.create(.init(id: "alias", content: "Jn 3:16–18."))
        _ = try notes.create(.init(id: "chapter-alias", content: "Jn 3"))
        _ = try notes.create(.init(id: "different-chapter", content: "John 30:17"))
        for index in 0..<90 {
            _ = try notes.create(.init(id: "ordinary-\(index)", content: "John 3:17"))
        }
        let all = try notes.crossReferences(bookId: "JHN", chapter: 3, textId: "kjva")
        #expect(all.indirect.count == 92)
        #expect(all.indirectByVerse[17]?.count == 91)
        #expect(all.indirectByVerse[16]?.map(\.id) == ["alias"])
        #expect(all.indirectByVerse[18]?.map(\.id) == ["alias"])
        #expect(all.indirectByVerse[0]?.map(\.id) == ["chapter-alias"])
        #expect(!all.indirect.contains { $0.id == "different-chapter" })

        _ = try notes.update("alias", .init(content: "Jn 4:1"))
        try notes.delete("ordinary-0")
        let edited = try notes.crossReferences(bookId: "JHN", chapter: 3, textId: "kjva", selected: [17])
        #expect(edited.indirect.count == 90) // 89 verse notes + the whole-chapter mention.
        #expect(!edited.indirect.contains { $0.id == "alias" || $0.id == "ordinary-0" })
        #expect(try notes.crossReferences(bookId: "JHN", chapter: 4, textId: "kjva").indirect.map(\.id) == ["alias"])
        _ = try notes.restore("ordinary-0")
        #expect(try notes.crossReferences(bookId: "JHN", chapter: 3, textId: "kjva", selected: [17]).indirect.count == 91)
    }

    @Test func wholeChapterCitationsUseAliasesAndExcludeVerseOnlyAndTrashedNotes() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let notes = NotesService(db: db, now: { 1 })
        for (id, content) in [("alias", "See Exod 20."), ("verse", "Exodus 20:11"),
                              ("different", "Leviticus 20"), ("trash", "Exodus 20")] {
            _ = try notes.create(.init(id: id, type: "verse", title: id, content: content,
                                       verseRef: "JHN.3.16", textId: "kjva"))
        }
        _ = try notes.create(.init(id: "general", title: "General", content: "Exodus 20"))
        try notes.delete("trash")
        #expect(try notes.notesCitingChapter("EXO", 20, textId: "kjva").map(\.id) == ["alias"])
    }

    @Test func verseInspectorIncludesRangeAttachments() throws {
        let range = try svc.create(.init(type: "verse", title: "Range", verseRef: "JHN.3.14-16", textId: "kjva")).note
        let chapter = try svc.create(.init(type: "verse", title: "Chapter", verseRef: "JHN.3", textId: "kjva")).note
        let first = try svc.coveringVerse("JHN", 3, 14, textId: "kjva").map(\.id)
        let last = try svc.coveringVerse("JHN", 3, 16, textId: "kjva").map(\.id)
        #expect(first.contains(range.id))
        #expect(last.contains(range.id))
        let counts = try svc.coveringVerseCounts("JHN", 3, verses: [14, 16, 17], textId: "kjva")
        #expect(counts[14] == first.count)
        #expect(counts[16] == last.count)
        #expect(counts[15] == nil)
        #expect(!last.contains(chapter.id))
        #expect(!(try svc.coveringVerse("JHN", 3, 17, textId: "kjva")).contains { $0.id == range.id })
    }

    @Test func disjointAttachmentsMatchEachChapterAndCountOnce() throws {
        let note = try svc.create(.init(type: "verse", title: "Disjoint",
                                       verseRef: "JHN.3.14-15, JHN.3.15, JHN.3.17, JHN.4.2", textId: "kjva")).note
        #expect(try svc.coveringVerse("JHN", 3, 17, textId: "kjva").contains { $0.id == note.id })
        #expect(!(try svc.coveringVerse("JHN", 3, 16, textId: "kjva")).contains { $0.id == note.id })
        #expect(try svc.coveringVerses("JHN", 3, [14, 17], textId: "kjva").filter { $0.id == note.id }.count == 1)
        #expect(try svc.coveringVerses("JHN", 3, [13, 16], textId: "kjva").allSatisfy { $0.id != note.id })
        #expect(try svc.coveringVerse("JHN", 4, 2, textId: "kjva").contains { $0.id == note.id })
        let matching = try svc.coveringVerse("JHN", 3, 15, textId: "kjva")
        #expect(matching.filter { $0.id == note.id }.count == 1)
        #expect(try svc.coveringVerseCounts("JHN", 3, verses: [15], textId: "kjva")[15] == matching.count)
    }

    @Test func verseAndChapter() throws {
        for c in g.arr("byVerse") {
            #expect(try svc.byVerse(c["ref"]!.str, textId: c["textId"]!.str).map(\.id) == c["ids"]!.array.map(\.str), "\(c["ref"]!.str) \(c["textId"]!.str)")
        }
        for c in g.arr("byChapter") {
            let b = c["bookId"]!.str, ch = c["chapter"]!.int, t = c["textId"]!.str
            #expect(try svc.byChapter(b, ch, textId: t).map(\.id) == c["ids"]!.array.map(\.str), "\(b) \(ch) \(t)")
            var want: [Int: Int] = [:]
            for (k, v) in c["counts"]!.object.entries { want[Int(k.string)!] = v.int }
            #expect(try svc.chapterCounts(b, ch, textId: t) == want, "counts \(b) \(ch) \(t)")
        }
    }

    @Test func writeScript() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let clock = FakeClock(); clock.t = 50_000
        let counter = FakeClock(); counter.t = 0
        let log = EventLog()
        let w = NotesService(db: db, now: { clock.t }, uuid: { counter.t += 1; return "id\(counter.t)" }, onChange: { log.items.append(DataChange(entity: $0, id: $1, op: $2)) })
        var results: [JSValue] = []
        func created(_ r: (note: Note, existed: Bool)) -> JSValue {
            var o = JSObject(); o["success"] = .bool(true); o["note"] = noteJSON(r.note); if r.existed { o["existed"] = .bool(true) }; return .object(o)
        }
        func ok(_ b: Bool) -> JSValue { var o = JSObject(); o["success"] = .bool(b); if !b { o["error"] = js("Note not found") }; return .object(o) }
        results.append(created(try w.create(.init(title: "First", content: "Hello", tags: ["a"]))))
        clock.t += 10; results.append(created(try w.create(.init(type: "daily", title: "Daily — 2026-11-07", content: "today"))))
        clock.t += 10; results.append(created(try w.create(.init(type: "daily", title: "Daily — 2026-11-07", content: "second same day"))))
        clock.t += 10; results.append(created(try w.create(.init(id: "share-1", title: "Shared", content: "x"))))
        clock.t += 10; results.append(created(try w.create(.init(id: "share-1", title: "Shared again", content: "y"))))
        try db.run(#"INSERT INTO settings (key, value) VALUES ('defaultNoteStatus', '"todo"') ON CONFLICT(key) DO UPDATE SET value = excluded.value"#)
        clock.t += 10; results.append(created(try w.create(.init(type: "verse", title: "Gen 1:1", verseRef: "GEN.1.1", color: "green", textId: "lxx", idiomAliases: ["x"], idiomAutoVariants: true))))
        clock.t += 10; results.append(created(try w.create(.init(title: "No status", status: .some(nil)))))
        clock.t += 10; results.append(ok(try w.update("id1", .init(title: "First (edited)", content: "Hello world", icon: .some(""), status: .some("done"), tags: [], idiomAliases: [], idiomData: .some(["k": 1])))))
        clock.t += 10; results.append(ok(try w.update("missing", .init(title: "x"))))
        let folder = try w.createFolder("Studies"); clock.t += 10; _ = try w.createFolder("", parentId: folder)
        try w.setFolder("id1", folder); try w.setPinned("id1", true); try w.renameFolder(folder, to: "Bible Studies")
        clock.t += 10; try w.delete("id1"); clock.t += 10
        try db.run("DELETE FROM note_folders WHERE id = ?", [.text(folder)])
        results.append(ok(try w.restore("id1"))); results.append(ok(try w.restore("nope")))
        // Version history.
        func vr(_ r: NoteVersionResult) -> JSValue {
            var o = JSObject(); o["success"] = .bool(true)
            switch r { case .created(let id): o["id"] = js(id); case .skipped: o["skipped"] = .bool(true) }
            return .object(o)
        }
        func rr(_ r: NoteRestoreResult) -> JSValue {
            var o = JSObject()
            switch r {
            case .restored(let c): o["success"] = .bool(true); o["content"] = js(c)
            case .versionNotFound: o["success"] = .bool(false); o["error"] = js("Version not found")
            case .noteNotFound: o["success"] = .bool(false); o["error"] = js("Note not found")
            }
            return .object(o)
        }
        var versions: [JSValue] = []
        let vn = try w.create(.init(title: "Versioned", content: "v0")).note.id
        clock.t += 10; versions.append(vr(try w.createVersion(noteId: vn, title: "Versioned", content: "v0")))
        clock.t += 10; versions.append(vr(try w.createVersion(noteId: vn, title: "Versioned", content: "v0")))
        clock.t += 10; versions.append(vr(try w.createVersion(noteId: vn, title: "", content: "v1", kind: "manual")))
        _ = try w.update(vn, .init(content: "v2 typed"))
        let firstVersionId = try w.versions(of: vn).last!.id
        clock.t += 10; versions.append(rr(try w.restoreVersion(noteId: vn, versionId: firstVersionId)))
        clock.t += 10; versions.append(rr(try w.restoreVersion(noteId: vn, versionId: firstVersionId)))
        versions.append(rr(try w.restoreVersion(noteId: vn, versionId: "nope"))); versions.append(rr(try w.restoreVersion(noteId: "nope", versionId: firstVersionId)))
        let hour: Int64 = 3_600_000
        for i in 0..<60 { clock.t += 6 * hour; versions.append(vr(try w.createVersion(noteId: vn, title: "Versioned", content: "c\(i)", kind: i % 17 == 0 ? "manual" : "auto"))) }
        clock.t += 10 * 24 * hour; versions.append(vr(try w.createVersion(noteId: vn, title: "Versioned", content: "latest")))
        let list: [JSValue] = try w.versions(of: vn).map { v in
            var o = JSObject(); o["id"] = js(v.id); o["noteId"] = js(v.noteId); o["title"] = js(v.title); o["content"] = js(v.content)
            o["kind"] = js(v.kind); o["createdAt"] = .number(Double(v.createdAt)); return .object(o)
        }
        let want = g["writes"]!.object
        #expect(JSValue.array(versions) == want["versions"]!)
        #expect(JSValue.array(list) == want["versionList"]!)
        #expect(JSValue.array(results) == want["results"]!)
        #expect(log.items.map { "\($0.entity)/\($0.id)/\($0.op)" } == want.arr("events").map { "\($0["entity"]!.str)/\($0["id"]!.str)/\($0["op"]!.str)" })
        #expect(rowsJSON(try db.query("SELECT * FROM notes ORDER BY id")) == want["notes"]!)
        #expect(rowsJSON(try db.query("SELECT * FROM note_folders ORDER BY id")) == want["folders"]!)
    }
}

@Suite("note markdown golden") struct NoteMarkdownConformanceTests {
    static func note(_ v: JSValue) -> Note {
        func s(_ k: String) -> String? { v[k]?.optionalString }
        return Note(id: s("id")!, type: s("type")!, title: s("title") ?? "", content: s("content") ?? "", verseRef: s("verseRef"),
                    color: s("color") ?? "blue", icon: s("icon"), status: s("status"),
                    createdAt: Int64(v["createdAt"]!.numberValue!), updatedAt: Int64(v["updatedAt"]!.numberValue!),
                    tags: v["tags"]?.array.map(\.str) ?? [], importedAt: nil, folderId: s("folderId"), textId: "kjva",
                    idiomTerm: nil, idiomMeaning: nil, idiomAliases: nil, idiomAutoVariants: false, idiomData: nil, deletedAt: nil,
                    pinned: false, aiExcluded: v["aiExcluded"]?.boolValue ?? false)
    }

    @Test func export() throws {
        let g = try Golden.load("note-markdown")
        let notes = g.arr("notes"), exported = g.arr("exported")
        #expect(notes.count == exported.count && notes.count >= 10)
        for (i, n) in notes.enumerated() { #expect(NoteMarkdownFile.markdown(for: Self.note(n)) == exported[i].str, "note \(i)") }
    }

    @Test func parse() throws {
        let g = try Golden.load("note-markdown")
        for (i, t) in g.arr("exported").enumerated() {
            #expect(NoteMarkdownFile.parse(t.str).jsValue == g.arr("roundTrip")[i], "round trip \(i)")
        }
        for (i, c) in g.arr("parsed").enumerated() {
            #expect(NoteMarkdownFile.parse(c["input"]!.str, fallbackTitle: "Fallback").jsValue == c["output"]!, "file \(i)")
        }
    }

    @Test func fileNames() throws {
        let g = try Golden.load("note-markdown")
        let extra: [(String, String)] = [("  a/b\\c:d*e?f\"g<h>i|j  ", "abcdef123456"), ("|||", "zz"), (String(repeating: "é", count: 100), "long"), ("a\u{2003}\u{3000}b\n\tc", "ws")]
        let inputs = g.arr("notes").map { ($0["title"]?.str ?? "", $0["id"]!.str) } + extra
        #expect(inputs.map { NoteMarkdownFile.fileName(title: $0.0, id: $0.1) } == g.arr("names").map(\.str))
    }

    @Test func isoDates() {
        #expect(JSDate.isoString(0) == "1970-01-01T00:00:00.000Z")
        #expect(JSDate.isoString(-1) == "1969-12-31T23:59:59.999Z")
        #expect(JSDate.isoString(951_782_400_999) == "2000-02-29T00:00:00.999Z")
        #expect(JSDate.isoString(253_402_300_800_000) == "+010000-01-01T00:00:00.000Z")
    }
}

@Suite("note markdown import") struct NoteImportTests {
    @Test func importCreatesThenUpdatesByBereanId() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let w = NotesService(db: db)
        guard case .created(let id) = try w.importMarkdown("# Sabbath\n\nRemember the sabbath day.", fileName: "sabbath.MD") else { Issue.record("expected create"); return }
        let n = try w.one(id)!
        #expect(n.title == "Sabbath" && n.content == "Remember the sabbath day." && n.type == "general")
        let file = NoteMarkdownFile.markdown(for: n).replacingOccurrences(of: "Remember the sabbath day.", with: "Keep it holy.")
            .replacingOccurrences(of: "---\n\n", with: "ai_excluded: true\n---\n\n")
        #expect(try w.importMarkdown(file, fileName: "x.md") == .updated(id))
        let u = try w.one(id)!
        #expect(u.content == "Keep it holy." && u.aiExcluded)
        try w.delete(id)
        guard case .created(let other) = try w.importMarkdown(file, fileName: "x.md") else { Issue.record("trashed note must not be updated"); return }
        #expect(other != id)
        guard case .created(let plain) = try w.importMarkdown("", fileName: "Empty file.markdown") else { return }
        #expect(try w.one(plain)!.title == "Empty file")
    }
}

@Suite("verse tags golden") struct VerseTagsConformanceTests {
    static func ranges(_ v: JSValue) -> [TagRange] { v.array.compactMap(TagRange.init) }
    static func verses(_ list: [TaggedVerse]) -> JSValue {
        .array(list.map { var o = JSObject(); o["bookId"] = js($0.bookId); o["chapter"] = .number(Double($0.chapter)); o["verse"] = .number(Double($0.verse)); return .object(o) })
    }
    static func summary(_ l: [VerseTagSummary]) -> JSValue {
        .array(l.map { t in
            var o = JSObject()
            o["id"] = js(t.id); o["name"] = js(t.name); o["color"] = t.color.map(js) ?? .null; o["createdAt"] = .number(Double(t.createdAt))
            o["colorSlot"] = t.colorSlot.map { .number(Double($0)) } ?? .null; o["graphX"] = t.graphX.map { .number($0) } ?? .null
            o["graphY"] = t.graphY.map { .number($0) } ?? .null; o["graphPinned"] = .bool(t.graphPinned)
            o["memberCount"] = .number(Double(t.memberCount)); o["verseCount"] = .number(Double(t.verseCount)); o["chapterCount"] = .number(Double(t.chapterCount))
            return .object(o)
        })
    }
    static func lite(_ t: TagLite) -> JSValue {
        var o = JSObject(); o["id"] = js(t.id); o["name"] = js(t.name); o["color"] = t.color.map(js) ?? .null; o["colorSlot"] = t.colorSlot.map { .number(Double($0)) } ?? .null; return .object(o)
    }
    static func chapter(_ r: (verseTags: [Int: [TagLite]], chapterTags: [TagLite])) -> JSValue {
        var vt = JSObject()
        for k in r.verseTags.keys.sorted() { vt[String(k)] = .array(r.verseTags[k]!.map(lite)) }
        var o = JSObject(); o["verseTags"] = .object(vt); o["chapterTags"] = .array(r.chapterTags.map(lite)); return .object(o)
    }
    static func members(_ l: [TagMemberDetail]) -> JSValue {
        .array(l.map { m in
            var o = JSObject()
            o["memberId"] = js(m.memberId); o["tagId"] = js(m.tagId); o["tagName"] = js(m.tagName); o["tagColor"] = m.tagColor.map(js) ?? .null
            o["tagColorSlot"] = m.tagColorSlot.map { .number(Double($0)) } ?? .null; o["kind"] = js(m.kind); o["label"] = js(m.label); o["ranges"] = m.ranges
            o["verses"] = verses(m.verses)
            o["wholeChapters"] = .array(m.wholeChapters.map { var w = JSObject(); w["bookId"] = js($0.bookId); w["chapter"] = .number(Double($0.chapter)); return .object(w) })
            return .object(o)
        })
    }
    static func del(_ r: TagDeleteResult) -> JSValue {
        var o = JSObject()
        switch r {
        case .deleted(let l): o["deleted"] = .bool(true); o["list"] = summary(l)
        case .blocked(let n, let name): o["deleted"] = .bool(false); o["blocked"] = .bool(true); o["noteRefCount"] = .number(Double(n)); o["name"] = js(name)
        case .notFound: o["deleted"] = .bool(false); o["notFound"] = .bool(true)
        }
        return .object(o)
    }

    @Test func expand() throws {
        let g = try Golden.load("verse-tags")
        for (i, c) in g.arr("expandCases").enumerated() { #expect(Self.verses(VerseTagsService.expand(Self.ranges(c))) == g.arr("expanded")[i], "case \(i)") }
    }

    @Test func script() throws {
        let g = try Golden.load("verse-tags")
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try db.exec("PRAGMA foreign_keys = ON")   // as UserDatabase and the TS test adapter (members cascade on tag delete)
        try Migrator.migrate(db)
        let clock = FakeClock(); clock.t = 70_000
        let ids = FakeClock(); ids.t = 0
        let log = EventLog()
        let svc = VerseTagsService(db: db, now: { clock.t }, uuid: { ids.t += 1; return "t\(ids.t)" }, pick: { _ in 0 },
                                   onChange: { e, id, op in log.items.append(DataChange(entity: e, id: id ?? "", op: op)) })
        var steps: [JSValue] = []
        func r(_ b: String, _ c: Double, _ s: Double, _ e: Double) -> TagRange { TagRange(bookId: b, chapter: c, spans: [(s, e)]) }
        steps.append(Self.summary(try svc.create("Sabbath")))
        clock.t += 10; steps.append(Self.summary(try svc.create("sabbath")))
        clock.t += 10; steps.append(Self.summary(try svc.create("Feasts", color: "#ff0000")))
        clock.t += 10; steps.append(Self.summary(try svc.addMembers(tagIds: ["t1"], newTagNames: ["Covenant", "Feasts"], ranges: [r("EXO", 20, 8, 11)], label: "Exodus 20:8-11")))
        clock.t += 10; steps.append(Self.summary(try svc.addMembers(tagIds: ["t1"], ranges: [TagRange(bookId: "GEN", chapter: 2, whole: true)], label: "Genesis 2", kind: "chapter")))
        clock.t += 10; steps.append(Self.summary(try svc.rename("t3", to: "Appointed Times")))
        steps.append(Self.summary(try svc.setColor("t1", "#00aa00")))
        steps.append(Self.summary(try svc.setColorSlot("t1", 15)))
        steps.append(Self.summary(try svc.reorder(["t3", "t1"])))
        steps.append(Self.chapter(try svc.forChapter("EXO", 20))); steps.append(Self.chapter(try svc.forChapter("GEN", 2))); steps.append(Self.chapter(try svc.forChapter("JHN", 3)))
        steps.append(Self.members(try svc.members(["t1", "t3"]))); steps.append(Self.members(try svc.members([])))
        let first = try db.query("SELECT id FROM verse_tag_members WHERE label = 'Exodus 20:8-11' AND tag_id = 't1'").first!["id"]!.string!
        clock.t += 10; steps.append(Self.summary(try svc.updateMemberRanges(first, ranges: [r("EXO", 20, 8, 8)], label: "Exodus 20:8")))
        steps.append(Self.summary(try svc.updateMemberRanges(first, ranges: [TagRange(bookId: "EXO", chapter: 20, whole: true)], label: "Exodus 20", kind: "chapter")))
        steps.append(Self.summary(try svc.updateMemberRanges("nope", ranges: [], label: "x")))
        steps.append(Self.summary(try svc.merge("t4", into: "t1")))
        try db.run("INSERT INTO notes (id, type, title, content, created_at, updated_at) VALUES ('n1', 'general', 'x', 'see #Appointed Times', 1, 1)")
        steps.append(Self.del(try svc.delete("t3"))); steps.append(Self.del(try svc.delete("t3", force: true))); steps.append(Self.del(try svc.delete("missing")))
        steps.append(Self.summary(try svc.removeMember(first)))
        let want = g.arr("steps")
        #expect(steps.count == want.count)
        for (i, s) in steps.enumerated() where i < want.count { #expect(s == want[i], "step \(i)") }
        #expect(log.items.map { "\($0.entity)/\($0.id)/\($0.op)" } == g.arr("events").map { "\($0["entity"]!.str)/\($0["id"]?.optionalString ?? "")/\($0["op"]!.str)" })
        let tables = g["tables"]!.object
        for t in ["verse_tags", "verse_tag_members", "verse_tag_verse", "tag_edges"] {
            #expect(rowsJSON(try db.query("SELECT * FROM \(t) ORDER BY rowid")) == tables[t]!, "table \(t)")
        }
    }
}

@Suite("markdown live preview spans") struct MarkdownLiveSpansTests {
    @Test func inlineCodeWithBacktickRuns() {
        let markdown = "```a``b```"
        let spans = MarkdownLiveSpans.spans(markdown)
        #expect(spans.contains { $0.kind == .code && $0.range == NSRange(location: 3, length: 4) })
        #expect(!spans.contains { $0.kind == .codeBlock })
        #expect(plain(markdown) == "a``b")
        #expect(MarkdownLiveSpans.spans("```swift\ntext\n```").contains { $0.kind == .codeBlock })
    }

    func plain(_ s: String) -> String { MarkdownLiveSpans.plainText(s) }

    @Test func inlineMarkupIsHidden() {
        #expect(plain("A **bold** and *italic* and ~~gone~~ and ==hi== word") == "A bold and italic and gone and hi word")
        #expect(plain("<u>under</u> <mark class=\"hl-red\">red</mark> `code *not italic*`") == "under red code *not italic*")
        #expect(plain("See [Exodus](https://x.y/z) and [[Gen 1:1]] and [[Note title|alias]]") == "See Exodus and Gen 1:1 and alias")
        #expect(plain("**bold with *italic* inside**") == "bold with italic inside")
        #expect(plain("2 * 3 * 4 and snake_case_name") == "2 * 3 * 4 and snake_case_name")
    }

    @Test func blocks() {
        #expect(plain("## Heading\nBody") == "Heading\nBody")
        #expect(plain("- one\n- two\n  - nested") == "• one\n• two\n  • nested")
        #expect(plain("1. first\n2. second") == "1. first\n2. second")
        #expect(plain("- [ ] todo\n- [x] done") == "• □ todo\n• ☑ done")
        #expect(plain("> quoted **text**") == "quoted text")
        #expect(plain("> [!note] Remember") == "Note: Remember")
        #expect(plain("![Diagram|w300](data:image/png;base64,AAAA)") == "Diagram")
    }

    @Test func structuresKeptButHidden() {
        let md = "<!-- berean:columns -->\n<!-- berean:col -->\nLeft\n<!-- /berean:col -->\n<!-- /berean:columns -->"
        #expect(plain(md).trimmingCharacters(in: .whitespacesAndNewlines) == "Left")
        let spans = MarkdownLiveSpans.spans(md)
        #expect(spans.filter { $0.kind == .structure }.count == 4)
    }

    @Test func codeFenceContentsAreLiteral() {
        let md = "```swift\nlet x = **y**\n```"
        let spans = MarkdownLiveSpans.spans(md)
        #expect(!spans.contains { $0.kind == .bold })
        #expect(spans.filter { $0.kind == .codeBlock }.count == 3)
    }

    @Test func tables() {
        let spans = MarkdownLiveSpans.spans("| a | b |\n| --- | :---: |\n| 1 | 2 |")
        #expect(spans.filter { $0.kind == .tableRow }.count == 2)
        #expect(spans.filter { $0.kind == .tableRule }.count == 1)
    }

    @Test func detectsIPhoneTableSeparatorsWithoutConsumingEmDashCells() {
        let recovered = "| Topic | Verse |\n| — | — |\n| Prayer | Romans 8:1 |"
        let canonical = "| Topic | Verse |\n| --- | --- |\n| — | — |\n| Prayer | Romans 8:1 |"
        let standalone = "| Topic | Verse |\n| — | — |"
        for markdown in [recovered, canonical] {
            let spans = MarkdownLiveSpans.spans(markdown)
            #expect(spans.filter { $0.kind == .tableHeader }.count == 1)
            #expect(spans.filter { $0.kind == .tableRule }.count == 1)
        }
        #expect(!MarkdownLiveSpans.spans(standalone).contains { $0.kind == .tableHeader })
        let canonicalRule = MarkdownLiveSpans.spans(canonical).first { $0.kind == .tableRule }
        #expect(canonicalRule.map { (canonical as NSString).substring(with: $0.range) } == "| --- | --- |")
    }

    @Test func tableEscapeMarkersAreHiddenOnlyInRecognizedTables() {
        let markdown = #"""
        | Name | A\|B |
        | --- | --- |
        | 📝 | `C\|D` |

        Outside \| remains unchanged.
        """#
        let plainText = plain(markdown)
        #expect(plainText.contains("| Name | A|B |"))
        #expect(plainText.contains("| 📝 | C|D |"))
        #expect(plainText.contains(#"Outside \| remains unchanged."#))
        let escaped = #"| X\\\|Y | Z |"# as NSString
        let cells = MarkdownLiveSpans.tableCells(in: escaped, range: NSRange(location: 0, length: escaped.length))
        #expect(cells.count == 2)
    }

    @Test func tableHeaderRequiresMatchingAdjacentSeparator() {
        let markdown = "| 📝 | a\\|b |\r\n| :--- | ---: |\r\n| one | two |\r\n\r\n| malformed | row |\r\n| --- |"
        let source = markdown as NSString
        let headers = MarkdownLiveSpans.spans(markdown).filter { $0.kind == .tableHeader }
        #expect(headers.map { source.substring(with: $0.range) } == ["| 📝 | a\\|b |"])
    }

    @Test func rangesStayInsideTheString() throws {
        let g = try Golden.load("note-markdown")
        for n in g.arr("notes") {
            let s = n["content"]?.str ?? ""
            let len = (s as NSString).length
            for sp in MarkdownLiveSpans.spans(s) { #expect(sp.range.location >= 0 && NSMaxRange(sp.range) <= len, "\(s)") }
        }
    }
}

@Suite("note folders and trash") struct NoteFolderTrashTests {
    @Test func folderOperations() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try db.exec("PRAGMA foreign_keys = ON")
        try Migrator.migrate(db)
        let w = NotesService(db: db)
        let a = try w.createFolder("A"), b = try w.createFolder("B", parentId: a), c = try w.createFolder("C", parentId: b)
        #expect(try w.setFolderParent(a, c) == false)            // cycle refused
        let n1 = try w.create(.init(title: "in B", content: "x", folderId: b)).note.id
        let n2 = try w.create(.init(title: "in C", content: "y", folderId: c)).note.id
        try w.deleteFolder(b)                                       // C moves up to A, n1 to root
        #expect(try w.one(n1)!.folderId == nil)
        #expect(try w.folders().first { $0.id == c }?.parentId == a)
        let trashed = try w.deleteFolderDeep(a)                    // A and C removed, n2 trashed
        #expect(trashed == [n2])
        #expect(try w.folders().isEmpty)
        #expect(try w.trash().map(\.id) == [n2])
        #expect(try w.purgeTrashItem(n1) == false)                 // not in trash
        try w.delete(n1)
        #expect(try w.emptyTrash().sorted() == [n1, n2].sorted())
        #expect(try w.trash().isEmpty && w.one(n1) == nil)
    }

    @Test func systemFolders() {
        func n(_ type: String, _ title: String, ref: String? = nil, tags: [String] = []) -> Note {
            Note(id: "x", type: type, title: title, content: "", verseRef: ref, color: "blue", icon: nil, status: nil, createdAt: 0, updatedAt: 0, tags: tags,
                 importedAt: nil, folderId: nil, textId: "kjva", idiomTerm: nil, idiomMeaning: nil, idiomAliases: nil, idiomAutoVariants: false, idiomData: nil,
                 deletedAt: nil, pinned: false, aiExcluded: false)
        }
        #expect(NotesService.systemFolder(n("daily", "Daily — 2026-11-12")) == "daily")
        #expect(NotesService.systemFolder(n("general", "Daily — 2026-01-01")) == "daily")
        #expect(NotesService.systemFolder(n("verse", "x", ref: "JHN.3.16")) == "verse")
        #expect(NotesService.systemFolder(n("general", "x", tags: ["esword"])) == "esword")
        #expect(NotesService.systemFolder(n("general", "Topic")) == nil)
    }
}

@Suite("navigation history") struct HistoryServiceTests {
    @Test func distinctAdvancedSearchesCanShareALegacyQuery() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let history = HistoryService(db: db)
        let first = HistoryEntry(id: "a", type: "search", title: "grace", timestamp: 1, query: "grace")
        var second = first
        second.id = "b"
        second.timestamp = 2
        #expect(try history.add(first))
        #expect(try history.add(second, deduplicate: false))
        #expect(try history.all().map(\.id) == ["b", "a"])
    }

    @Test func addDedupPageDeleteClear() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let h = HistoryService(db: db)
        func e(_ id: String, _ ts: Int64, ch: Int = 3) -> HistoryEntry { HistoryEntry(id: id, type: "bible", title: "John \(ch)", timestamp: ts, bookId: "JHN", chapter: ch) }
        #expect(try h.add(e("a", 1_000)))
        #expect(try h.add(e("b", 1_000 + 60_000)) == false)            // same place within 5 minutes
        #expect(try h.add(e("c", 1_000 + 6 * 60_000)))                  // same place later
        #expect(try h.add(e("d", 1_000 + 7 * 60_000, ch: 4)))
        #expect(try h.all().map(\.id) == ["d", "c", "a"])
        #expect(try h.page(before: 1_000 + 6 * 60_000).map(\.id) == ["a"])
        _ = try h.add(HistoryEntry(id: "s", type: "search", title: "\"grace\"", timestamp: 9_999_999, query: "grace"), maxEntries: 2)
        #expect(try h.all().map(\.id) == ["s", "d"])                   // capped to 2
        try h.delete("s")
        #expect(try h.all().map(\.id) == ["d"])
        try h.clear()
        #expect(try h.all().isEmpty)
    }
}


@Suite("note version restore safety") struct NoteVersionRestoreSafetyTests {
    @Test func reviewedWritesRejectSameTimestampChangesAndTamperedVersions() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let service = NotesService(db: db, now: { 1_700_000_000_000 })
        let baseline = try service.create(.init(title: "Study", content: "Café")).note
        try service.createVersion(noteId: baseline.id, title: "Study", content: "Earlier")
        let target = try #require(try service.versions(of: baseline.id).first)
        // Same timestamp and canonically equal in Swift, different document bytes.
        let edit = "Cafe\u{301}"
        try db.run("UPDATE notes SET content = ? WHERE id = ?", [.text(edit), .text(baseline.id)])
        #expect(throws: NoteVersionWriteError.noteChanged) {
            try service.createVersion(ifUnchanged: baseline)
        }
        #expect(throws: NoteVersionWriteError.noteChanged) {
            try service.restoreVersion(target, ifUnchanged: baseline)
        }
        let current = try #require(try service.one(baseline.id))
        try db.run("UPDATE note_versions SET content = 'Other' WHERE id = ?", [.text(target.id)])
        #expect(throws: NoteVersionWriteError.targetChanged) {
            try service.restoreVersion(target, ifUnchanged: current)
        }
        #expect(try service.one(baseline.id)?.content.utf8.elementsEqual(edit.utf8) == true)
        #expect(try service.versions(of: baseline.id).count == 1)
    }

    @Test func reviewedRestoreRequiresRecoverableCopyAndPreservesTitle() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let service = NotesService(db: db)
        let baseline = try service.create(.init(title: "Study", content: "My edits")).note
        try service.createVersion(noteId: baseline.id, title: "Old title", content: "Earlier")
        let target = try #require(try service.versions(of: baseline.id).first)
        try db.exec("""
            CREATE TRIGGER drop_copy AFTER INSERT ON note_versions WHEN NEW.kind = 'pre-restore'
            BEGIN DELETE FROM note_versions WHERE id = NEW.id; END;
            """)
        #expect(throws: NoteVersionWriteError.copyNotRetained) {
            try service.restoreVersion(target, ifUnchanged: baseline)
        }
        #expect(try service.one(baseline.id) == baseline)
        #expect(try service.versions(of: baseline.id) == [target])
        try db.exec("DROP TRIGGER drop_copy")
        #expect(try service.restoreVersion(target, ifUnchanged: baseline) == .restored(content: "Earlier"))
        let restored = try #require(try service.one(baseline.id))
        #expect(restored.title == baseline.title)
        let copy = try #require(try service.versions(of: baseline.id).first { $0.kind == "pre-restore" })
        #expect(try service.restoreVersion(copy, ifUnchanged: restored) == .restored(content: baseline.content))
    }

    @Test func rejectsForeignVersionsAndRollsBackFailedRestore() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let service = NotesService(db: db)
        let note = try service.create(.init(title: "First", content: "Original")).note
        let other = try service.create(.init(title: "Second", content: "Unrelated")).note
        try service.createVersion(noteId: note.id, title: note.title, content: "Older text")
        let version = try #require(try service.versions(of: note.id).first)
        #expect(try service.restoreVersion(noteId: other.id, versionId: version.id) == .versionNotFound)
        #expect(try service.one(other.id)?.content == "Unrelated")
        #expect(try service.versions(of: other.id).isEmpty)

        try db.exec("""
            CREATE TRIGGER reject_restore BEFORE UPDATE OF content ON notes
            BEGIN SELECT RAISE(ABORT, 'test restore failure'); END;
            """)
        #expect(throws: (any Error).self) {
            try service.restoreVersion(noteId: note.id, versionId: version.id)
        }
        #expect(try service.one(note.id)?.content == "Original")
        #expect(try service.versions(of: note.id).map(\.id) == [version.id])

        try db.exec("DROP TRIGGER reject_restore")
        #expect(try service.restoreVersion(noteId: note.id, versionId: version.id) == .restored(content: "Older text"))
        #expect(try service.versions(of: note.id).first(where: { $0.kind == "pre-restore" })?.content == "Original")
    }
}

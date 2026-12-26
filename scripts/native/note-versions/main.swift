import Foundation
import BereanNotes
import BereanSQLite
import BereanStore

func mustReject(_ action: () throws -> Void) {
    do { try action(); fatalError("A guarded write unexpectedly succeeded") }
    catch {}
}

let oldTable = "| Source | Text |\n| --- | --- |\n| [Genesis 1][ref] | ==Light== |"
let newTable = "| Source | Text |\n| --- | --- |\n| [Genesis 1][ref] | **Light** |"
let definition = "[ref]: https://example.org"
let oldCode = "````swift\nfirst\n\n```\nsecond\n````"
let newCode = oldCode.replacingOccurrences(of: "second", with: "last")
let before = ["# Creation", oldTable, "Keep this", oldCode, "שָׁלוֹם 👩🏽‍💻", definition].joined(separator: "\n\n")
let after = ["# Creation", newTable, "Keep this", newCode, "שָׁלוֹם 👩🏽‍💻", definition].joined(separator: "\n\n")
let preview = NoteRevisionDisplay(current: before, saved: after)
guard case .changes(let edits) = preview.difference else { fatalError("Missing comparison") }
precondition(edits.count == 2)
precondition(edits[0].current.contains("| --- | --- |") && edits[0].saved.contains("**Light**"))
precondition(!edits[0].saved.contains("[ref]") && edits[0].saved.contains("example.org"))
precondition(edits[1].current == oldCode && edits[1].saved == newCode)
precondition(NoteRevisionDisplay(current: before, saved: before).difference == .identical)
precondition(NoteRevisionDisplay(current: "line\n", saved: "line\r\n").difference == .presentationOnly)
precondition(NoteRevisionDisplay(current: "A", saved: "").difference == .changes([.init(current: "A", saved: "")]))
precondition(NoteRevisionDisplay(current: "", saved: "B").difference == .changes([.init(current: "", saved: "B")]))
precondition(NoteRevisionDisplay(current: "a\n\nb\n\nb", saved: "a\n\nb").difference == .changes([.init(current: "b", saved: "")]))
precondition(NoteRevisionDisplay(current: String(repeating: "a\n\n", count: 600), saved: before).difference == .large)
let image = "![Map|w300](data:image/png;base64," + String(repeating: "AA==", count: 300_000) + ")"
let imageNote = "שָׁלוֹם\n\n" + image + "\n\n**Following text**"
let capped = NoteRevisionDisplay(current: before, saved: imageNote)
precondition(capped.omittedImages && !capped.saved.contains("base64") && capped.saved.contains("Map"))
precondition(capped.saved.hasSuffix("**Following text**") && NoteRevisionDisplay.excerptSource(image) == nil)
let smallImage = "![Thumbnail](data:image/png;base64," + String(repeating: "AA==", count: 7000) + ")"
let gallery = NoteRevisionDisplay(current: "", saved: String(repeating: smallImage + "\n", count: 4))
precondition(gallery.omittedImages && !gallery.saved.contains("base64"))
precondition(NoteRevisionDisplay.excerptSource(String(repeating: "Simple prose ", count: 300))?.count == 200)

// Use real migrations and service transactions in memory, including millisecond ties.
let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
try Migrator.migrate(db)
let notes = NotesService(db: db, now: { 1_779_000_000_000 })
let current = try notes.create(.init(type: "idiom", title: "Current title", content: before, tags: ["source"],
                                    textId: "lxx", idiomTerm: "Creation", idiomMeaning: "Beginning",
                                    idiomAliases: ["Origins"], idiomAutoVariants: true), pinned: true).note
let baseline = try NoteRevisionReview(current)
let other = try notes.create(.init(title: "Another", content: "Other")).note
try notes.createVersion(noteId: other.id, title: other.title, content: after)
let unrelated = try notes.versions(of: other.id)[0]
try notes.createVersion(noteId: current.id, title: "Old title", content: after)
let target = try notes.versions(of: current.id)[0]
try notes.createVersion(noteId: current.id, title: "Title only changed", content: before)
let history = try notes.versions(of: current.id)
let ordered = NoteRevisionReview.ordered(history)
precondition(ordered.count == 2 && ordered == NoteRevisionReview.ordered(history.reversed()))
precondition(history[0].createdAt == history[1].createdAt)
func restore(_ version: NoteVersion, pending: Bool = false) throws -> String {
    try baseline.restore(version, in: notes, editorTitle: current.title, editorBody: current.content, pendingDraft: pending)
}
mustReject { _ = try restore(unrelated) }
mustReject { _ = try restore(history.first { $0.content == before }!) }
mustReject { _ = try restore(target, pending: true) }
mustReject { _ = try baseline.save(in: notes, editorTitle: current.title, editorBody: "Unsaved", pendingDraft: false) }
var stale = target
stale.content += "changed"
mustReject { _ = try restore(stale) }

// A failed safety copy, manual save or note write may not appear successful.
try db.exec("CREATE TRIGGER reject_version BEFORE INSERT ON note_versions BEGIN SELECT RAISE(ABORT, 'fixture'); END")
mustReject { _ = try restore(target) }
let otherReview = try NoteRevisionReview(other)
mustReject { _ = try otherReview.save(in: notes, editorTitle: other.title, editorBody: other.content, pendingDraft: false) }
try db.exec("DROP TRIGGER reject_version")
try db.exec("CREATE TRIGGER reject_restore BEFORE UPDATE OF content ON notes BEGIN SELECT RAISE(ABORT, 'fixture'); END")
mustReject { _ = try restore(target) }
try db.exec("DROP TRIGGER reject_restore")
let unchanged = try notes.one(current.id)
let unchangedHistory = try notes.versions(of: current.id)
precondition(unchanged == current && unchangedHistory == history)
let restored = try restore(target)
let restoredNote = try notes.one(current.id)!
let versions = try notes.versions(of: current.id)
let copy = baseline.recovery(in: versions, excluding: Set(history.map(\.id)))!
precondition(restored.utf8.elementsEqual(after.utf8) && copy.content.utf8.elementsEqual(before.utf8))
precondition(restoredNote.title == current.title && restoredNote.tags == current.tags && restoredNote.pinned)
precondition(restoredNote.textId == "lxx" && NoteIdiomFields(note: restoredNote) == NoteIdiomFields(note: current))
mustReject { _ = try restore(target) }
let next = try NoteRevisionReview(restoredNote)
mustReject { _ = try next.restore(target, in: notes, editorTitle: current.title, editorBody: after, pendingDraft: false) }
let undone = try next.restore(copy, in: notes, editorTitle: current.title, editorBody: after, pendingDraft: false)
precondition(undone.utf8.elementsEqual(before.utf8))
let afterUndo = try notes.versions(of: current.id)
precondition(afterUndo.contains { $0.kind == "pre-restore" && $0.content.utf8.elementsEqual(after.utf8) })
_ = try notes.update(current.id, .init(content: imageNote))
mustReject { _ = try restore(target) }
let withImage = try NoteRevisionReview(notes.one(current.id))
let result = try withImage.save(in: notes, editorTitle: current.title, editorBody: imageNote, pendingDraft: false)
guard case .created(let manualID) = result else { fatalError("Manual version missing") }
let savedImage = try notes.versions(of: current.id).first { $0.id == manualID }!
precondition(savedImage.content.utf8.elementsEqual(imageNote.utf8))
try notes.delete(current.id)
mustReject { _ = try withImage.restore(target, in: notes, editorTitle: current.title, editorBody: imageNote, pendingDraft: false) }

// Swift treats these two spellings as equal. The service would consequently
// skip the safety copy, so the review must refuse to overwrite either spelling.
let unicode = try notes.create(.init(title: "Unicode", content: "Cafe\u{301}")).note
let unicodeReview = try NoteRevisionReview(unicode)
try notes.createVersion(noteId: unicode.id, title: unicode.title, content: "Caf\u{e9}")
let equivalent = try notes.versions(of: unicode.id)[0]
mustReject {
    _ = try unicodeReview.restore(equivalent, in: notes, editorTitle: unicode.title,
                                  editorBody: unicode.content, pendingDraft: false)
}
let unchangedSpelling = try notes.one(unicode.id)!.content
precondition(unchangedSpelling.utf8.elementsEqual("Cafe\u{301}".utf8))

// A misdated archive can immediately prune a new recovery copy at the cap.
let future = NotesService(db: db, now: { 4_102_444_800_000 })
let full = try future.create(.init(title: "Archive", content: "Retain me")).note
for index in 0..<50 {
    try future.createVersion(noteId: full.id, title: full.title, content: String(index), kind: "manual")
}
let atLimit = try notes.versions(of: full.id)
let fullReview = try NoteRevisionReview(full)
mustReject {
    _ = try fullReview.restore(atLimit[0], in: notes, editorTitle: full.title, editorBody: full.content, pendingDraft: false)
}
let stillFull = try notes.versions(of: full.id)
let untouched = try notes.one(full.id)
precondition(stillFull == atLimit && untouched == full)
print("Revision comparison, attachment bounds, stale and failed writes, body-only restore and undo verified")

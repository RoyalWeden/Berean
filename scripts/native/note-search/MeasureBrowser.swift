// Invoked only by check.py --measure-browser. Each read runs in a separate
// process beside the same synthetic database. Never open an app library.
import Foundation
import Darwin
import BereanNotes
import BereanStore
import BereanSQLite

private func footprintKiB() -> Int {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<natural_t>.size)
    let status = withUnsafeMutablePointer(to: &info) { p in
        p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    precondition(status == KERN_SUCCESS)
    return Int(info.phys_footprint) / 1024
}

private func seed(_ file: URL) throws {
    precondition(!FileManager.default.fileExists(atPath: file.path))
    let db = try SQLiteConnection(readWritePath: file.path, create: true)
    try Migrator.migrate(db)
    let paragraph = String(repeating: "A word in the beginning. ", count: 2600)
    try db.exec("BEGIN")
    for i in 1...2000 {
        try db.run("""
            INSERT INTO notes(id, title, content, created_at, updated_at, deleted_at)
            VALUES(?, ?, ?, ?, ?, ?)
            """, [.text("row-\(i)"), .text("Note \(i)"),
                  .text("**A line.**\n" + paragraph + "\nLook for the garden in \(i)."),
                  .integer(1), .integer(Int64(10000 - i)), i % 10 == 0 ? .integer(30000) : .null])
    }
    try db.exec("COMMIT")
}

private func measure<Snapshot>(_ read: () throws -> Snapshot, verify: (Snapshot) -> Int) rethrows {
    let before = footprintKiB()
    let start = ContinuousClock.now
    let snapshot = try read()
    let elapsed = (ContinuousClock.now - start).components
    let ms = Int(elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000)
    let growth = footprintKiB() - before
    let retainedBytes = verify(snapshot)
    print("\(ms) \(growth) \(retainedBytes)")
    withExtendedLifetime(snapshot) {}
}

let folder = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
precondition(folder.lastPathComponent.hasPrefix("berean-note-search-"))
let path = folder.appendingPathComponent("generated-browse.sqlite")
let mode = CommandLine.arguments[1]
if mode == "seed" {
    try seed(path)
} else {
    let service = NotesService(db: try SQLiteConnection(readOnlyPath: path.path))
    switch mode {
    case "full":
        try measure({ try service.browseSnapshot() }) { state in
            precondition(state.notes.count == 1800 && state.trash.count == 200 && state.notes.first?.id == "row-1")
            return state.notes.reduce(0) { $0 + $1.content.utf8.count } + state.trash.reduce(0) { $0 + $1.content.utf8.count }
        }
    case "list":
        try measure({ try service.noteList() }) { state in
            precondition(state.notes.count == 1800 && state.trash.count == 200 && state.notes.first?.id == "row-1")
            precondition(state.notes.allSatisfy { $0.clipped && $0.lead.utf8.count <= 1024 })
            precondition(state.trash.allSatisfy { $0.lead.isEmpty })
            return state.notes.reduce(0) { $0 + $1.lead.utf8.count }
        }
    default: preconditionFailure("Unexpected read mode")
    }
}

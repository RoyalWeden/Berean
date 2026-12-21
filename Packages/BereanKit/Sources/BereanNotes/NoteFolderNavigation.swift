import Foundation
import BereanSQLite

extension NoteFolder {
    /// The browser passes its expansion state. Move menus always show the complete
    /// hierarchy, omitting the folder being moved and its entire subtree.
    public static func rows(_ folders: [NoteFolder], under parent: String? = nil,
                            expanded: Set<String>? = nil, excluding: String? = nil) -> [(NoteFolder, Int)] {
        let children = Dictionary(grouping: folders, by: \.parentId)
        var seen = Set<String>()
        if let parent { seen.insert(parent) }
        if let excluding { seen.insert(excluding) }
        var stack: [(NoteFolder, Int)] = []
        func enqueue(_ key: String?, depth: Int) {
            let ordered = (children[key] ?? []).sorted {
                let order = $0.name.localizedCaseInsensitiveCompare($1.name)
                return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
            }
            for folder in ordered.reversed() { stack.append((folder, depth)) }
        }
        var result: [(NoteFolder, Int)] = []
        enqueue(parent, depth: 0)
        while let (folder, depth) = stack.popLast() {
            guard seen.insert(folder.id).inserted else { continue }
            result.append((folder, depth))
            if expanded?.contains(folder.id) != false { enqueue(folder.id, depth: depth + 1) }
        }
        return result
    }
}

enum FolderChangeError: LocalizedError {
    case invalidHierarchy, missingNote, missingFolder
    var errorDescription: String? {
        switch self {
        case .invalidHierarchy: "This folder contains a circular reference. No notes were moved."
        case .missingNote: "A selected note is no longer available."
        case .missingFolder: "The destination folder is no longer available."
        }
    }
}

extension NotesService {
    /// A failed move must leave every note in place and publish no change notifications.
    public func moveNotes(_ ids: [String], to folder: String?) throws {
        var seen = Set<String>()
        let unique = ids.filter { seen.insert($0).inserted }
        guard !unique.isEmpty else { return }
        try tx {
            if let folder, try db.query("SELECT 1 FROM note_folders WHERE id = ?", [.text(folder)]).isEmpty {
                throw FolderChangeError.missingFolder
            }
            for id in unique {
                let change = try db.run("UPDATE notes SET folder_id = ? WHERE id = ? AND deleted_at IS NULL",
                                        [Self.t(folder), .text(id)])
                guard change.changes == 1 else { throw FolderChangeError.missingNote }
            }
        }
        for id in unique { onChange("note", id, "upsert") }
    }
}

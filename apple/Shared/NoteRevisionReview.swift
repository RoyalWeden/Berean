import Foundation
import BereanNotes

/// The note the person actually reviewed. Save and Restore always use original
/// bodies, never a truncated excerpt, a rendered projection, or the editor's old title.
struct NoteRevisionReview: Equatable {
    let id: String
    let title: String
    let body: String
    let textID: String
    let updatedAt: Int64

    enum Failure: Error, LocalizedError {
        case missing, changed, draft, unavailable, identical, clock
        var errorDescription: String? {
            switch self {
            case .missing: "This note is no longer available. Check Recently Deleted."
            case .changed: "This note changed elsewhere. Close history and review the current note before trying again."
            case .draft: "This note has unsaved changes. Save or recover the draft before changing its history."
            case .unavailable: "That version changed or is no longer available. Reload history and choose a version again."
            case .identical: "This version already matches the current text."
            case .clock: "The saved versions are dated ahead of this device. Check the date before saving a safety copy."
            }
        }
    }

    init(_ note: Note?) throws {
        guard let note, note.deletedAt == nil else { throw Failure.missing }
        id = note.id
        title = note.title
        body = note.content
        textID = note.textId
        updatedAt = note.updatedAt
    }

    func validate(in notes: NotesService, editorTitle: String, editorBody: String, pendingDraft: Bool) throws {
        guard !pendingDraft else { throw Failure.draft }
        let now = try NoteRevisionReview(notes.one(id))
        guard updatedAt == now.updatedAt, textID == now.textID,
              title.utf8.elementsEqual(now.title.utf8), body.utf8.elementsEqual(now.body.utf8),
              title.utf8.elementsEqual(editorTitle.utf8), body.utf8.elementsEqual(editorBody.utf8)
        else { throw Failure.changed }
    }

    func save(in notes: NotesService, editorTitle: String, editorBody: String, pendingDraft: Bool) throws -> NoteVersionResult {
        try validate(in: notes, editorTitle: editorTitle, editorBody: editorBody, pendingDraft: pendingDraft)
        return try notes.createVersion(noteId: id, title: title, content: body, kind: "manual")
    }

    func restore(_ target: NoteVersion, in notes: NotesService, editorTitle: String,
                 editorBody: String, pendingDraft: Bool) throws -> String {
        try validate(in: notes, editorTitle: editorTitle, editorBody: editorBody, pendingDraft: pendingDraft)
        let versions = try notes.versions(of: id)
        guard target.noteId == id, let saved = versions.first(where: { $0.id == target.id }),
              saved == target, saved.content.utf8.elementsEqual(target.content.utf8),
              saved.title.utf8.elementsEqual(target.title.utf8) else { throw Failure.unavailable }
        // The service uses canonical String equality to decide whether it needs
        // a safety copy. Never overwrite a canonically equivalent spelling.
        guard body != saved.content else { throw Failure.identical }
        // The existing retention cap could immediately prune a new safety copy
        // if 50 newer (or tied) versions already exist on a misdated device.
        if versions.count >= 50, versions[49].createdAt >= Int64(Date().timeIntervalSince1970 * 1000) {
            throw Failure.clock
        }
        switch try notes.restoreVersion(noteId: id, versionId: saved.id) {
        case .restored(let content): return content
        case .noteNotFound: throw Failure.missing
        case .versionNotFound: throw Failure.unavailable
        }
    }

    static func ordered(_ versions: [NoteVersion]) -> [NoteVersion] {
        versions.sorted { a, b in a.createdAt != b.createdAt ? a.createdAt > b.createdAt : a.id > b.id }
    }

    func recovery(in versions: [NoteVersion], excluding prior: Set<String>) -> NoteVersion? {
        versions.first {
            $0.noteId == id && $0.kind == "pre-restore" && !prior.contains($0.id)
                && $0.content.utf8.elementsEqual(body.utf8)
        }
    }
}

/// A bounded, disposable display projection. Whole blocks keep tables, reference
/// links, lists, callouts and fenced code intact for the shared rich preview.
struct NoteRevisionDisplay: Sendable {
    struct Change: Sendable, Equatable {
        let current: String
        let saved: String
        var isLong: Bool {
            current.utf8.count + saved.utf8.count > 1400 ||
                current.utf8.count(where: { $0 == 10 }) + saved.utf8.count(where: { $0 == 10 }) > 12
        }
    }
    enum Difference: Sendable, Equatable {
        case identical, presentationOnly, large
        case changes([Change])
    }
    let current: String
    let saved: String
    let difference: Difference
    let omittedImages: Bool

    init(current body: String, saved version: String) {
        let compactCurrent = Self.compactImages(body)
        let compactSaved = body == version ? compactCurrent : Self.compactImages(version)
        current = compactCurrent
        saved = compactSaved
        omittedImages = compactCurrent.utf8.count != body.utf8.count || compactSaved.utf8.count != version.utf8.count
        difference = body == version ? .identical : Self.compare(compactCurrent, compactSaved)
    }

    /// Do not parse a cut-off source URL, image, or emphasis marker as text in
    /// the version list. Use only complete lines when the note exceeds the budget.
    static func excerptSource(_ source: String) -> String? {
        if source.utf8.count <= 2048 { return source }
        let prefix = source.prefix(2048)
        if let end = prefix.lastIndex(where: \.isNewline) {
            let lines = String(prefix[..<end])
            // The link definition may be outside this list preview.
            return lines.contains("][") ? nil : lines
        }
        guard !prefix.contains(where: { "*_[]~`=<".contains($0) }) else { return nil }
        return String(prefix.prefix(200))
    }

    /// Keep large payloads out of the preview layout and Scripture matcher. The
    /// original image (including width and caption) stays in the saved version.
    private static func compactImages(_ source: String) -> String {
        guard !Task.isCancelled, source.utf8.count > 65_536, source.contains("![") else { return source }
        let images = NoteImages.find(in: source).filter { $0.source.prefix(11).lowercased() == "data:image/" }
        guard images.reduce(0, { $0 + $1.source.utf8.count }) > 65_536 else { return source }
        let output = NSMutableString(string: source)
        for image in images.reversed() {
            let caption = image.alt.isEmpty ? "Image" : "Image · " + image.alt
            output.replaceCharacters(in: image.range, with: caption)
        }
        return output as String
    }

    private static func compare(_ current: String, _ saved: String) -> Difference {
        guard current.utf8.count + saved.utf8.count <= 196_608,
              !Task.isCancelled, let old = blocks(current), let new = blocks(saved) else { return .large }
        guard old != new else { return .presentationOnly }
        let difference = new.difference(from: old)
        let deletions = Set(difference.removals.map { $0.offset })
        let additions = Set(difference.insertions.map { $0.offset })
        var i = 0, j = 0, changes: [Change] = []
        while i < old.count || j < new.count {
            let startOld = i, startNew = j
            while deletions.contains(i) { i += 1 }
            while additions.contains(j) { j += 1 }
            if startOld < i || startNew < j {
                changes.append(Change(current: old[startOld..<i].joined(separator: "\n\n"),
                                      saved: new[startNew..<j].joined(separator: "\n\n")))
            } else {
                i += 1
                j += 1
            }
        }
        return .changes(changes)
    }

    private static func blocks(_ body: String) -> [String]? {
        guard body.utf8.count(where: { $0 == 10 }) <= 2500, !Task.isCancelled else { return nil }
        let source = MarkdownLiveSpans.resolvingReferenceLinksForPreview(body)
            .replacingOccurrences(of: "\r\n", with: "\n")
        var result: [String] = [], lines: [String] = []
        var fence: NoteCodeFence?
        func finish() {
            if !lines.isEmpty { result.append(lines.joined(separator: "\n")); lines.removeAll() }
        }
        for line in source.components(separatedBy: "\n") {
            guard result.count < 384, !Task.isCancelled else { return nil }
            if let open = fence {
                lines.append(line)
                if open.closes(line) { finish(); fence = nil }
            } else if let opening = NoteCodeFence(opening: line) {
                finish()
                fence = opening
                lines.append(line)
            } else if line.allSatisfy(\.isWhitespace) {
                finish()
            } else {
                lines.append(line)
            }
        }
        finish()
        return result
    }
}

private extension CollectionDifference.Change {
    var offset: Int {
        switch self {
        case .insert(let index, _, _), .remove(let index, _, _): index
        }
    }
}

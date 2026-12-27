import Foundation

/// A command may arrive before asynchronous results. Resolving its identity
/// never needs to fetch the entire result page's note bodies.
public enum QuickNoteDetail: Sendable {
    case title
    case excerpt
    case browse
}

/// An immutable navigation destination, never a partial document for editing.
public struct QuickNoteHit: Identifiable, Equatable, Sendable {
    public let id, title, textId: String
    public let updatedAt: Int64
    public let pinned: Bool
    public let dailyDateKey: String?
    public internal(set) var preview: QuickNotePreview?
    public var displayTitle: String { title.isEmpty ? "Untitled" : title }
    public var rowTitle: String { dailyDateKey.flatMap(NotesService.dailyDisplayTitle) ?? displayTitle }

    init(_ note: Note) {
        id = note.id
        title = note.title
        textId = note.textId
        updatedAt = note.updatedAt
        pinned = note.pinned
        dailyDateKey = note.type == "daily" || note.type == "journal" || NotesService.systemFolder(note) == "daily"
            ? NotesService.dailyDateKey(note.title) : nil
    }
}

/// Bounded Markdown sources for the shared rich renderer. Preserve the
/// distinction between an idiom's meaning, explanation and other names.
public struct QuickNotePreview: Equatable, Sendable {
    public let candidates: [String]
    public let lead: String
    public let sections: [String]

    /// Complete, short, single-body rows have all the source already.
    public init(singleSource: String, terms: [String]) {
        lead = NotePreviewWindow.source(singleSource, terms: [], limit: 4096)
        let window = NotePreviewWindow.source(singleSource, terms: terms, limit: 4096)
        candidates = NotePreviewWindow.containsHit(window, terms: terms) ? [window] : []
        sections = []
    }

    public init(_ note: Note, terms: [String], browse: Bool = false) {
        let document = NotePresentationDocument(note: note)
        var sources = document.sections
        if note.type == "idiom", !terms.isEmpty {
            let names = (note.idiomAliases ?? []) + [note.idiomTerm ?? ""]
            sources += names.lazy.filter { NotePreviewWindow.containsHit($0, terms: terms) }.prefix(4)
        }
        let limit = 4_096
        var windows = [String]()
        if !terms.isEmpty {
            for source in sources where !source.isEmpty {
                let window = NotePreviewWindow.source(source, terms: terms, limit: limit)
                if NotePreviewWindow.containsHit(window, terms: terms) {
                    windows.append(window)
                }
            }
        }
        candidates = windows
        lead = NotePreviewWindow.source(NoteBrowsePreview.source(for: note), terms: [], limit: limit)

        // Only the Mac browse mode has a document preview beside the results.
        var remaining = browse ? 40_000 : 0
        sections = document.sections.compactMap { source in
            guard remaining > 0 else { return nil }
            let bounded = NotePreviewWindow.source(source, terms: [], limit: remaining)
            remaining -= bounded.unicodeScalars.count
            return bounded.isEmpty ? nil : bounded
        }
    }
}

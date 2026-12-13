import Foundation

/// Presentation source for a saved note in list, gallery, board and peek surfaces.
/// Idiom meanings are stored separately from the optional editor body by the legacy apps.
public enum NoteBrowsePreview {
    public static func source(for note: Note) -> String {
        if note.type == "idiom", let meaning = note.idiomMeaning,
           !meaning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return meaning
        }
        return note.content
    }
}

import Foundation

/// Reader-facing document parts. Keep the editor body separate so its verified
/// reference ranges remain valid; this never changes saved Markdown or vault files.
public struct NotePresentationDocument: Equatable, Sendable {
    public let preface: String?
    public let body: String

    public init(note: Note, body: String? = nil) {
        self.body = body ?? note.content
        if note.type == "idiom", let meaning = note.idiomMeaning,
           !meaning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           meaning.trimmingCharacters(in: .whitespacesAndNewlines)
                != self.body.trimmingCharacters(in: .whitespacesAndNewlines) {
            preface = meaning
        } else {
            preface = nil
        }
    }

    public var sections: [String] {
        (preface.map { [$0] } ?? []) + (body.isEmpty ? [] : [body])
    }
}

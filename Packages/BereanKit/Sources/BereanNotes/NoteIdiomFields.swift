import Foundation

/// Exact metadata owned by an idiom editor, independent of body text and unrelated note details.
/// Nil remains distinct from an empty source. Equality is byte-exact, like body draft ownership.
public struct NoteIdiomFields: Codable, Equatable, Sendable {
    public var term: String?
    public var meaning: String?
    public var aliases: [String]?
    public var automaticVariants: Bool

    public init(term: String?, meaning: String?, aliases: [String]?, automaticVariants: Bool) {
        self.term = term; self.meaning = meaning; self.aliases = aliases; self.automaticVariants = automaticVariants
    }

    public init(note: Note) {
        self.init(term: note.idiomTerm, meaning: note.idiomMeaning, aliases: note.idiomAliases,
                  automaticVariants: note.idiomAutoVariants)
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        func bytes(_ value: String?) -> Data? { value.map { Data($0.utf8) } }
        return bytes(lhs.term) == bytes(rhs.term) && bytes(lhs.meaning) == bytes(rhs.meaning)
            && lhs.aliases?.map { Data($0.utf8) } == rhs.aliases?.map { Data($0.utf8) }
            && lhs.automaticVariants == rhs.automaticVariants
    }

    /// Metadata columns use NULL for empty strings/arrays in the existing shared writer.
    public var normalizedForStorage: Self {
        .init(term: term.flatMap { $0.isEmpty ? nil : $0 },
              meaning: meaning.flatMap { $0.isEmpty ? nil : $0 },
              aliases: aliases.flatMap { $0.isEmpty ? nil : $0 }, automaticVariants: automaticVariants)
    }

    public var containsNull: Bool {
        ([term, meaning].compactMap { $0 } + (aliases ?? [])).contains { $0.contains("\0") }
    }
}

extension NoteDraftRecord {
    public var update: NotesService.Update {
        .init(title: title, content: content, idiomTerm: idiomFields.map { $0.term ?? "" },
              idiomMeaning: idiomFields.map { $0.meaning ?? "" },
              idiomAliases: idiomFields.map { $0.aliases ?? [] },
              idiomAutoVariants: idiomFields?.automaticVariants)
    }

    public func matchesSaved(_ note: Note) -> Bool {
        note.id == noteID && note.deletedAt == nil
            && title.utf8.elementsEqual(note.title.utf8) && content.utf8.elementsEqual(note.content.utf8)
            && (idiomFields == nil || (note.type == "idiom" && idiomFields?.normalizedForStorage == NoteIdiomFields(note: note)))
    }

    /// Copy every recoverable field, including an imported matching term that differs from its title.
    /// Keep raw meaning/body markup so a failed draft can be reconstructed without losing formatting.
    public var recoveryCopyText: String {
        var sections = [title]
        if let fields = idiomFields {
            sections.append("Matching term: " + (fields.term ?? ""))
            sections.append("Meaning\n" + (fields.meaning ?? ""))
            sections.append("Also matches: " + (fields.aliases ?? []).joined(separator: ", "))
            sections.append(fields.automaticVariants ? "Plurals and possessives included" : "Exact forms only")
        }
        if !content.isEmpty { sections.append(content) }
        return sections.joined(separator: "\n\n")
    }

    public var isReverted: Bool {
        title.utf8.elementsEqual(baseline.title.utf8) && content.utf8.elementsEqual(baseline.content.utf8)
            && idiomFields == baseline.idiomFields
    }
}

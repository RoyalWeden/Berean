import Foundation

/// Shared fence boundaries for live editing, automatic reference blocks and previews.
/// A shorter or different marker inside code is literal content, never a close.
public struct NoteCodeFence: Equatable, Sendable {
    public let marker: Character
    public let length: Int

    public init?(opening line: String) {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard let marker = trimmed.first, marker == "`" || marker == "~" else { return nil }
        let length = trimmed.prefix { $0 == marker }.count
        guard length >= 3, marker == "~" || !trimmed.dropFirst(length).contains(marker) else { return nil }
        self.marker = marker
        self.length = length
    }

    public func closes(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.count >= length && trimmed.allSatisfy { $0 == marker }
    }
}

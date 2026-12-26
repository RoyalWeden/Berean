import Foundation

public enum NoteTextItemLink {
    /// Whether every character in a previously offered link's UTF-16 range still points to its destination.
    public static func contains(url: URL, in storage: NSAttributedString, range: NSRange,
                                attribute: NSAttributedString.Key) -> Bool {
        guard range.location >= 0, range.location != NSNotFound, range.length > 0,
              range.location <= storage.length, range.length <= storage.length - range.location else { return false }
        var valid = true
        storage.enumerateAttribute(attribute, in: range) { value, _, stop in
            if (value as? URL) != url {
                valid = false
                stop.pointee = true
            }
        }
        return valid
    }
}

import Foundation

/// Transient recovery state, separate from whether an error alert is visible.
/// Never serialized or synced. A normal retry does not repeatedly interrupt
/// editing; an explicit failed Retry may request a fresh presentation.
public struct WorkspaceSaveRecovery: Equatable, Sendable {
    public struct Failure: Equatable, Sendable {
        public let id: UUID
        public let presentation: Int
        public let message: String
    }

    public private(set) var failure: Failure?
    private var ownedLibraryError: String?

    public init() {}

    public func ownsLibraryError(_ message: String?) -> Bool {
        ownedLibraryError != nil && message == ownedLibraryError
    }

    /// Preserve a different library error rather than replacing its diagnosis.
    public mutating func failed(message: String, libraryError: String?, presentAgain: Bool = false) -> String? {
        let previous = failure
        failure = Failure(id: previous?.id ?? UUID(),
                          presentation: (previous?.presentation ?? 0) + (presentAgain && previous != nil ? 1 : 0),
                          message: message)
        guard libraryError == nil || ownsLibraryError(libraryError) else { return libraryError }
        ownedLibraryError = message
        return message
    }

    /// Only clear the error this recovery episode owns. Unrelated errors survive.
    public mutating func succeeded(libraryError: String?) -> String? {
        let remaining = ownsLibraryError(libraryError) ? nil : libraryError
        failure = nil
        ownedLibraryError = nil
        return remaining
    }

    /// An older alert finishing dismissal must not erase a newer Retry error.
    public func dismissing(_ shown: Failure, libraryError: String?) -> String? {
        guard failure?.id == shown.id, failure?.presentation == shown.presentation,
              ownsLibraryError(libraryError) else { return libraryError }
        return nil
    }
}

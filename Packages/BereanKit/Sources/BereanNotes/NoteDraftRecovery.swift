import Foundation

/// The immutable compare-and-swap inputs from the moment an editor opened.
public struct NoteDraftBaseline: Codable, Equatable, Sendable {
    public let noteID: String
    public let updatedAt: Int64
    public let title: String
    public let content: String
    public let idiomFields: NoteIdiomFields?

    public init(noteID: String, updatedAt: Int64, title: String, content: String, idiomFields: NoteIdiomFields? = nil) {
        self.noteID = noteID
        self.updatedAt = updatedAt
        self.title = title
        self.content = content
        self.idiomFields = idiomFields
    }

    public init(note: Note) {
        self.init(noteID: note.id, updatedAt: note.updatedAt, title: note.title, content: note.content,
                  idiomFields: note.type == "idiom" ? NoteIdiomFields(note: note) : nil)
    }
}

/// One editor's local checkpoint. Every edit has a distinct revision.
public struct NoteDraftRecord: Codable, Equatable, Sendable, Identifiable {
    public static let currentFormatVersion = 2

    public let formatVersion: Int
    public let id: UUID
    public let baseline: NoteDraftBaseline
    public let title: String
    public let content: String
    public let idiomFields: NoteIdiomFields?
    public let revision: UUID
    public let updatedAt: Int64
    public var noteID: String { baseline.noteID }

    public init(id: UUID = UUID(), baseline: NoteDraftBaseline, title: String, content: String, idiomFields: NoteIdiomFields? = nil,
                revision: UUID = UUID(), updatedAt: Int64) {
        self.formatVersion = idiomFields == nil && baseline.idiomFields == nil ? 1 : Self.currentFormatVersion
        self.id = id
        self.baseline = baseline
        self.title = title
        self.content = content
        self.idiomFields = idiomFields
        self.revision = revision
        self.updatedAt = updatedAt
    }
}

/// One private, local checkpoint directory per locked native library.
public final class NoteDraftRecoveryStore: Sendable {
    public struct Issue: Equatable, Sendable, Identifiable {
        public let fileName: String
        public let reason: String
        public var id: String { fileName }
    }

    public struct Scan: Equatable, Sendable {
        public let records: [NoteDraftRecord]
        public let issues: [Issue]
    }

    private enum StoreError: LocalizedError {
        case invalidDirectory
        case invalidFile
        case unsupportedVersion(Int)
        case mismatchedID

        var errorDescription: String? {
            switch self {
            case .invalidDirectory: "The draft recovery path is not a directory."
            case .invalidFile: "The entry is not a recognized draft recovery file."
            case .unsupportedVersion(let version): "Draft recovery format version \(version) is unsupported."
            case .mismatchedID: "The draft recovery file name does not match its record."
            }
        }
    }

    private struct FormatHeader: Decodable {
        let formatVersion: Int
    }

    // The native library lock serializes processes. This lock also serializes a stale
    // revision check and its unlink with writers using other instances in this process.
    private static let lock = NSLock()
    private let directory: URL

    public init(directory: URL) throws {
        self.directory = directory
        try Self.lock.withLock {
            let manager = FileManager.default
            try manager.createDirectory(at: directory, withIntermediateDirectories: true,
                                        attributes: [.posixPermissions: 0o700])
            let attributes = try manager.attributesOfItem(atPath: directory.path)
            guard attributes[.type] as? FileAttributeType == .typeDirectory else {
                throw StoreError.invalidDirectory
            }
            try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
            #if canImport(Darwin)
            var directory = directory
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try directory.setResourceValues(values)
            #endif
        }
    }

    public func write(_ record: NoteDraftRecord) throws {
        try Self.lock.withLock {
            try validateVersion(record.formatVersion)
            let destination = fileURL(for: record.id)
            // Preserve an unreadable or future-format entry even if a caller has its UUID.
            _ = try readIfPresent(at: destination)
            let data = try JSONEncoder().encode(record)
            let temporary = directory.appendingPathComponent(".write-\(UUID().uuidString)")
            let manager = FileManager.default
            try data.write(to: temporary, options: .withoutOverwriting)
            defer { try? manager.removeItem(at: temporary) }
            try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temporary.path)
            // Finish every fallible preparation step before replacing the last good file.
            let result = rename(temporary.path, destination.path)
            if result != 0 {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        }
    }

    /// Valid entries remain available even when their neighbors cannot be read.
    public func scan() throws -> Scan {
        try Self.lock.withLock {
            let entries = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            var records: [NoteDraftRecord] = []
            var issues: [Issue] = []
            for entry in entries {
                do {
                    records.append(try read(at: entry))
                } catch {
                    issues.append(Issue(fileName: entry.lastPathComponent, reason: error.localizedDescription))
                }
            }
            records.sort {
                if $0.updatedAt != $1.updatedAt { return $0.updatedAt > $1.updatedAt }
                return $0.id.uuidString < $1.id.uuidString
            }
            issues.sort { $0.fileName < $1.fileName }
            return Scan(records: records, issues: issues)
        }
    }

    /// Use scan() to also show diagnostics for unreadable entries.
    public func records() throws -> [NoteDraftRecord] {
        try scan().records
    }

    /// A late acknowledgment for a saved revision cannot remove a newer checkpoint.
    @discardableResult
    public func remove(_ record: NoteDraftRecord) throws -> Bool {
        try Self.lock.withLock {
            let url = fileURL(for: record.id)
            guard let current = try readIfPresent(at: url),
                  current.id == record.id, current.revision == record.revision else { return false }
            try FileManager.default.removeItem(at: url)
            return true
        }
    }

    private func fileURL(for id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString.lowercased()).appendingPathExtension("json")
    }

    private func readIfPresent(at url: URL) throws -> NoteDraftRecord? {
        do {
            return try read(at: url)
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    private func read(at url: URL) throws -> NoteDraftRecord {
        guard let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
              url.lastPathComponent == fileURL(for: id).lastPathComponent else { throw StoreError.invalidFile }
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular else { throw StoreError.invalidFile }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        try validateVersion(decoder.decode(FormatHeader.self, from: data).formatVersion)
        let record = try decoder.decode(NoteDraftRecord.self, from: data)
        guard record.id == id else { throw StoreError.mismatchedID }
        return record
    }

    private func validateVersion(_ version: Int) throws {
        guard version == 1 || version == NoteDraftRecord.currentFormatVersion else { throw StoreError.unsupportedVersion(version) }
    }
}

import Foundation
import Testing
import BereanNotes

struct NoteDraftRecoveryTests {
    private let baseline = NoteDraftBaseline(noteID: "../legacy/note", updatedAt: 100, title: "Original", content: "Body")

    @Test func checkpointsSurviveReopeningWithTitleOnlyAndEmptyEdits() throws {
        try withStore { directory, store in
            let titleOnly = NoteDraftRecord(baseline: baseline, title: "New title", content: baseline.content, updatedAt: 101)
            let empty = NoteDraftRecord(baseline: baseline, title: "", content: "", updatedAt: 102)
            try store.write(titleOnly)
            try store.write(empty)

            let reopened = try NoteDraftRecoveryStore(directory: directory)
            #expect(try reopened.records() == [empty, titleOnly])
            #expect(try reopened.scan().issues.isEmpty)
            let entries = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            #expect(Set(entries) == Set([fileName(titleOnly.id), fileName(empty.id)]))
            let directoryAttributes = try FileManager.default.attributesOfItem(atPath: directory.path)
            #expect(directoryAttributes[.posixPermissions] as? Int == 0o700)
            for entry in entries {
                let attributes = try FileManager.default.attributesOfItem(atPath: directory.appendingPathComponent(entry).path)
                #expect(attributes[.posixPermissions] as? Int == 0o600)
            }
            #if os(macOS)
            // The URL getter can report false on macOS even when Time Machine recognizes the exclusion.
            let backupExclusion = getxattr(directory.path, "com.apple.metadata:com_apple_backup_excludeItem", nil, 0, 0, 0)
            #expect(backupExclusion > 0)
            #endif
        }
    }

    @Test func acknowledgmentRemovesOnlyAnExactEditorRevision() throws {
        try withStore { directory, store in
            let first = NoteDraftRecord(baseline: baseline, title: "First", content: "Body", updatedAt: 101)
            let otherEditor = NoteDraftRecord(baseline: baseline, title: "Other", content: "Body", updatedAt: 102)
            let latest = NoteDraftRecord(id: first.id, baseline: baseline, title: "Latest", content: "New body", updatedAt: 103)
            let otherInstance = try NoteDraftRecoveryStore(directory: directory)
            try store.write(first)
            try store.write(otherEditor)
            try otherInstance.write(latest)

            #expect(try store.remove(first) == false)
            #expect(try store.records() == [latest, otherEditor])
            #expect(try store.remove(latest))
            #expect(try store.remove(latest) == false)
            #expect(try otherInstance.records() == [otherEditor])
        }
    }

    @Test func unsupportedAndUnreadableEntriesAreReportedAndRetained() throws {
        try withStore { directory, store in
            let good = NoteDraftRecord(baseline: baseline, title: "Good", content: "Body", updatedAt: 101)
            try store.write(good)

            let corrupt = NoteDraftRecord(baseline: baseline, title: "Corrupt", content: "", updatedAt: 102)
            let corruptURL = directory.appendingPathComponent(fileName(corrupt.id))
            let corruptData = Data("{".utf8)
            try corruptData.write(to: corruptURL)
            let futureURL = directory.appendingPathComponent(fileName(UUID()))
            let futureData = Data(#"{"formatVersion":42,"futureField":"opaque"}"#.utf8)
            try futureData.write(to: futureURL)
            let mismatchURL = directory.appendingPathComponent(fileName(UUID()))
            let mismatchData = try JSONEncoder().encode(good)
            try mismatchData.write(to: mismatchURL)
            let unknownURL = directory.appendingPathComponent("unknown.txt")
            let unknownData = Data("opaque".utf8)
            try unknownData.write(to: unknownURL)
            let linkURL = directory.appendingPathComponent(fileName(UUID()))
            try FileManager.default.createSymbolicLink(at: linkURL, withDestinationURL: corruptURL)

            let scan = try store.scan()
            #expect(scan.records == [good])
            #expect(Set(scan.issues.map(\.fileName)) == Set([
                corruptURL, futureURL, mismatchURL, unknownURL, linkURL
            ].map(\.lastPathComponent)))
            #expect(scan.issues.first { $0.fileName == futureURL.lastPathComponent }?.reason.contains("42") == true)
            #expect(throws: (any Error).self) { try store.write(corrupt) }
            #expect(throws: (any Error).self) { try store.remove(corrupt) }
            #expect(try Data(contentsOf: corruptURL) == corruptData)
            #expect(try Data(contentsOf: futureURL) == futureData)
            #expect(try Data(contentsOf: mismatchURL) == mismatchData)
            #expect(try Data(contentsOf: unknownURL) == unknownData)
            #expect(try FileManager.default.destinationOfSymbolicLink(atPath: linkURL.path) == corruptURL.path)
        }
    }

    @Test(.enabled(if: geteuid() != 0))
    func failedFilesystemWriteKeepsPreviousCheckpoint() throws {
        try withStore { directory, store in
            let first = NoteDraftRecord(baseline: baseline, title: "Saved locally", content: "Body", updatedAt: 101)
            let second = NoteDraftRecord(id: first.id, baseline: baseline, title: "New draft", content: "", updatedAt: 102)
            try store.write(first)

            let manager = FileManager.default
            try manager.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
            defer { try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path) }
            #expect(throws: (any Error).self) { try store.write(second) }
            #expect(try store.records() == [first])
        }
    }

    private func withStore(_ body: (URL, NoteDraftRecoveryStore) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try body(directory, NoteDraftRecoveryStore(directory: directory))
    }

    private func fileName(_ id: UUID) -> String {
        id.uuidString.lowercased() + ".json"
    }
}

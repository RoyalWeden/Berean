import Foundation
import BereanNotes

extension AppModel {
    var recoverableNoteDrafts: [NoteDraftRecord] {
        noteDraftRecords.values.filter { !activeNoteDraftIDs.contains($0.id) && !isRevertedNoteDraft($0) }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    func prepareNoteDraftRecovery() {
        do {
            let store = try NoteDraftRecoveryStore(directory: UserLibrary.directory.appendingPathComponent("NoteDraftRecovery", isDirectory: true))
            noteDraftStore = store
            let scan = try store.scan()
            for record in scan.records {
                // Disk must never replace a newer live draft after a failed write.
                if noteDraftRecords[record.id] == nil { noteDraftRecords[record.id] = record }
                durableNoteDraftRevisions[record.id] = record.revision
            }
            noteDraftScanIssues = scan.issues.map { "\($0.fileName): \($0.reason)" }
            // These contain only the acknowledged baseline, not unsaved edits.
            // A crash after recording an Undo/reversion can leave its unlink pending.
            for record in scan.records where isRevertedNoteDraft(record) && noteDraftRecords[record.id] == record {
                clearNoteDraft(record)
            }
        } catch {
            noteDraftScanIssues = ["Draft recovery is unavailable: \(error)"]
        }
    }

    /// Keep memory first; failed atomic writes retain the previous good disk checkpoint.
    @discardableResult
    func checkpointNoteDraft(_ record: NoteDraftRecord) -> Bool {
        noteDraftRecords[record.id] = record
        do {
            if noteDraftStore == nil { prepareNoteDraftRecovery() }
            guard let noteDraftStore else { return false }
            try noteDraftStore.write(record)
            durableNoteDraftRevisions[record.id] = record.revision
            noteDraftOperationErrors.removeValue(forKey: record.id)
            return true
        } catch {
            noteDraftOperationErrors[record.id] = "Could not checkpoint an unsaved draft: \(error)"
            return false
        }
    }

    private func isRevertedNoteDraft(_ record: NoteDraftRecord) -> Bool {
        record.title.utf8.elementsEqual(record.baseline.title.utf8)
            && record.content.utf8.elementsEqual(record.baseline.content.utf8)
    }

    /// A clean checkpoint records the user's reversion before unlinking. Failed
    /// cleanup must not offer an intentionally discarded revision as a draft.
    func revertNoteDraft(_ previous: NoteDraftRecord) {
        guard noteDraftRecords[previous.id] == previous else { return }
        let clean = isRevertedNoteDraft(previous) ? previous : NoteDraftRecord(
            id: previous.id, baseline: previous.baseline,
            title: previous.baseline.title, content: previous.baseline.content,
            updatedAt: Int64(Date().timeIntervalSince1970 * 1000))
        if checkpointNoteDraft(clean) { clearNoteDraft(clean) }
    }

    /// Called only after a confirmed save or an explicit edit back to baseline.
    /// Never let an old callback remove a newer editor revision.
    func clearNoteDraft(_ record: NoteDraftRecord) {
        guard noteDraftRecords[record.id] == record else { return }
        do {
            guard let store = noteDraftStore else { return }
            let scan = try store.scan()
            if let stored = scan.records.first(where: { $0.id == record.id }) {
                guard durableNoteDraftRevisions[record.id] == stored.revision,
                      try store.remove(stored) else { return }
            } else if scan.issues.contains(where: { $0.fileName.lowercased().hasPrefix(record.id.uuidString.lowercased()) }) {
                return
            }
            noteDraftRecords.removeValue(forKey: record.id)
            durableNoteDraftRevisions.removeValue(forKey: record.id)
            noteDraftOperationErrors.removeValue(forKey: record.id)
        } catch {
            noteDraftOperationErrors[record.id] = "The note saved, but its recovery checkpoint could not be cleared: \(error)"
        }
    }

    /// A quit may proceed if each live editor either saves or checkpoints its latest draft.
    func preserveNoteEditorsBeforeTermination() -> Bool {
        let handlers = Array(noteSaveHandlers.values)
        var safe = true
        for handler in handlers { if !handler() { safe = false } }
        // A failed writer may already have left its tab/window. Those drafts
        // are still owned by AppModel and must participate in the quit gate.
        if !checkpointPendingNoteDrafts() { safe = false }
        if !safe { userMessage = "Some note edits could not be saved or safely checkpointed. Keep Berean open and try again." }
        return safe
    }

    @discardableResult
    func checkpointPendingNoteDrafts() -> Bool {
        let pending = noteDraftRecords.values.filter { durableNoteDraftRevisions[$0.id] != $0.revision }
        var safe = true
        for record in pending { if !checkpointNoteDraft(record) { safe = false } }
        return safe
    }

    /// Explicit recovery only: no startup replay, fresh baseline, or resurrection.
    func saveRecoveredNoteDraft(_ record: NoteDraftRecord) throws {
        guard noteDraftRecords[record.id] == record, !hasMountedNoteEditor(record.baseline.noteID) else {
            throw NoteDraftRecoveryActionError.editorOpen
        }
        guard let notes, let live = try notes.one(record.baseline.noteID), live.deletedAt == nil else {
            throw NoteDraftRecoveryActionError.unavailable
        }
        if !live.title.utf8.elementsEqual(record.title.utf8) || !live.content.utf8.elementsEqual(record.content.utf8) {
            guard try notes.update(record.baseline.noteID, .init(title: record.title, content: record.content), ifUnchangedDraft: record.baseline),
                  let saved = try notes.one(record.baseline.noteID), saved.deletedAt == nil,
                  saved.title.utf8.elementsEqual(record.title.utf8), saved.content.utf8.elementsEqual(record.content.utf8) else {
                throw NoteDraftRecoveryActionError.conflict
            }
            refreshNoteTabTitles(saved)
        }
        clearNoteDraft(record)
    }
}

enum NoteDraftRecoveryActionError: LocalizedError {
    case editorOpen, unavailable, conflict
    var errorDescription: String? {
        switch self {
        case .editorOpen: "This note is open in an editor. Leave that editor before saving this recovered draft."
        case .unavailable: "This note is missing or in Trash. Your draft remains available to copy."
        case .conflict: "The saved note changed after this draft began. Your draft remains available to review and copy; the saved note was not overwritten."
        }
    }
}

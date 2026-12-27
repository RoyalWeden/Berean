import Testing
import BereanSQLite
import BereanStore
import BereanWorkspace

struct WorkspaceSaveRecoveryTests {
    @Test func automaticFailuresAndDismissalRetainOneEpisode() throws {
        var recovery = WorkspaceSaveRecovery()
        let firstError = recovery.failed(message: "Library is busy", libraryError: nil)
        let first = try #require(recovery.failure)
        #expect(firstError == first.message)
        #expect(recovery.ownsLibraryError(firstError))

        let dismissedError = recovery.dismissing(first, libraryError: firstError)
        #expect(dismissedError == nil)
        #expect(recovery.failure == first)

        let repeatedError = recovery.failed(message: "Library is still busy", libraryError: dismissedError)
        let repeated = try #require(recovery.failure)
        #expect(repeated.id == first.id)
        #expect(repeated.presentation == first.presentation)
        #expect(repeated.message == repeatedError)
    }

    @Test func explicitRetryCanPresentAgainAndRejectsStaleDismissal() throws {
        var recovery = WorkspaceSaveRecovery()
        let firstError = recovery.failed(message: "Library is busy", libraryError: nil)
        let first = try #require(recovery.failure)

        let retryError = recovery.failed(message: "Library is busy", libraryError: firstError, presentAgain: true)
        let retry = try #require(recovery.failure)
        #expect(retry.id == first.id)
        #expect(retry.presentation == first.presentation + 1)
        #expect(recovery.dismissing(first, libraryError: retryError) == retryError)
        #expect(recovery.dismissing(retry, libraryError: retryError) == nil)
        #expect(recovery.failure == retry)
    }

    @Test func successClearsOwnedErrorAndNextFailureStartsNewEpisode() throws {
        var recovery = WorkspaceSaveRecovery()
        let firstError = recovery.failed(message: "Library is busy", libraryError: nil)
        let first = try #require(recovery.failure)

        #expect(recovery.succeeded(libraryError: firstError) == nil)
        #expect(recovery.failure == nil)
        #expect(!recovery.ownsLibraryError(firstError))

        let nextError = recovery.failed(message: "Library is busy", libraryError: nil, presentAgain: true)
        let next = try #require(recovery.failure)
        #expect(next.id != first.id)
        #expect(next.presentation == first.presentation)
        #expect(recovery.dismissing(first, libraryError: nextError) == nextError)
    }

    @Test func unrelatedLibraryErrorSurvivesFailureDismissalAndSuccess() throws {
        var recovery = WorkspaceSaveRecovery()
        let other = "Could not create the note."
        #expect(recovery.failed(message: "Library is busy", libraryError: other) == other)
        let first = try #require(recovery.failure)
        #expect(!recovery.ownsLibraryError(other))
        #expect(recovery.dismissing(first, libraryError: other) == other)
        #expect(recovery.succeeded(libraryError: other) == other)
        #expect(recovery.failure == nil)

        let owned = recovery.failed(message: "Library is busy", libraryError: nil)
        let shown = try #require(recovery.failure)
        #expect(recovery.ownsLibraryError(owned))
        #expect(recovery.dismissing(shown, libraryError: other) == other)
        #expect(recovery.failed(message: "Library is still busy", libraryError: other) == other)
        #expect(recovery.succeeded(libraryError: other) == other)
        #expect(recovery.failure == nil)
        #expect(!recovery.ownsLibraryError(owned))
    }

    @MainActor @Test func failedCommitRetainsLatestEditsThroughDismissalAndRetry() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let service = SessionsService(db: db, now: { 1_000 })
        let genesis = Tab(id: "genesis", spaceId: .scripture, type: "bible", title: "Genesis")
        let workspace = Session(id: "study", name: "Study", tabs: [.scripture: [genesis]], activeTabId: [.scripture: genesis.id])
        let store = WorkspaceStore(service: service, sessions: [workspace])
        let seeded = try store.save()
        try #require(seeded)
        let committed = try service.allRows()
        let committedLocal = try service.localState(sessionId: workspace.id)

        try db.exec("""
            CREATE TEMP TRIGGER reject_recovery_selection BEFORE INSERT ON session_local_state
            BEGIN SELECT RAISE(ABORT, 'test selection failure'); END
            """)
        let john = Tab(id: "john", spaceId: .scripture, type: "bible", title: "John")
        store.sessions[0].tabs[.scripture, default: []].append(john)
        store.sessions[0].activeTabId[.scripture] = john.id
        let pending = store.sessions
        var recovery = WorkspaceSaveRecovery()
        var libraryError: String?
        do {
            try store.save()
            Issue.record("Expected the selection trigger to fail the workspace commit")
        } catch let error as SQLiteError {
            libraryError = recovery.failed(message: error.message, libraryError: libraryError)
        }

        let shown = try #require(recovery.failure)
        libraryError = recovery.dismissing(shown, libraryError: libraryError)
        #expect(libraryError == nil)
        #expect(recovery.failure == shown)
        #expect(store.sessions == pending)
        #expect(try service.allRows().tabs == committed.tabs)
        #expect(try service.localState(sessionId: workspace.id) == committedLocal)

        // Newer live edits must be included when retrying the failed snapshot.
        store.sessions[0].name = "Latest Study"
        try db.exec("DROP TRIGGER reject_recovery_selection")
        let retried = try store.save()
        try #require(retried)
        libraryError = recovery.succeeded(libraryError: libraryError)
        #expect(recovery.failure == nil)
        #expect(libraryError == nil)
        #expect(try service.listSessions().first?.name == "Latest Study")
        #expect(try service.listTabs().map(\.id) == [genesis.id, john.id])
        #expect(try service.localState(sessionId: workspace.id)["scripture"]?.stringValue?.string == john.id)
    }
}

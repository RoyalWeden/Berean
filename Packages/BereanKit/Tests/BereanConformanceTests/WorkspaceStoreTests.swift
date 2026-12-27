import Testing
import Observation
import BereanCore
import BereanSQLite
import BereanStore
import BereanWorkspace

@MainActor @Suite("Canonical workspace writer")
struct WorkspaceStoreTests {
    private func fixture() -> Session {
        Session(id: "study", name: "Study", tabs: [.scripture: [
            Tab(id: "john", spaceId: .scripture, type: "bible", title: "John 1",
                state: JSValue(dictionaryLiteral: ("bookId", "JHN"), ("chapter", 1), ("translation", "kjva")).objectValue!),
            Tab(id: "psalm", spaceId: .scripture, type: "bible", title: "Psalm 3",
                state: JSValue(dictionaryLiteral: ("bookId", "PSA"), ("chapter", 3), ("translation", "lxx")).objectValue!)
        ]], activeTabId: [.scripture: "john"])
    }

    @Test func failedSaveRetainsCommittedKeysAndPendingEditsForRetry() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let service = SessionsService(db: db, now: { 1_800_000_000_000 })
        let store = WorkspaceStore(service: service, sessions: [fixture()])
        #expect(try store.save())
        let committed = store.orderKeys
        let before = try service.allRows()
        store.sessions[0].tabs[.scripture]?.reverse()
        store.sessions[0].tabs[.scripture]?.append(Tab(id: "note", spaceId: .scripture, type: "note", title: "Note"))
        store.sessions[0].activeTabId[.scripture] = "note"
        let pending = store.sessions
        try db.exec("CREATE TEMP TRIGGER fail_selection BEFORE INSERT ON session_local_state BEGIN SELECT RAISE(ABORT, 'test selection failure'); END")
        #expect(throws: SQLiteError.self) { try store.save() }
        #expect(store.orderKeys == committed)
        #expect(store.sessions == pending)
        #expect(try service.allRows().sessions == before.sessions)
        #expect(try service.allRows().tabs == before.tabs)
        #expect(try service.localState(sessionId: "study")["scripture"] == .string("john"))
        try db.exec("DROP TRIGGER fail_selection")
        #expect(try store.save())
        #expect(store.orderKeys != committed)
        #expect(try service.listTabs().map(\.id) == ["psalm", "john", "note"])
        #expect(try service.localState(sessionId: "study")["scripture"] == .string("note"))
    }

    @Test func hydratedKeysAndLocalOnlySelectionDoNotChurnSyncedRows() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        try Migrator.migrate(db)
        let clock = FakeClock()
        let service = SessionsService(db: db, now: { clock.t })
        let initial = WorkspaceStore(service: service, sessions: [fixture()], displayOrders: ["study": ["psalm", "john"]])
        try initial.save()
        let rows = try service.allRows()
        let hydrated = TabPersistence.hydrate(sessions: rows.sessions, tabs: rows.tabs, groups: rows.groups,
                                             localState: ["study": ["scripture": "john"]])
        let reopened = WorkspaceStore(service: service, sessions: hydrated.sessions,
                                      displayOrders: hydrated.displayOrders, archivedGroups: hydrated.archivedGroups,
                                      orderKeys: hydrated.keys)
        clock.t += 5_000
        reopened.sessions[0].activeTabId[.scripture] = "psalm"
        try reopened.save()
        #expect(reopened.orderKeys == hydrated.keys)
        #expect(try service.allRows().sessions == rows.sessions)
        #expect(try service.allRows().tabs == rows.tabs)
        #expect(try service.localState(sessionId: "study")["scripture"] == .string("psalm"))
    }

    @Test func nestedCanonicalEditsInvalidateObservation() {
        final class Probe: @unchecked Sendable { var changes = 0 }
        let store = WorkspaceStore(sessions: [fixture()])
        let probe = Probe()
        withObservationTracking {
            _ = store.sessions[0].tabs[.scripture]?.first?.title
        } onChange: { probe.changes += 1 }
        store.sessions[0].tabs[.scripture]?[0].title = "John 2"
        #expect(probe.changes == 1)
    }

    @Test func activeTabReadsCanonicalValueAcrossSpacesAndWorkspaceReplacement() {
        var primary = fixture()
        primary.tabs[.notes] = [Tab(id: "note", spaceId: .notes, type: "note", title: "Journal")]
        primary.activeTabId[.notes] = "note"
        var secondary = fixture()
        secondary.id = "other"
        secondary.activeTabId[.scripture] = "psalm"
        let store = WorkspaceStore(sessions: [primary, secondary])
        #expect(store.activeTab(in: 0, space: .scripture)?.id == "john")
        #expect(store.activeTab(in: 0, space: .notes)?.id == "note")
        #expect(store.activeTab(in: 1, space: .scripture)?.id == "psalm")
        store.sessions[1].tabs[.scripture]?.reverse()
        #expect(store.activeTab(in: 1, space: .scripture)?.id == "psalm")
        store.sessions[1].tabs[.scripture]?[0].title = "New title"
        #expect(store.activeTab(in: 1, space: .scripture)?.title == "New title")
        store.sessions[1].activeTabId[.scripture] = "john"
        #expect(store.activeTab(in: 1, space: .scripture)?.id == "john")
        store.sessions.removeFirst()
        #expect(store.activeTab(in: 1, space: .scripture) == nil)
        #expect(store.activeTab(in: 0, space: .scripture)?.id == "john")
        store.sessions[0].tabs[.scripture]?.removeLast()
        #expect(store.activeTab(in: 0, space: .scripture) == nil)
        #expect(store.activeTab(in: 0, space: .notes) == nil)
        store.sessions.removeAll()
        #expect(store.activeTab(in: 0, space: .scripture) == nil)
    }

    @Test func warmSelectionRemainsObservedAndPreservesFirstMatch() {
        final class Probe: @unchecked Sendable { var changes = 0 }
        let store = WorkspaceStore(sessions: [fixture()])
        store.sessions[0].activeTabId[.scripture] = "psalm"
        #expect(store.activeTab(in: 0, space: .scripture)?.title == "Psalm 3")
        let probe = Probe()
        withObservationTracking {
            _ = store.activeTab(in: 0, space: .scripture)
        } onChange: { probe.changes += 1 }
        // Even a malformed older workspace with duplicate IDs must return
        // the first canonical value, never a previously resolved offset.
        store.sessions[0].tabs[.scripture]?[0].id = "psalm"
        #expect(probe.changes == 1)
        #expect(store.activeTab(in: 0, space: .scripture)?.title == "John 1")
    }

    @Test func namedTabKeepsCanonicalOrderingEvenForAnActiveDuplicate() {
        var primary = fixture()
        let duplicate = Tab(id: "john", spaceId: .notes, type: "note", title: "John note")
        primary.tabs[.notes] = [duplicate]
        primary.activeTabId[.notes] = "john"
        let other = Session(id: "elsewhere", name: "Elsewhere", tabs: [.notes: [duplicate]])
        let store = WorkspaceStore(sessions: [primary, other])
        #expect(store.activeTab(in: 0, space: .notes) == duplicate)
        #expect(store.tab(id: "john", in: 0)?.title == "John 1")
        #expect(store.tab(id: "john", in: 1) == duplicate)
        #expect(store.tab(id: "john", in: 0)?.title == "John 1")
        store.sessions[0].tabs[.scripture]?.removeFirst()
        #expect(store.tab(id: "john", in: 0) == duplicate)
        // The old position still contains the same ID. A new earlier match must win.
        store.sessions[0] = primary
        #expect(store.tab(id: "john", in: 0)?.title == "John 1")
        store.sessions.removeFirst()
        #expect(store.tab(id: "john", in: 0) == duplicate)
        #expect(store.tab(id: "john", in: 1) == nil)
        #expect(store.tab(id: "john", in: -1) == nil)
        #expect(store.tab(id: "missing", in: 0) == nil)
    }

    @Test func namedTabTracksContentAndMovesAcrossMoreDocumentsThanTheWorkingSet() {
        final class Probe: @unchecked Sendable { var changes = 0 }
        let store = WorkspaceStore(sessions: [fixture()])
        let probe = Probe()
        #expect(store.tab(id: "psalm", in: 0)?.title == "Psalm 3")
        withObservationTracking {
            _ = store.tab(id: "psalm", in: 0)
        } onChange: { probe.changes += 1 }
        store.sessions[0].tabs[.scripture]?[1].state["chapter"] = .number(23)
        #expect(probe.changes == 1)
        #expect(store.tab(id: "psalm", in: 0)?.state["chapter"] == .number(23))
        store.sessions[0].tabs[.scripture]?.reverse()
        store.sessions[0].tabs[.notes] = (0..<24).map {
            Tab(id: "note-\($0)", spaceId: .notes, type: "note", title: "Note \($0)")
        }
        let all = store.sessions[0].allTabs
        for tab in all + all.reversed() {
            #expect(store.tab(id: tab.id, in: 0) == tab)
        }
        store.sessions[0].tabs.removeValue(forKey: .notes)
        #expect(store.tab(id: "note-0", in: 0) == nil)
    }

    @Test func unavailablePersistenceDoesNotAcceptUncommittedOrderKeys() throws {
        let store = WorkspaceStore(sessions: [fixture()])
        #expect(!store.canPersist)
        #expect(try store.save() == false)
        #expect(store.orderKeys == .init())
        #expect(store.sessions == [fixture()])
    }
}

import Foundation
import Testing
import BereanSQLite
import BereanStore
import BereanWorkspace

@Suite("Workspace launch read")
struct WorkspaceLaunchReadTests {
    @Test func liveRowsHydrateExactlyLikeTheLegacyReads() throws {
        try withDatabase { db, service in
            try db.exec("""
                INSERT INTO sessions (id, name, order_key, created_at, updated_at, deleted_at) VALUES
                    ('z-live', 'Study', 'a0', 1, 2, NULL),
                    ('a-live', 'Second', 'a0', 1, 2, 'legacy'),
                    ('missing-state', 'Missing local state', 'a1', 1, 2, NULL),
                    ('array-state', 'Non-object local state', 'a2', 1, 2, NULL),
                    ('café', 'Composed ID', 'a3', 1, 2, NULL),
                    ('cafe\u{0301}', 'Deleted equivalent ID', 'a4', 1, 2, 3),
                    (CAST(X'6E756C006964' AS TEXT), 'Embedded NUL', 'a4', 1, 2, NULL),
                    ('gone', 'Deleted', 'a5', 1, 2, 3);
                INSERT INTO session_local_state (session_id, active_tab_json, updated_at) VALUES
                    ('z-live', '{"scripture":"first", "scripture":"selected", "lexicon":17, "notes":null}', 1),
                    ('a-live', '{malformed', 1),
                    ('array-state', '["first"]', 1),
                    ('café', '{"scripture":"equivalent-first"}', 1),
                    ('cafe\u{0301}', '{"scripture":"equivalent-second"}', 1),
                    ('nul', '{"scripture":"nul-second"}', 1),
                    (CAST(X'6E756C006964' AS TEXT), '{"scripture":"nul-first"}', 1),
                    ('gone', '{"scripture":"gone-tab"}', 1),
                    ('orphan', '{"scripture":"orphan-tab"}', 1);
                INSERT INTO tabs (id, session_id, space_id, type, title, is_pinned, order_key, display_order_key,
                                  origin_tab_id, origin_space_id, sync_state_json, local_state_json,
                                  created_at, updated_at, deleted_at) VALUES
                    ('selected', 'z-live', 'scripture', 'bible', 'John 3', 1, 'a1', 'a0', 'first', 'notes',
                        '{"bookId":"JHN","chapter":3}', '{"scrollPosition":42}', 1, 2, NULL),
                    ('first', 'z-live', 'scripture', 'bible', 'John 1', 0, 'a0', 'a1', NULL, NULL,
                        '{"bookId":"JHN","chapter":1}', '{}', 1, 2, X'FF'),
                    ('invalid-state', 'a-live', 'scripture', 'unknown-type', 'Read', 0, 'a0', 'a0', '', '',
                        '{malformed', '["not an object"]', 1, 2, NULL),
                    ('deleted', 'z-live', 'scripture', 'bible', 'Deleted', 0, 'a0', 'a0', NULL, NULL, '{}', '{}', 1, 3, 3.5),
                    ('gone-tab', 'gone', 'scripture', 'bible', 'Deleted session', 0, 'a0', 'a0', NULL, NULL, '{}', '{}', 1, 2, NULL),
                    ('orphan-tab', 'orphan', 'scripture', 'bible', 'Orphan', 0, 'a0', 'a0', NULL, NULL, '{}', '{}', 1, 2, NULL),
                    ('equivalent-first', 'café', 'scripture', 'bible', 'First', 0, 'a0', 'a0', NULL, NULL, '{}', '{}', 1, 2, NULL),
                    ('equivalent-second', 'cafe\u{0301}', 'scripture', 'bible', 'Second', 0, 'a1', 'a1', NULL, NULL, '{}', '{}', 1, 2, NULL),
                    ('nul-first', 'nul', 'scripture', 'bible', 'First', 0, 'a0', 'a0', NULL, NULL, '{}', '{}', 1, 2, NULL),
                    ('nul-second', 'nul', 'scripture', 'bible', 'Second', 0, 'a1', 'a1', NULL, NULL, '{}', '{}', 1, 2, NULL);
                INSERT INTO archived_groups (id, label, archived_at, tabs_json, created_at, updated_at, deleted_at) VALUES
                    ('z-tie', 'First saved', 4, '[{"unknown":42},null]', 1, 2, NULL),
                    ('a-tie', 'Second saved', 4, 'legacy data', 1, 2, 'legacy'),
                    ('newer', 'Newest', 5, '[]', 1, 2, NULL),
                    ('deleted-group', 'Deleted', 6, '[]', 1, 3, 3);
                """)
            let stored = try service.allRows()
            let launch = try service.launchRows()
            let legacy = try legacyLocalState(service, sessions: stored.sessions)
            let expected = TabPersistence.hydrate(sessions: stored.sessions, tabs: stored.tabs, groups: stored.groups, localState: legacy)
            let actual = TabPersistence.hydrate(sessions: launch.sessions, tabs: launch.tabs, groups: launch.groups, localState: launch.localState)

            #expect(launch.sessions == stored.sessions.filter { $0.deletedAt == nil })
            #expect(launch.tabs.map(\.id) == ["selected", "first", "invalid-state", "equivalent-first", "equivalent-second", "nul-first", "nul-second"])
            #expect(launch.groups == stored.groups.filter { $0.deletedAt == nil })
            #expect(launch.localState == legacy.filter { key, _ in launch.sessions.contains { $0.id == key } })
            #expect(actual.sessions == expected.sessions)
            #expect(actual.displayOrders == expected.displayOrders)
            #expect(actual.archivedGroups == expected.archivedGroups)
            #expect(actual.keys == expected.keys)
            #expect(actual.archivedGroups.map(\.id) == ["newer", "z-tie", "a-tie"])
            #expect(actual.sessions.first { $0.id == "z-live" }?.activeTabId[.scripture] == "selected")
            #expect(actual.sessions.first { $0.id == "café" }?.activeTabId[.scripture] == "equivalent-second")
            #expect(actual.sessions.first { $0.id == "nul" }?.activeTabId[.scripture] == "nul-second")
        }
    }

    @Test func launchDoesNotRetainLargeDeletedPayloadsOrChangeStoredRows() throws {
        try withDatabase { db, service in
            let payload = String(repeating: "x", count: 32 * 1_024)
            let tabJSON = "{\"text\":\"\(payload)\"}"
            let groupJSON = "[\(tabJSON)]"
            try db.exec("""
                INSERT INTO sessions (id, name, order_key, created_at, updated_at) VALUES ('live', 'Live', 'a0', 1, 2);
                INSERT INTO tabs (id, session_id, space_id, type, order_key, display_order_key, created_at, updated_at) VALUES
                    ('live-tab', 'live', 'scripture', 'bible', 'a0', 'a0', 1, 2);
                INSERT INTO archived_groups (id, label, archived_at, tabs_json, created_at, updated_at) VALUES
                    ('live-group', 'Live', 4, '[]', 1, 2);
                """)
            try db.run("""
                WITH RECURSIVE n(x) AS (VALUES(1) UNION ALL SELECT x + 1 FROM n WHERE x < 128)
                INSERT INTO tabs (id, session_id, space_id, type, order_key, display_order_key, sync_state_json,
                                  local_state_json, created_at, updated_at, deleted_at)
                SELECT 'large-' || x, CASE WHEN x % 2 = 0 THEN 'live' ELSE 'orphan' END,
                       'scripture', 'bible', 'a1', 'a1', ?, ?, 1, 2, CASE WHEN x % 2 = 0 THEN 3 ELSE NULL END
                FROM n
                """, [.text(tabJSON), .text(tabJSON)])
            try db.run("""
                WITH RECURSIVE n(x) AS (VALUES(1) UNION ALL SELECT x + 1 FROM n WHERE x < 64)
                INSERT INTO archived_groups (id, label, archived_at, tabs_json, created_at, updated_at, deleted_at)
                SELECT 'large-' || x, 'Deleted', 2, ?, 1, 2, 3 FROM n
                """, [.text(groupJSON)])
            let before = try service.allRows()
            try db.exec("PRAGMA query_only = ON")
            let launch = try service.launchRows()

            #expect(before.tabs.count == 129)
            #expect(before.groups.count == 65)
            #expect(payloadBytes(tabs: before.tabs, groups: before.groups) > 10 * 1_024 * 1_024)
            #expect(payloadBytes(tabs: launch.tabs, groups: launch.groups) == 6)
            #expect(try service.allRows().sessions == before.sessions)
            #expect(try service.allRows().tabs == before.tabs)
            #expect(try service.allRows().groups == before.groups)
        }
    }

    @Test func unreadableIdentitiesCannotEnableWritesOnAPartiallyLoadedLibrary() throws {
        for sql in [
            "INSERT INTO sessions (name, order_key, created_at, updated_at) VALUES ('Missing', 'a1', 1, 2)",
            "INSERT INTO tabs (session_id, space_id, type, order_key, display_order_key, created_at, updated_at) VALUES ('live','scripture','bible','a0','a0',1,2)",
            "INSERT INTO archived_groups (label, archived_at, tabs_json, created_at, updated_at) VALUES ('Missing',4,'[]',1,2)"
        ] {
            try withDatabase { db, service in
                try db.exec("INSERT INTO sessions (id, name, order_key, created_at, updated_at) VALUES ('live','Live','a0',1,2)")
                try db.exec(sql)
                try db.exec("PRAGMA query_only = ON")
                #expect(throws: (any Error).self) { try service.launchRows() }
            }
        }
    }

    @Test func failedLocalReadThrowsBeforeAnEmptyWorkspaceCanBeSeeded() throws {
        try withDatabase { db, service in
            try db.exec("DROP TABLE session_local_state")
            #expect(try service.launchRows().sessions.isEmpty)

            try db.exec("""
                INSERT INTO sessions (id, name, order_key, created_at, updated_at, deleted_at) VALUES ('gone', 'Deleted', 'a0', 1, 2, 3)
                """)
            #expect(throws: SQLiteError.self) { try service.launchRows() }

            try db.exec("UPDATE sessions SET deleted_at = NULL")
            #expect(throws: SQLiteError.self) { try service.launchRows() }
        }
    }

    private func withDatabase(_ body: (SQLiteConnection, SessionsService) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let db = try SQLiteConnection(readWritePath: directory.appendingPathComponent("launch.sqlite").path, create: true)
        try Migrator.migrate(db)
        try body(db, SessionsService(db: db, now: { 0 }))
    }

    private func legacyLocalState(_ service: SessionsService, sessions: [SessionRow]) throws -> [String: [String: String?]] {
        var state: [String: [String: String?]] = [:]
        for session in sessions {
            let object = try service.localState(sessionId: session.id)
            state[session.id] = Dictionary(uniqueKeysWithValues: object.entries.map { ($0.key.string, $0.value.stringValue?.string) })
        }
        return state
    }

    private func payloadBytes(tabs: [TabRow], groups: [ArchivedGroupRow]) -> Int {
        tabs.reduce(0) { $0 + $1.syncStateJSON.utf8.count + $1.localStateJSON.utf8.count } +
            groups.reduce(0) { $0 + $1.tabsJSON.utf8.count }
    }
}

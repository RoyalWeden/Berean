import Testing
import BereanSQLite

@Suite("Incremental SQLite reads")
struct SQLiteVisitTests {
    @Test func boundedReadsCountMatchesAndStopBeforeLaterRows() throws {
        let db = try SQLiteConnection(readWritePath: ":memory:", create: true)
        let sql = """
            WITH RECURSIVE n(x) AS (VALUES(1) UNION ALL SELECT x + 1 FROM n WHERE x < ?)
            SELECT x, CASE WHEN x < 6 THEN 'kept' ELSE json('malformed') END AS label FROM n
            """
        var seen: [Int] = []
        try db.visitRows(sql, [.integer(10)]) { row in
            seen.append(row["x"]!.int!)
            return seen.count < 3
        }
        #expect(seen == [1, 2, 3])
        let rows = try db.query(sql, [.integer(10)], matching: { ($0["x"]!.int! % 2) == 0 }, limit: 2)
        #expect(rows.map { $0["x"]?.int } == [2, 4])
        #expect(try db.query(sql, [.integer(10)], limit: 0).isEmpty)
        #expect(throws: SQLiteError.self) { try db.visitRows(sql, [.integer(10)]) { _ in true } }
        #expect(throws: SQLiteError.self) { try db.query(sql, [.integer(10)]) }
        #expect(try db.query("SELECT 42 AS value").first?["value"]?.int == 42)
    }
}

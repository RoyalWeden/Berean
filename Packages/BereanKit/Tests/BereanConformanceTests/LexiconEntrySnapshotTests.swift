import Foundation
import Testing
import BereanBible
import BereanSQLite

@Suite("Lexicon entry snapshots") struct LexiconEntrySnapshotTests {
    private struct Fixture {
        let directory: URL
        let lexicon: String
        let hebrewLexicon: String
        let kjva: String
        let lxx: String
        let broken: String

        init() throws {
            directory = FileManager.default.temporaryDirectory.appendingPathComponent("berean-lexicon-\(UUID())")
            lexicon = directory.appendingPathComponent("lexicon.db").path
            hebrewLexicon = directory.appendingPathComponent("hebrew.db").path
            kjva = directory.appendingPathComponent("kjva.db").path
            lxx = directory.appendingPathComponent("lxx.db").path
            broken = directory.appendingPathComponent("broken.db").path
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
            do {
                let db = try SQLiteConnection(readWritePath: lexicon, create: true)
                let entries = """
                    CREATE TABLE entries (strongs_id TEXT PRIMARY KEY, word TEXT, transliteration TEXT,
                        short_def TEXT, derivation TEXT);
                    """
                try db.exec(entries + """
                    INSERT INTO entries VALUES ('G1', 'first', '', '', ''), ('G2', 'word', 'logos', 'word', ''),
                        ('G3', 'third', '', '', 'from G2');
                    """)
                let hebrewDB = try SQLiteConnection(readWritePath: hebrewLexicon, create: true)
                try hebrewDB.exec(entries + "INSERT INTO entries VALUES ('H2', 'word', '', 'word', '');")
                let verses = "CREATE TABLE verses (book_id TEXT, chapter INTEGER, verse_num INTEGER, text TEXT, text_tagged TEXT);"
                let kjvaDB = try SQLiteConnection(readWritePath: kjva, create: true)
                try kjvaDB.exec(verses + """
                    INSERT INTO verses VALUES ('EXO', 1, 1, 'word', 'word{G2}'),
                        ('GEN', 1, 2, 'word', 'word{G2}'), ('GEN', 1, 2, 'duplicate', 'duplicate{G2}'),
                        ('GEN', 1, 3, 'word', 'word{H2}');
                    """)
                let lxxDB = try SQLiteConnection(readWritePath: lxx, create: true)
                try lxxDB.exec(verses + "INSERT INTO verses VALUES ('GEN', 1, 5, 'word', 'word{G2}');")
                let brokenDB = try SQLiteConnection(readWritePath: broken, create: true)
                try brokenDB.exec("CREATE TABLE entries (strongs_id TEXT); INSERT INTO entries VALUES ('G2');")
            } catch {
                remove()
                throw error
            }
        }

        func remove() { try? FileManager.default.removeItem(at: directory) }

        var service: LexiconService {
            LexiconService(lexiconPath: lexiconPath, textPath: { ["kjva": kjva, "lxx": lxx][$0] })
        }

        func lexiconPath(_ language: Character) -> String? { language == "H" ? hebrewLexicon : lexicon }
    }

    @Test func completeAndSampledSnapshotsMatchExistingLookups() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let service = fixture.service
        let complete = try #require(await service.loadEntrySnapshot(" g2 "))
        let neighbors = await service.adjacentEntries("G2")
        #expect(complete.entry == (await service.entry("G2")))
        #expect(complete.previous == "G1" && complete.previous == neighbors.previous)
        #expect(complete.next == "G3" && complete.next == neighbors.next)
        #expect(complete.related.map(\.strongsNum) == ["G3"])
        #expect(complete.related == (await service.related("G2")))
        #expect(!complete.truncated)
        #expect(complete.occurrences == (await service.allOccurrences("G2")))
        #expect(complete.occurrences.map(\.bookId) == ["GEN", "EXO", "GEN"])
        #expect(complete.occurrences.map(\.textId) == ["kjva", "kjva", "lxx"])
        #expect(complete.occurrences.allSatisfy { $0.text == "word" && $0.matchWordIndices == [0] })

        let sample = try #require(await service.loadEntrySnapshot("G2", quickLimit: 1))
        let oldSample = await service.occurrenceBatch("G2", quickLimit: 1)
        #expect(sample.occurrences == oldSample.rows)
        #expect(sample.occurrences.map(\.textId) == ["kjva", "lxx"])
        #expect(sample.truncated && sample.truncated == oldSample.truncated)

        let exact = try #require(await service.loadEntrySnapshot("H2", quickLimit: 1))
        #expect(exact.occurrences.count == 1 && !exact.truncated)
    }

    @Test func missingEntryAndEntryWithoutOccurrencesAreDistinct() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let service = fixture.service
        #expect(try await service.loadEntrySnapshot("G9999") == nil)
        let empty = try #require(await service.loadEntrySnapshot("G3"))
        #expect(empty.entry.strongsNum == "G3" && empty.occurrences.isEmpty && !empty.truncated)
        await #expect(throws: LexiconSnapshotError.invalidStrongsID("X2")) {
            try await service.loadEntrySnapshot("X2")
        }
    }

    @Test func missingCorpusThrowsAndLegacyLookupStillReturnsAvailableRows() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let unavailable = LexiconService(lexiconPath: { _ in nil }, textPath: { _ in nil })
        await #expect(throws: LexiconSnapshotError.unavailableCorpus("G")) {
            try await unavailable.loadEntrySnapshot("G2")
        }

        let service = LexiconService(lexiconPath: fixture.lexiconPath,
                                     textPath: { $0 == "kjva" ? fixture.kjva : nil })
        await #expect(throws: LexiconSnapshotError.unavailableCorpus("lxx")) {
            try await service.loadEntrySnapshot("G2")
        }
        await #expect(throws: LexiconSnapshotError.unavailableCorpus("lxx")) {
            try await service.loadEntrySnapshot("G2", quickLimit: 1)
        }
        #expect((await service.allOccurrences("G2")).map(\.textId) == ["kjva", "kjva"])
        #expect((await service.occurrences("G2", quickLimit: 1)).map(\.textId) == ["kjva"])
        let hebrew = try #require(await service.loadEntrySnapshot("H2"))
        #expect(hebrew.occurrences.count == 1)
    }

    @Test func sqlFailuresThrowForMetadataAndBothOccurrenceScopes() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let failingMetadata = LexiconService(lexiconPath: { _ in fixture.broken }, textPath: { _ in fixture.kjva })
        await #expect(throws: SQLiteError.self) { try await failingMetadata.loadEntrySnapshot("G2") }
        #expect((await failingMetadata.related("G2")).isEmpty)

        let failingText = LexiconService(lexiconPath: { _ in fixture.lexicon },
                                         textPath: { $0 == "kjva" ? fixture.kjva : fixture.broken })
        await #expect(throws: SQLiteError.self) { try await failingText.loadEntrySnapshot("G2") }
        await #expect(throws: SQLiteError.self) { try await failingText.loadEntrySnapshot("G2", quickLimit: 1) }
        #expect((await failingText.allOccurrences("G2")).count == 2)
        #expect((await failingText.occurrenceBatch("G2", quickLimit: 1)).rows.count == 1)
    }

    @Test func canceledLoadThrowsInsteadOfReturningEmptyOrIncompleteData() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let service = fixture.service
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.loadEntrySnapshot("G2")
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}

import BereanCore
import BereanWorkspace
import Foundation
import Testing

struct CompareVerseSelectionTests {
    private func bookmark(selected: Int = 1, pinned: Bool = false) throws -> CompareVerseSelectionBookmark {
        let destination = try #require(CompareBookmarkDestination(textID: "lxx", bookID: "JON", chapter: 1))
        return try #require(CompareVerseSelectionBookmark(column: .init(id: UUID(), destination: destination),
            pinned: pinned, selectedChapter: selected, focus: 3, verses: [1, 3, 4]))
    }

    @Test func preservesExistingPickerShapeAndDisjointFocus() throws {
        let saved = try bookmark()
        #expect(saved.value["compareColumn"]?["version"] == 1)
        #expect(saved.value["compareColumn"]?["selectionChapter"] == nil)
        #expect(saved.value["verses"] == [1, 3, 4])
        #expect(saved.value["activeVerse"] == 3)
        #expect(CompareVerseSelectionBookmark(value: saved.value) == saved)
    }

    @Test func preservesMappedChapterWithoutMovingColumn() throws {
        let saved = try bookmark(selected: 2, pinned: true)
        #expect(saved.value["compareColumn"]?["version"] == 2)
        #expect(saved.value["compareColumn"]?["chapter"] == 1)
        #expect(saved.value["compareColumn"]?["selectionChapter"] == 2)
        #expect(saved.value["passage"] == "lxx|JON|2")
        #expect(saved.columnDestination == "lxx:JON:1:pinned")
        #expect(CompareVerseSelectionBookmark(value: saved.value) == saved)
    }

    @Test func rejectsDamagedSelectionRatherThanRestoringAnotherRange() throws {
        let saved = try bookmark()
        for bad: JSValue in [[1, 1, 3], [1, 3.5], [1, "3"], [], [-1, 3], [1, 1_000_000]] {
            var value = try #require(saved.value.objectValue)
            value["verses"] = bad
            #expect(CompareVerseSelectionBookmark(value: .object(value)) == nil)
        }
        for bad: JSValue in [2, 3.5, "3", .null, .number(.nan), .number(.infinity)] {
            var value = try #require(saved.value.objectValue)
            value["activeVerse"] = bad
            #expect(CompareVerseSelectionBookmark(value: .object(value)) == nil)
        }
        var oversized = try #require(saved.value.objectValue)
        oversized["verses"] = .array((0..<1000).map { .number(Double($0)) })
        #expect(CompareVerseSelectionBookmark(value: .object(oversized)) == nil)
    }

    @Test func rejectsMismatchedIdentityLocationVersionAndFractionalChapter() throws {
        let saved = try bookmark(selected: 2)
        for (key, bad): (String, JSValue) in [
            ("version", 3), ("version", 1.5), ("columnID", "not-a-uuid"),
            ("destination", "kjva:JON:1"), ("chapter", 1.5),
            ("selectionChapter", 2.5), ("selectionChapter", -1),
            ("chapter", .number(.nan)), ("selectionChapter", .number(.infinity))
        ] {
            var value = try #require(saved.value.objectValue)
            var metadata = try #require(value["compareColumn"]?.objectValue)
            metadata[key] = bad
            value["compareColumn"] = .object(metadata)
            #expect(CompareVerseSelectionBookmark(value: .object(value)) == nil)
        }
        var wrongPassage = try #require(saved.value.objectValue)
        wrongPassage["passage"] = "lxx|JON|1"
        #expect(CompareVerseSelectionBookmark(value: .object(wrongPassage)) == nil)
    }
    @Test func preservesChapterZeroAndRejectsEmptyOrUnfocusedSelections() throws {
        let zero = try bookmark(selected: 0)
        #expect(CompareVerseSelectionBookmark(value: zero.value) == zero)
        #expect(zero.value["passage"] == "lxx|JON|0")
        #expect(CompareVerseSelectionBookmark(column: zero.column, pinned: false,
            selectedChapter: 0, focus: 3, verses: []) == nil)
        #expect(CompareVerseSelectionBookmark(column: zero.column, pinned: false,
            selectedChapter: 0, focus: 2, verses: [1, 3]) == nil)
    }

}

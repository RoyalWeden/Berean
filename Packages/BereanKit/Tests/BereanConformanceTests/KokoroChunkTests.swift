import Testing
import BereanText

struct KokoroChunkTests {
    @Test func matchesOriginalLatencyAndUTF16Alignment() throws {
        let golden = try Golden.load("speech-chunks")
        for fixture in golden.arr("cases") {
            let input = fixture.object
            let queue = input.arr("queue").map { verse in
                verse.array.map { value in
                    let word = value.object
                    return SpokenWord(text: word["text"]!.str, charStart: word["charStart"]!.int,
                                      charLen: word["charLen"]!.int, wordIndex: word["wordIndex"]!.int)
                }
            }
            let chunks = KokoroChunks.build(queue, startIndex: input["startIndex"]!.int)
            let expected = input.arr("output")
            #expect(chunks.count == expected.count)
            for (chunk, value) in zip(chunks, expected) {
                let want = value.object
                #expect(chunk.text == want["text"]!.str)
                #expect(chunk.startVerseIndex == want["startVerseIndex"]!.int)
                #expect(chunk.endVerseIndex == want["endVerseIndex"]!.int)
                let offsets = Dictionary(uniqueKeysWithValues: want.arr("verseCharOffsets").map { ($0.array[0].int, $0.array[1].int) })
                #expect(chunk.verseCharOffsets == offsets)
                var timeline = KokoroWordTimeline(chunk: chunk, queue: queue, duration: 7.25)
                let onsets = timeline.events.map {
                    "\($0.verseIndex)/\($0.word.wordIndex)/\(Int(($0.seconds * 1e6).rounded()))"
                }.joined(separator: " ")
                #expect(onsets == want["onsets"]!.str)
                var fired = -1
                let ticks = [0, 0, 0.25, 0.91, 2.7, 2.51, 6.4, 7.25, 9].map { seconds in
                    fired += timeline.advance(to: seconds).count
                    return String(fired)
                }.joined(separator: " ")
                #expect(ticks == want["ticks"]!.str)
            }
        }
    }

    @Test func seekAndReplayKeepOriginalVerseAndWordIdentity() throws {
        let queue = [
            [SpokenWord(text: "At first,", charStart: 0, charLen: 9, wordIndex: 0),
             SpokenWord(text: "", charStart: 9, charLen: 0, wordIndex: 1),
             SpokenWord(text: "go,", charStart: 10, charLen: 3, wordIndex: 2)],
            [SpokenWord(text: "Next.", charStart: 0, charLen: 5, wordIndex: 0)]
        ]
        let chunk = try #require(KokoroChunks.build(queue).first)
        for duration in [Double.nan, .infinity, 0, -1] {
            #expect(KokoroWordTimeline(chunk: chunk, queue: queue, duration: duration).events.isEmpty)
        }
        var time = KokoroWordTimeline(chunk: chunk, queue: queue, duration: 2.5)
        let events = time.events
        try #require(events.map(\.word.wordIndex) == [0, 2, 0])
        #expect(events.map(\.verseIndex) == [0, 0, 1])
        #expect(time.advance(to: .infinity).isEmpty)
        #expect(time.advance(to: 0).first == events[0])
        #expect(time.advance(to: 0).isEmpty)
        #expect(Array(time.advance(to: 3)) == Array(events.dropFirst()))
        #expect(time.advance(to: 0).isEmpty)
        #expect(time.seek(to: events[1].seconds) == events[1])
        #expect(time.advance(to: events[1].seconds).isEmpty)
        #expect(time.seek(to: .nan) == nil)
        #expect(Array(time.advance(to: 3)) == [events[2]])
        #expect(time.seek(to: -1) == nil)
        #expect(Array(time.advance(to: 3)) == events)
    }

    @Test func rejectsInvalidStartingIndices() {
        let word = SpokenWord(text: "Hello.", charStart: 0, charLen: 6, wordIndex: 0)
        #expect(KokoroChunks.build([[word]], startIndex: -1).isEmpty)
        #expect(KokoroChunks.build([[word]], startIndex: Int.max).isEmpty)
    }
}

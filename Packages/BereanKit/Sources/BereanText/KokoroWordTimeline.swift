/// Approximate word onsets within one rendered Kokoro chunk. Use the duration
/// of the actual PCM at the model sample rate and the media playhead in seconds.
/// Pitch-preserving speed changes alter wall time, never these coordinates.
public struct KokoroWordTimeline: Sendable {
    public struct Event: Equatable, Sendable {
        public let seconds: Double
        public let verseIndex: Int
        public let word: SpokenWord
    }

    public let events: [Event]
    private var next = 0

    public init(chunk: KokoroChunk, queue: [[SpokenWord]], duration: Double) {
        let length = chunk.text.utf16.count
        let start = max(0, chunk.startVerseIndex)
        let end = min(queue.count - 1, chunk.endVerseIndex)
        guard duration.isFinite, duration > 0, length > 0, start <= end else {
            events = []
            return
        }

        var spoken: [(start: Int, verse: Int, word: SpokenWord, weight: Double)] = []
        for verse in start...end {
            guard let offset = chunk.verseCharOffsets[verse] else { continue }
            for word in queue[verse] where !word.text.isEmpty {
                let (position, overflow) = word.charStart.addingReportingOverflow(offset)
                guard !overflow, position >= 0, position < length else { continue }
                // Keep original word slots for blanked terms and replacements
                // spanning multiple words. Include punctuation in the prior word.
                let pause: Double
                if KokoroChunks.ends(word.text, punctuation: ".!?") { pause = 11 }
                else if KokoroChunks.ends(word.text, punctuation: ",;:") { pause = 5 }
                else { pause = 0 }
                let weight = Double(word.text.utf16.count) + 2.2 + pause
                spoken.append((position, verse, word, weight))
            }
        }
        spoken.sort { $0.start < $1.start }
        let total = spoken.reduce(0.0) { $0 + $1.weight }
        var elapsed = 0.0
        events = spoken.map { item in
            defer { elapsed += item.weight }
            return Event(seconds: elapsed / total * duration, verseIndex: item.verse, word: item.word)
        }
    }

    /// Report every crossed onset once, even if a callback missed a whole verse.
    /// Stale clock ticks after a forward move must never rewind highlighting.
    public mutating func advance(to seconds: Double) -> ArraySlice<Event> {
        let first = next
        if seconds.isFinite {
            while next < events.count, events[next].seconds <= seconds { next += 1 }
        }
        return events[first..<next]
    }

    /// Explicit seeks replace the highlighted word without replaying skipped
    /// verses. The next clock tick continues after the restored position.
    @discardableResult public mutating func seek(to seconds: Double) -> Event? {
        guard seconds.isFinite else { return nil }
        var lower = 0, upper = events.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if events[middle].seconds <= seconds { lower = middle + 1 }
            else { upper = middle }
        }
        next = lower
        return next == 0 ? nil : events[next - 1]
    }
}

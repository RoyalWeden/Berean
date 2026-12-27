import Foundation
import BereanBible
import BereanText

typealias Preview = LexiconOccurrenceDisplay
typealias Index = LexiconOccurrenceIndex

func verifySameCorpus(_ existing: LexiconEntrySnapshot, _ tagged: LexiconEntrySnapshot) {
    precondition(existing.entry == tagged.entry && existing.related == tagged.related)
    precondition(existing.previous == tagged.previous && existing.next == tagged.next)
    precondition(existing.truncated == tagged.truncated && existing.occurrences.count == tagged.occurrences.count)
    for (before, after) in zip(existing.occurrences, tagged.occurrences) {
        var raw = before
        raw.matchWordIndices = []
        precondition(raw == after)
    }
}

func verifyFilters(_ index: Index, _ rows: [LexiconOccurrence]) async throws {
    precondition(index.rows == Array(rows.indices) && index.scopedCount == rows.count)
    let first = rows.first!
    let scoped = rows.indices.filter { rows[$0].textId == first.textId && rows[$0].bookId == first.bookId }
    let words = Set(scoped.flatMap { index.previews[$0].spans.map(\.wording) }.prefix(4))
    let selected = scoped.filter { words.isEmpty || !index.previews[$0].renderings.isDisjoint(with: words) }
    let ordered = selected.sorted {
        index.previews[$0].matching(words).count > index.previews[$1].matching(words).count
    }
    let expected = Preview.grouped(ordered, selected: words, preview: { index.previews[$0] }, id: { $0 })
    let filter = Index.Filter(edition: first.textId, book: first.bookId, words: words, mostMatches: true, grouped: true)
    let filtered = try await index.filtered(rows, by: filter)
    precondition(filtered.rows == expected.rows && filtered.headings == expected.headings)
    precondition(filtered.scopedCount == scoped.count && filtered.books[first.bookId] == scoped.count)
    let expectedForms = scoped.reduce(into: [String: Int]()) { counts, i in
        for word in index.previews[i].renderings { counts[word, default: 0] += 1 }
    }
    precondition(filtered.forms == expectedForms)
    precondition(filtered.orderedWords == expectedForms.sorted { (-$0.value, $0.key) < (-$1.value, $1.key) }.map(\.key))
    let found = try await filtered.find("chápter", in: rows, editions: [:]) { "Chapter " + String($0.chapter) }
    precondition(found.rows == filtered.rows && found.count >= found.rows.count)
    let cleared = try await filtered.filtered(rows, by: .init())
    precondition(cleared.rows == index.rows && cleared.forms == index.forms)
    let absent = try await index.filtered(rows, by: .init(book: "__absent"))
    precondition(absent.rows.isEmpty && absent.forms.isEmpty)
}


let first = Preview(text: "First, of the firstfruits.", tagged: "First,{H7225} of{} the{} firstfruits.{H1061}",
                    edition: "kjva", number: "H7225")
precondition(first.renderings == ["first"] && first.spans.map(\.range) == [0..<1])
precondition(Preview.core(first.words[0]) == "First")
let absent = Preview(text: "An article", tagged: nil, edition: "kjva", number: "H7225")
let unsupported = Preview(text: "In the beginning", tagged: "In{G1722} beginning{G746}", edition: "lxx", number: "G746")
let mismatch = Preview(text: "In the beginning", tagged: "In{G1722} beginning{G746} was{}", edition: "lxx", number: "G746")
precondition(absent.spans.isEmpty && unsupported.spans.isEmpty && mismatch.spans.isEmpty)
let unspoken = Preview(text: "God created", tagged: "God{H430} created{H1254} ~{H853}", edition: "kjva", number: "H853")
precondition(unspoken.renderings.isEmpty)
let groups = Preview(text: "“God-ward” Lord’s", tagged: "“God-ward”{H430} Lord's{H430}", edition: "kjva", number: "H430")
precondition(groups.renderings == ["god-ward", "lord's"] && Preview.core(groups.words[0]) == "God-ward")
let rule = WordReplacerRule(id: "name", queries: [], replacement: "Sacred Name", wholeWord: true, enabled: true, strongsNum: "H3068")
let restored = Preview(text: "The Lord spoke.", tagged: "The{} LORD{H3068} spoke.{H1696}", edition: "kjva",
                       number: "H3068", replacerEnabled: true, rules: [rule])
precondition(restored.words == ["Sacred", "Name", "spoke."] && restored.renderings == ["sacred name"])
precondition(restored.spans.map(\.range) == [0..<2])
let join = WordReplacerRule(id: "join", queries: ["the first"], replacement: "first", wholeWord: true, enabled: true)
let shift = Preview(text: "the first day", tagged: "the{} first{G746} day{G2250}", edition: "lxx",
                    number: "G746", replacerEnabled: true, rules: [join])
precondition(shift.words == ["first", "day"] && shift.spans.isEmpty)
let long = Array(repeating: "context", count: 22)
let separated = Preview(text: (["first"] + long + ["last"]).joined(separator: " "),
                        tagged: (["first{G746}"] + long.map { $0 + "{}" } + ["last{G746}"]).joined(separator: " "),
                        edition: "lxx", number: "G746")
let excerpts = separated.windows(for: separated.spans, context: 24, expanded: false)
precondition(excerpts == [0..<4, 20..<24])
precondition(separated.windows(for: separated.matching(["last"]), context: 24, expanded: false) == [20..<24])
precondition(separated.windows(for: [], context: 24, expanded: true) == [0..<24])
let choices = [absent, first, separated, groups]
let sorted = Preview.grouped(choices.indices.map { $0 }, selected: [], preview: { choices[$0] }, id: { $0 })
precondition(sorted.rows == [1, 2, 3, 0] && sorted.headings[1] == .init(wording: "first", count: 2))
precondition(sorted.headings[0] == .init(wording: nil, count: 1))
print("Verified tag-only matches, punctuation, particles, replacements, missing alignment, filtered windows and grouping")

precondition(Index.canShowFirstPage(total: 1_000, filter: .init(), limit: 40))
precondition(!Index.canShowFirstPage(total: 1_000, filter: .init(grouped: true), limit: 40))
precondition(!Index.canShowFirstPage(total: 1_000, filter: .init(), limit: 80))
precondition(!Index.canShowFirstPage(total: 1_000, filter: .init(edition: "lxx"), limit: 40))
if CommandLine.arguments.count > 1 {
    let data = CommandLine.arguments[1]
    let lexicon = LexiconService(lexiconPath: { data + ($0 == "H" ? "/strongs_hebrew.db" : "/strongs_greek.db") },
                                 textPath: { data + ($0 == "lxx" ? "/lxx_brenton.db" : "/kjva.db") })
    for id in ["H7225", "G746", "G26", "H853", "H3068", "G3588"] {
        guard let result = try await lexicon.loadEntrySnapshot(id) else { fatalError("Missing entry \(id)") }
        let tagged = try await lexicon.loadTaggedEntrySnapshot(id)!
        verifySameCorpus(result, tagged)
        let limited = try await lexicon.loadTaggedEntrySnapshot(id, quickLimit: 60)!
        let originalLimited = try await lexicon.loadEntrySnapshot(id, quickLimit: 60)!
        verifySameCorpus(originalLimited, limited)
        let rows = tagged.occurrences
        let unchanged = try await Index.prepare(tagged, filter: .init(), replacerEnabled: false, rules: [])
        let raw = unchanged.previews
        try await verifyFilters(unchanged, rows)
        let page = try await Index.prepare(tagged, filter: .init(), replacerEnabled: true,
                                           rules: WordReplacer.defaultRules, firstPageOnly: true)
        precondition(page.rows == Array(rows.indices.prefix(40)))
        let indexed = try await Index.prepare(tagged, filter: .init(), replacerEnabled: true,
                                              rules: WordReplacer.defaultRules, preparedPrefix: page.previews)
        try await verifyFilters(indexed, rows)
        if id == "H3068" {
            let hits = try await indexed.find("YEHOVAH", in: rows, editions: [:]) { _ in "" }
            // H3069 can render the same name in these passages. Find searches
            // all visible words, whereas the highlights are strictly H3068.
            let expected = indexed.previews.reduce(0) {
                $0 + $1.text.lowercased().components(separatedBy: "yehovah").count - 1
            }
            precondition(hits.rows == indexed.rows && hits.count == expected)
        }
        if id == "G3588" {
            let full = try await indexed.filtered(rows, by: .init(grouped: true))
            precondition(full.rows.count == 27_490 && full.headings.count == 1_517)
            precondition(full.previews.reduce(0) { $0 + $1.spans.count } == 76_164)
            let cancelled = Task {
                withUnsafeCurrentTask { $0?.cancel() }
                return try await Index.prepare(tagged, filter: .init(), replacerEnabled: true, rules: WordReplacer.defaultRules)
            }
            do {
                _ = try await cancelled.value
                fatalError("Cancelled work returned a partial index")
            } catch is CancellationError {}
        }
        let grouping = Preview.grouped(Array(rows.indices), selected: [], preview: { raw[$0] }, id: { $0 })
        precondition(grouping.rows.sorted() == Array(rows.indices))
        precondition(grouping.headings.values.reduce(0) { $0 + $1.count } == rows.count)
        if id == "H7225" {
            precondition(rows.count == 49 && grouping.headings.count == 9)
            precondition(raw.reduce(0) { $0 + $1.spans.count } == 51)
            let exodus = rows.firstIndex { $0.bookId == "EXO" && $0.chapter == 23 && $0.verseNum == 19 }!
            let deuteronomy = rows.firstIndex { $0.bookId == "DEU" && $0.chapter == 18 && $0.verseNum == 4 }!
            let composite = rows.firstIndex { $0.bookId == "DEU" && $0.chapter == 26 && $0.verseNum == 10 }!
            precondition(raw[exodus].renderings == ["first"])
            precondition(raw[deuteronomy].renderings == ["first", "firstfruit"])
            precondition(raw[composite].renderings == ["firstfruits"])
            let narrowed = Preview.grouped([deuteronomy], selected: ["first"], preview: { raw[$0] }, id: { $0 })
            precondition(narrowed.headings[deuteronomy]?.wording == "first")
            let quick = try await lexicon.loadEntrySnapshot(id, quickLimit: 60)!
            precondition(quick.occurrences.count == rows.count && !quick.truncated)
        }
        if id == "H853" { precondition(raw.allSatisfy { $0.renderings.isEmpty }) }
        if id == "G746" {
            let genesis = rows.firstIndex { $0.bookId == "GEN" && $0.chapter == 1 && $0.verseNum == 1 && $0.textId == "lxx" }!
            precondition(raw[genesis].renderings == ["beginning"])
        }
        var marked = 0
        var unaligned = 0
        for i in rows.indices {
            let row = rows[i]
            let preview = indexed.previews[i]
            if i < 40 || i % 101 == 0 {
                let single = Preview(row, entry: result.entry, replacerEnabled: true, rules: WordReplacer.defaultRules)
                precondition(single.spans == preview.spans && single.text.utf8.elementsEqual(preview.text.utf8))
            }
            for version in [raw[i], preview] {
                let matches = version.spans
                let words = version.words
                let windows = version.windows(for: matches, context: 26, expanded: false, in: words)
                precondition(windows.allSatisfy { $0.lowerBound >= 0 && $0.upperBound <= words.count })
                for span in matches {
                    precondition(windows.contains(where: { $0.lowerBound <= span.range.lowerBound && $0.upperBound >= span.range.upperBound }))
                }
            }
            if preview.spans.isEmpty { unaligned += 1 } else { marked += 1 }
            if id == "H3068", row.bookId == "GEN", row.chapter == 2, row.verseNum == 4 {
                precondition(preview.renderings == ["yehovah"])
            }
        }
        print("\(id) · \(rows.count) verses · \(marked) with visible marks · \(unaligned) without a verified word")
    }
}

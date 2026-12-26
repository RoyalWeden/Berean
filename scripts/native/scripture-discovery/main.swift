import Foundation
import BereanBible
import BereanText

let data = CommandLine.arguments[1]
let databases = [
    "kjva": "kjva", "lxx": "lxx_brenton", "kjv": "kjv", "apoc_elijah": "apoc_elijah",
    "didache": "didache_hoole", "recog_clement": "recog_clement"
]
let bible = BibleService { id in databases[id].map { data + "/" + $0 + ".db" } }
let lexicon = LexiconService(lexiconPath: { data + ($0 == "H" ? "/strongs_hebrew.db" : "/strongs_greek.db") },
                             textPath: { id in databases[id].map { data + "/" + $0 + ".db" } })
let editions = ["kjva", "lxx", "apoc_elijah", "didache", "recog_clement"]
var books: [CatalogBook] = []
for text in editions {
    books += await bible.getBooks(text).map { CatalogBook(textId: text, book: $0) }
}
let catalog = DiscoveryCatalog(bookCatalog: books, explicitKJVBooks: await bible.getBooks("kjv"))
func request(_ raw: String, in texts: [String] = editions, preferred: String? = nil, replacer: Bool = false) -> ScriptureDiscovery {
    ScriptureDiscovery(query: raw, qualified: catalog.editionQualifiedQuery(raw), texts: texts, preferred: preferred,
                        replacer: replacer, rules: WordReplacer.defaultRules)
}

func verify(_ raw: String, _ texts: [String]?, _ preferred: String?, _ edition: String, _ book: String, _ chapter: Int, _ verse: Int?) {
    let destination = catalog.resolveSearchPassage(raw, in: texts, preferring: preferred)
    precondition(destination?.textId == edition && destination?.bookId == book
                 && destination?.chapter == chapter && destination?.verse == verse, "\(raw) => \(String(describing: destination))")
}
verify("Psalm 3", ["lxx"], "kjva", "lxx", "PSA", 3, nil)
verify("Psalm 3", ["kjva"], "lxx", "kjva", "PSA", 3, nil)
verify("Psalm 3", ["kjva", "lxx"], "lxx", "lxx", "PSA", 3, nil)
verify("Psalm 3", ["kjva", "lxx"], "didache", "kjva", "PSA", 3, nil)
verify("John 3", ["lxx", "kjva"], "lxx", "kjva", "JHN", 3, nil)
verify("Jude 5", ["kjva"], "lxx", "kjva", "JUD", 1, 5)
verify("Obadiah 3", nil, "kjva", "kjva", "OBA", 1, 3)
verify("rec 7 6", nil, "kjva", "recog_clement", "RCL7", 6, nil)
verify("Apocalypse of Elijah", ["apoc_elijah"], "kjva", "apoc_elijah", "AEL", 1, nil)
verify("didache", nil, "kjva", "didache", "DID", 1, nil)
verify("KJV: John 3:16", ["lxx"], "lxx", "kjv", "JHN", 3, 16)
precondition(catalog.resolveSearchPassage("John 3", in: ["lxx"], preferring: "kjva") == nil)
precondition(catalog.resolveSearchPassage("Psalm 3", in: [], preferring: "kjva") == nil)
precondition(catalog.resolveSearchPassage("faith", in: editions, preferring: "kjva") == nil)
precondition(catalog.editionQualifiedQuery("John 3:16") == nil)
print("Verified source restrictions, explicit editions, one-book and one-chapter addresses, Recognitions shorthand")

for term in ["the beginning", "“the beginning”", "\"the beginning\""] {
    precondition(ScriptureDisplayQuery.label(term) == "“the beginning”")
}
precondition(ScriptureDisplayQuery.label("“the be") == "“the be")
precondition(ScriptureDisplayQuery.label("Yehovah’s") == "“Yehovah’s”")

let ordinary = request("faith")
let inline = try await ordinary.verses(limit: 2, bible: bible, lexicon: lexicon)
let full = await ScriptureSearch.run("faith", in: editions, mode: .all, replacer: false, bible: bible)
precondition(inline.hits == Array(full.hits.prefix(2)) && inline.hasMore)
let restored = request("faith", replacer: true)
precondition(restored.offersSamples && ordinary != restored && ordinary != request("faith", in: ["lxx"]))
let restoredInline = try await restored.verses(limit: 2, bible: bible, lexicon: lexicon)
precondition(restoredInline.hits == inline.hits)
precondition(ordinary.parsed.matchTitle == "Prefix" && ordinary.offersSamples)
let definitions = try await ordinary.words(lexicon: lexicon)
precondition(Set(definitions.map(\.strongsNum)) == ["G4102", "H530"])
precondition(!request("G3588").offersSamples && !request("G3588 faith").offersSamples)
precondition(!request("Yehovah", replacer: true).offersSamples)
precondition(!request("lxx: faith").offersLexicon)
precondition(!request("“faith”").offersLexicon)
for alias in ["lxx:", "Septuagint:", "Brenton:"] {
    let q = request(alias + " faith", in: ["kjva"], preferred: "kjva")
    precondition(q.keyword == "faith" && q.texts == ["lxx"] && q.edition == "lxx")
    let hits = try await q.verses(limit: 20, bible: bible, lexicon: lexicon)
    precondition(hits.hits.count == 20 && hits.hits.allSatisfy { $0.textId == "lxx" })
}
let limited = try await request("bethlehem", in: ["apoc_elijah"]).verses(limit: 24, bible: bible, lexicon: lexicon)
precondition(limited.hits.isEmpty && !limited.hasMore)
let excluded = try await request("faith", in: [], preferred: "kjva").verses(limit: 2, bible: bible, lexicon: lexicon)
precondition(excluded.hits.isEmpty && !excluded.hasMore)
let ordered = try await request("faith", preferred: "lxx").verses(limit: 24, bible: bible, lexicon: lexicon)
precondition(ordered.hits.count == 24 && ordered.hits.allSatisfy { $0.textId == "lxx" })
let ascii = try await request("\"the beginning\"").verses(limit: 20, bible: bible, lexicon: lexicon)
let smart = try await request("“the beginning”").verses(limit: 20, bible: bible, lexicon: lexicon)
precondition(ascii.hits == smart.hits && !smart.hits.isEmpty)
let phraseInLXX = try await request("lxx: “the beginning”").verses(limit: 20, bible: bible, lexicon: lexicon)
precondition(!phraseInLXX.hits.isEmpty && phraseInLXX.hits.allSatisfy { $0.textId == "lxx" })
let quoted = request("“faith”", in: ["kjva"])
let whole = try await quoted.verses(limit: 500, bible: bible, lexicon: lexicon)
let prefixes = try await request("faith", in: ["kjva"]).verses(limit: 500, bible: bible, lexicon: lexicon)
precondition(quoted.parsed.matchTitle == "Whole word" && prefixes.hits.count > whole.hits.count)
let cache = ScriptureSearchSnippetCache()
let marking = ScriptureMatchDisplay(query: quoted.parsed, replacerEnabled: false, rules: [])
for hit in whole.hits {
    let snippet = cache.snippet(for: hit, replacerEnabled: false, rules: [])
    precondition(!marking.ranges(in: snippet).isEmpty)
}
let mixed = request("G5485 race", in: ["kjva"])
let bridge = try await mixed.verses(limit: 8, bible: bible, lexicon: lexicon)
precondition(!bridge.hits.isEmpty)
let residual = ScriptureMatchDisplay(query: mixed.parsed, replacerEnabled: false, rules: [])
for hit in bridge.hits {
    let snippet = cache.snippet(for: hit, replacerEnabled: false, rules: [])
    let parts = residual.ranges(in: snippet).map { String(snippet.text[$0]).lowercased() }
    precondition(parts.contains("race") && parts.contains(where: { $0.contains("grace") }))
}
let task = Task {
    withUnsafeCurrentTask { $0?.cancel() }
    return try await ordinary.verses(limit: 2, bible: bible, lexicon: lexicon)
}
do {
    _ = try await task.value
    fatalError("Cancelled request produced rows")
} catch is CancellationError {}
print("Verified \(prefixes.hits.count) prefixes, \(whole.hits.count) whole words, curly and straight quotes, scoped empty results, mixed Strong’s, lexicon words, cancellation")

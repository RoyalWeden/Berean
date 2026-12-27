import SwiftUI
import BereanBible

extension ScriptureDiscovery {
    @MainActor init(_ query: String, app: AppModel, texts: [String]? = nil, preferred: String? = nil) {
        self.init(query: query, qualified: app.editionQualifiedQuery(query),
                  texts: texts ?? availableTexts.map(\.id), preferred: preferred,
                  replacer: app.wordReplacerEnabled, rules: app.wordReplacerRules)
    }

    struct Verse: Identifiable {
        let hit: ScriptureHit
        let excerpt: AttributedString
        var id: String { "\(hit.textId)|\(hit.bookId)|\(hit.chapter)|\(hit.verseNum)" }
        var passage: ResolvedPassage {
            ResolvedPassage(textId: hit.textId, bookId: hit.bookId, chapter: hit.chapter, verse: hit.verseNum)
        }
    }

    @MainActor func rows(_ hits: [ScriptureHit]) -> [Verse] {
        let display = ScriptureMatchDisplay(query: parsed, replacerEnabled: replacer, rules: rules)
        let cache = ScriptureSearchSnippetCache()
        return hits.map { hit in
            let snippet = cache.snippet(for: hit, replacerEnabled: replacer, rules: rules, windowed: !display.isPhrase)
            let ranges = display.ranges(in: snippet)
            var excerpt = AttributedString(snippet.text)
            for range in ranges {
                guard let start = AttributedString.Index(range.lowerBound, within: excerpt),
                      let end = AttributedString.Index(range.upperBound, within: excerpt) else { continue }
                excerpt[start..<end].font = .callout.weight(.semibold)
                excerpt[start..<end].foregroundColor = .primary
            }
            if let start = ScriptureMatchDisplay.compactStart(in: snippet.text, matches: ranges, after: 42),
               let offset = AttributedString.Index(start, within: excerpt) {
                excerpt = AttributedString("… ") + AttributedString(excerpt[offset...])
            }
            return Verse(hit: hit, excerpt: excerpt)
        }
    }

    struct Samples {
        let request: ScriptureDiscovery
        let verses: [Verse]
        let words: [LexiconEntry]

        @MainActor static func load(_ request: ScriptureDiscovery, app: AppModel) async throws -> Self {
            try await Task.sleep(for: .milliseconds(210))
            try Task.checkCancellation()
            let bible = app.bible
            let lexicon = app.lexicon
            async let words = request.words(lexicon: lexicon)
            let result = try await request.verses(limit: 2, bible: bible, lexicon: lexicon)
            let entries = try await words
            try Task.checkCancellation()
            return Self(request: request, verses: request.rows(result.hits), words: entries)
        }
    }
}

struct ScriptureDiscoveryRow: View {
    let verse: ScriptureDiscovery.Verse

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(verse.passage.label).font(.subheadline.weight(.medium))
                Spacer(minLength: 6)
                Text(textInfo(verse.hit.textId).short).font(.caption).foregroundStyle(.secondary)
            }
            Text(verse.excerpt).font(.callout).foregroundStyle(.secondary).lineLimit(3)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
    }
}

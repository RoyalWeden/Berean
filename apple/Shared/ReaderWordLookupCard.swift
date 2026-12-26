import SwiftUI
import BereanBible
import BereanText

/// A quick lookup lives outside TextKit. It never inserts codes in the verse
/// or moves the scroll limit. Opening the full entry is an explicit action.
struct ReaderWordLookupCard: View {
    let lookup: ReaderWordLookup?
    let untagged: Bool
    let open: (String) -> Void
    let showCodes: () -> Void
    let done: () -> Void
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            if let lookup {
                ReaderWordDefinition(word: lookup.word, numbers: lookup.numbers, open: open, done: done)
                    .id(lookup)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .frame(maxWidth: 380)
                    .background { surface }
            } else {
                HStack(spacing: 6) {
                    #if os(macOS)
                    Text("Click a word")
                    #else
                    Text(untagged ? "No code here" : "Tap a word")
                    #endif
                    Button("Show All Codes", action: showCodes)
                        .foregroundStyle(Color.accentColor)
                        .buttonStyle(OptionButtonStyle())
                    Button("Done", action: done)
                        .fontWeight(.medium)
                        .buttonStyle(OptionButtonStyle())
                }
                .font(.callout)
                .padding(.leading, 14)
                .padding(.trailing, 6)
                .padding(.vertical, 3)
                .glassEffectCompat(interactive: true, backingOpacity: 0.5)
            }
        }
        .padding(.horizontal, 10)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("Reader.WordLookup")
    }

    @ViewBuilder private var surface: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        if reduceTransparency {
            shape.fill(.background)
        } else if #available(macOS 26, iOS 26, *) {
            shape.fill(.background.opacity(0.5)).glassEffect(.regular, in: shape)
        } else {
            shape.fill(.regularMaterial)
        }
    }
}

struct ReaderWordDefinition: View {
    @Environment(AppModel.self) private var app
    let word: String
    let numbers: [String]
    let open: (String) -> Void
    let done: () -> Void
    var doneTitle = "Done"
    @State private var choice: String?
    @State private var resolved: String?
    @State private var entry: LexiconEntry?

    private var number: String { choice ?? numbers.first ?? "" }

    var body: some View {
        let current = number
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(word).font(.headline).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                if numbers.count > 1 {
                    Menu {
                        ForEach(numbers, id: \.self) { id in
                            Button { choice = id } label: {
                                if id == current { Label(id, systemImage: "checkmark") }
                                else { Text(id) }
                            }
                        }
                    } label: {
                        Text(current).monospacedDigit()
                    }
                    .fixedSize()
                    .accessibilityLabel("Strong’s number, \(numbers.count) available")
                    .accessibilityValue(current)
                } else {
                    Text(current).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                }
                Button(doneTitle, action: done).buttonStyle(OptionButtonStyle())
            }
            if resolved == current, let entry {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(entry.lemma).font(.title3).lineLimit(1)
                    Text(entry.transliteration).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
                Text(meaning(entry)).font(.callout).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            } else if resolved == current {
                Text("No definition available for \(current).").font(.callout).foregroundStyle(.secondary)
            } else {
                ProgressView().controlSize(.small).accessibilityLabel("Looking up \(current)")
            }
            Button("Entry and Occurrences", systemImage: "character.book.closed") { open(current) }
                .buttonStyle(OptionButtonStyle())
                .foregroundStyle(Color.accentColor)
                .accessibilityHint("Open the complete lexicon entry for \(current)")
        }
        .task(id: current) {
            let result = await app.lexicon.entry(current)
            guard !Task.isCancelled, number == current else { return }
            entry = result
            resolved = current
        }
    }

    private func meaning(_ entry: LexiconEntry) -> String {
        let gloss = entry.gloss.trimmingCharacters(in: .whitespacesAndNewlines)
        let meaning = gloss.isEmpty ? entry.definition : gloss
        return app.wordReplacerEnabled ? WordReplacer.apply(meaning, rules: app.wordReplacerRules) : meaning
    }
}

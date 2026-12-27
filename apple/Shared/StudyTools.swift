import Foundation
import BereanReference
import BereanStore

/// Only these stable identifiers are saved as recents. Queries, contacts,
/// message drafts and passages never enter the tools preference.
enum StudyTool: String, CaseIterable, Identifiable {
    case trail, messages, tags, scripture, lexicon, notes, history, calendar, gettingStarted

    var id: String { rawValue }

    var details: (title: String, symbol: String, summary: String, keywords: String) {
        switch self {
        case .trail: ("Study Trail", "point.topleft.down.to.point.bottomright.curvepath",
                      "Collect passages and trace their connections.", "record recording map stops journey")
        case .messages: ("Messages", "bubble.left.and.text.bubble.right",
                         "Private conversations on this device.", "local chat draft question reference")
        case .tags: ("Tags", "tag", "Browse tagged passages in a list or graph.", "topics organize labels")
        case .scripture: ("Scripture Search", "text.magnifyingglass",
                          "Find a word or phrase across texts.", "advanced bible verses books filter")
        case .lexicon: ("Lexicon", "character.book.closed",
                        "Look up a Hebrew or Greek word.", "strong strongs strong’s number dictionary definition")
        case .notes: ("Notes", "note.text", "Read and organize your notes.", "folders writing sticky")
        case .history: ("History", "clock.arrow.circlepath", "Return to a recent passage or search.", "visited")
        case .calendar: ("Calendar", "calendar", "Find daily notes by date.", "today yesterday")
        case .gettingStarted: ("Getting Started", "checklist", "Learn the basics of reading and study.", "help guide")
        }
    }

    static func recent(_ value: String) -> [Self] {
        var seen = Set<Self>()
        return value.split(separator: ",").compactMap { Self(rawValue: String($0)) }
            .filter { seen.insert($0).inserted }.prefix(3).map { $0 }
    }

    func remembered(in value: String) -> String {
        ([self] + Self.recent(value).filter { $0 != self }).prefix(3).map(\.rawValue).joined(separator: ",")
    }

    static func matches(_ query: String, recent value: String) -> [Self] {
        let terms = query.replacingOccurrences(of: "'", with: "’").split(whereSeparator: \.isWhitespace)
        let recent = recent(value)
        let ordered = recent + allCases.filter { !recent.contains($0) }
        return ordered.filter { tool in
            let info = tool.details
            let fields = [info.title, info.summary, info.keywords].joined(separator: " ")
            return terms.allSatisfy { fields.localizedStandardContains(String($0)) }
        }
    }
}

/// Link addresses retain stored numbering while their labels use the reader's
/// numbering. Separate verse runs never turn into one larger passage.
struct StudyToolsPassage: Equatable {
    let textID: String
    let book: String
    let chapter: Int
    let ranges: [ClosedRange<Int>]
    let label: String
    let links: String

    init?(textID: String, book: String, chapter: Int, verses: Set<Int>, edition: String) {
        guard !textID.isEmpty, !edition.isEmpty, verses.allSatisfy({ (1...999).contains($0) }) else { return nil }
        let groups = consecutiveVerseRuns(verses)
        func title(_ runs: [ClosedRange<Int>]) -> String {
            let location = ResolvedPassage(textId: textID, bookId: book, chapter: chapter,
                                           verse: runs.first?.lowerBound, verseGroups: runs)
            return location.label + " · " + edition
        }
        var links = [String]()
        let parts = groups.isEmpty ? [[]] : groups.map { [$0] }
        for part in parts {
            let range = part.first
            let end = range.flatMap { $0.lowerBound < $0.upperBound ? $0.upperBound : nil }
            guard let url = DeepLink.nativeDevPassageURL(bookId: book, chapter: chapter, verse: range?.lowerBound,
                                                         endVerse: end, textId: textID) else { return nil }
            let target = url.absoluteString.replacingOccurrences(of: "(", with: "%28").replacingOccurrences(of: ")", with: "%29")
            links.append("[\(title(part))](\(target))")
        }
        self.textID = textID
        self.book = book
        self.chapter = chapter
        self.ranges = groups
        self.label = title(groups)
        self.links = links.joined(separator: "\n")
    }

    /// The existing store creates the trail and first stop separately. Surface
    /// partial completion so an interrupted write never invites a duplicate.
    func startTrail(in service: StudyTrailService, name: String, at time: Int64,
                    makeID: () -> String) throws -> (id: String, complete: Bool) {
        let id = try service.start(name: name.trimmingCharacters(in: .whitespacesAndNewlines), id: makeID(), at: time)
        let stop = makeID()
        do {
            guard try service.recordStop(trailId: id, id: stop, bookId: book, chapter: chapter,
                                         translation: textID, at: time) else { return (id, false) }
            // The store breaks equal timestamps by random connection IDs.
            for (index, range) in ranges.enumerated() {
                let end = range.lowerBound < range.upperBound ? range.upperBound : nil
                let link = StudyTrailService.Connection.Destination.scripture(bookId: book, chapter: chapter,
                                                                               verse: range.lowerBound, endVerse: end)
                guard try service.addConnection(link, id: makeID(), fromStopId: stop,
                                                trailId: id, at: time + Int64(index)) else { return (id, false) }
            }
            return (id, true)
        } catch { return (id, false) }
    }
}

/// Unsaved passage offers stay in memory until explicitly inserted or discarded.
/// Opening another thread, closing Messages, or changing workspace cannot consume one.
struct StudyMessageDraft: Equatable {
    private var offers: [String: [StudyToolsPassage]] = [:]

    func pending(in workspace: String) -> [StudyToolsPassage] { offers[workspace] ?? [] }

    mutating func discard(workspace: String) {
        offers[workspace] = nil
    }

    mutating func offer(_ passage: StudyToolsPassage, in workspace: String) {
        guard !pending(in: workspace).contains(passage) else { return }
        offers[workspace, default: []].append(passage)
    }

    mutating func remove(_ passage: StudyToolsPassage, in workspace: String) {
        offers[workspace]?.removeAll { $0 == passage }
        if offers[workspace]?.isEmpty == true { offers[workspace] = nil }
    }

    static func appending(_ passage: StudyToolsPassage, to draft: String) -> String {
        let separator = draft.isEmpty || draft.hasSuffix("\n") ? "" : "\n"
        return draft + separator + passage.links + "\n"
    }

    // Keep the existing Markdown message format. Expose a readable line in the
    // editor and retain its exact link only while its whole label is unchanged.
    private static let prefix = "](\(DeepLink.nativeDevScheme)://verse/"

    private static func label(of line: String) -> String? {
        guard line.hasPrefix("["), line.hasSuffix(")"), let marker = line.range(of: prefix) else { return nil }
        let label = line[line.index(after: line.startIndex)..<marker.lowerBound]
        let destination = line[marker.upperBound..<line.index(before: line.endIndex)]
        guard label.contains(" · "), !label.contains("]"), !destination.contains(")"),
              destination.contains("?text="), !destination.contains(where: \.isWhitespace) else { return nil }
        return String(label)
    }

    static func readable(_ stored: String) -> String {
        guard stored.contains(prefix) else { return stored }
        return stored.components(separatedBy: "\n").map { label(of: $0) ?? $0 }.joined(separator: "\n")
    }

    static func editing(_ text: String, previous: String) -> String {
        guard previous.contains(prefix) else { return text }
        let previousLines = previous.components(separatedBy: "\n")
        let titles = Set(previousLines.compactMap { label(of: $0) })
        var originals = [String: [String]]()
        for line in previousLines {
            // Plain text can precede a link with an identical visible title.
            // Preserve its place instead of turning the earlier line into a link.
            let title = label(of: line) ?? line
            if titles.contains(title) { originals[title, default: []].append(line) }
        }
        let edited = text.components(separatedBy: "\n")
        var seen = [String: Int]()
        return edited.map { line in
            guard let links = originals[line] else { return line }
            let index = seen[line, default: 0]
            seen[line] = index + 1
            return index < links.count ? links[index] : line
        }.joined(separator: "\n")
    }
}

import Foundation
import BereanReference
import BereanWorkspace

extension BereanWorkspace.Tab {
    /// Describe the destination from tab state, even if the legacy title is
    /// something like “One bible”. Do not load notes or expose recovery drafts.
    var studyLocation: String? {
        func value(_ raw: String?) -> String? {
            let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty ? nil : text
        }
        switch tabType {
        case .bible:
            guard let book = value(state["bookId"]?.stringValue?.string),
                  let chapter = state["chapter"]?.numberValue.flatMap(Int.init(exactly:)),
                  (0...9999).contains(chapter) else { return nil }
            let edition = state["translation"]?.stringValue?.string ?? "kjva"
            let viewport = state["compareMode"]?.boolValue == true ? nil
                : ReaderViewports.position(in: state, chapter: "\(edition)|\(book)|\(chapter)")
            func verseNumber(_ raw: Double?) -> Int? {
                guard let number = raw.flatMap(Int.init(exactly:)), (0...999_999).contains(number) else { return nil }
                return number
            }
            let explicit = verseNumber(state["verse"]?.numberValue)
            let verse = explicit ?? viewport.flatMap { $0.offset > 0 ? $0.verse : nil }
            let end = explicit == nil ? nil : verseNumber(state["endVerse"]?.numberValue)
            let passage = ResolvedPassage(textId: edition, bookId: book, chapter: chapter, verse: verse, endVerse: end)
            return passage.label
        case .search:
            return value(state["query"]?.stringValue?.string)
        case .lexicon:
            return value(state["strongsNum"]?.stringValue?.string) ?? value(state["searchQuery"]?.stringValue?.string)
        case .note:
            if state["noteId"]?.stringValue != nil {
                guard let name = value(title), !["untitled", "untitled note", "new note"].contains(name.lowercased())
                else { return nil }
                return name
            }
            switch state["listFolderId"]?.stringValue?.string {
            case "sys:daily": return "Daily Notes"
            case "sys:verse": return "Verse Notes"
            case "all": return "All Notes"
            case "trash": return "Recently Deleted"
            default: return nil
            }
        default: return nil
        }
    }
}

enum WorkspaceStudy {
    /// The current subject and one useful companion fit on a single line.
    /// Inputs are in the workspace's preferred preview order, not sidebar order.
    static func suggestion(_ tabs: [BereanWorkspace.Tab]) -> String? {
        func compact(_ value: String) -> String {
            let line = value.prefix(80).split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return line.count > 30 ? String(line.prefix(29)) + "…" : line
        }
        func subject(_ tab: BereanWorkspace.Tab) -> String? {
            guard let place = tab.studyLocation else { return nil }
            if tab.tabType == .bible, tab.state["translation"]?.stringValue?.string == "lxx" {
                return compact(place) + " LXX"
            }
            return compact(place)
        }
        guard let primary = tabs.first(where: { $0.studyLocation != nil }), let first = subject(primary) else { return nil }
        if primary.tabType == .bible {
            if primary.state["compareMode"]?.boolValue == true { return first + " · Compare" }
            if primary.state["showStrongs"]?.boolValue == true { return first + " · Word study" }
        }
        func different(_ tab: BereanWorkspace.Tab) -> Bool {
            guard tab.id != primary.id, let label = subject(tab) else { return false }
            return label.localizedCaseInsensitiveCompare(first) != .orderedSame
        }
        let companion = tabs.first { $0.isPinned && different($0) }
            ?? tabs.first { $0.tabType != primary.tabType && different($0) }
            ?? tabs.first(where: different)
        guard let companion, let next = subject(companion) else { return first }
        return first + " · " + next
    }
}

/// A view over open tabs only. The user’s order and the stable “Tab 2”
/// disambiguators never change when switching to Recents or filtering.
struct WorkspaceTabOrder {
    enum Mode: Hashable { case manual, recent }
    let pinned: [BereanWorkspace.Tab]
    let regular: [BereanWorkspace.Tab]
    let recent: [BereanWorkspace.Tab]

    init(tabs: [BereanWorkspace.Tab], recentIDs: [String]) {
        pinned = tabs.filter(\.isPinned)
        regular = tabs.filter { !$0.isPinned }
        var byID = Dictionary(regular.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        recent = recentIDs.compactMap { byID.removeValue(forKey: $0) }
    }
}

/// A temporary decision preview. Compare the complete selected destinations and
/// the exact copies to keep, so a title match or a reused id cannot authorize
/// a different archive or move between drawing the sheet and clicking its action.
struct WorkspaceTabReview: Equatable {
    let workspaceID: String
    let selected: [BereanWorkspace.Tab]
    let kept: [String: BereanWorkspace.Tab]

    init(workspaceID: String, selected: [BereanWorkspace.Tab], originals: [String: BereanWorkspace.Tab]) {
        self.workspaceID = workspaceID
        self.selected = selected
        var kept: [String: BereanWorkspace.Tab] = [:]
        for tab in selected { kept[tab.id] = originals[tab.id] }
        self.kept = kept
    }

    var ids: [String] { selected.map(\.id) }
    var keptCount: Int { Set(kept.values.map(\.id)).count }
}

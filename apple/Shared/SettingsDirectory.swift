import Foundation

enum SettingsPage: String, CaseIterable, Identifiable {
    case reading = "Reading", appearance = "Appearance", notes = "Notes"
    case workspaces = "Workspaces", history = "History", printing = "Print & Export"
    case shortcuts = "Shortcuts", about = "About"

    var id: Self { self }
    var symbol: String {
        switch self {
        case .reading: "book"
        case .appearance: "paintbrush"
        case .notes: "note.text"
        case .workspaces: "square.stack"
        case .history: "clock.arrow.circlepath"
        case .printing: "printer"
        case .shortcuts: "keyboard"
        case .about: "info.circle"
        }
    }
}

/// Each result leads to the existing control, never to an executable action.
/// The index is fixed UI text only. User notes, names and history stay out.
enum SettingsTopic: CaseIterable, Identifiable {
    case edition, typography, verseStyle, replacement, interaction
    case appearance, palette, customThemes
    #if os(iOS)
    case haptics
    #endif
    case notesFont, references, recognition, editing, snapshots, navigation, retention, printing, shortcuts, help, library

    var id: Self { self }
    var page: SettingsPage { description.page }
    var title: String { description.title }

    private var description: (page: SettingsPage, title: String, keywords: String) {
        switch self {
        case .edition: (.reading, "Default text and edition", "bible scripture translation kjva lxx septuagint shepherd of hermas taylor roberts donaldson")
        case .typography: (.reading, "Scripture font, size and spacing", "text width larger smaller zoom compact comfortable spacious wide narrow typeface serif georgia palatino mono")
        case .verseStyle: (.reading, "Verse numbers and red letters", "scripture words of yeshua jesus color colour")
        case .replacement: (.reading, "Word Replacer", "word replacement replacements replace names strongs rules divine restore jesus yeshua")
        #if os(macOS)
        case .interaction: (.reading, "Chapter gestures, highlights and layout", "pull to change chapters copy verses highlighting clipboard underline idioms default new scripture tabs")
        #else
        case .interaction: (.reading, "Chapter gestures and highlights", "pull to change chapters copy verses highlighting clipboard")
        #endif
        case .appearance: (.appearance, "App theme", "system light dark mode")
        case .palette: (.appearance, "Reading theme", "scripture page color colour background accent preset preview")
        case .customThemes: (.appearance, "Custom themes", "create edit new duplicate delete palette accent color colour")
        #if os(iOS)
        case .haptics: (.appearance, "Haptic feedback", "vibrate vibration tap verse selection turn chapter")
        #endif
        case .notesFont: (.notes, "Notes font", "typeface serif georgia palatino mono")
        case .references: (.notes, "Scripture and Strong’s references", "detect automatic links strongs numbers suggest blocks")
        case .recognition: (.notes, "Format Scripture blocks", "pasted passage recognition text match threshold")
        case .editing: (.notes, "Typing, trash and default status", "check spelling confirm before moving notes to trash delete em dash new notes")
        case .snapshots: (.workspaces, "Saved snapshots", "save workspace session open rename delete restore")
        case .navigation: (.history, "Back and Forward", "pages per tab navigation depth limit clear")
        case .retention: (.history, "History log", "entries kept retention limit clear erase")
        case .printing: (.printing, "Print settings", "output printed notes manuscript presets compact standard spacious page paper size margins font title grayscale colour color")
        case .shortcuts: (.shortcuts, "Keyboard shortcuts", "hotkeys commands keys")
        case .help: (.about, "Getting started and hints", "help onboarding tutorial checklist replay reset tips")
        case .library: (.about, "Version, texts and library", "installed data location storage development build sync")
        }
    }

    static func matching(_ query: String, themeNames: [String] = [], textNames: [String] = []) -> [Self] {
        let terms = words(query)
        guard !terms.isEmpty else { return [] }
        return allCases.filter { topic in
            let entry = topic.description
            var text = entry.page.rawValue + " " + entry.title + " " + entry.keywords
            if topic == .palette { text += " " + themeNames.joined(separator: " ") }
            if topic == .edition { text += " " + textNames.joined(separator: " ") }
            return terms.allSatisfy { text.localizedStandardContains($0) }
        }
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: "’", with: "").replacingOccurrences(of: "'", with: "")
            .split(whereSeparator: { $0.isWhitespace || $0 == "+" }).map(String.init)
    }

    /// A modifier with a key must match a chord, not a stray letter in the
    /// name of a command. Also allow natural language and raw key symbols.
    static func shortcuts(_ list: [(String, String)], matching query: String) -> [(String, String)] {
        let symbols = ["⌘": "cmd", "⌥": "opt", "⌃": "ctrl", "⇧": "shift", "←": "left", "→": "right",
                       "↩": "return", "−": "-"]
        let aliases = ["command": "cmd", "option": "opt", "alt": "opt", "control": "ctrl", "enter": "return"]
        func tokens(_ value: String) -> [String] {
            let expanded = value.map { symbols[String($0)].map { " " + $0 + " " } ?? String($0) }.joined()
            return words(expanded).map { aliases[$0] ?? $0 }
        }
        let terms = tokens(query)
        guard !terms.isEmpty else { return query.allSatisfy(\.isWhitespace) ? list : [] }
        let modifiers = Set(["cmd", "opt", "ctrl", "shift"])
        let nonModifiers = terms.filter { !modifiers.contains($0) }
        let requested = Set(terms)
        let chord = terms.count > 1 && nonModifiers.count == 1 &&
            (nonModifiers[0].count == 1 || ["tab", "return", "left", "right"].contains(nonModifiers[0]))
        return list.filter { keys, title in
            if chord {
                let parts = keys.split(whereSeparator: \.isWhitespace).map { tokens(String($0)) }
                if parts.contains(where: { Set($0) == requested }) { return true }
                // A displayed range such as ⌘1 … ⌘5 also includes ⌘2, ⌘3 and ⌘4.
                guard parts.count >= 3, parts[1] == ["…"],
                      parts[0].dropLast() == parts[2].dropLast(),
                      let first = parts[0].last.flatMap(Int.init), let last = parts[2].last.flatMap(Int.init),
                      let number = Int(nonModifiers[0]), first < number, number < last else { return false }
                return Set(parts[0].dropLast()) == requested.intersection(modifiers)
            }
            let labels = tokens(title + " " + keys)
            return terms.allSatisfy { term in
                labels.contains { term.count == 1 || modifiers.contains(term) ? $0 == term : $0.localizedStandardContains(term) }
            }
        }
    }
}

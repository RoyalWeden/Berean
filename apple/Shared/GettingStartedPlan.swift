import Foundation
import BereanBible

/// Presentation only. Reopening the guide does not change a preference or move
/// the reader. A task runs only after its own button is pressed.
enum GettingStartedPlan {
    enum Action: Equatable {
        case read(ResolvedPassage)
        case search
        case note
    }

    static let sampleQuery = "wisdom"

    static func supportsReading(_ text: String) -> Bool {
        text == "kjv" || availableTexts.contains(where: { $0.id == text })
    }

    static func choices(current: String, matching query: String = "") -> [TextInfo] {
        var texts = availableTexts
        // Mirror Settings, including a legacy default that isn't in the picker.
        if !texts.contains(where: { $0.id == current }) { texts.append(textInfo(current)) }
        let words = query.split(whereSeparator: \.isWhitespace)
        return texts.filter { text in
            let label = [text.name, text.short, text.id, text.section].joined(separator: " ")
            return words.allSatisfy { label.localizedStandardContains(String($0)) }
        }
    }

    /// Never assume that a text has Genesis or starts at chapter 1. Retry uses
    /// the read-only service directly, not a potentially empty cached book list.
    static func firstPassage(in text: String, bible: BibleService) async -> ResolvedPassage? {
        guard supportsReading(text) else { return nil }
        let books = await bible.getBooks(text)
        for book in books {
            guard !Task.isCancelled else { return nil }
            if let chapter = await bible.chapterNumbers(book.id, textId: text).first {
                return ResolvedPassage(textId: text, bookId: book.id, chapter: chapter, verse: nil)
            }
        }
        return nil
    }
}

extension AppModel {
    /// Use the same departure check as the editor before *creating* anything.
    /// A blocked save keeps the guide and current tab in place.
    func performStartingTask(_ action: GettingStartedPlan.Action) -> String? {
        if case .read(let passage) = action, passage.textId != defaultText {
            return "Your default text changed. Choose Read again to open the new text."
        }
        guard mayChangePane() else {
            return "The current note couldn’t be saved. Close this guide and check the note before continuing."
        }
        switch action {
        case .read(let passage):
            visitScripture(passage, intent: .currentTab)
        case .search:
            openSearch(GettingStartedPlan.sampleQuery, intent: .currentTab)
        case .note:
            guard notes != nil, let id = newNote(openEditor: false) else {
                return "The note couldn’t be created. Check your library and try again."
            }
            openNote(id, intent: .currentTab)
        }
        return nil
    }
}

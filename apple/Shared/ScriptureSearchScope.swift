import BereanBible
import Foundation

extension AppModel {
    /// Keep the unlisted KJV edition accessible to an explicit search or a
    /// restored tab without adding a duplicate Bible to ordinary searches.
    func searchBookCatalog(for texts: [String]) -> [CatalogBook] {
        guard texts.contains("kjv"), let legacy = explicitKJVBooks else { return bookCatalog }
        return bookCatalog + legacy.map { CatalogBook(textId: "kjv", book: $0) }
    }
}

enum ScriptureScopeConflict: Equatable {
    case edition, group, books
}

extension ScriptureChapterScope.Filters {
    var textChoices: [TextInfo] {
        texts.contains("kjv") ? [textInfo("kjv")] + availableTexts : availableTexts
    }

    /// Return the narrowest single filter that explains an empty scope.
    /// Only use catalog facts. An unfinished load or a valid combination
    /// with no matching words should still get ordinary search feedback.
    func conflict(in catalog: [CatalogBook]) -> ScriptureScopeConflict? {
        guard !catalog.isEmpty, focus != nil || testament != "all" || !books.isEmpty else { return nil }
        let sources = Set(texts), selected = Set(books)
        var anySource = false, focusedSource = false, groupExists = false, otherMatch = false
        for entry in catalog where sources.contains(entry.textId) {
            anySource = true
            let sameEdition = focus == nil || focus == entry.textId
            if sameEdition { focusedSource = true }
            guard testament == "all" || entry.book.testament == testament else { continue }
            if sameEdition { groupExists = true }
            guard selected.isEmpty || selected.contains(entry.book.id) else { continue }
            if sameEdition { return nil }
            otherMatch = true
        }
        guard anySource else { return nil }
        if focus != nil, !focusedSource || otherMatch { return .edition }
        if !groupExists { return .group }
        return selected.isEmpty ? nil : .books
    }

    /// A committed selection, not the last grid the user happened to browse,
    /// supplies the chapter page. Prefer the current edition when it has the
    /// book, then a selected edition that actually includes it.
    func chapterStart(in catalog: [CatalogBook], preferring current: String,
                      chapter: ScriptureChapterScope?) -> (text: String, book: String) {
        if let chapter, texts.contains(chapter.textId) { return (chapter.textId, chapter.bookId) }
        let preferred = [focus, current].compactMap { $0 }.first(where: texts.contains) ?? texts.first ?? ""
        guard let book = books.first, books.count == 1 else { return (preferred, "") }
        let matches = Set(catalog.lazy.filter { $0.book.id == book }.map(\.textId))
        if matches.contains(preferred) { return (preferred, book) }
        if let alternate = texts.first(where: matches.contains) { return (alternate, book) }
        return (preferred, "")
    }
}

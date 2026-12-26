import SwiftUI
import BereanBible
import BereanReference
import BereanText

/// One recently opened passage (picker History). Kept per device (UserDefaults), newest first.
struct RecentPassage: Codable, Hashable, Identifiable {
    var textId: String
    var bookId: String
    var chapter: Int
    var verse: Int?
    var endVerse: Int? = nil
    var verseGroups: [ClosedRange<Int>]? = nil

    var id: String {
        "\(textId)|\(bookId)|\(chapter)|\(verse.map(String.init) ?? "")|\(endVerse.map(String.init) ?? "")|\(verseGroups ?? [])"
    }

    var label: String {
        ResolvedPassage(textId: textId, bookId: bookId, chapter: chapter, verse: verse, endVerse: endVerse, verseGroups: verseGroups ?? []).label
    }
}

/// A book in some text (the picker searches every bundled text, not just the current one).
struct CatalogBook: Hashable, Identifiable {
    let textId: String
    let book: BookRow
    var id: String { "\(textId)|\(book.id)" }
    static func == (a: CatalogBook, b: CatalogBook) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

private struct PassageBookSection: Identifiable {
    let id: String
    let books: [BookRow]

    static func group(_ books: [BookRow], byTestament: Bool) -> [Self] {
        guard !books.isEmpty else { return [] }
        guard byTestament else { return [Self(id: "", books: books)] }

        // Brenton interleaves Old Testament and Apocrypha in its book order.
        // Keep that order within each section and give each testament one identity.
        let grouped = Dictionary(grouping: books) { $0.testament.uppercased() }
        let sectionOrder = ["OT", "APOCRYPHA", "NT"]
        let order = sectionOrder + grouped.keys.filter { !sectionOrder.contains($0) }.sorted()
        return order.compactMap { id in grouped[id].map { Self(id: id, books: $0) } }
    }
}

struct BookPickerColumns: DynamicProperty {
    @ScaledMetric(relativeTo: .body) private var minimumTileWidth: CGFloat = 104

    func items(for width: CGFloat) -> [GridItem] {
        let spacing: CGFloat = 8
        #if os(iOS)
        let count = if width >= 3 * minimumTileWidth + 2 * spacing { 3 }
        else if width >= 2 * minimumTileWidth + spacing { 2 }
        else { 1 }
        #else
        let count = 2
        #endif
        return Array(repeating: GridItem(.flexible(), spacing: spacing), count: count)
    }
}

extension AppModel {
    static let recentKey = "nativeRecentPassages"

    var recentPassages: [RecentPassage] {
        (UserLibrary.defaults.data(forKey: Self.recentKey)).flatMap { try? JSONDecoder().decode([RecentPassage].self, from: $0) } ?? []
    }

    /// Records a visited destination, newest first, with up to 40 entries.
    func recordRecent(textId: String, bookId: String, chapter: Int, verse: Int?, endVerse: Int? = nil, verseGroups: [ClosedRange<Int>] = []) {
        let destination = RecentPassage(textId: textId, bookId: bookId, chapter: chapter, verse: verse, endVerse: endVerse, verseGroups: verseGroups.isEmpty ? nil : verseGroups)
        var list = recentPassages.filter { $0 != destination }
        list.insert(destination, at: 0)
        if let data = try? JSONEncoder().encode(Array(list.prefix(40))) { UserLibrary.defaults.set(data, forKey: Self.recentKey) }
        let storedDestination = (try? JSONEncoder().encode(destination)).flatMap { String(data: $0, encoding: .utf8) }
        recordHistory(type: "bible", title: destination.label, bookId: bookId, chapter: chapter, verse: verse,
                      query: storedDestination)
    }

    /// Every book of every listed text, in list order.
    func catalog() async -> [CatalogBook] {
        var out: [CatalogBook] = []
        for t in availableTexts { out += await books(for: t.id).map { CatalogBook(textId: t.id, book: $0) } }
        return out
    }
}

/// The passage navigator: search & history (left), books → chapters (middle), texts (right).
struct PassagePicker: View {
    @Environment(AppModel.self) private var app
    private var bookLayout = BookPickerColumns()
    private static let bookGridInset: CGFloat = 12
    let textId: String
    let currentBook: String
    let currentChapter: Int
    /// (textId, bookId, chapter, verse)
    let onPick: (ResolvedPassage) -> Void
    var compact = false
    /// Compact navigation belongs to iPhone. Shared sheet callers cannot
    /// accidentally replace the desktop's three-column browser with phone tiles.
    private var usesCompactLayout: Bool {
        #if os(iOS)
        compact
        #else
        false
        #endif
    }
    /// An optional chapter preview enables the verse grid; a verse tap finishes
    /// with onPick. This works within either platform's own browser layout.
    /// Nil keeps the one-tap chapter pick.
    var onPreview: ((ResolvedPassage) -> Void)? = nil
    @State private var verseGrid: (edition: ChapterEdition, rows: [ChapterVerseRow])?
    @State private var chapterPreviewID: UUID?
    @State private var versePickRequestID: UUID?

    @State private var showingTexts = false
    @State private var textQuery = ""
    @State private var chosenText: String?
    private var text: String { chosenText ?? textId }
    @State private var loadedRequest: BrowseRequest?
    @State private var bookChoice: CatalogBook?
    @State private var didPick = false
    @State private var query = ""
    @State private var searchAllTexts = true
    @State private var verseHits: [ScriptureDiscovery.Verse] = []
    @State private var verseSearchTruncated = false
    @State private var completedVerseSearch: ScriptureDiscovery?
    @State private var books: [BookRow] = []
    @State private var chosenBookSection: String?
    @State private var catalog: [CatalogBook] = []
    @State private var openBook: BookRow?
    @State private var chapters: [Int] = []
    @State private var alternateEdition: ChapterEdition?
    @FocusState private var searchFocused: Bool
    #if os(iOS)
    @ScaledMetric(relativeTo: .body) private var searchTextHeight: CGFloat = 24
    private let searchBottomGap: CGFloat = 8

    private var searchDockHeight: CGFloat { max(48, searchTextHeight + 12) }
    private var searchContentClearance: CGFloat? {
        usesCompactLayout ? searchDockHeight + searchBottomGap + 12 : nil
    }
    #endif

    init(textId: String, currentBook: String, currentChapter: Int, onPick: @escaping (ResolvedPassage) -> Void,
         compact: Bool = false, onPreview: ((ResolvedPassage) -> Void)? = nil) {
        self.textId = textId
        self.currentBook = currentBook
        self.currentChapter = currentChapter
        self.onPick = onPick
        self.compact = compact
        self.onPreview = onPreview
    }

    var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// A typed edition or an explicit scope constrains both Books and Verses.
    var bookMatches: [CatalogBook] {
        let request = verseRequest
        guard !request.keyword.isEmpty else { return [] }
        let q = request.keyword.lowercased()
        let candidates = request.texts == ["kjv"]
            ? (app.explicitKJVBooks ?? []).map { CatalogBook(textId: "kjv", book: $0) } : catalog
        let hits = candidates.filter { match in
            guard request.texts.contains(match.textId) else { return false }
            return match.book.name.lowercased().contains(q)
                || match.book.shortName.lowercased().hasPrefix(q)
                || match.book.id.lowercased().hasPrefix(q)
                || Self.pickerBookName(match.book, in: match.textId).lowercased().contains(q)
        }
        func rank(_ c: CatalogBook) -> (Int, Int, Int) {
            (c.textId == text ? 0 : 1, c.book.name.lowercased().hasPrefix(q) ? 0 : 1,
             c.textId == app.hermasEdition.rawValue ? 0 : 1)
        }
        return Array(hits.sorted { rank($0) < rank($1) }.prefix(40))
    }

    var resolved: ResolvedPassage? {
        trimmed.isEmpty ? nil : app.resolveSearchPassage(trimmed, in: searchAllTexts ? nil : [text], preferring: text)
    }

    var body: some View {
        Group {
            if usesCompactLayout {
                GeometryReader { geometry in
                    VStack(spacing: 0) {
                        compactTextChooser
                        if trimmed.isEmpty { middleColumn(atWidth: geometry.size.width) }
                        else { leftColumn }
                    }
                }
                #if os(iOS)
                .overlay(alignment: .bottom) { floatingSearch }
                #endif
            } else {
                HStack(spacing: 0) {
                    leftColumn.frame(width: 250)
                    Divider()
                    middleColumn(atWidth: 330).frame(width: 330)
                    Divider()
                    textColumn.frame(width: 210)
                }
                .frame(height: 480)
            }
        }
        .task {
            searchFocused = !usesCompactLayout
            catalog = app.bookCatalog.isEmpty ? await app.catalog() : app.bookCatalog
        }
        .task(id: verseRequest) {
            let request = verseRequest
            completedVerseSearch = nil
            guard request.keyword.utf16.count >= 2 else { verseHits = []; return }
            do { try await Task.sleep(for: .milliseconds(220)) } catch { return }
            guard !Task.isCancelled, request == verseRequest, !didPick,
                  let found = try? await request.verses(limit: 24, bible: app.bible, lexicon: app.lexicon),
                  !Task.isCancelled, request == verseRequest, !didPick else { return }
            verseHits = request.rows(found.hits)
            verseSearchTruncated = found.hasMore
            completedVerseSearch = request
        }
        .task(id: BrowseRequest(text: text, choice: bookChoice)) {
            let request = BrowseRequest(text: text, choice: bookChoice)
            guard request != loadedRequest, !didPick else { return }
            let requestedText = request.text
            let choice = request.choice
            let initial = loadedRequest == nil
            let bookID: String?
            if choice?.textId == requestedText {
                bookID = choice?.book.id
            } else if requestedText == "kjva" {
                bookID = nil
            } else {
                bookID = openBook?.id ?? (initial ? currentBook : nil)
            }
            let newBooks = await app.books(for: requestedText)
            let book = newBooks.count == 1 ? newBooks.first : newBooks.first { $0.id == bookID }
            let newChapters: [Int]
            if let book {
                newChapters = await app.bible.chapterNumbers(book.id, textId: requestedText)
            } else {
                newChapters = []
            }
            guard !Task.isCancelled, !didPick, requestedText == text, choice == bookChoice else { return }
            books = newBooks
            chapters = newChapters
            openBook = newChapters.isEmpty || (newBooks.count > 1 && initial && choice == nil && newChapters.count == 1) ? nil : book
            loadedRequest = request
            if trimmed.isEmpty, choice?.textId == requestedText, let book, newChapters.count == 1, let chapter = newChapters.first {
                pick(ResolvedPassage(textId: requestedText, bookId: book.id, chapter: chapter, verse: nil))
            }
        }
        #if os(iOS)
        .sheet(isPresented: $showingTexts) {
            NavigationStack {
                textColumn
                    .searchable(text: $textQuery, prompt: "Find a text")
                    .scrollDismissesKeyboard(.interactively)
                    .navigationTitle("Texts")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showingTexts = false } } }
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        #endif
        .task(id: sourceEdition) {
            alternateEdition = nil
            let target = await app.installedCounterpart(of: sourceEdition)
            guard !Task.isCancelled else { return }
            alternateEdition = target
        }
        .onChange(of: verseRequest) {
            chapterPreviewID = nil
            versePickRequestID = nil
        }
        .onDisappear { chapterPreviewID = nil; versePickRequestID = nil }
    }

    private struct BrowseRequest: Equatable {
        let text: String
        let choice: CatalogBook?
    }

    private var sourceEdition: ChapterEdition {
        ChapterEdition(book: currentBook, chapter: currentChapter, text: textId)
    }

    // MARK: left — search across all texts, Go to, History

    var leftColumn: some View {
        VStack(spacing: 0) {
            if !usesCompactLayout {
                TextField("Book, reference or verse text", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .focused($searchFocused)
                    .onSubmit(submit)
                    .padding(10)
                    .accessibilityLabel("Search books, references and verse text")
            }
            List {
                if trimmed.isEmpty, let target = alternateEdition, target == sourceEdition.counterpart {
                    Section("Same Passage") {
                        Button {
                            pick(ResolvedPassage(textId: target.text, bookId: target.book, chapter: target.chapter, verse: nil))
                        } label: {
                            HStack {
                                Label(Reference.readerChapterLabel(target.book, target.chapter, textId: target.text),
                                      systemImage: "arrow.left.arrow.right")
                                Spacer()
                                Text(textInfo(target.text).short).font(.caption).foregroundStyle(.secondary)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.interactivePlain)
                    }
                }
                if let p = resolved {
                    Section("Go to") {
                        Button { pick(p) } label: {
                            HStack {
                                Label(p.label, systemImage: "arrow.right.circle")
                                Spacer()
                                Text(textInfo(p.textId).short).font(.caption).foregroundStyle(.secondary)
                            }.contentShape(.rect)
                        }
                        .buttonStyle(.interactivePlain)
                    }
                }
                if !bookMatches.isEmpty {
                    Section("Books") {
                        ForEach(bookMatches) { m in
                            Button { choose(m) } label: {
                                HStack {
                                    Text(Self.pickerBookName(m.book, in: m.textId))
                                        .accessibilityLabel(m.book.name)
                                    Spacer()
                                    Text(textInfo(m.textId).short).font(.caption).foregroundStyle(.secondary)
                                }.contentShape(.rect)
                            }.buttonStyle(.interactivePlain)
                        }
                    }
                }
                if verseRequest.keyword.utf16.count >= 2 { verseSearchSection }
                if trimmed.isEmpty {
                    Section("History") {
                        let recents = app.recentPassages
                        if recents.isEmpty { Text("Passages you open appear here.").foregroundStyle(.secondary) }
                        ForEach(recents.prefix(25)) { r in
                            Button { pick(ResolvedPassage(textId: r.textId, bookId: r.bookId, chapter: r.chapter, verse: r.verse, endVerse: r.endVerse, verseGroups: r.verseGroups ?? [])) } label: {
                                HStack {
                                    Image(systemName: "clock.arrow.circlepath").foregroundStyle(.secondary)
                                    Text(r.label)
                                    Spacer()
                                    if r.textId != "kjva" { Text(textInfo(r.textId).short).font(.caption).foregroundStyle(.secondary) }
                                }.contentShape(.rect)
                            }.buttonStyle(.interactivePlain)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            #if os(iOS)
            .contentMargins(.bottom, searchContentClearance, for: .scrollContent)
            .scrollDismissesKeyboard(usesCompactLayout ? .interactively : .automatic)
            #endif
        }
    }

    private var verseRequest: ScriptureDiscovery {
        ScriptureDiscovery(trimmed, app: app, texts: searchAllTexts ? nil : [text], preferred: text)
    }

    private func setSearchScope(all: Bool) {
        // If the user changes a typed scope, keep the words they entered.
        if let qualified = app.editionQualifiedQuery(trimmed) { query = qualified.query }
        searchAllTexts = all
    }

    private func openVerseHit(_ hit: ScriptureHit, request: ScriptureDiscovery) {
        guard !didPick, completedVerseSearch == request, request == verseRequest, verseHits.contains(where: { $0.hit == hit }) else { return }
        let token = UUID()
        versePickRequestID = token
        let edition = ChapterEdition(book: hit.bookId, chapter: hit.chapter, text: hit.textId)
        Task { @MainActor in
            let chapter = await app.readerChapter(edition)
            guard !Task.isCancelled, versePickRequestID == token, !didPick,
                  completedVerseSearch == request, request == verseRequest else { return }
            let row = chapter.rows.first { $0.verseNum == hit.verseNum } ?? {
                // Brenton title rows are folded into the first rendered body verse.
                // Verify that the prepared chapter really performed that fold.
                guard hit.textId == "lxx", hit.bookId == "PSA" else { return nil }
                let displayed = PsalmSuperscription.readerVerseNum(hit.verseNum,
                    bookId: hit.bookId, chapter: hit.chapter, textId: hit.textId)
                return chapter.rows.first { $0.readerVerseNum == displayed && $0.title != nil }
            }()
            guard let row else {
                app.userMessage = "This verse is not available in the installed text."
                return
            }
            pick(ResolvedPassage(textId: hit.textId, bookId: row.bookId, chapter: row.chapter, verse: row.verseNum))
        }
    }

    private var verseSearchSection: some View {
        Section {
            if completedVerseSearch != verseRequest {
                HStack { ProgressView().controlSize(.small); Text("Searching verses…").foregroundStyle(.secondary) }
            } else if verseHits.isEmpty {
                Text("No matching verses").foregroundStyle(.secondary)
            } else {
                ForEach(verseHits) { verse in
                    let request = verseRequest
                    Button { openVerseHit(verse.hit, request: request) } label: {
                        ScriptureDiscoveryRow(verse: verse)
                    }
                    .buttonStyle(.interactivePlain)
                    .help("Open this verse")
                }
            }
        } header: {
            HStack {
                Text("Verses")
                Spacer()
                Menu {
                    Button("All texts") { setSearchScope(all: true) }
                    Button(textInfo(text).name) { setSearchScope(all: false) }
                } label: {
                    Text(verseRequest.edition.map { textInfo($0).short } ?? (searchAllTexts ? "All texts" : textInfo(text).short))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .accessibilityLabel("Book and verse search scope")
            }
        } footer: {
            if completedVerseSearch == verseRequest, verseSearchTruncated {
                Text("Showing the first \(verseHits.count) matches. Add words to narrow your search.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    #if os(iOS)
    private var floatingSearch: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Reference, words or Strong’s", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                    .onSubmit(submit)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Search books, references and verse text")
                    .textInputAutocapitalization(.never)
                    .submitLabel(.go)
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Label("Clear search", systemImage: "xmark.circle.fill")
                            .labelStyle(.iconOnly).foregroundStyle(.secondary)
                            .frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .buttonStyle(.interactivePlain)
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, query.isEmpty ? 14 : 4)
            .frame(minHeight: searchDockHeight)
            .glassEffectCompat(interactive: true)

            if searchFocused {
                Button { searchFocused = false } label: {
                    Label("Dismiss keyboard", systemImage: "keyboard.chevron.compact.down")
                        .labelStyle(.iconOnly).foregroundStyle(.secondary)
                        .frame(width: 44, height: 44).contentShape(.circle)
                }
                .buttonStyle(.interactivePlain)
                .glassEffectCompat(interactive: true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, searchBottomGap)
    }
    #endif

    private var compactTextChooser: some View {
        Button {
            searchFocused = false
            textQuery = ""
            showingTexts = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "books.vertical").font(.title3).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(textInfo(text).name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text("Bible and other writings").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "arrow.left.arrow.right").font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14).frame(minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .accessibilityLabel("Choose text, currently \(textInfo(text).name)")
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
    }

    private func selectText(_ id: String) {
        chapterPreviewID = nil
        searchFocused = false
        if id != text { chosenBookSection = nil }
        chosenText = id
        bookChoice = nil
        verseGrid = nil
        query = ""
        showingTexts = false
    }

    private func pick(_ passage: ResolvedPassage) {
        guard !didPick else { return }
        searchFocused = false
        didPick = true
        chapterPreviewID = nil
        onPick(passage)
    }

    private func showBooks() {
        chapterPreviewID = nil
        openBook = nil
        chapters = []
        bookChoice = nil
        loadedRequest = BrowseRequest(text: text, choice: nil)
    }

    func submit() {
        if let p = resolved { pick(p) }
        else if let first = bookMatches.first { choose(first) }
        else if completedVerseSearch == verseRequest, let verse = verseHits.first { openVerseHit(verse.hit, request: verseRequest) }
    }

    func choose(_ match: CatalogBook) {
        chapterPreviewID = nil
        searchFocused = false
        verseGrid = nil
        if match.textId != text { chosenBookSection = nil }
        chosenText = match.textId
        bookChoice = match
        query = ""
    }

    func open(_ book: BookRow, in textId: String) {
        chapterPreviewID = nil
        searchFocused = false
        verseGrid = nil
        bookChoice = CatalogBook(textId: textId, book: book)
    }

    // MARK: middle — books, then chapters (with an internal Back)

    @ViewBuilder private func middleColumn(atWidth width: CGFloat) -> some View {
        if loadedRequest != BrowseRequest(text: text, choice: bookChoice) {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let grid = verseGrid {
            let edition = grid.edition
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Button { chapterPreviewID = nil; verseGrid = nil } label: { Label("Chapters", systemImage: "chevron.backward") }
                        .buttonStyle(.interactivePlain)
                    Spacer()
                    Text(Reference.readerChapterLabel(edition.book, edition.chapter, textId: edition.text)).font(.headline).lineLimit(1)
                }.padding(10)
                Divider()
                if grid.rows.isEmpty {
                    ContentUnavailableView("No Verses Available", systemImage: "book")
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44, maximum: 52), spacing: 6)], spacing: 6) {
                            ForEach(grid.rows, id: \.verseNum) { row in
                                Button {
                                    pick(ResolvedPassage(textId: edition.text, bookId: edition.book,
                                                         chapter: edition.chapter, verse: row.verseNum))
                                } label: {
                                    Text(row.readerVerseLabel).monospacedDigit()
                                        .lineLimit(1).minimumScaleFactor(0.65)
                                        .frame(maxWidth: .infinity).frame(height: 44)
                                        .background(Color.secondary.opacity(0.12), in: .rect(cornerRadius: 8))
                                        .contentShape(.rect)
                                }
                                .buttonStyle(.interactivePlain)
                                .accessibilityLabel(row.readerVerseNumbers.lowerBound == row.readerVerseNumbers.upperBound
                                    ? "Verse \(row.readerVerseLabel)" : "Verses \(row.readerVerseLabel)")
                            }
                        }
                        .padding(12)
                    }
                    #if os(iOS)
                    .contentMargins(.bottom, searchContentClearance, for: .scrollContent)
                    .scrollDismissesKeyboard(usesCompactLayout ? .interactively : .automatic)
                    #endif
                }
            }
        } else if let b = openBook {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    if books.count > 1 {
                        Button(action: showBooks) { Label("Books", systemImage: "chevron.backward") }
                            .buttonStyle(.interactivePlain)
                            .keyboardShortcut(.leftArrow, modifiers: [.command])
                            .help("Back to the book list (⌘←)")
                    }
                    Spacer()
                    Text(Self.pickerBookName(b, in: text)).font(.headline).lineLimit(1)
                        .accessibilityLabel(b.name)
                }.padding(10)
                Divider()
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44, maximum: 52), spacing: 6)], spacing: 6) {
                            ForEach(chapters, id: \.self) { chapter in
                                chapterButton(chapter, in: b)
                                    .id(chapter)
                            }
                        }
                        .padding(12)
                    }
                    #if os(iOS)
                    .contentMargins(.bottom, searchContentClearance, for: .scrollContent)
                    .scrollDismissesKeyboard(usesCompactLayout ? .interactively : .automatic)
                    #endif
                    .onAppear {
                        if b.id == currentBook, text == textId, chapters.contains(currentChapter) {
                            proxy.scrollTo(currentChapter, anchor: .center)
                        }
                    }
                }
            }
        } else if books.isEmpty {
            ContentUnavailableView("No Books Available", systemImage: "book.closed")
        } else {
            VStack(spacing: 0) {
                #if os(macOS)
                HStack {
                    Text("Books").font(.headline)
                    Spacer()
                    Text("\(books.count)").font(.caption).monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                Divider()
                #endif
                if let activeBookSection {
                    bookSectionPicker(selection: activeBookSection)
                }
                ScrollViewReader { proxy in
                    bookList(columns: bookLayout.items(for: width - 2 * Self.bookGridInset))
                        .id(activeBookSection)
                        .onAppear {
                            if text == textId, displayedBookSections.contains(where: { $0.books.contains { $0.id == currentBook } }) {
                                proxy.scrollTo(currentBook, anchor: .center)
                            }
                        }
                }
            }
        }
    }

    private var activeBookSection: String? {
        guard text == "kjva", sections.count > 1 else { return nil }
        if let chosenBookSection, sections.contains(where: { $0.id == chosenBookSection }) { return chosenBookSection }
        if text == textId, let current = sections.first(where: { $0.books.contains { $0.id == currentBook } }) {
            return current.id
        }
        return sections.first?.id
    }

    private var displayedBookSections: [PassageBookSection] {
        guard let activeBookSection else { return sections }
        return sections.filter { $0.id == activeBookSection }
    }

    private func bookSectionPicker(selection: String) -> some View {
        Picker("Book section", selection: Binding(get: { selection }, set: { section in
            if usesCompactLayout { searchFocused = false }
            chosenBookSection = section
        })) {
            ForEach(sections) { section in
                let title = Self.sectionTitle(section.id)
                let label = ["OT", "NT"].contains(section.id) ? section.id : title
                Text(label).accessibilityLabel(title).tag(section.id)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func bookList(columns: [GridItem]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: usesCompactLayout ? 14 : 8,
                       pinnedViews: usesCompactLayout ? [.sectionHeaders] : []) {
                ForEach(displayedBookSections) { section in
                    Section {
                        LazyVGrid(columns: columns, spacing: usesCompactLayout ? 6 : 4) {
                            ForEach(section.books, id: \.id) { book in
                                Group {
                                    if usesCompactLayout {
                                        Self.bookTile(book, in: text, selected: book.id == currentBook && text == textId,
                                                      showsChapterCount: true) { open(book, in: text) }
                                    } else { bookRow(book) }
                                }
                                .id(book.id)
                            }
                        }
                        .padding(.horizontal, Self.bookGridInset)
                    } header: {
                        if activeBookSection == nil, hasTestamentSections {
                            Text(Self.sectionTitle(section.id)).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, usesCompactLayout ? 16 : 12)
                                .padding(.vertical, usesCompactLayout ? 6 : 0)
                                .background(.background)
                        }
                    }
                }
            }
            .padding(.vertical, 8)
        }
        #if os(iOS)
        .contentMargins(.bottom, searchContentClearance, for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
        #endif
    }

    private func bookRow(_ book: BookRow) -> some View {
        let current = book.id == currentBook && text == textId
        return Button { open(book, in: text) } label: {
            HStack(spacing: 4) {
                Text(Self.pickerBookName(book, in: text))
                    .fontWeight(current ? .semibold : .regular)
                    .lineLimit(2)
                    .accessibilityLabel(book.name)
                Spacer(minLength: 0)
                if book.chaptersCount > 1 {
                    Text("\(book.chaptersCount)")
                        .font(.caption).foregroundStyle(.tertiary).monospacedDigit()
                        .fixedSize()
                        .accessibilityLabel("\(book.chaptersCount) chapters")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .background(current ? Color.accentColor.opacity(0.14) : .clear, in: .rect(cornerRadius: 6))
            .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    static func bookTile(_ book: BookRow, in textId: String, selected: Bool, showsChapterCount: Bool = false,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Text(pickerBookName(book, in: textId))
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if showsChapterCount && book.chaptersCount > 1 {
                    Text("\(book.chaptersCount)").font(.caption2).monospacedDigit()
                        .foregroundStyle(selected ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.tertiary))
                }
            }
            .foregroundStyle(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(4)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(selected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary.opacity(0.6)),
                        in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .accessibilityLabel(showsChapterCount && book.chaptersCount > 1 ? "\(book.name), \(book.chaptersCount) chapters" : book.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    static func pickerBookName(_ book: BookRow, in textId: String) -> String {
        switch (textId, book.id) {
        case ("recog_clement", _) where book.id.hasPrefix("RCL"):
            if let number = Int(book.id.dropFirst(3)), (1...10).contains(number) {
                return "Book \(number)"
            }
            return book.name
        case ("hermas", "HER_VIS"), ("hermas_taylor", "HER_VIS"):
            return "Visions"
        case ("hermas", "HER_MAN"), ("hermas_taylor", "HER_MAN"):
            return "Mandates"
        case ("hermas", "HER_SIM"), ("hermas_taylor", "HER_SIM"):
            return "Similitudes"
        default:
            return book.name
        }
    }

    private func chapterButton(_ chapter: Int, in book: BookRow) -> some View {
        let current = book.id == currentBook && chapter == currentChapter && text == textId
        let number = Reference.displayChapterString(book.id, chapter)
        let label = if chapter == 0 {
            "\(book.name) prologue"
        } else if Reference.isHermasBook(book.id) {
            Reference.readerChapterLabel(book.id, chapter, textId: text)
        } else {
            "\(book.name) chapter \(number)"
        }
        return Button {
            let passage = ResolvedPassage(textId: text, bookId: book.id, chapter: chapter, verse: nil)
            if let onPreview {
                let requestID = UUID()
                chapterPreviewID = requestID
                onPreview(passage)
                let edition = ChapterEdition(book: book.id, chapter: chapter, text: text)
                Task {
                    let rows = await app.readerChapter(edition).rows
                    guard !Task.isCancelled, chapterPreviewID == requestID, text == edition.text, !didPick else { return }
                    if rows.count == 1 { pick(passage) } else { verseGrid = (edition, rows) }
                }
            } else {
                pick(passage)
            }
        } label: {
            Text(chapter == 0 ? "Prol." : number)
                .font(chapter == 0 ? .caption : .body)
                .monospacedDigit()
                .frame(maxWidth: .infinity)
                .frame(height: usesCompactLayout ? 44 : 34)
                .background(current ? Color.accentColor : Color.secondary.opacity(0.12), in: .rect(cornerRadius: 8))
                .foregroundStyle(current ? .white : .primary)
                .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(current ? .isSelected : [])
        .help(label)
    }

    private var hasTestamentSections: Bool { textInfo(text).section == "Bible" }

    private var sections: [PassageBookSection] {
        PassageBookSection.group(books, byTestament: hasTestamentSections)
    }

    static func sectionTitle(_ t: String) -> String {
        switch t.uppercased() { case "OT": "Old Testament"; case "NT": "New Testament"; case "": "Books"; default: t.capitalized }
    }

    // MARK: right — texts

    var textColumn: some View {
        #if os(macOS)
        // Text choices are actions, not outline-row selections. Keeping real
        // buttons also exposes their activation to keyboard/accessibility clients.
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
                ForEach(["Bible", "Other writings"], id: \.self) { section in
                    let matches = matchingTexts(in: section)
                    if !matches.isEmpty {
                        Text(section).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                            .padding(.horizontal, 10).padding(.top, 12).padding(.bottom, 4)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(matches) { textChoice($0) }
                    }
                }
            }
            .padding(.horizontal, 8).padding(.bottom, 8)
        }
        #else
        List {
            ForEach(["Bible", "Other writings"], id: \.self) { section in
                let matches = matchingTexts(in: section)
                if !matches.isEmpty {
                    Section(section) { ForEach(matches) { textChoice($0) } }
                }
            }
        }
        .listStyle(.sidebar)
        #endif
    }

    private func matchingTexts(in section: String) -> [TextInfo] {
        availableTexts.filter {
            $0.section == section && (textQuery.isEmpty || $0.name.localizedCaseInsensitiveContains(textQuery)
                || $0.short.localizedCaseInsensitiveContains(textQuery))
        }
    }

    private func textChoice(_ choice: TextInfo) -> some View {
        Button { selectText(choice.id) } label: {
            HStack(spacing: 6) {
                Text(choice.name).lineLimit(2)
                Spacer(minLength: 0)
                if choice.id == text { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
            .frame(maxWidth: .infinity, minHeight: usesCompactLayout ? 48 : 32, alignment: .leading)
            #if os(macOS)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(choice.id == text ? Color.accentColor.opacity(0.12) : .clear,
                        in: .rect(cornerRadius: 6))
            #endif
            .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .accessibilityLabel(choice.name)
        .accessibilityIdentifier("passage-text-" + choice.id)
        .accessibilityAddTraits(choice.id == text ? .isSelected : [])
    }

}

extension Reference {
    static func readerChapterLabel(_ bookId: String, _ chapter: Int, textId: String) -> String {
        if isHermasBook(bookId) {
            return bookChapterVerseLabel(bookId, chapter: chapter, hermas: HermasText(textId: textId))
        }
        return bookChapterLabel(bookId, chapter: Double(chapter))
    }

    #if os(iOS)
    /// Keep the volume and chapter together in the narrow floating picker.
    /// Only the presentation changes. Copy and navigation keep the full reference.
    static func phonePassageTitle(_ bookId: String, _ chapter: Int, textId: String) -> String {
        if textId == "recog_clement", bookId.hasPrefix("RCL"),
           let book = Int(bookId.dropFirst(3)), (1...10).contains(book) {
            return "Recognitions\nBook \(book) · Ch. \(displayChapterString(bookId, chapter))"
        }
        return readerChapterLabel(bookId, chapter, textId: textId)
    }
    #endif

    /// The chapter number as shown to readers (custom-numbered books such as Recognitions 3 differ from storage).
    static func displayChapterString(_ bookId: String, _ stored: Int) -> String {
        let d = displayChapter(bookId, Double(stored))
        return d == d.rounded() ? String(Int(d)) : String(d)
    }
}

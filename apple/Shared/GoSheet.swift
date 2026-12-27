import SwiftUI
import BereanBible
import BereanNotes
import BereanReference
import BereanText

/// The iPhone destination picker. Go replaces the current tab; New Tab opens a separate tab.
struct GoSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Closes the sheet through the presenter's binding (`dismiss()` alone left the sheet up after a navigation).
    let newTab: Bool
    enum Presentation { case tools, trail, messages }
    let presentAfterClose: (Presentation) -> Void
    var close: (() -> Void)? = nil
    @State private var text = ""
    @State private var creatingSticky = false
    @State private var samples: ScriptureDiscovery.Samples?
    @State private var noteLookup: NoteLookupResult?
    @State private var noteRetry = 0
    private var noteRequest: NoteLookupRequest {
        NoteLookupRequest(query: trimmed, revision: app.notesRevision, retry: noteRetry)
    }
    @State private var videoHits: (query: String, hits: [TranscriptService.SearchHit]) = ("", [])
    @State private var strongsPreview: (id: String, text: String)?
    @State private var passagePreview: (passage: ResolvedPassage, text: String)?
    @FocusState private var focused: Bool

    var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchField
                List {
                    Group {
                        if trimmed.isEmpty {
                            shortcuts.clickableCursor()
                        } else {
                            results.clickableCursor()
                        }
                    }
                    #if os(iOS)
                    .tint(.primary)   // navigation rows use primary text, not accent-coloured links
                    #endif
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(newTab ? "New Tab" : "Go")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { if let close { close() } else { dismiss() } } } }
        }
        .sheet(isPresented: $creatingSticky) {
            StickyEditor { title, body in
                guard let service = app.notes else { return false }
                do {
                    _ = try service.create(.init(type: "general", title: title, content: body), pinned: true)
                    creatingSticky = false
                    text = "sticky"
                    return true
                } catch { return false }
            }
        }
        .defaultFocus($focused, true, priority: .userInitiated)
        .task {
            // A sheet does not always attach its field editor until presentation has settled.
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            if text.isEmpty { focused = true }
        }
        .task(id: noteRequest) {
            let request = noteRequest
            guard let response = await request.load(using: app.studyNoteReader),
                  !Task.isCancelled, request == noteRequest else { return }
            noteLookup = response
        }
        .task(id: sampleRequest) {
            guard let request = sampleRequest else { samples = nil; return }
            guard let result = try? await ScriptureDiscovery.Samples.load(request, app: app),
                  !Task.isCancelled, request == sampleRequest else { return }
            samples = result
        }
        .task(id: trimmed) {
            let query = trimmed
            guard query.count >= 3, let searcher = app.transcriptSearcher else { videoHits = (query, []); return }
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }   // debounce typing
            let hits = await searcher.search(query)
            if !Task.isCancelled { videoHits = (query, hits) }
        }
        .task(id: StrongsId.normalize(trimmed)) {
            guard let id = StrongsId.normalize(trimmed) else {
                strongsPreview = nil
                return
            }
            let excerpt = await app.strongsExcerpt(id)
            guard !Task.isCancelled, StrongsId.normalize(trimmed) == id else { return }
            strongsPreview = excerpt.map { (id, $0) }
        }
        .task(id: resolvedPassage) {
            guard let passage = resolvedPassage else {
                passagePreview = nil
                return
            }
            let excerpt = await app.passageExcerpt(passage)
            guard !Task.isCancelled, passage == resolvedPassage else { return }
            passagePreview = excerpt.map { (passage, $0) }
        }
    }

    private var searchField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Passage or search", text: $text)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .submitLabel(.go)
                    .onSubmit { go() }
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                if !text.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") { text = ""; focused = true }
                        .labelStyle(.iconOnly).foregroundStyle(.secondary)
                }
                if focused {
                    Button("Dismiss keyboard", systemImage: "keyboard.chevron.compact.down") { focused = false }
                        .labelStyle(.iconOnly).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16).frame(minHeight: 52)
            .readerControlGlass()
            if trimmed.isEmpty {
                Text("John 3:16 · Psalm 23 LXX · H3068 · grace")
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 6)
            }
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
    }

    @ViewBuilder private var shortcuts: some View {
        Section("Open") {
            let columns = [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 260 : 130),
                                    spacing: 8, alignment: .leading)]
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(destinations, id: \.title) { d in row(d.title, d.symbol, d.tint, action: d.run) }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
        if !recents.isEmpty {
            Section("Recent") {
                ForEach(recents) { r in
                    Button { finish { openRecentPassage(r) } } label: {
                        Label(r.label + (r.textId == "kjva" ? "" : " · \(textInfo(r.textId).short)"), systemImage: "clock.arrow.circlepath")
                    }
                }
            }
        }
    }

    var recents: [RecentPassage] { Array(app.recentPassages.prefix(5)) }
    var lastPassage: RecentPassage { app.recentPassages.first ?? RecentPassage(textId: app.defaultText, bookId: "GEN", chapter: 1) }
    private var preferActiveTab: Bool { !newTab }
    private var openingIntent: TabOpeningIntent { newTab ? .newTab : .currentTab }

    private func openRecentPassage(_ passage: RecentPassage) {
        app.openScripture(bookId: passage.bookId, chapter: passage.chapter, verse: passage.verse,
                          endVerse: passage.endVerse, textId: passage.textId, reuseTab: !newTab,
                          verseGroups: passage.verseGroups ?? [], preferActiveTab: preferActiveTab, intent: openingIntent)
    }

    private var preferredText: String? {
        app.activeTab.flatMap { $0.tabType == .bible ? BibleState($0.state).translation : nil }
    }

    private var resolvedPassage: ResolvedPassage? {
        trimmed.isEmpty ? nil : app.resolvePassage(trimmed, preferring: preferredText)
    }

    /// The Open shortcuts; typing filters them into a Commands section (like the Mac ⌘K palette).
    private var destinations: [(title: String, symbol: String, tint: Color, run: () -> Void)] {
        var out: [(title: String, symbol: String, tint: Color, run: () -> Void)] = [
            ("Scripture", "book", .blue, { openRecentPassage(lastPassage) }),
            ("Notes", "note.text", .orange, { app.openNotesHome(newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }),
            ("Study Tools", "books.vertical", .blue, { presentAfterClose(.tools) }),
            ("Study Trail", "point.topleft.down.to.point.bottomright.curvepath", .blue, { presentAfterClose(.trail) }),
            ("History", "clock", .secondary, { app.openHistory(newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }),
            ("Lexicon", "character.book.closed", .green, { app.openLexiconSearch(newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }),
            ("New Note", "square.and.pencil", .orange, {
                if let id = app.newNote(openEditor: false) { app.openNote(id, newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }
            }),
            ("Today's Note", "calendar", .orange, { app.openTodayDailyNote(newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }),
            ("Tags", "tag", .secondary, { app.openTags(newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }),
            ("PDFs", "doc.richtext", .secondary, { app.openPdfLibrary(newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }),
            ("YouTube", "play.rectangle", .secondary, { app.openYouTube(newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }),
        ]
        // Keep the empty grid compact. Calendar is also available from
        // Study Tools and the Notes menu when the user is not searching.
        if !trimmed.isEmpty {
            out.append(("Calendar", "calendar", .orange, openCalendar))
        }
        #if os(iOS)
        out.insert(("Messages", "bubble.left.and.text.bubble.right", .blue, { presentAfterClose(.messages) }), at: 4)
        #endif
        return out
    }

    private func openCalendar() {
        app.openCalendar(newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent)
    }

    private var offersSticky: Bool {
        StickyQuery.filter(trimmed) == "" || trimmed.lowercased() == "sticky note" ||
            (trimmed.count > 4 && CommandSearch.isPreferred(trimmed, title: "New Sticky Note"))
    }

    private var sampleRequest: ScriptureDiscovery? {
        guard trimmed.count >= 3, !offersSticky, StickyQuery.filter(trimmed) == nil,
              resolvedPassage == nil, StrongsId.normalize(trimmed) == nil,
              !destinations.contains(where: { CommandSearch.isPreferred(trimmed, title: $0.title) }) else { return nil }
        let request = ScriptureDiscovery(trimmed, app: app)
        return request.offersSamples ? request : nil
    }

    private var scriptureResults: some View {
        let request = ScriptureDiscovery(trimmed, app: app)
        let scope = request.edition.map { textInfo($0).short } ?? "all texts"
        let verses = samples?.request == request ? samples?.verses ?? [] : []
        return Section {
            Button {
                finish { app.openSearch(request.query, reuseTab: !newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }
            } label: {
                Label("Search \(scope) for \(ScriptureDisplayQuery.label(request.keyword))", systemImage: "magnifyingglass")
            }
            .disabled(request.keyword.utf16.count < 2)
            ForEach(verses) { verse in
                Button {
                    guard sampleRequest == request else { return }
                    finish { app.goToScripture(verse.passage, newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }
                } label: { ScriptureDiscoveryRow(verse: verse) }
            }
        } header: {
            HStack {
                Text("Scripture")
                Spacer(minLength: 8)
                Text(request.parsed.matchTitle).textCase(nil)
            }
        }
    }

    @ViewBuilder private var lexiconResults: some View {
        let request = ScriptureDiscovery(trimmed, app: app)
        if request.offersLexicon {
            let words = samples?.request == request ? samples?.words ?? [] : []
            Section("Lexicon") {
                ForEach(words, id: \.strongsNum) { word in
                    Button {
                        guard sampleRequest == request else { return }
                        finish { app.openLexicon(word.strongsNum, reuseTab: !newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(word.lemma).font(.headline)
                                Text(word.transliteration).font(.callout).foregroundStyle(.secondary)
                                Spacer(minLength: 6)
                                Text(word.strongsNum).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            Text(word.gloss).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                    }
                }
                Button {
                    finish { app.openLexiconSearch(request.query, newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }
                } label: {
                    Label("Search Lexicon for \(ScriptureDisplayQuery.label(request.query))", systemImage: "character.book.closed")
                }
            }
        }
    }

    @ViewBuilder private var results: some View {
        if offersSticky {
            Button("New Sticky Note", systemImage: "plus.square") { focused = false; creatingSticky = true }
        }
        if let ref = resolvedPassage {
            Section("Passage") {
                Button { finish { app.goToScripture(ref, newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent) } } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ref.label)
                            Text(textInfo(ref.textId).name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let passagePreview, passagePreview.passage == ref, !passagePreview.text.isEmpty {
                                Text(passagePreview.text)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                    } icon: { Image(systemName: "book") }
                }
            }
        } else if let id = StrongsId.normalize(trimmed) {
            Section("Lexicon") {
                Button { finish { app.openLexicon(id, reuseTab: !newTab, preferActiveTab: preferActiveTab, intent: openingIntent) } } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Look up \(id)")
                            if let strongsPreview, strongsPreview.id == id {
                                Text(strongsPreview.text)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                    } icon: { Image(systemName: "character.book.closed") }
                }
            }
        }
        let commands = destinations.filter { CommandSearch.matches(trimmed, title: $0.title) }
        if !commands.isEmpty {
            Section("Commands") {
                ForEach(commands, id: \.title) { d in
                    Button { finish(d.run) } label: { Label { Text(d.title) } icon: { Image(systemName: d.symbol).foregroundStyle(d.tint) } }
                }
            }
        }
        let lookup = noteLookup.flatMap { $0.query == trimmed && $0.revision == app.notesRevision ? $0 : nil }
        let noteHits = lookup?.notes ?? []
        let sticky = StickyQuery.filter(trimmed) != nil
        let exact = sticky ? [] : noteHits.filter { $0.displayTitle.caseInsensitiveCompare(trimmed) == .orderedSame }
        let others = noteHits.filter { hit in !exact.contains(where: { $0.id == hit.id }) }
        if !exact.isEmpty { Section("Top Hit") { noteRows(exact) } }
        if !sticky { scriptureResults }
        Section(sticky ? "Sticky Notes" : "Notes") {
            if lookup?.unavailable == true {
                NoteLookupRetryNotice { noteRetry &+= 1 }
            }
            noteRows(Array(others.prefix(sticky ? 6 : 3)))
            Button {
                let query = trimmed
                finish { app.openNotesSearch(query, newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }
            } label: {
                Label("Search Notes for \(ScriptureDisplayQuery.label(trimmed))", systemImage: "note.text")
            }
        }
        if sticky { scriptureResults }
        lexiconResults
        // Transcript matches (original Q10: unified search includes YouTube transcripts).
        if videoHits.query == trimmed, !videoHits.hits.isEmpty {
            let videos = videoHits.hits
            Section("Videos") {
                ForEach(videos, id: \.videoId) { hit in
                    Button {
                        finish { app.openYouTubeVideo(hit.videoId, startMs: hit.startMs, newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(hit.title).lineLimit(1)
                                Text("\(TranscriptService.clock(hit.startMs)) · \(hit.snippet)")
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                        } icon: { Image(systemName: "play.rectangle") }
                    }
                }
            }
        }
        let archived = newTab ? [] : app.matchingArchivedTabs(trimmed)
        if !archived.isEmpty {
            Section("Archived Tabs") {
                ForEach(archived) { match in
                    Button { finish { app.restoreArchivedTab(match.tab.id, from: match.groupID) } } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                match.tab.navigationLabelText
                                Text("Restore in New Tab · \(match.groupTitle)").font(.caption).foregroundStyle(.secondary)
                            }
                        } icon: { Image(systemName: "archivebox") }
                    }
                    .accessibilityHint("Restore in New Tab")
                    .contextMenu {
                        if let source = match.sourceName {
                            Button("Restore to \(source)", systemImage: "square.stack") {
                                finish { app.restoreArchivedTab(match.tab.id, from: match.groupID, toSource: true) }
                            }
                        }
                    }
                }
            }
        }
    }

    private func noteRows(_ notes: [QuickNoteHit]) -> some View {
        let query = StickyQuery.filter(trimmed) ?? trimmed
        return ForEach(notes) { note in
            Button {
                finish {
                    app.openNote(note.id, newTab: newTab, preferActiveTab: preferActiveTab,
                                 intent: openingIntent, matching: query)
                }
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(notePreviewTitle(note.displayTitle))
                        let excerpt = noteSearchPreview(note, query: query)
                        if !excerpt.characters.isEmpty {
                            Text(excerpt)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                } icon: { Image(systemName: note.pinned ? "pin.fill" : "note.text") }
            }
        }
    }

    func row(_ title: String, _ symbol: String, _ tint: Color, action: @escaping () -> Void) -> some View {
        Button { finish(action) } label: {
            Label {
                Text(title).foregroundStyle(.primary)
            } icon: {
                Image(systemName: symbol).foregroundStyle(tint)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 13).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .glassEffectCompat(interactive: true)
        }
        .buttonStyle(.interactivePlain)
    }

    private func noteMatches(_ query: String) -> [QuickNoteHit] {
        if let noteLookup, noteLookup.query == query, noteLookup.revision == app.notesRevision {
            return noteLookup.notes
        }
        return NoteLookupResult(query: query, service: app.notes, revision: app.notesRevision).notes
    }

    private func go() {
        let query = trimmed
        guard !query.isEmpty else { return }
        if offersSticky { focused = false; creatingSticky = true; return }
        if let keyword = StickyQuery.filter(query), let note = noteMatches(query).first {
            finish { app.openNote(note.id, newTab: newTab, preferActiveTab: preferActiveTab,
                                  intent: openingIntent, matching: keyword) }
            return
        }
        if let passage = app.resolvePassage(query, preferring: preferredText) {
            finish { app.goToScripture(passage, newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }
        } else if let id = StrongsId.normalize(query) {
            finish { app.openLexicon(id, reuseTab: !newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }
        } else if CommandSearch.isExact(query, title: "Calendar") {
            finish(openCalendar)
        } else if let note = noteMatches(query).first(where: {
            $0.displayTitle.caseInsensitiveCompare(query) == .orderedSame
        }) {
            finish { app.openNote(note.id, newTab: newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }
        } else {
            finish { app.openSearch(query, reuseTab: !newTab, preferActiveTab: preferActiveTab, intent: openingIntent) }
        }
    }
    private func finish(_ action: () -> Void) {
        if let close { close() } else { dismiss() }
        action()
    }
}

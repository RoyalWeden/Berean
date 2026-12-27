// Mount the real editor in a disposable profile. A TEMP trigger on only the
// synthetic note makes the first save fail on this connection and nowhere else.
#if DEBUG && (os(macOS) || targetEnvironment(simulator))
import BereanNotes
import BereanStore

@MainActor
enum DraftDepartureCheck {
    #if os(macOS)
    typealias View = NSView
    typealias Editor = NoteTextView
    #else
    typealias View = UIView
    typealias Editor = NoteUITextView
    #endif

    private static func find(in view: View, marker: String) -> Editor? {
        if let editor = view as? Editor, editor.window != nil, !editor.isHidden,
           source(editor).contains(marker) { return editor }
        for child in view.subviews {
            if let editor = find(in: child, marker: marker) { return editor }
        }
        return nil
    }

    private static func source(_ editor: Editor) -> String {
        #if os(macOS)
        return editor.string
        #else
        return editor.textStorage.string
        #endif
    }

    private static func visibleEditor(_ marker: String) -> Editor? {
        #if os(macOS)
        let roots = NSApp.windows.filter(\.isVisible).compactMap(\.contentView)
        #else
        let roots = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
        #endif
        for root in roots {
            if let editor = find(in: root, marker: marker) { return editor }
        }
        return nil
    }

    private static func change(_ editor: Editor, to body: String) {
        #if os(macOS)
        editor.string = body
        editor.didChangeText()
        #else
        editor.text = body
        editor.delegate?.textViewDidChange?(editor)
        #endif
    }

    private static func matchLocation(_ editor: Editor, range: NSRange) -> (visible: Bool, cue: NSRange?, y: CGFloat)? {
        #if os(macOS)
        guard let layout = editor.layoutManager as? NoteTableLayout, let container = editor.textContainer,
              let clip = editor.enclosingScrollView?.contentView, editor.selectedRange().length == 0 else { return nil }
        let height = clip.bounds.height, offset = clip.bounds.minY - editor.frame.minY
        let top = editor.textContainerOrigin.y
        #else
        guard let layout = editor.layoutManager as? NoteTableLayout, editor.selectedRange.length == 0,
              !editor.isFirstResponder else { return nil }
        let container = editor.textContainer, height = editor.bounds.height
        let offset = editor.contentOffset.y, top = editor.textContainerInset.top
        #endif
        let glyphs = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        let mid = layout.boundingRect(forGlyphRange: glyphs, in: container).midY + top - offset
        return (offset > 30 && mid > 0 && mid < height, layout.searchMatch, offset)
    }

    private static func searchReturn(_ app: AppModel, service: NotesService, log: (String) -> Void) async throws {
        let token = UUID().uuidString
        let document = token + " [read](https://example.test/garden)\n\n"
            + String(repeating: "Previous paragraph.\n", count: 180)
            + "**Garden** and the river.\n" + String(repeating: "Next paragraph.\n", count: 35)
        let record = try service.create(.init(type: "general", title: "Check a search result", content: document))
        guard !record.existed else { log("FAIL unexpected existing search note"); return }
        let id = record.note.id, range = (document as NSString).range(of: "Garden")
        defer { try? service.delete(id) }
        let tab = app.activeTab?.id, count = app.session.allTabs.count
        app.openNote(id, intent: .currentTab, matching: "garden")
        var originalOffset: CGFloat?
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(50))
            guard let editor = visibleEditor(token), let reading = matchLocation(editor, range: range),
                  reading.visible && reading.cue == range else { continue }
            originalOffset = reading.y
            break
        }
        guard let originalOffset, app.activeTab?.id == tab else { log("FAIL distant visible search match"); return }
        app.goBack()
        for _ in 0..<80 where visibleEditor(token) != nil { try await Task.sleep(for: .milliseconds(50)) }
        guard visibleEditor(token) == nil else { log("FAIL search departure"); return }
        app.goForward()
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(50))
            guard let editor = visibleEditor(token), let reading = matchLocation(editor, range: range),
                  reading.visible, reading.cue == nil, abs(reading.y - originalOffset) < 3 else { continue }
            guard try service.one(id)?.content.utf8.elementsEqual(document.utf8) == true,
                  source(editor).utf8.elementsEqual(document.utf8), app.activeTab?.id == tab,
                  app.session.allTabs.count == count else { log("FAIL search modified source or tabs"); return }
            app.goBack()
            for _ in 0..<80 where visibleEditor(token) != nil { try await Task.sleep(for: .milliseconds(50)) }
            log("SEARCH visible body match, same tab, preserved source and exact return without replaying highlight")
            return
        }
        log("FAIL search return to reading position")
    }

    static func run(_ app: AppModel, log: (String) -> Void) async {
        let process = ProcessInfo.processInfo
        guard process.arguments.contains("--study-73") && process.arguments.contains("--draft-74") else { return }
        #if os(macOS)
        guard UserLibrary.directory.lastPathComponent == "BereanNativeQA-codex-study-73",
              Bundle.main.bundleIdentifier == "com.berean.native.mac.dev" else { log("FAIL isolated profile"); return }
        #else
        guard let sim = process.environment["SIMULATOR_UDID"], process.arguments.contains("--study-simulator=" + sim),
              Bundle.main.bundleIdentifier == "com.berean.native.ios.dev" else { log("FAIL simulator"); return }
        #endif
        guard let database = app.database?.connection, let service = app.notes else { log("FAIL library"); return }
        func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
        app.completeOnboarding()
        let initial = app.currentSessionId
        app.newSession(named: "Test an editor departure")
        let scratch = app.currentSessionId
        guard initial != scratch, let sibling = app.activeTab else { log("FAIL scratch"); return }
        let token = UUID().uuidString
        let original = token + " Cafe\u{301} and a reference to John 1:1"
        let replacement = token + " Caf\u{e9} and a reference to John 1:1"
        let revised = replacement + "\nA local addition 🕊"
        var created: String?
        var triggerInstalled = false
        defer {
            if triggerInstalled { try? database.exec("DROP TRIGGER temp.qa_editor_save") }
            app.userMessage = nil
            app.switchSession(initial)
            if app.currentSessionId == initial { app.deleteSession(scratch) }
            if let created { try? service.delete(created) }
        }
        do {
            let record = try service.create(.init(type: "general", title: "Synthetic editor", content: original))
            guard !record.existed else { log("FAIL unexpected existing note"); return }
            let id = record.note.id
            created = id
            app.openNote(id, intent: .newTab)
            guard let tab = app.activeTab, tab.id != sibling.id else { log("FAIL editor tab"); return }
            for _ in 0..<120 {
                if visibleEditor(token) != nil { break }
                await pause(50)
            }
            guard let editor = visibleEditor(token), source(editor).utf8.elementsEqual(original.utf8) else {
                log("FAIL mounted source"); return
            }
            let before = (original as NSString).range(of: "John 1:1")
            let after = (replacement as NSString).range(of: "John 1:1")
            #if os(macOS)
            editor.setSelectedRange(before)
            #else
            editor.selectedRange = before
            #endif
            // Canonical String equality holds, but byte and UTF-16 lengths differ.
            guard original == replacement, original.utf16.count != replacement.utf16.count,
                  try service.update(id, .init(content: replacement)) else { log("FAIL external update"); return }
            for _ in 0..<40 {
                if source(editor).utf8.elementsEqual(replacement.utf8) { break }
                await pause(50)
            }
            if !source(editor).utf8.elementsEqual(replacement.utf8) { log("FAIL stale canonical editor bytes") }
            #if os(macOS)
            let selected = editor.selectedRange()
            #else
            let selected = editor.selectedRange
            #endif
            if selected != after { log("FAIL canonical selection moved") }
            let escaped = id.replacingOccurrences(of: "'", with: "''")
            try database.exec("""
                CREATE TEMP TRIGGER qa_editor_save BEFORE UPDATE ON main.notes
                WHEN OLD.id = '\(escaped)' BEGIN SELECT RAISE(ABORT,'QA failed save'); END
                """)
            triggerInstalled = true
            change(editor, to: revised)
            await pause(90)
            app.selectNextTab(1)
            guard app.activeTab?.id == tab.id, app.hasMountedNoteEditor(id), visibleEditor(token) === editor,
                  source(editor).utf8.elementsEqual(revised.utf8),
                  try service.one(id)?.content.utf8.elementsEqual(replacement.utf8) == true,
                  app.noteDraftRecords.values.contains(where: { $0.content.utf8.elementsEqual(revised.utf8) }) else {
                log("FAIL rejected update left the source editor or lost the draft")
                return
            }
            try database.exec("DROP TRIGGER temp.qa_editor_save")
            triggerInstalled = false
            app.userMessage = nil
            guard app.requestTab(sibling.id), app.activeTab?.id == sibling.id,
                  try service.one(id)?.content.utf8.elementsEqual(revised.utf8) == true else {
                log("FAIL retry after unblocking"); return
            }
            log("DRAFT mounted canonical replacement, rejected departure, exact draft and successful retry")
            try await searchReturn(app, service: service, log: log)
        } catch {
            log("FAIL editor check \(error)")
        }
    }
}
#endif

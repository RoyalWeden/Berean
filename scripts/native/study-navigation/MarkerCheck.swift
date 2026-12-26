// Compiled into the disposable Debug host only, alongside StudyRouteCheck.
// Supply its pinned QA profile or the dedicated synthetic simulator, never
// an owner library. This exercise waits for the reader's actual task.
#if DEBUG
import Foundation
import BereanNotes

@MainActor
enum ReaderMarkerCheck {
    static func run(_ app: AppModel, log: (String) -> Void) async {
        #if os(macOS)
        guard UserLibrary.directory.lastPathComponent == "BereanNativeQA-codex-study-73",
              Bundle.main.bundleIdentifier == "com.berean.native.mac.dev" else { return }
        #elseif targetEnvironment(simulator)
        guard let device = ProcessInfo.processInfo.environment["SIMULATOR_UDID"],
              ProcessInfo.processInfo.arguments.contains("--study-simulator=" + device),
              Bundle.main.bundleIdentifier == "com.berean.native.ios.dev" else { return }
        #else
        return
        #endif
        guard let notes = app.notes, let reader = app.studyNoteReader else { log("FAIL missing isolated library"); return }
        let before = app.currentSessionId
        app.completeOnboarding()
        app.newSession(named: "Disposable chapter markers")
        let scratch = app.currentSessionId
        guard scratch != before else { log("FAIL failed to create disposable workspace"); return }
        let chapter = ChapterEdition(book: "MIC", chapter: 7, text: "kjva")
        var ids: [String] = []
        defer {
            app.switchSession(before)
            if app.currentSessionId == before { app.deleteSession(scratch) }
            for id in ids { try? notes.delete(id) }
        }
        var checks = 0
        func expect(_ ok: Bool, _ message: String) {
            checks += 1
            if !ok { log("FAIL " + message) }
        }
        func rendered(after revision: Int) async -> ScriptureChapterPresentation? {
            for _ in 0..<240 {
                if app.notesRevision > revision, let presentation = app.readerPresentations[chapter],
                   presentation.notesRevision == app.notesRevision { return presentation }
                try? await Task.sleep(for: .milliseconds(35))
            }
            return nil
        }
        func create(_ attachment: String?, _ body: String) throws -> String {
            let response = try notes.create(.init(type: attachment == nil ? "note" : "verse",
                                                   title: "A study of mercy", content: body, verseRef: attachment))
            if !response.existed { ids.append(response.note.id) }
            return response.note.id
        }
        do {
            let revision = app.notesRevision
            let passage = try create("MIC.7.17-19,MIC.7.18", String(repeating: "mercy ", count: 1350) + " **John 3:16**. Micah 7.")
            let incoming = try create("ROM.8.28", "Micah 7:18.")
            let mention = try create(nil, "# Mercy\n\n**Micah 7:18** and *Micah 7:19*.")
            app.openScripture(bookId: "MIC", chapter: 7, textId: "kjva", intent: .currentTab)
            guard let initial = await rendered(after: revision) else { log("FAIL initial render timed out"); return }
            expect(initial.attachments[18]?.filter { $0 == passage }.count == 1, "duplicate covering note")
            expect(initial.chapterCitations.contains(passage), "same-chapter source lost")
            expect(initial.verseCitations[18]?.contains { $0.noteID == passage && $0.bookId == "JHN" && $0.verse == 16 } == true,
                   "outbound link after preview limit")
            expect(initial.verseCitations[18]?.contains { $0.noteID == incoming && $0.bookId == "ROM" && $0.verse == 28 } == true,
                   "reverse link")
            expect(initial.indirectMentions[18]?.contains(where: { $0.id == mention }) == true, "ordinary mention missing")
            let preview = try await reader.preview(passage)
            expect(preview != nil && (preview?.source.count ?? 0) <= 4096, "unbounded hover preview")
            let stamp = app.notesRevision
            for index in 0..<8 {
                let text = index == 7 ? "John 1:1." : "John 3:\(index + 1)."
                _ = try notes.update(passage, .init(content: text))
                await Task.yield()
            }
            for _ in 0..<100 where app.notesRevision < stamp + 8 { try? await Task.sleep(for: .milliseconds(20)) }
            guard let changed = await rendered(after: stamp) else { log("FAIL edited render timed out"); return }
            expect(!changed.chapterCitations.contains(passage), "stale chapter citation after edits")
            expect(changed.verseCitations[18]?.contains { $0.noteID == passage && $0.chapter == 1 && $0.verse == 1 } == true,
                   "last of eight edits lost")
            let prior = app.readerChapterRevision
            await app.prepareReaderNotes(chapter, revision: stamp)
            expect(prior == app.readerChapterRevision, "a stale revision refreshed the reader")
            let deletion = app.notesRevision
            try notes.delete(mention)
            ids.removeAll { $0 == mention }
            guard let final = await rendered(after: deletion) else { log("FAIL deletion render timed out"); return }
            expect(final.indirectMentions[18]?.contains(where: { $0.id == mention }) != true, "deleted mention still visible")
            let gone = try await reader.preview(mention)
            expect(gone == nil, "deleted source still visible in hover")
            let failed = app.readerPresentation(chapter, markers: .unavailable)
            expect(failed?.unavailable.isSuperset(of: ["Notes", "Citations", "References"]) == true &&
                   failed?.attachments == final.attachments && failed?.verseCitations == final.verseCitations,
                   "failed refresh lost last successful projection")
            await app.prepareReaderNotes(chapter, revision: app.notesRevision, retry: true)
            expect(app.readerPresentations[chapter]?.unavailable.isEmpty == true, "retry did not recover")
            // A visit can cross both a memory warning and rapid history traversal.
            // Do not count stale cache content as a successful return.
            let origin = app.activeTab?.id
            app.openScripture(bookId: "MIC", chapter: 6, textId: "kjva", intent: .currentTab)
            let away = ChapterEdition(book: "MIC", chapter: 6, text: "kjva")
            for _ in 0..<150 {
                if app.readerPresentations[away]?.notesRevision == app.notesRevision,
                   !app.visibleReaderEditions.values.contains(where: { $0.contains(chapter) }) { break }
                try? await Task.sleep(for: .milliseconds(20))
            }
            app.trimReaderChapters(to: 0)
            expect(app.readerPresentations[chapter] == nil, "old chapter remained resident")
            for _ in 0..<4 {
                app.goBack()
                try? await Task.sleep(for: .milliseconds(18))
                app.goForward()
                try? await Task.sleep(for: .milliseconds(18))
            }
            app.goBack()
            let restored = await rendered(after: deletion)
            expect(origin != nil && app.activeTab?.id == origin && app.activeReaderState?.chapter == 7,
                   "history lost the original tab or destination")
            expect(restored?.attachments[18]?.contains(passage) == true &&
                   restored?.verseCitations[18]?.contains { $0.noteID == passage && $0.chapter == 1 && $0.verse == 1 } == true &&
                   restored?.indirectMentions[18]?.contains(where: { $0.id == mention }) != true, "history restored stale or empty markers")
            log("MARKERS \(checks) checks")
        } catch { log("FAIL marker fixture \(error)") }
    }
}
#endif

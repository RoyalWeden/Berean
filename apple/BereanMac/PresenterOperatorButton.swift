import SwiftUI
import AppKit
import Observation
import BereanNotes
import BereanWorkspace
import BereanCore

/// There is exactly one Window(id: "presenter"). Main windows and menu commands
/// operate that same transient session, independent of which window is key.
@MainActor @Observable
final class PresenterSession {
    static let shared = PresenterSession()
    private init() {}

    struct SavedNote {
        let note: Note
        let configuration: RichNotePreviewConfiguration
    }
    struct Preview: Equatable {
        let column: UUID?
        let title: String
        var pages: PresenterPageControl?
        var range = ""
        var excerpt = ""
    }

    var held = false
    var blank = false
    var onTop = false
    var mirrors = true
    var canHold = false
    var preview: [Preview] = []
    var pageRequest: PresenterPageControl.Step?
    private(set) var approved: PresenterSharedNote<SavedNote>?
    private var unavailableTarget: PresenterNoteTarget?

    static func noteTarget(_ app: AppModel) -> PresenterNoteTarget? {
        guard let tab = app.activeTab, tab.tabType == .note,
              let id = tab.state["noteId"]?.stringValue?.string, !id.isEmpty else { return nil }
        return .init(workspace: app.currentSessionId, tab: tab.id,
                     visit: app.navigationGestureGeneration, note: id)
    }

    func shareCurrentNote(_ app: AppModel) {
        guard !held, let target = Self.noteTarget(app) else { return }
        guard let note = try? app.notes?.one(target.note), note.deletedAt == nil else {
            approved = nil
            unavailableTarget = target
            return
        }
        // An immutable copy prevents later autosaves from revealing private edits.
        approved = .init(target: target, snapshot: .init(note: note, configuration: .init(app: app)))
        unavailableTarget = nil
    }

    func noteUnavailable(for target: PresenterNoteTarget) -> Bool {
        unavailableTarget == target
    }

    func retainNote(onlyFor target: PresenterNoteTarget?) {
        if let approved, !approved.matches(target) { self.approved = nil }
        if let unavailableTarget, unavailableTarget != target { self.unavailableTarget = nil }
    }

    func end() {
        retainNote(onlyFor: nil)
        preview = []
        pageRequest = nil
        held = false
        blank = false
        canHold = false
        mirrors = true
        onTop = false
    }

    func status(in app: AppModel) -> String {
        if blank { return "Blank screen" }
        if held { return "Holding" }
        if let target = Self.noteTarget(app) {
            return approved?.matches(target) == true ? "Saved note" : "Note hidden"
        }
        return "Following"
    }
}

/// The sidebar's original single-action launcher becomes a remote when the
/// audience window is open. Its panel stays inside the operator's window.
struct PresenterOperatorButton: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openWindow) private var openWindow
    @State private var showingControls = false
    private let session = PresenterSession.shared
    var expands = false

    var body: some View {
        let presenting = app.presenterOpen
        Button {
            if presenting {
                showingControls.toggle()
            } else {
                session.shareCurrentNote(app)
                openWindow(id: "presenter")
            }
        } label: {
            Label("Presenter", systemImage: presenting ? "play.rectangle.on.rectangle.fill" : "play.rectangle.on.rectangle")
                .frame(maxWidth: expands ? .infinity : nil, minHeight: expands ? 32 : nil)
                .contentShape(.rect)
        }
        .labelStyle(.iconOnly)
        .clickableCursor()
        .accessibilityLabel(presenting ? "Presenter controls"
                             : PresenterSession.noteTarget(app) == nil ? "Presenter" : "Present saved note")
        .accessibilityValue(presenting ? session.status(in: app) : "Closed")
        .help(presenting ? "Presenter controls · " + session.status(in: app)
              : PresenterSession.noteTarget(app) == nil ? "Open Presenter (⇧⌘B)" : "Present a copy of the saved note (⇧⌘B)")
        .popover(isPresented: $showingControls) { PresenterOperatorPanel() }
        .onChange(of: presenting) { _, visible in if !visible { showingControls = false } }
    }
}

private struct PresenterOperatorPanel: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @AppStorage("presenter.scale") private var scale = PresenterZoom.standard
    private let session = PresenterSession.shared

    private var blankNotice: String {
        if session.held { return "Show Screen returns to the held view." }
        if let target = PresenterSession.noteTarget(app) {
            return session.approved?.matches(target) == true
                ? "Show Screen reveals the saved copy. Later edits stay private."
                : "This note stays hidden until you choose Show Saved Note."
        }
        return "Show Screen follows the current tab."
    }

    private func pageStep(_ pages: PresenterPageControl, title: String, forward: Bool) -> some View {
        let label = (forward ? "Next" : "Previous") + " audience page · " + title
        return Button {
            session.pageRequest = .init(viewport: pages.viewport, forward: forward)
        } label: {
            Image(systemName: forward ? "chevron.down" : "chevron.up")
                .frame(width: 25, height: 25).contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .disabled(forward ? !pages.canAdvance : !pages.canGoBack)
        .accessibilityLabel(label)
        .help(label)
    }

    var body: some View {
        @Bindable var controls = session
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Presenter").font(.headline)
                Spacer()
                Text(session.status(in: app)).font(.callout.weight(.medium)).foregroundStyle(.secondary)
            }
            if session.blank {
                Text(blankNotice)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                if let target = PresenterSession.noteTarget(app), !session.held {
                    let shared = session.approved?.matches(target) == true
                    Text(session.noteUnavailable(for: target) ? "The saved note is unavailable."
                         : shared ? "Only the saved copy is visible. Refresh to share later edits."
                                  : "The audience screen is blank. Your note is private.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(shared ? "Refresh Saved Note" : "Show Saved Note") { session.shareCurrentNote(app) }
                } else if !session.preview.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(session.preview.enumerated()), id: \.offset) { _, pane in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(pane.title).lineLimit(1).truncationMode(.middle)
                                    Spacer()
                                    Text(pane.range).monospacedDigit().foregroundStyle(.secondary)
                                    if let pages = pane.pages {
                                        pageStep(pages, title: pane.title, forward: false)
                                        pageStep(pages, title: pane.title, forward: true)
                                    }
                                }
                                if !pane.excerpt.isEmpty {
                                    Text(pane.excerpt).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }
                        }
                    }
                    .padding(10)
                    .background(.quaternary.opacity(0.45), in: .rect(cornerRadius: 10))
                }
            }
            Picker("Follow the main window", selection: $controls.held) {
                Text("Follow").tag(false)
                Text("Hold").tag(true).disabled(!session.canHold && !session.held)
            }
            .labelsHidden().pickerStyle(.segmented)
            .disabled(!session.held && !session.canHold)
            HStack {
                Button(session.blank ? "Show Screen" : "Blank Screen", systemImage: session.blank ? "eye" : "eye.slash") {
                    session.blank.toggle()
                }
                Spacer()
                Toggle("On Top", systemImage: "pin", isOn: $controls.onTop).toggleStyle(.button)
                    .help("Keep the audience window above other windows")
            }
            Divider()
            HStack(spacing: 6) {
                Text("Text size")
                Spacer()
                Button("Smaller", systemImage: "textformat.size.smaller") { scale = PresenterZoom.clamped(scale - 0.2) }
                    .labelStyle(.iconOnly).disabled(scale <= PresenterZoom.range.lowerBound)
                Button("\(Int((scale * 100).rounded()))%") { scale = PresenterZoom.standard }
                    .monospacedDigit().help("Reset Presenter text size")
                Button("Larger", systemImage: "textformat.size.larger") { scale = PresenterZoom.clamped(scale + 0.2) }
                    .labelStyle(.iconOnly).disabled(scale >= PresenterZoom.range.upperBound)
            }
            Toggle("Mirror selected verses and text", isOn: $controls.mirrors)
            Divider()
            HStack {
                Button("Bring Forward") { openWindow(id: "presenter") }
                Spacer()
                Button("End Presentation") { dismissWindow(id: "presenter") }
            }
        }
        .padding(16)
        .frame(width: 310)
    }
}

/// Keep titles and the top drag strip unimpeded. The audience control tray
/// remains reachable by moving into its corner or by keyboard navigation.
struct PresenterControlTray<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var introductory = true
    @State private var pointer = PresenterTrayPointer.outside
    @FocusState private var focused: Bool
    let quiet: Bool
    @ViewBuilder let content: Content

    var body: some View {
        let visible = pointer.revealsControls(quiet: quiet, introductory: introductory,
                                              focused: focused, voiceOver: voiceOver)
        content
            .focused($focused)
            .opacity(visible ? 1 : 0)
            .allowsHitTesting(visible)
            .animation(reduceMotion || quiet ? nil : .easeOut(duration: 0.16), value: visible)
            .padding(16)
            // Keep the corner receptive even when its buttons are hidden.
            // Re-entering it, keyboard focus or VoiceOver reveals the tray.
            .background(Color.clear)
            .contentShape(.rect)
            .onHover { pointer.hover($0) }
            .onChange(of: PresenterSession.shared.blank) { _, blank in
                pointer.blankChanged(blank)
                if blank && !voiceOver { focused = false }
            }
            .task {
                try? await Task.sleep(for: .seconds(2.5))
                if !Task.isCancelled { introductory = false }
            }
    }
}

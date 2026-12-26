import SwiftUI
import AppKit
import BereanWorkspace

@main
struct BereanMacApp: App {
    @State private var app = AppModel()
    @NSApplicationDelegateAdaptor(BereanApplicationLifecycle.self) private var lifecycle
    @FocusedValue(\.bereanStudyWindow) private var isStudyWindow
    @FocusedValue(\.studySidebarVisibility) private var sidebarVisibility
    @FocusedValue(\.printFocusedNote) private var printFocusedNote
    /// Set while the Presenter window is key: ⌘= / ⌘- / ⌘0 then size the audience text.
    @FocusedValue(\.presenterZoom) private var presenterZoom

    init() {
        BereanTips.configure()
        // Berean has its own sidebar tabs; AppKit's automatic window tabbing added a second,
        // unrelated "tab" system (Show Tab Bar, Merge All Windows…) to the View/Window menus.
        NSWindow.allowsAutomaticWindowTabbing = false
        #if DEBUG
        NativeCursorDiagnostics.installIfRequested()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            MacRootView()
                .environment(app)
                .onAppear { lifecycle.app = app }
                .defaultAppStorage(UserLibrary.defaults)
                .preferredColorScheme(app.colorScheme)
                .frame(minWidth: MacLayoutLimits.windowMinimum, minHeight: 520)
                .focusedSceneValue(\.bereanStudyWindow, true)
                .onOpenURL(perform: app.openNativeDevURL)
                .sheet(isPresented: Binding(get: { app.noteDraftRecoveryShown }, set: { app.noteDraftRecoveryShown = $0 })) {
                    NoteDraftRecoveryView().environment(app)
                }
                .sheet(isPresented: Binding(get: { app.idiomDraft != nil }, set: { if !$0 { app.idiomDraft = nil } })) {
                    NewIdiomSheet(term: app.idiomDraft?.term ?? "", meaning: app.idiomDraft?.meaning ?? "").environment(app)
                }
                .sheet(isPresented: Binding(get: { app.eSwordImportShown }, set: { app.eSwordImportShown = $0 })) {
                    ESwordImportView().environment(app)
                }
                .sheet(isPresented: Binding(get: { app.onboardingShown }, set: { if !$0 { app.completeOnboarding() } })) {
                    OnboardingView().environment(app)
                }
        }
        .windowResizability(.contentMinSize)
        .windowBackgroundDragBehavior(.enabled)
        MenuBarExtra("Berean Sticky Notes", systemImage: "note.text") {
            StickyMenu().environment(app).preferredColorScheme(app.colorScheme)
        }
        .menuBarExtraStyle(.window)
        WindowGroup("Sticky Note", id: "sticky-note", for: String.self) { $id in
            if let id {
                MacStickyWindow(id: id)
                    .environment(app).defaultAppStorage(UserLibrary.defaults).preferredColorScheme(app.colorScheme)
                    .focusedSceneValue(\.bereanStudyWindow, false)
            }
        }
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.enabled)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 360, height: 325)
        .restorationBehavior(.disabled)
        .commandsRemoved()
        Window("Messages", id: "chat") {
            ChatView().environment(app).defaultAppStorage(UserLibrary.defaults).preferredColorScheme(app.colorScheme)
                .focusedSceneValue(\.bereanStudyWindow, false)
                .frame(minWidth: 620, minHeight: 420)
        }
        .defaultSize(width: 900, height: 640)
        .commandsRemoved() // listed once, with its shortcut, by PresenterCommand
        Window("Presenter", id: "presenter") {
            PresenterView().environment(app).defaultAppStorage(UserLibrary.defaults).preferredColorScheme(app.colorScheme)
                .focusedSceneValue(\.bereanStudyWindow, false)
                .frame(minWidth: 480, minHeight: 320)
        }
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.enabled)
        .defaultSize(width: 1000, height: 700)
        .commandsRemoved()
        Settings {
            SettingsView().environment(app).defaultAppStorage(UserLibrary.defaults).preferredColorScheme(app.colorScheme)
        }
        .commands {
            CommandGroup(after: .newItem) {
                Group {
                    Button("New Tab…") { app.showCommandPalette(newTab: true) }.keyboardShortcut("t")
                    Button(app.commandPaletteShown ? "Search Result Actions" : "Open Reference or Search…") {
                        if app.commandPaletteShown {
                            app.commandPaletteActionsRequest += 1
                        } else {
                            app.showCommandPalette()
                        }
                    }.keyboardShortcut("k")
                    Button("Go to Location…") { app.showLocation() }.keyboardShortcut("l")
                    Button("New Note") { app.newNote() }.keyboardShortcut("n", modifiers: [.command, .shift])
                    Button("Recover Unsaved Drafts…") { app.noteDraftRecoveryShown = true }
                        .disabled(app.recoverableNoteDrafts.isEmpty && app.noteDraftRecoveryIssues.isEmpty)
                    Button("Today's Note") { app.openTodayDailyNote() }.keyboardShortcut("d", modifiers: [.command, .shift])
                    Button("New Workspace") { app.newWorkspace() }.keyboardShortcut("0", modifiers: [.command, .shift])
                }.disabled(isStudyWindow != true)
            }
            // No help book ships; the Help menu opens the Getting Started checklist instead
            // of macOS's "Help isn't available".
            CommandGroup(replacing: .help) {
                Button("Berean Help — Getting Started") { app.gettingStartedShown = true }
            }
            // Close belongs to saveItem. Replace the default command rather than
            // registering a second ⌘W that competes with AppKit's Close Window.
            CommandGroup(replacing: .saveItem) {
                Button(isStudyWindow == true ? "Close Tab" : "Close") {
                    if isStudyWindow == true { app.closeActiveTab() }
                    else { NSApp.keyWindow?.performClose(nil) }
                }.keyboardShortcut("w")
                Button("Close Window") { NSApp.keyWindow?.performClose(nil) }
                    .keyboardShortcut("w", modifiers: [.command, .shift])
            }
            CommandGroup(replacing: .printItem) {
                Button("Print…") {
                    guard isStudyWindow == true, let window = NSApp.keyWindow,
                          window.sheetParent == nil, window.attachedSheet == nil else { return }
                    printFocusedNote?.run()
                }
                .keyboardShortcut("p")
                .disabled(isStudyWindow != true || printFocusedNote == nil)
            }
            CommandGroup(before: .windowList) {
                PresenterCommand().environment(app)
                Divider()
            }
            CommandGroup(replacing: .importExport) {
                Group {
                    Button("Import Markdown…") { app.importMarkdownFiles() }
                    Button("Import from e-Sword…") { app.eSwordImportShown = true }
                    Divider()
                    Button("New Idiom…") { app.idiomDraft = ("", "") }
                    Button("Export Idioms as PDF…") { app.exportIdioms() }
                    Button("Export Note as Markdown…") { app.exportActiveNote() }.keyboardShortcut("e", modifiers: [.command, .shift])
                        .disabled(app.activeNoteId == nil)
                }.disabled(isStudyWindow != true)
            }
            CommandGroup(before: .toolbar) {
                // Presenter window key: its text-size items, outside the study-window-only group
                // below (that group's .disabled used to swallow ⌘= / ⌘- / ⌘0 in the Presenter).
                if let zoom = presenterZoom {
                    Button("Larger Presenter Text") { zoom.set(zoom.scale + 0.2) }
                        .keyboardShortcut("=").disabled(zoom.scale >= PresenterZoom.range.upperBound)
                    Button("Smaller Presenter Text") { zoom.set(zoom.scale - 0.2) }
                        .keyboardShortcut("-").disabled(zoom.scale <= PresenterZoom.range.lowerBound)
                    Button("Reset Presenter Text Size") { zoom.set(PresenterZoom.standard) }
                        .keyboardShortcut("0").disabled(abs(zoom.scale - PresenterZoom.standard) < 0.01)
                }
                Group {
                    if presenterZoom == nil {
                    Button("Increase Scripture Text Size") {
                        app.fontSize = ScriptureTextSize.clamped(app.fontSize + 1)
                    }
                    .keyboardShortcut("=")
                    .disabled(app.fontSize >= ScriptureTextSize.range.upperBound)
                    Button("Decrease Scripture Text Size") {
                        app.fontSize = ScriptureTextSize.clamped(app.fontSize - 1)
                    }
                    .keyboardShortcut("-")
                    .disabled(app.fontSize <= ScriptureTextSize.range.lowerBound)
                    Button("Reset Scripture Text Size") { app.fontSize = ScriptureTextSize.standard }
                        .keyboardShortcut("0")
                        .disabled(app.fontSize == ScriptureTextSize.standard)
                    }
                    Divider()
                    Button("Toggle Sidebar") {
                        guard isStudyWindow == true, let sidebarVisibility else { return }
                        withAnimation {
                            sidebarVisibility.wrappedValue = sidebarVisibility.wrappedValue == .detailOnly ? .all : .detailOnly
                        }
                    }
                    .keyboardShortcut("s", modifiers: [.command, .control])
                    .disabled(sidebarVisibility == nil)
                    Toggle("Compare Texts", isOn: Binding(get: { app.activeReaderState?.compareMode ?? false },
                                                         set: { app.setReaderCompareMode($0) }))
                        .keyboardShortcut("c", modifiers: [.command, .option])
                        .disabled(app.activeReaderState == nil)
                    Toggle("Study Panel", isOn: Binding(get: { app.activeReaderState?.rightPanelOpen ?? false },
                                                       set: { app.setReaderStudyPanelOpen($0) }))
                        .keyboardShortcut("i", modifiers: [.command, .option])
                        .disabled(app.activeReaderState == nil)
                }.disabled(isStudyWindow != true)
            }
            CommandMenu("Go") {
                Group {
                    Button("History") { app.openHistory() }.keyboardShortcut("y")
                    Button("Study Tools…") { app.showStudyTools = true }
                    Button("Study Trail") { app.showStudyTrail = true }
                    Button("Messages") { app.chatWindowRequest += 1 }
                    Button("Getting Started Checklist") { app.gettingStartedShown = true }
                    Button("Calendar") { app.openCalendar() }
                    Button("Tags") { app.openTags() }
                    Button("PDFs") { app.openPdfLibrary() }
                    Button("YouTube") { app.openYouTube() }
                    Divider()
                    Button("Back") { app.goBack() }.keyboardShortcut("[").disabled(!app.canGoBack)
                    Button("Forward") { app.goForward() }.keyboardShortcut("]").disabled(!app.canGoForward)
                    Menu("This Tab’s History") {
                        ForEach([false, true], id: \.self) { forward in
                            let visits = app.historyChoices(forward: forward)
                            if !visits.isEmpty {
                                Section(forward ? "Forward" : "Back") {
                                    ForEach(visits) { visit in
                                        Button { app.visitHistoryChoice(visit) } label: {
                                            Label(visit.title, systemImage: visit.symbol)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .disabled(!app.canGoBack && !app.canGoForward)
                    Divider()
                    ForEach(Array(SpaceId.allCases.enumerated()), id: \.offset) { i, space in
                        Button(space.title) { app.requestSpace(space) }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                    }
                    Divider()
                    Button("Next Tab") { app.selectNextTab(1) }.keyboardShortcut(.tab, modifiers: .control)
                    Button("Previous Tab") { app.selectNextTab(-1) }.keyboardShortcut(.tab, modifiers: [.control, .shift])
                }.disabled(isStudyWindow != true)
            }
        }
    }
}

/// Remains alive after SwiftUI tears down the windows during Quit. A view's
/// willTerminate subscription can disappear before the notification arrives.
@MainActor
final class BereanApplicationLifecycle: NSObject, NSApplicationDelegate {
    weak var app: AppModel?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if app?.preserveNoteEditorsBeforeTermination() == false { return .terminateCancel }
        if app?.saveNow() == false { return .terminateCancel }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        app?.saveNow()
    }
}

private struct StudyWindowFocusKey: FocusedValueKey { typealias Value = Bool }
private struct StudySidebarVisibilityKey: FocusedValueKey { typealias Value = Binding<NavigationSplitViewVisibility> }
extension FocusedValues {
    var bereanStudyWindow: Bool? {
        get { self[StudyWindowFocusKey.self] }
        set { self[StudyWindowFocusKey.self] = newValue }
    }

    var studySidebarVisibility: Binding<NavigationSplitViewVisibility>? {
        get { self[StudySidebarVisibilityKey.self] }
        set { self[StudySidebarVisibilityKey.self] = newValue }
    }
}

/// Presenter text scale exposed to the menu bar while the Presenter window is key.
struct PresenterZoom: Equatable {
    static let range: ClosedRange<Double> = 0.8...4
    static let standard = 1.6
    let scale: Double
    let set: (Double) -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        // The single Presenter scene republishes a setter for the same scale binding.
        // Only a change in scale changes what its focused menu commands expose.
        lhs.scale == rhs.scale
    }

    static func clamped(_ value: Double) -> Double { (min(range.upperBound, max(range.lowerBound, value)) * 10).rounded() / 10 }
}
private struct PresenterZoomKey: FocusedValueKey { typealias Value = PresenterZoom }
extension FocusedValues {
    var presenterZoom: PresenterZoom? {
        get { self[PresenterZoomKey.self] }
        set { self[PresenterZoomKey.self] = newValue }
    }
}

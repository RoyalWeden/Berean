import SwiftUI
import AppKit
import BereanCore
import BereanWorkspace
import BereanReference

/// The native Mac window: a sidebar of Spaces with vertical tabs (Arc-style) inside the current session,
/// and the active tab's content with its toolbar and study inspector.
struct MacRootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openWindow) private var openWindow
    @State private var columns: NavigationSplitViewVisibility = .all
    @State private var showsArchive = false
    @State private var inspectorWidth: CGFloat = 340
    @State private var panes = MacStudyPanes()
    @State private var dragging: SidebarTabDrag?
    private let paletteDimOpacity = 0.12

    var body: some View {
        @Bindable var app = app
        NavigationSplitView(columnVisibility: $columns) {
            BereanSidebar(browseArchive: { showsArchive = true }, panes: panes, dragging: $dragging)
                .frame(minWidth: MacLayoutLimits.sidebarMinimum)
                .navigationSplitViewColumnWidth(min: MacLayoutLimits.sidebarMinimum, ideal: 260, max: 360)
                // Browser-style: [sidebar] [‹] [›] together in the sidebar's title bar (Yab / Safari / Arc).
                .toolbar(removing: .sidebarToggle)
                .toolbar { ToolbarItemGroup(placement: .automatic) { if columns != .detailOnly { navGroup } } }
        } detail: {
            // Keep one content split even when the right column is empty.
            // Presenting a window inspector on Back resizes the window and
            // reflows the passage before its saved position can be restored.
            HSplitView {
                detail
                    .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
                if let tabID = visibleStudyTab {
                    StudyInspector(tabId: tabID)
                        .frame(minWidth: MacLayoutLimits.studyPanelMinimum, idealWidth: inspectorWidth,
                               maxWidth: 520, maxHeight: .infinity)
                        .background {
                            StudyColumnWidthReader(preferredWidth: inspectorWidth,
                                                   isCurrent: { visibleStudyTab == tabID }) { width in
                                guard visibleStudyTab == tabID,
                                      width >= MacLayoutLimits.studyPanelMinimum, width <= 520,
                                      abs(width - inspectorWidth) > 0.5 else { return }
                                inspectorWidth = width
                            }
                        }
                        .background(.bar)
                }
            }
            .transaction(value: visibleStudyTab) { transaction in
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
            .toolbar {
                ToolbarItemGroup(placement: .navigation) {
                    if columns == .detailOnly { navGroup; PresenterLaunchButton() }
                }
            }
        }
        .transaction(value: app.activeTab?.id) { transaction in
            transaction.animation = nil
            transaction.disablesAnimations = true
        }
        .toolbarBackground(scriptureToolbarBackground, for: .windowToolbar)
        .environment(panes)
        .overlay {
            if let dragging, panes.preview == nil, let tab = app.findTab(dragging.payload.tabID) {
                SidebarDragLabel(drag: dragging, tab: tab)
            }
        }
        .background { NativeDividerCursorRegions() }
        // Both scrims switch immediately from the same visibility state. A fade
        // on the SwiftUI overlay leaves the native title bar dimming ahead of it.
        .background { ToolbarDimOverlay(isVisible: app.commandPaletteShown, opacity: paletteDimOpacity) }
        .disabled(app.commandPaletteShown)
        .studyTrailSheet(app: app)
        .studyToolsSheet(app: app)
        .sheet(isPresented: $showsArchive) { MacArchivedTabsSheet() }
        .overlay(alignment: .bottomTrailing) { CrashReportBanner() }
        .overlay(alignment: .top) {
            if app.commandPaletteShown {
                GeometryReader { geometry in
                    ZStack(alignment: .top) {
                        Color.black.opacity(paletteDimOpacity)
                            .contentShape(.rect)
                            .onTapGesture { app.commandPaletteShown = false }
                            .pointerStyle(.default)
                            .accessibilityHidden(true)
                        CommandPalette(newTab: app.commandPaletteCreatesTab,
                                       location: app.commandPaletteLocationRequest,
                                       resultsHeight: min(390, max(100, geometry.size.height - 156)),
                                       close: { app.commandPaletteShown = false })
                            .id(app.commandPaletteLocationRequest?.id)
                            .frame(maxWidth: 680)
                            .padding(.horizontal, 20)
                            .padding(.top, 24)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                .transition(.identity)
            }
        }
        .focusedSceneValue(\.studySidebarVisibility, $columns)
        .onChange(of: app.chatWindowRequest) { openWindow(id: "chat") }
        .sheet(isPresented: Binding(get: { app.gettingStartedShown }, set: { app.gettingStartedShown = $0 })) {
            GettingStartedChecklist().environment(app)
        }
        .alert(app.userMessage ?? "", isPresented: Binding(get: { app.userMessage != nil }, set: { if !$0 { app.userMessage = nil } })) { Button("OK") {} }
        .alert("Library", isPresented: Binding(get: { app.libraryError != nil }, set: { if !$0 { app.libraryError = nil } })) {
            Button("OK") { app.libraryError = nil }
        } message: { Text(app.libraryError ?? "") }
    }

    private var scriptureToolbarBackground: Visibility {
        guard let tab = app.activeTab, tab.tabType == .bible, !BibleState(tab.state).compareMode else { return .automatic }
        return .hidden
    }

    private var visibleStudyTab: String? {
        guard let tab = app.activeTab, inspectorState(in: tab)?.rightPanelOpen == true else { return nil }
        return tab.id
    }

    private func inspectorState(in tab: BereanWorkspace.Tab) -> BibleState? {
        guard tab.tabType == .bible else { return nil }
        let state = BibleState(tab.state)
        let layout = ScriptureLayout(rawValue: state.scriptureLayout) ?? .standard
        return layout.usesInspector ? state : nil
    }

    /// [sidebar] [‹] [›] stay together in the sidebar title bar.
    @ViewBuilder var navGroup: some View {
        ControlGroup {
        Button { withAnimation { columns = columns == .detailOnly ? .all : .detailOnly } } label: {
            Label(columns == .detailOnly ? "Show Sidebar" : "Hide Sidebar", systemImage: "sidebar.left")
        }
        .clickableCursor()
        .accessibilityIdentifier(ProcessInfo.processInfo.arguments.contains("--qa-library") ? "berean-native-qa-sidebar-toggle" : "sidebar-toggle")
        .help(columns == .detailOnly ? "Show Sidebar (⌃⌘S)" : "Hide Sidebar (⌃⌘S)")
        historyButtons
        }
        .controlGroupStyle(.navigation)
        .labelStyle(.iconOnly)

    }

    @ViewBuilder var historyButtons: some View {
        historyButton(forward: false)
        historyButton(forward: true)
    }

    private func historyButton(forward: Bool) -> some View {
        let direction = forward ? "Forward" : "Back"
        let shortcut = forward ? "⌘]" : "⌘["
        let source = forward ? nil : app.noteReturn
        let destination = source?.title ?? app.nextHistoryTitle(forward: forward)
        let label = destination.map { "\(direction) to \($0)" } ?? direction
        return Menu {
            ForEach(app.historyChoices(forward: forward)) { choice in
                Button { app.visitHistoryChoice(choice) } label: {
                    Label(choice.title, systemImage: choice.symbol)
                }
            }
        } label: {
            Label(direction, systemImage: forward ? "chevron.forward" : "chevron.backward")
        } primaryAction: {
            if let source { app.returnToSourceNote(source) }
            else if forward { app.goForward() } else { app.goBack() }
        }
        .menuIndicator(.hidden)
        .accessibilityLabel(label)
        .accessibilityIdentifier(forward ? "history-forward" : "history-back")
        .clickableCursor(destination != nil)
        .disabled(destination == nil)
        .help("\(label) (\(shortcut))")
    }

    @ViewBuilder var detail: some View {
        if let tab = app.activeTab {
            MacPaneCanvas(active: tab.id, panes: panes, dragging: $dragging)
        } else {
            ContentUnavailableView {
                Label("No tab open", systemImage: app.activeSpace.symbol)
            } description: {
                Text("Open a passage, a note or a search.")
            } actions: {
                Button("Go…") { app.showCommandPalette() }
                    .buttonStyle(.borderedProminent)
                    .clickableCursor()
                if !app.archivedGroups.isEmpty {
                    Button("Browse Archived Tabs…") { showsArchive = true }
                        .buttonStyle(.bordered)
                        .clickableCursor()
                }
            }
        }
    }
}

/// Adds a pass-through tint over the native titlebar, where the SwiftUI content overlay cannot
/// reach the toolbar's glass buttons. The frame is derived from the public contentLayoutRect and
/// converted into the window frame view's coordinates; no titlebar implementation classes are
/// inspected.
private struct ToolbarDimOverlay: NSViewRepresentable {
    let isVisible: Bool
    let opacity: Double

    func makeNSView(context: Context) -> ToolbarDimOverlayHostView {
        ToolbarDimOverlayHostView()
    }

    func updateNSView(_ view: ToolbarDimOverlayHostView, context: Context) {
        view.configure(isVisible: isVisible, opacity: opacity)
    }
}

private final class ToolbarDimOverlayHostView: NSView {
    private let tintView = PassThroughTintView()
    private var isVisible = false
    private var opacity: Double = 0

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if let window {
            NotificationCenter.default.removeObserver(self, name: NSWindow.didResizeNotification, object: window)
        }
        tintView.removeFromSuperview()
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window {
            NotificationCenter.default.addObserver(self, selector: #selector(windowDidResize(_:)),
                                                   name: NSWindow.didResizeNotification, object: window)
        }
        layoutTitlebarTint()
    }

    @objc private func windowDidResize(_ notification: Notification) {
        layoutTitlebarTint()
    }

    func configure(isVisible: Bool, opacity: Double) {
        self.isVisible = isVisible
        self.opacity = opacity
        layoutTitlebarTint()
    }

    override func layout() {
        super.layout()
        layoutTitlebarTint()
    }

    private func layoutTitlebarTint() {
        guard let window, let frameView = window.contentView?.superview else {
            tintView.removeFromSuperview()
            return
        }
        guard isVisible else {
            tintView.removeFromSuperview()
            return
        }

        // contentLayoutRect is in window coordinates and ends where the titlebar begins.
        let contentRect = window.contentLayoutRect
        let titlebarRect = CGRect(x: 0, y: contentRect.maxY,
                                  width: window.frame.width,
                                  height: max(0, window.frame.height - contentRect.maxY))
        guard titlebarRect.height > 0 else {
            tintView.removeFromSuperview()
            return
        }
        tintView.frame = frameView.convert(titlebarRect, from: nil)
        tintView.layer?.backgroundColor = NSColor.black.withAlphaComponent(opacity).cgColor
        if tintView.superview !== frameView {
            tintView.removeFromSuperview()
            frameView.addSubview(tintView, positioned: .above, relativeTo: nil)
        }
    }
}

private final class PassThroughTintView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}



/// Remember the whole column including its insets. Measuring just the
/// contents causes a cumulative width loss on each return.
private struct StudyColumnWidthReader: NSViewRepresentable {
    let preferredWidth: CGFloat
    let isCurrent: () -> Bool
    let changed: (CGFloat) -> Void
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) {
        view.configure(preferredWidth: preferredWidth, isCurrent: isCurrent, changed: changed)
    }
    static func dismantleNSView(_ view: Probe, coordinator: Void) { view.stop() }

    final class Probe: NSView {
        var changed: (CGFloat) -> Void = { _ in }
        private var queued = false
        private var lastWidth: CGFloat?
        private var settle: Timer?
        private var preferredWidth: CGFloat?
        private var pendingRestoreWidth: CGFloat?
        private var isCurrent: () -> Bool = { false }

        func configure(preferredWidth: CGFloat, isCurrent: @escaping () -> Bool,
                       changed: @escaping (CGFloat) -> Void) {
            self.isCurrent = isCurrent
            self.changed = changed
            if self.preferredWidth == nil { pendingRestoreWidth = preferredWidth }
            self.preferredWidth = preferredWidth
            scheduleReport()
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            pendingRestoreWidth = preferredWidth
            NotificationCenter.default.addObserver(self, selector: #selector(splitResized(_:)),
                name: NSSplitView.didResizeSubviewsNotification, object: nil)
            scheduleReport()
        }
        override func layout() { super.layout(); scheduleReport() }
        @objc private func splitResized(_ notification: Notification) {
            guard let split = notification.object as? NSSplitView, isDescendant(of: split) else { return }
            // A user resize owns the width immediately, including one that starts
            // before the first presentation layout has completed.
            if split.inLiveResize || window?.inLiveResize == true || NSApp.currentEvent?.type == .leftMouseDragged {
                pendingRestoreWidth = nil
            }
            scheduleReport()
        }
        func stop() {
            settle?.invalidate()
            settle = nil
            lastWidth = nil
            NotificationCenter.default.removeObserver(self, name: NSSplitView.didResizeSubviewsNotification, object: nil)
        }
        func scheduleReport() {
            guard !queued else { return }
            queued = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.queued = false
                guard self.window != nil, self.isCurrent() else { return }
                var child: NSView = self
                while let parent = child.superview {
                    if let split = parent as? NSSplitView, split.isVertical,
                       split.arrangedSubviews.last === child {
                        let width = child.frame.width
                        if let requested = self.pendingRestoreWidth {
                            // Restore once after the real panes have a usable width.
                            // A drag or a window resize cancels this pending request.
                            let minimum = MacLayoutLimits.studyPanelMinimum
                            guard !child.isHidden, !split.isSubviewCollapsed(child),
                                  abs(child.frame.maxX - split.bounds.maxX) < 1, width >= minimum,
                                  let point = NativeSplitDividerGeometry.trailingPosition(
                                    in: split, preferredWidth: requested, minimum: minimum
                                  ) else { return }
                            self.pendingRestoreWidth = nil
                            if abs(child.frame.minX - split.dividerThickness - point) > 0.5 {
                                split.setPosition(point, ofDividerAt: 0)
                                self.scheduleReport()
                                return
                            }
                        }
                        guard width > 0, self.lastWidth != width else { return }
                        self.lastWidth = width
                        self.settle?.invalidate()
                        // Commit a settled width without feeding each live drag back into SwiftUI.
                        let timer = Timer(timeInterval: 0.25, repeats: false) { [weak self] _ in
                            MainActor.assumeIsolated {
                                guard let self, self.window != nil, self.isCurrent(),
                                      self.pendingRestoreWidth == nil, self.lastWidth == width else { return }
                                self.changed(width)
                                self.settle = nil
                            }
                        }
                        self.settle = timer
                        RunLoop.main.add(timer, forMode: .common)
                        return
                    }
                    child = parent
                }
            }
        }
    }
}

import SwiftUI
import TipKit
import UIKit
import BereanCore
import BereanWorkspace
import BereanReference
import BereanText
import BereanNotes

private struct HistoryEdgeSwipe: UIGestureRecognizerRepresentable {
    let backEnabled: Bool
    let forwardEnabled: Bool
    let backEdge: UIRectEdge
    let identity: NavigationGestureVisit
    let isCurrent: (NavigationGestureVisit) -> Bool
    let action: (Bool) -> Void
    let onBegin: () -> Bool
    let onProgress: (Bool, CGFloat?) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var backEnabled = false
        var forwardEnabled = false
        var backEdge: UIRectEdge = .left
        var identity = NavigationGestureVisit.empty
        var lease = NavigationGestureLease<NavigationGestureVisit>()
        var forward: Bool?
        var startsOnRight = false
        var didArm = false

        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let view = gesture.view else { return false }
            let x = touch.location(in: view).x - view.bounds.minX
            let edge = x <= 24 || x >= view.bounds.width - 24
            IOSNavigationGestureDiagnostics.mark(edge ? "history-receive-edge" : "history-reject-interior")
            IOSNavigationGestureDiagnostics.measure("history-touch-x", x)
            IOSNavigationGestureDiagnostics.measure("history-view-width", view.bounds.width)
            guard edge else { return false }
            startsOnRight = x >= view.bounds.width - 24
            let isBack = startsOnRight == (backEdge == .right)
            guard isBack ? backEnabled : forwardEnabled else {
                IOSNavigationGestureDiagnostics.mark(isBack ? "history-reject-back" : "history-reject-forward")
                IOSNavigationGestureDiagnostics.flush()
                return false
            }
            forward = !isBack
            lease.begin(identity)
            didArm = false
            return true
        }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer, lease.validate(identity) else {
                IOSNavigationGestureDiagnostics.mark("history-reject-origin")
                IOSNavigationGestureDiagnostics.flush()
                return false
            }
            let velocity = pan.velocity(in: pan.view)
            let direction = HorizontalNavigationIntent.initialDirection(
                translation: NavigationPanGestureRecognizer.travel(of: pan), velocity: velocity)
            let accepts = direction == (startsOnRight ? 1 : -1)
            IOSNavigationGestureDiagnostics.mark(accepts ? "history-begin-allowed" : "history-reject-direction")
            if !accepts { IOSNavigationGestureDiagnostics.flush() }
            return accepts
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = NavigationPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.delaysTouchesBegan = false
        recognizer.delegate = context.coordinator
        updateUIGestureRecognizer(recognizer, context: context)
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.backEnabled = backEnabled
        context.coordinator.forwardEnabled = forwardEnabled
        context.coordinator.backEdge = backEdge
        context.coordinator.lease.validate(identity)
        if let forward = context.coordinator.forward, !(forward ? forwardEnabled : backEnabled) {
            context.coordinator.lease.cancel()
        }
        context.coordinator.identity = identity
        recognizer.isEnabled = backEnabled || forwardEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        IOSNavigationGestureDiagnostics.mark("history-state-\(recognizer.state.rawValue)")
        let owner = context.coordinator
        guard let forward = owner.forward else { return }
        guard let origin = owner.lease.origin, owner.lease.validate(identity), isCurrent(origin) else {
            IOSNavigationGestureDiagnostics.mark("history-reject-visit")
            IOSNavigationGestureDiagnostics.flush()
            owner.lease.cancel()
            owner.forward = nil
            owner.didArm = false
            onProgress(forward, nil)
            return
        }
        let enabled = forward ? forwardEnabled : backEnabled
        let translation = NavigationPanGestureRecognizer.travel(of: recognizer)
        let inward = owner.startsOnRight ? -translation.x : translation.x
        let width = recognizer.view?.bounds.width ?? 0
        switch recognizer.state {
        case .began, .changed:
            guard enabled, owner.lease.validate(identity) else { onProgress(forward, nil); return }
            if recognizer.state == .began, !onBegin() {
                owner.lease.cancel()
                owner.forward = nil
                return
            }
            if HorizontalNavigationIntent.shouldCommit(inward: inward, vertical: translation.y, width: width), !owner.didArm {
                owner.didArm = true
                if UserLibrary.defaults.object(forKey: "berean.haptics.enabled") as? Bool ?? true {
                    UISelectionFeedbackGenerator().selectionChanged()
                }
            }
            onProgress(forward, HorizontalNavigationIntent.preview(inward: inward, width: width))
        case .ended:
            if IOSNavigationGestureDiagnostics.holdHistoryPreviewForQA() {
                owner.lease.cancel()
                owner.forward = nil
                owner.didArm = false
                onProgress(forward, width > 0 ? min(1, max(0, inward / width)) : 0)
                return
            }
            let commit = enabled && owner.lease.validate(identity)
                && HorizontalNavigationIntent.shouldCommit(inward: inward, vertical: translation.y, width: width)
            owner.lease.cancel()
            owner.forward = nil
            owner.didArm = false
            IOSNavigationGestureDiagnostics.mark(commit ? "history-commit" : "history-release-cancel")
            IOSNavigationGestureDiagnostics.flush()
            if commit { action(forward) } else { onProgress(forward, nil) }
        case .cancelled, .failed:
            IOSNavigationGestureDiagnostics.flush()
            owner.lease.cancel()
            owner.forward = nil
            owner.didArm = false
            onProgress(forward, nil)
        default: break
        }
    }
}

/// The native iPhone shell, following the existing iPhone navigation (docs/mobile/mobile-navigation.md):
/// bottom-left tabs, bottom-centre Go (reference / Strong's / search), bottom-right More with the
/// current tab's commands. Content views are shared with the Mac app.
struct IOSRootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var showArchive = false
    @State private var historySwipe: IOSHistorySwipePreview?
    @State private var completingHistorySwipe = false
    @State private var historySnapshotSource = IOSHistorySnapshotController()

    private var historyGestureIdentity: NavigationGestureVisit { app.navigationGestureVisit }

    @State private var readerArchiveUndo: ReaderArchiveUndo?
    @State private var archiveNoticeHeight: CGFloat = 0

    private struct ReaderArchiveUndo {
        let groupID: String
        let tabID: String
        let workspaceID: String
    }
    @State private var showTabs = false
    @State private var paired: WindowPanes?
    @State private var tabSheetDetent = PresentationDetent.large
    private struct GoRequest: Identifiable {
        let id = UUID()
        let newTab: Bool
    }
    @State private var goRequest: GoRequest?
    @State private var pendingGoPresentation: GoSheet.Presentation?
    @State private var presenterRequest: IOSPresenterRequest?
    @State private var showSettings = false
    @State private var pendingGuide: SettingsView.Guide?
    @State private var keyboardUp = false
    @State private var noteEditingFocus = NoteEditingFocus()
    @State private var showScriptureDisplay = false
    @State private var chapterTagTarget: ChapterTagTarget?
    @State private var findRequest = 0
    @State private var editionFlipRequest = 0
    @State private var wordLookupRequest = 0
    @State private var pendingNewTab = false
    @State private var alternateEdition: ChapterEdition?
    @State private var availableEdition: ChapterEdition?

    private var readerEdition: ChapterEdition? {
        guard let tab = app.activeTab, tab.tabType == .bible else { return nil }
        let state = BibleState(tab.state)
        return state.compareMode ? nil : ChapterEdition(state)
    }

    private var documentStack: some View {
        NavigationStack {
            content
                .transaction(value: app.activeTab?.id) { transaction in
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }
                .overlay(alignment: .top) { CrashReportBanner() }
                .sheet(isPresented: Binding(get: { app.gettingStartedShown }, set: { app.gettingStartedShown = $0 })) {
                    GettingStartedChecklist().environment(app)
                }
                // Transparent document margins (notably the Notes editor's
                // 20-point inset) belong to the same 24-point swipe edge.
                .contentShape(.interaction, Rectangle())
                .gesture(HistoryEdgeSwipe(
                    backEnabled: app.canGoBack && !keyboardUp && !completingHistorySwipe,
                    forwardEnabled: app.canGoForward && !keyboardUp && !completingHistorySwipe,
                    backEdge: layoutDirection == .rightToLeft ? .right : .left,
                    identity: historyGestureIdentity,
                    isCurrent: { $0 == app.navigationGestureVisit },
                    action: { [visit = historyGestureIdentity] in finishHistorySwipe(forward: $0, expectedVisit: visit) },
                    onBegin: beginHistorySwipe,
                    onProgress: updateHistoryPreview
                ))
                .onChange(of: historyGestureIdentity) {
                    if !completingHistorySwipe { clearHistorySwipe() }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if app.activeTab?.tabType != .bible && browserDockDestination == nil && !keyboardUp {
                        bottomControls
                    }
                }
                // The dock steps aside while typing (the note editor's format bar docks above the keyboard).
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
                    // Covers the software keyboard and the accessory-only bar shown with a hardware keyboard.
                    guard let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
                    let screen = (note.object as? UIScreen)?.bounds ?? UIScreen.main.bounds
                    let up = end.minY < screen.maxY - 1 && end.height > 0
                    if up != keyboardUp { withAnimation(.snappy(duration: 0.2)) { keyboardUp = up } }
                }
                .onReceive(NotificationCenter.default.publisher(for: .bereanNoteEditing)) { note in
                    guard let activity = note.object as? NoteEditorActivity,
                          let up = noteEditingFocus.receive(activity) else { return }
                    if up != keyboardUp { withAnimation(.snappy(duration: 0.2)) { keyboardUp = up } }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                    withAnimation(.snappy(duration: 0.2)) { keyboardUp = false }
                }
        }
    }

    var body: some View {
        @Bindable var app = app
        let studyPair = livePair
        // A safe-area inset can overlap the system toolbar or draw over a
        // selected verse in an edge-to-edge reader. Reserve the actual height
        // of the tab controls above the document, including at larger type.
        VStack(spacing: 0) {
            if let studyPair { pairedTabs(studyPair) }
            documentStack
        }
        .onChange(of: studyPair?.layout) { paired = studyPair }
        .background { IOSHistorySnapshotSource(controller: historySnapshotSource) }
        .onAppear {
            let source = historySnapshotSource
            source.didDisplay(app.navigationGestureGeneration)
            app.navigationPageCapture = (source.id, { [weak source] in
                guard let source else { return nil }
                return source.frozenOutgoing ?? source.presentedSource ?? source.capture()
            }, { [weak source, history = $historySwipe, completing = $completingHistorySwipe] in
                guard !completing.wrappedValue, (history.wrappedValue?.progress ?? 0) == 0 else { return false }
                if history.wrappedValue != nil {
                    history.wrappedValue = nil
                    // The chapter deck captures synchronously before the next display pass.
                    DispatchQueue.main.async { [weak source] in
                        if history.wrappedValue == nil { source?.frozenOutgoing = nil }
                    }
                }
                return true
            }, { [weak source] in source?.renderedGeneration })
        }
        .onChange(of: app.navigationGestureGeneration) { _, generation in
            // Mark the generation SwiftUI has actually applied. Deferring
            // another turn loses already-visible pages during quick reversals.
            historySnapshotSource.didDisplay(generation)
        }
        .onChange(of: goRequest == nil) { _, closed in
            if closed { releaseClosedGoPreview() }
        }
        .onChange(of: scenePhase) { _, phase in
            // A suspended/cancelled gesture must never commit on return from background.
            // Clearing its identity also invalidates any in-flight completion callback.
            if phase != .active {
                app.chapterSwipePreview?.reset()
                clearHistorySwipe()
            }
            if phase == .background { historySnapshotSource.presentedSource = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            app.chapterSwipePreview?.reset()
            // Free both frames held by an uncommitted edge pull. An accepted
            // release still owns its single navigation until it settles.
            if !completingHistorySwipe { clearHistorySwipe() }
            historySnapshotSource.presentedSource = nil
        }
        .onDisappear {
            historySnapshotSource.presentedSource = nil
            if app.navigationPageCapture?.owner == historySnapshotSource.id { app.navigationPageCapture = nil }
            clearHistorySwipe()
        }
        .overlay {
            if let preview = historySwipe {
                IOSHistoryPageTransition(preview: preview)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .studyTrailSheet(app: app)
        .studyToolsSheet(app: app)
        .task(id: readerEdition) {
            availableEdition = nil
            guard let source = readerEdition else { return }
            let address = source.address
            let chapters = await app.bible.chapterNumbers(address.bookId, textId: source.text)
            guard !Task.isCancelled, readerEdition == source else { return }
            if chapters.contains(address.chapter) { availableEdition = source }
        }
        .task(id: readerEdition) {
            alternateEdition = nil
            guard let source = readerEdition else { return }
            let target = await app.installedCounterpart(of: source)
            guard !Task.isCancelled, readerEdition == source else { return }
            alternateEdition = target
        }
        .onReceive(NotificationCenter.default.publisher(for: .bereanExternalRoute)) { _ in
            pendingGuide = nil
            pendingGoPresentation = nil
            app.showStudyTools = false
            showTabs = false; goRequest = nil; showSettings = false; showScriptureDisplay = false
            presenterRequest = nil
            chapterTagTarget = nil; showArchive = false
            app.gettingStartedShown = false
        }
        .onChange(of: presenterOrigin) { _, origin in
            if let presenterRequest, origin != presenterRequest.origin { self.presenterRequest = nil }
        }
        .sheet(isPresented: $showSettings, onDismiss: finishSettings) {
            NavigationStack {
                SettingsView(presentGuide: { guide in
                    pendingGuide = guide
                    showSettings = false
                })
                .navigationTitle("Settings")
                .toolbar { Button("Done") { showSettings = false } }
            }
        }
        .fullScreenCover(item: $presenterRequest) { request in
            IOSPresenterView(request: request, isCurrent: {
                presenterRequest?.id == request.id && presenterOrigin == request.origin
            })
            .environment(app)
        }
        .fullScreenCover(isPresented: Binding(get: { app.chatShown }, set: { app.chatShown = $0 })) {
            ChatView(onDone: { app.chatShown = false })
        }
        .sheet(isPresented: Binding(get: { app.idiomDraft != nil }, set: { if !$0 { app.idiomDraft = nil } })) {
            NewIdiomSheet(term: app.idiomDraft?.term ?? "", meaning: app.idiomDraft?.meaning ?? "")
                .presentationDetents([.medium])
        }
        .fullScreenCover(isPresented: Binding(get: { app.onboardingShown }, set: { if !$0 { app.completeOnboarding() } })) {
            OnboardingView()
        }
        .sheet(item: $chapterTagTarget) { target in
            TagPickerView(ranges: target.ranges, label: target.label, kind: "chapter")
        }
        .sheet(isPresented: $showScriptureDisplay) {
            NavigationStack {
                Form { ScriptureDisplayOptions(); ScriptureAnnotationOptions() }
                    .navigationTitle("Scripture Display")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showScriptureDisplay = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showTabs, onDismiss: {
            guard pendingNewTab else { return }
            pendingNewTab = false
            openGo(newTab: true)
        }) {
            TabCardsSheet(onNewTab: {
                pendingNewTab = true
                showTabs = false
            }, onPair: pair)
            // Compact height shows only the large detent, including when rotating an open sheet.
            .presentationDetents(verticalSizeClass == .compact ? [.large] : [.medium, .large],
                                 selection: verticalSizeClass == .compact ? .constant(.large) : $tabSheetDetent)
        }
        .sheet(isPresented: $showArchive) {
            NavigationStack {
                ArchivedTabsPage(onOpen: { showArchive = false })
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showArchive = false }
                        }
                    }
            }
        }
        .sheet(item: $goRequest, onDismiss: finishGo) { request in
            GoSheet(newTab: request.newTab, presentAfterClose: { pendingGoPresentation = $0 },
                    close: { goRequest = nil })
                .presentationDetents([.large])
        }
        .modifier(IOSAppNoticePresenter(canPresent: canPresentAppNotice))
    }

    // Present from the root only after Go has released its sheet. A concurrent
    // external route cancels this handoff instead of reopening a stale tool.
    private func finishGo() {
        guard let destination = pendingGoPresentation else { return }
        pendingGoPresentation = nil
        guard canPresentAppNotice else { return }
        switch destination {
        case .tools: app.showStudyTools = true
        case .trail: app.showStudyTrail = true
        case .messages: app.chatShown = true
        }
    }

    private func finishSettings() {
        guard let guide = pendingGuide else { return }
        pendingGuide = nil
        guard app.settingsService != nil, canPresentAppNotice else { return }
        switch guide {
        case .welcome: app.replayOnboarding()
        case .checklist: app.gettingStartedShown = true
        }
    }

    private var canPresentAppNotice: Bool {
        !showSettings && pendingGuide == nil && !showTabs && goRequest == nil && !showArchive && !showScriptureDisplay
            && chapterTagTarget == nil && presenterRequest == nil && !app.chatShown && !app.onboardingShown
            && !app.gettingStartedShown && app.idiomDraft == nil && !app.showStudyTrail
            && !app.showStudyTools && pendingGoPresentation == nil
    }

    private func beginHistorySwipe() -> Bool {
        guard !completingHistorySwipe, app.chapterSwipePreview?.completing != true else { return false }
        app.chapterSwipePreview?.arrival = nil
        // A second pan may arrive while either overlay is still retracting.
        // Keep the unoccluded source and invalidate the old completion first.
        historySwipe = nil
        if let deck = app.chapterSwipePreview, deck.cue != nil {
            if let frame = deck.sourceFrame, frame.visit == app.navigationGestureVisit,
               frame.position == app.liveScriptureReader?.capture(nil) {
                historySnapshotSource.frozenOutgoing = frame.image
            }
            deck.reset()
        }
        return true
    }

    private func clearHistorySwipe() {
        historySwipe = nil
        completingHistorySwipe = false
        historySnapshotSource.frozenOutgoing = nil
    }

    private func cancelHistorySwipe() {
        guard let id = historySwipe?.id, !completingHistorySwipe else { return }
        guard historySwipe?.needsSettlement == true else { clearHistorySwipe(); return }
        let duration = HorizontalNavigationIntent.settleDuration(reveal: historySwipe?.progress ?? 0, commit: false)
        settleNavigationCard(duration: duration, reduceMotion: reduceMotion) {
            historySwipe?.progress = 0
        } completion: {
            if historySwipe?.id == id { clearHistorySwipe() }
        }
    }

    private func finishHistorySwipe(forward: Bool, expectedVisit: NavigationGestureVisit) {
        guard let id = historySwipe?.id, !completingHistorySwipe,
              expectedVisit == app.navigationGestureVisit else { cancelHistorySwipe(); return }
        guard historySwipe?.needsSettlement == true else {
            goFromHistoryEdge(forward: forward, expectedVisit: expectedVisit)
            clearHistorySwipe()
            return
        }
        completingHistorySwipe = true
        let duration = HorizontalNavigationIntent.settleDuration(reveal: historySwipe?.progress ?? 0, commit: true)
        settleNavigationCard(duration: duration, reduceMotion: reduceMotion) {
            historySwipe?.progress = 1
        } completion: {
            guard historySwipe?.id == id else { return }
            guard expectedVisit == app.navigationGestureVisit else { clearHistorySwipe(); return }
            goFromHistoryEdge(forward: forward, expectedVisit: expectedVisit)
            historySnapshotSource.frozenOutgoing = nil
            // Retain the destination image while SwiftUI installs/restores the actual page.
            DispatchQueue.main.async {
                DispatchQueue.main.async {
                    if historySwipe?.id == id { clearHistorySwipe() }
                }
            }
        }
    }

    private func goFromHistoryEdge(forward: Bool, expectedVisit: NavigationGestureVisit) {
        guard !keyboardUp, expectedVisit == app.navigationGestureVisit else { return }
        if forward {
            guard app.canGoForward else { return }
            app.goForward()
        } else {
            guard app.canGoBack else { return }
            app.goBack()
        }
    }

    private func openTabs() {
        // An editor can still own its input accessory with the software keyboard
        // hidden. Release focus before the workspace sheet takes over.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        tabSheetDetent = .large
        showTabs = true
    }

    private func openGo(newTab: Bool = false) {
        historySnapshotSource.presentedSource = !newTab && app.activeTab != nil
            && historySnapshotSource.renderedGeneration == app.navigationGestureGeneration
            ? historySnapshotSource.capture() : nil
        GoTip().invalidate(reason: .actionPerformed)   // the hint has done its job once Go is used
        // Presentation and destination intent travel together. Separate state
        // variables can leave a newly presented sheet with the previous mode.
        goRequest = GoRequest(newTab: newTab)
        // A presentation cancelled before the next display pass won't
        // trigger onChange. Don't retain the outgoing page in that case.
        if historySnapshotSource.presentedSource != nil { releaseClosedGoPreview() }
    }

    private func releaseClosedGoPreview() {
        // Go closes its sheet immediately before executing the route. Keep
        // the unobscured source until that synchronous navigation finishes.
        DispatchQueue.main.async {
            if goRequest == nil { historySnapshotSource.presentedSource = nil }
        }
    }

    private var browserDockDestination: IOSBrowserSearchDockContext.Destination? {
        guard let tab = app.activeTab else { return nil }
        switch tab.tabType {
        case .note where tab.state["noteId"]?.stringValue == nil: return .notes
        case .lexicon where tab.state["strongsNum"]?.stringValue?.string.isEmpty != false: return .lexicon
        case .history: return .history
        default: return nil
        }
    }

    private func browserDockContext(for tabID: String) -> IOSBrowserSearchDockContext? {
        guard app.activeTab?.id == tabID, let destination = browserDockDestination else { return nil }
        let workspaceID = app.currentSessionId
        let ownsDock = {
            self.app.currentSessionId == workspaceID && self.app.activeTab?.id == tabID && self.browserDockDestination == destination
        }
        let go = {
            guard ownsDock() else { return }
            self.openGo()
        }
        return IOSBrowserSearchDockContext(tabID: tabID, destination: destination, tabCount: app.tabCount(workspaceID),
            onTabs: {
                guard ownsDock() else { return }
                self.openTabs()
            }, onGo: go, moreMenu: AnyView(tabMenu(browserGo: go)))
    }

    private var visibleArchiveUndo: ReaderArchiveUndo? {
        guard let receipt = readerArchiveUndo,
              app.currentSessionId == receipt.workspaceID,
              app.archivedGroups.contains(where: { $0.id == receipt.groupID }),
              browserDockDestination != nil || !app.readerChromeHidden else { return nil }
        return receipt
    }

    private var readerDockClearance: CGFloat {
        let noticeClearance = visibleArchiveUndo == nil ? 0 : max(44, archiveNoticeHeight)
        return ReaderFloatingControls.readerDockHeight + noticeClearance
    }

    private func undoArchive(_ receipt: ReaderArchiveUndo) {
        app.restoreArchivedTab(receipt.tabID, from: receipt.groupID, toSource: true)
        if !app.archivedGroups.contains(where: { $0.id == receipt.groupID }) {
            readerArchiveUndo = nil
            AccessibilityNotification.Announcement("Tab restored").post()
        }
    }

    private func readerDock(for id: String) -> IOSReaderDock {
        let workspace = app.currentSessionId
        let ownsReader = {
            app.currentSessionId == workspace && app.activeTab?.id == id && app.activeTab?.tabType == .bible
        }
        return IOSReaderDock(navigation: keyboardUp ? nil : AnyView(bottomControls),
                             notice: visibleArchiveUndo == nil ? nil : AnyView(archiveNotice),
                             clearance: readerDockClearance,
                             openGo: { if ownsReader() { openGo() } },
                             openTabs: { if ownsReader() { openTabs() } })
    }

    private var bottomControls: some View {
        VStack(spacing: 0) {
            archiveNotice
            bottomBar
        }
    }

    @ViewBuilder private var archiveNotice: some View {
        if let receipt = visibleArchiveUndo {
            HStack(spacing: 8) {
                Label("Tab archived", systemImage: "archivebox")
                    .font(.subheadline)
                Button("Undo") { undoArchive(receipt) }
                .buttonStyle(.bordered)
                .frame(minHeight: 44)
                Button("Dismiss archive notice", systemImage: "xmark") { readerArchiveUndo = nil }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .padding(.leading, 12)
            .readerControlGlass()
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .center)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { archiveNoticeHeight = $0 }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 8) {
            Button { openTabs() } label: { bottomItem(symbol: "square.on.square", badge: app.tabCount(app.currentSessionId)) }
                .accessibilityLabel("Tabs and workspaces, \(app.tabCount(app.currentSessionId)) open")
            Button { openGo() } label: { bottomItem(symbol: "magnifyingglass", prominent: true) }
                .popoverTip(canPresentAppNotice && app.activeTab?.tabType != .bible ? GoTip() : nil, arrowEdge: .bottom)
                .accessibilityLabel("Go to a passage or search")
            tabMenu()
        }
        .buttonStyle(.interactivePlain)
        .padding(.horizontal, 12)
        .padding(.vertical, ReaderFloatingControls.dockSurfacePadding)
        .glassEffectCompat(interactive: true, backingOpacity: readerEdition == nil ? 0 : ReaderFloatingControls.readerBackingOpacity)
        .frame(maxWidth: 260)
        .padding(.horizontal, 14)
        .padding(.vertical, ReaderFloatingControls.dockOuterPadding)
        // Swipe across the dock to move to the neighbouring tab (original BottomNav: >60 pt, mostly horizontal).
        .simultaneousGesture(
            DragGesture(minimumDistance: 24).onEnded { value in
                let dx = value.translation.width, dy = value.translation.height
                guard abs(dx) > 60, abs(dx) > abs(dy) * 1.5 else { return }
                if app.stepTab(dx < 0 ? 1 : -1),
                   UserLibrary.defaults.object(forKey: "berean.haptics.enabled") as? Bool ?? true {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            }
        )
        // Reader gestures never move this dock or change its clearance.
        // Keyboard presentation is handled by the owning root overlay.
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private func bottomItem(symbol: String, prominent: Bool = false, badge: Int? = nil) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 19, weight: .medium))
            .frame(width: 54, height: 40)
            .foregroundStyle(prominent ? Color.accentColor : Color.primary)
            .overlay(alignment: .topTrailing) {
                if let badge, badge > 0 {
                    Text(badge > 99 ? "99+" : String(badge))
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(.thinMaterial, in: .capsule)
                        .offset(x: 6, y: -1)
                        .accessibilityHidden(true)
                }
            }
        .frame(maxWidth: .infinity, minHeight: ReaderFloatingControls.dockButtonHeight)
        .contentShape(.rect)
    }

    // A phone keeps one live document. Switching sides doesn't create a new
    // tab, load an invisible editor or leave a second web player running.
    private var livePair: WindowPanes? {
        guard let paired, let state = app.windowPanes(previous: paired),
              state.layout.panes.count == 2 else { return nil }
        return state
    }

    private func updateHistoryPreview(_ forward: Bool, _ progress: CGFloat?) {
        if let progress {
            if historySwipe == nil, let target = app.historyPagePreview(forward: forward) {
                let outgoing = historySnapshotSource.frozenOutgoing ?? historySnapshotSource.capture()
                historySnapshotSource.frozenOutgoing = outgoing
                historySwipe = IOSHistorySwipePreview(forward: forward, progress: progress,
                    title: target.title, outgoing: outgoing, destination: target.image)
            } else if !completingHistorySwipe { historySwipe?.progress = progress }
            app.exerciseNavigationGestureRaceIfRequested("history")
        } else { cancelHistorySwipe() }
    }

    private func pair(_ tab: BereanWorkspace.Tab) {
        guard app.activeTab?.id != tab.id, app.mayChangePane(),
              let tab = app.findTab(tab.id), var state = app.windowPanes(previous: nil),
              let target = state.layout.focusedPaneID else { return }
        let sizes = state.minimums
        do {
            try state.history.transition(in: state.documents) { trial, live in
                try trial.perform(.insert(tabID: tab.id, paneID: "second", splitID: "pair", beside: target, edge: .right),
                                  liveTabIDs: live, in: WindowPanes.minimum, minimums: sizes, presentation: .focused)
            }
        } catch { return }
        paired = state
        app.select(tab.id, in: tab.spaceId)
        showTabs = false
    }

    private func focusPair(_ id: String) {
        guard app.activeTab?.id != id, livePair?.layout.panes.contains(where: { $0.tabID == id }) == true,
              app.requestTab(id) else { return }
        readerNavigationFeedback()
    }

    private func unpairTabs() {
        paired = nil
    }

    private func pairedTabs(_ state: WindowPanes) -> some View {
        let tabs = state.layout.panes.compactMap { app.findTab($0.tabID) }
        return HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(tabs) { tab in
                    let selected = tab.id == app.activeTab?.id
                    let position = tab.id == tabs.first?.id ? 1 : 2
                    let same = tabs.first?.navigationLabel == tabs.last?.navigationLabel
                    let title = tab.tabType == .search ? (tab.studyLocation ?? tab.navigationLabel) : tab.navigationLabel
                    let lxx = tab.tabType == .bible && ChapterMap.isLxx(BibleState(tab.state).translation)
                    Button { focusPair(tab.id) } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.symbol)
                                .font(.footnote.weight(.medium))
                                .accessibilityHidden(true)
                            Text(title)
                                .lineLimit(2).truncationMode(.middle)
                                .multilineTextAlignment(.center)
                            if lxx { Text("LXX").font(.caption2.weight(.medium)).fixedSize() }
                            if same {
                                Text("\(position)").font(.caption2.monospacedDigit().weight(.semibold))
                                    .padding(4).background(.quaternary, in: .circle)
                            }
                        }
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .padding(.horizontal, 7)
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 44)
                        .background(Color.accentColor.opacity(selected ? 0.16 : 0), in: .capsule)
                        .contentShape(.rect)
                    }
                    .accessibilityLabel("\(tab.navigationLabel), \(tab.navigationDetail)")
                    .accessibilityValue("\(position) of 2")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(3)
            .glassEffectCompat()
            Button(action: unpairTabs) {
                Image(systemName: "xmark").font(.body.weight(.medium))
                    .frame(width: 44, height: 44).contentShape(.circle)
                    .glassEffectCompat(interactive: true)
            }
            .accessibilityLabel("Unpair Tabs")
            .accessibilityHint("Keeps both tabs open.")
        }
        .buttonStyle(.interactivePlain)
        .frame(maxWidth: 560)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
    }

    @ViewBuilder private func wordOptions(tab: BereanWorkspace.Tab, state: BibleState) -> some View {
        let editions = state.compareMode
            ? CompareColumn.resolved(in: tab.state).map { ChapterEdition(book: $0.book, chapter: $0.chapter, text: $0.text) }
            : [ChapterEdition(state)]
        if app.readerHasStrongs(in: editions) {
            if !state.compareMode {
                Button("Look Up Words", systemImage: "text.magnifyingglass") { wordLookupRequest += 1 }
                    .disabled(!app.readerSelectedVerses(in: tab.id, state: state).isEmpty)
            }
            Toggle(isOn: Binding(get: { state.showStrongs }, set: { enabled in
                app.update(tab.id, recordHistory: false) { $0.state["showStrongs"] = .bool(enabled) }
            })) { Label("Strong's Numbers", systemImage: "number") }
        }
    }

    @ViewBuilder var content: some View {
        if let tab = app.activeTab {
            IOSTabContentHost(tabID: tab.id, browserDock: browserDockContext(for: tab.id),
                              findRequest: findRequest, editionFlipRequest: editionFlipRequest,
                              wordLookupRequest: wordLookupRequest,
                              readerDock: tab.tabType == .bible ? readerDock(for: tab.id) : nil)
                .id(tab.id)
        } else {
            ContentUnavailableView {
                Label("No tab open", systemImage: "book")
            } description: { Text("Open a passage, a note or a search.") } actions: {
                Button("Go…") { openGo() }.buttonStyle(.borderedProminent)
                if !app.archivedGroups.isEmpty {
                    Button("Browse Archived Tabs…") { showArchive = true }
                        .buttonStyle(.bordered)
                }
            }
        }
    }

    /// Commands for what is on screen, then the app-level items (always last, always the same).
    private func tabMenu(browserGo: (() -> Void)? = nil) -> some View {
        Menu {
            if let browserGo {
                Button("Go to a passage or search", systemImage: "magnifyingglass", action: browserGo)
                if let receipt = visibleArchiveUndo {
                    Button("Undo Archive", systemImage: "arrow.uturn.backward") { undoArchive(receipt) }
                }
                Divider()
            }
            if app.canGoBack || app.canGoForward {
                Section("This Tab") {
                    if let title = app.nextHistoryTitle(forward: false) {
                        Button { app.goBack() } label: { Label("Back to \(title)", systemImage: "chevron.backward") }
                    }
                    if let title = app.nextHistoryTitle(forward: true) {
                        Button { app.goForward() } label: { Label("Forward to \(title)", systemImage: "chevron.forward") }
                    }
                    let back = app.historyChoices(forward: false)
                    let ahead = app.historyChoices(forward: true)
                    if back.count > 1 || ahead.count > 1 {
                        Menu("Tab History", systemImage: "clock.arrow.circlepath") {
                            ForEach([back, ahead].filter { !$0.isEmpty }, id: \.first?.id) { items in
                                Section(items.first?.forward == true ? "Forward" : "Back") {
                                    ForEach(items) { choice in
                                        Button { app.visitHistoryChoice(choice) } label: {
                                            Label(choice.title, systemImage: choice.symbol)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if let tab = app.activeTab, tab.tabType == .bible {
                let st = BibleState(tab.state)
                let hasText = st.compareMode || availableEdition == ChapterEdition(st)
                Section {
                    if !st.compareMode {
                        Button("Find in Chapter", systemImage: "magnifyingglass") { findRequest += 1 }
                            .keyboardShortcut("f", modifiers: .command)
                        let source = ChapterEdition(st)
                        if let target = alternateEdition, target == source.counterpart {
                            Button("Switch to \(textInfo(target.text).short)", systemImage: "arrow.left.arrow.right") {
                                editionFlipRequest += 1
                            }
                        }
                    }
                    let passage = app.studyEdition(in: tab.id, state: st)
                    Button("Cross References", systemImage: "arrow.triangle.branch") {
                        app.showPassageStudy(.crossrefs, in: tab.id, source: passage,
                                             verse: app.studyVerse(in: tab.id, state: st),
                                             selected: app.studySelectedVerses(in: tab.id, state: st))
                    }
                    Button("Chapter Notes", systemImage: "note.text") {
                        app.showPassageStudy(.notes, in: tab.id, source: passage, verse: nil, selected: [])
                    }
                }
                Section {
                    Menu("Reading Options", systemImage: "textformat.size") {
                        wordOptions(tab: tab, state: st)
                        Toggle(isOn: Binding(get: { st.compareMode }, set: { enabled in
                            app.update(tab.id) { $0.state["compareMode"] = enabled ? .bool(true) : nil }
                        })) { Label("Compare Texts", systemImage: "rectangle.split.2x1") }
                        Button("Scripture Display…", systemImage: "textformat.size") { showScriptureDisplay = true }
                    }
                    Menu("Chapter Actions", systemImage: "square.and.arrow.up") {
                        Button("Tag Chapter…", systemImage: "tag") { chapterTagTarget = ChapterTagTarget(st) }
                            .disabled(!hasText)
                        Divider()
                        ChapterExportActions(state: st, tabId: tab.id, hasText: hasText)
                    }
                }
            }
            if app.workspaceSaveFailure != nil {
                Section {
                    Button("Retry Saving Workspace", systemImage: "arrow.clockwise") {
                        app.retryWorkspaceSave(presentError: true)
                    }
                }
            }
            Section {
                Button("Presenter", systemImage: "play.rectangle.on.rectangle", action: openPresenter)
                    .disabled(!canOpenPresenter)
                    .accessibilityHint(canOpenPresenter ? "Preview this chapter or saved note without changing your study" : "Open a Scripture chapter or saved note to present it")
                Button("Study Tools", systemImage: "books.vertical") { app.showStudyTools = true }
                Button("Study Trail", systemImage: "point.topleft.down.to.point.bottomright.curvepath") { app.showStudyTrail = true }
                Button("Messages", systemImage: "bubble.left.and.text.bubble.right") { app.chatShown = true }
            }
            if let tab = app.activeTab {
                Section {
                    Menu("Tab Actions", systemImage: "square.on.square") {
                        Menu {
                            ForEach(AppModel.TabKind.allCases, id: \.self) { kind in
                                Button(kind.rawValue) { app.switchTab(tab.id, to: kind) }
                            }
                        } label: { Label("Change Tab To", systemImage: "arrow.triangle.swap") }
                        Divider()
                        Button("Duplicate Tab", systemImage: "plus.square.on.square") { app.duplicate(tab.id) }
                        Button("Archive Tab", systemImage: "archivebox") {
                            let workspaceID = app.currentSessionId
                            if let group = app.archive([tab.id]) {
                                readerArchiveUndo = ReaderArchiveUndo(groupID: group.id, tabID: tab.id, workspaceID: workspaceID)
                                AccessibilityNotification.Announcement("Tab archived. Undo is available.").post()
                            }
                        }
                        Button("Close Tab", systemImage: "xmark", role: .destructive) { app.close(tab.id) }
                    }
                }
            }
            Section {
                Menu("Media", systemImage: "play.rectangle.on.rectangle") {
                    Button("PDFs", systemImage: "doc.richtext") { app.openPdfLibrary() }
                    Button("YouTube", systemImage: "play.rectangle") { app.openYouTube() }
                }
                Button { showSettings = true } label: { Label("Settings", systemImage: "gearshape") }
            }
        } label: {
            if browserGo != nil {
                Image(systemName: "ellipsis")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Color.primary)
                    .frame(width: 44, height: 44)
                    .contentShape(.circle)
                    .hoverEffect(.highlight)
            } else {
                bottomItem(symbol: "ellipsis").hoverEffect(.highlight)
            }
        }
        .menuOrder(.fixed)
        .accessibilityLabel("More: commands for this tab")
    }

    private var presenterOrigin: IOSPresenterRequest.Origin? {
        guard let tab = app.activeTab else { return nil }
        let source: IOSPresenterRequest.Origin.Source
        if let readerEdition { source = .scripture(readerEdition) }
        else if tab.tabType == .note, let noteID = tab.state["noteId"]?.stringValue?.string { source = .note(noteID) }
        else { return nil }
        return .init(workspaceID: app.currentSessionId, tabID: tab.id, source: source)
    }

    private var canOpenPresenter: Bool {
        guard let presenterOrigin, canPresentAppNotice else { return false }
        switch presenterOrigin.source {
        case .scripture(let edition): return availableEdition == edition
        case .note: return true
        }
    }

    private func openPresenter() {
        guard canOpenPresenter, let origin = presenterOrigin, let tab = app.activeTab else { return }
        let content: IOSPresenterRequest.Content
        switch origin.source {
        case .scripture(let edition):
            let hidden = tab.state["hiddenAnnotations"]?.arrayValue ?? []
            let selected = app.readerSelectedVerses(in: tab.id, state: BibleState(tab.state))
            content = .scripture(.init(edition: edition, selected: Set(selected),
                                      hiddenAnnotations: Set(hidden.compactMap { $0.stringValue?.string }),
                                      replacerEnabled: app.wordReplacerEnabled, rules: app.wordReplacerRules,
                                      fontFamily: app.scriptureFontFamily, fontSize: app.fontSize, lineSpacing: app.lineSpacing,
                                      theme: app.activeReaderTheme))
        case .note(let noteID):
            guard let note = try? app.notes?.one(noteID), note.deletedAt == nil else {
                app.userMessage = "This saved note is unavailable."
                return
            }
            content = .note(note)
        }
        presenterRequest = .init(origin: origin, content: content)
    }
}

/// Resolve the document by its own ID. Keep the pending inspector action local
/// to this host so a disappearing inspector cannot consume a different tab’s request.
private struct IOSTabContentHost: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(AppModel.self) private var app
    let tabID: String
    let browserDock: IOSBrowserSearchDockContext?
    let findRequest: Int
    let editionFlipRequest: Int
    let wordLookupRequest: Int
    let readerDock: IOSReaderDock?
    @State private var pendingStudyDestination = DeferredTabDestination()

    // Keep the presentation host alive across same-tab editor visits. A
    // compact inspector mounted with an already true binding can stay hidden
    // on Back, leaving further attempts to show it stuck at true.
    @ViewBuilder var body: some View {
        if UIDevice.current.userInterfaceIdiom == .phone {
            document.sheet(isPresented: panelPresented, onDismiss: finishStudyDestination) {
                studyContent
            }
        } else {
            document.inspector(isPresented: panelPresented) {
                studyContent.onDisappear(perform: finishStudyDestination)
            }
        }
    }

    private var panelPresented: Binding<Bool> {
        // Passing the method directly crashes Swift 6.3.3 during arm64 IR generation.
        Binding(get: {
            app.activeTab?.id == tabID && app.activeReaderState?.rightPanelOpen == true
        }, set: { updatePanel($0) })
    }

    private var studyContent: some View {
        StudyInspector(tabId: tabID, performStudyDestination: { action in
            guard app.activeTab?.id == tabID, app.activeTab?.tabType == .bible,
                  pendingStudyDestination.enqueue(from: tabID, visit: app.navigationGestureVisit,
                                                  action: action) else { return }
            updatePanel(false)
        })
        .presentationDetents(dynamicTypeSize.isAccessibilitySize || verticalSizeClass == .compact
                              ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func finishStudyDestination() {
        if let destination = pendingStudyDestination.take(at: app.navigationGestureVisit) {
            app.performAfterStudyDismissal(from: tabID, destination)
        }
    }

    @ViewBuilder private var document: some View {
        if let tab = app.findTab(tabID) {
            switch tab.tabType {
            case .bible:
                ScriptureView(tabId: tab.id, findRequest: findRequest, editionFlipRequest: editionFlipRequest,
                              wordLookupRequest: wordLookupRequest,
                              readerDock: readerDock)
                    .id(tab.id)
            case .lexicon:
                LexiconTabHost(tab: tab)
                    .environment(\.iosBrowserSearchDock, browserDock)
            case .search:
                SearchResultsView(tabId: tab.id).id(tab.id)
            case .note:
                if let id = tab.state["noteId"]?.stringValue?.string {
                    NoteDetailView(noteId: id, sourceTabID: tab.id).id([tab.id, id])
                } else {
                    NotesHomeView(tabId: tab.id, model: app).id(tab.id)
                        .environment(\.iosBrowserSearchDock, browserDock)
                }
            case .settings:
                SettingsView()
            case .calendar:
                DailyNoteCalendar(tabId: tab.id).id(tab.id)
            case .history:
                HistoryView(tabId: tab.id).id(tab.id)
                    .environment(\.iosBrowserSearchDock, browserDock)
            case .tags:
                TagManagerView(tabID: tab.id).id(tab.id)
            case .pdf:
                PdfTabView(tabId: tab.id).id(tab.id)
            case .youtube:
                if #available(iOS 26.0, macOS 26.0, *) {
                    let visit = app.youtubePageVisit(for: tab.id)
                    YouTubeTabView(visit: visit, app: app).id(visit)
                } else {
                    ContentUnavailableView("YouTube Needs iOS 26", systemImage: "play.rectangle",
                                           description: Text("Update to iOS 26 or later to watch YouTube in Berean."))
                }
            default:
                ContentUnavailableView(tab.title, systemImage: "square.dashed", description: Text("This kind of tab arrives in a later native build."))
            }
        } else {
            ContentUnavailableView("Tab Unavailable", systemImage: "rectangle.slash")
        }
    }

    private func updatePanel(_ visible: Bool) {
        guard app.activeTab?.id == tabID, app.activeTab?.tabType == .bible else { return }
        app.update(tabID, recordHistory: false) { $0.state["rightPanelOpen"] = .bool(visible) }
    }
}

/// A workspace's tabs in manual or recent order. Pinned tabs always come first.
struct TabCardsSheet: View {
    let onNewTab: () -> Void
    let onPair: (BereanWorkspace.Tab) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var query = ""
    @FocusState private var searchFocused: Bool
    @State private var actionDockHeight: CGFloat = 0
    private var dockMetrics = IOSBrowserSearchDockMetrics()
    @State private var showTabCleanup = false
    @State private var isSelecting = false
    @State private var selectedTabIDs: Set<String> = []
    @State private var undoArchiveID: String?
    @State private var movedTabsNotice: String?

    @State private var spaceFilter: SpaceId?
    @State private var typeFilter: TabType?
    @State private var repeatedTitlesOnly = false
    /// Existing manual preferences always win. Freeze the automatic choice for
    /// this visit so filtering, archiving or closing a tab never flips layouts.
    @AppStorage("tabCardsLayout") private var layout = "automatic"
    @State private var openingCount: Int?
    @State private var shelfWidth: CGFloat = 390
    @State private var shelfEditMode: EditMode = .inactive
    @State private var revealRequest: RevealRequest?
    @State private var listReady = false
    @State private var showWorkspaces = false
    @State private var showArchivedTabs = false

    private struct RevealRequest: Equatable {
        let workspace: String
        let active: String
        let explicit: Bool
        let id = UUID()
    }
    @ScaledMetric(relativeTo: .subheadline) private var cardBodyHeight: CGFloat = 146
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// "custom" = workspace order (drag in list mode); "recent" = most recently used first (original Recent/Custom sort).
    @AppStorage("tabCardsSort") private var tabSort = "custom"

    init(onNewTab: @escaping () -> Void, onPair: @escaping (BereanWorkspace.Tab) -> Void) {
        self.onPair = onPair
        self.onNewTab = onNewTab
    }

    private var isFiltering: Bool { spaceFilter != nil || typeFilter != nil || repeatedTitlesOnly }
    private var hasQuery: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var canReorder: Bool { !isSelecting && tabSort != "recent" && !isFiltering && !hasQuery }
    private var undoArchiveGroup: ArchivedGroup? {
        guard let undoArchiveID else { return nil }
        return app.archivedGroups.first { $0.id == undoArchiveID }
    }
    private var showsTabSearch: Bool { !shelfEditMode.isEditing && !isSelecting && movedTabsNotice == nil && undoArchiveGroup == nil }
    private var bottomClearance: CGFloat {
        showsTabSearch ? dockMetrics.clearance : max(dockMetrics.clearance, actionDockHeight + 12)
    }

    private func matchesFilters(_ tab: BereanWorkspace.Tab) -> Bool {
        (spaceFilter == nil || tab.spaceId == spaceFilter)
            && (typeFilter == nil || tab.tabType == typeFilter)
    }

    private func shown(_ ordered: [BereanWorkspace.Tab], repeated: [String: Int]) -> [BereanWorkspace.Tab] {
        let terms = query.replacingOccurrences(of: "–", with: "-").split(whereSeparator: \.isWhitespace)
        return ordered.filter {
            matchesFilters($0) && (!repeatedTitlesOnly || repeated[$0.id] != nil)
                && app.matchesOpenTab($0, terms: terms)
        }
    }

    private var selectableIDs: Set<String> {
        let ordered = app.orderedTabs
        let repeated = repeatedTitlesOnly ? AppModel.sameTitleTabIndices(ordered) : [:]
        return selectableIDs(in: shown(ordered, repeated: repeated))
    }

    private func selectableIDs(in tabs: [BereanWorkspace.Tab]) -> Set<String> {
        let protected = Set(app.session.activeTabId.values.compactMap { $0 })
        return Set(tabs.lazy.filter { !$0.isPinned && !protected.contains($0.id) }.map(\.id))
    }

    private func finishSelection() {
        selectedTabIDs.removeAll()
        isSelecting = false
    }

    private func openOrSelect(_ tab: BereanWorkspace.Tab, eligible: Bool) {
        if isSelecting {
            guard eligible else { return }
            if !selectedTabIDs.insert(tab.id).inserted { selectedTabIDs.remove(tab.id) }
        } else if app.requestTab(tab.id) {
            dismiss()
        }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                shelfContent(proxy)
            }
            .navigationDestination(isPresented: $showWorkspaces) { SessionsPage(closeTabs: { dismiss() }) }
            .navigationDestination(isPresented: $showArchivedTabs) { ArchivedTabsPage(onOpen: { dismiss() }) }
        }
    }

    private var gridColumns: Int {
        IOSTabShelf.columns(width: shelfWidth, largeText: dynamicTypeSize >= .xxLarge)
    }

    private func shelfContent(_ proxy: ScrollViewProxy) -> some View {
        let ordered = app.orderedTabs
        let size = openingCount ?? ordered.count
        let grid = IOSTabShelf.showsGrid(preference: layout, workspaceSize: size)
        let shelf = IOSTabShelf(open: ordered.map(\.id), current: app.activeTab?.id, recent: app.recentTabIDs)
        let sameTitleIndices = AppModel.sameTitleTabIndices(ordered)
        let visibleTabs = shown(ordered, repeated: sameTitleIndices)
        let eligible = selectableIDs(in: visibleTabs)
        let otherMatches = isSelecting || repeatedTitlesOnly ? [] : app.matchingWorkspaceTabs(query, excludingCurrent: true)
            .filter { matchesFilters($0.tab) }
        let pinned = shelf.sorted(visibleTabs.filter(\.isPinned), byRecent: tabSort == "recent")
        let others = shelf.sorted(visibleTabs.filter { !$0.isPinned }, byRecent: tabSort == "recent")
        return List {
            if isFiltering {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { activeFilters }
                        .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 4) { activeFilters }
                }
            }
            if isSelecting && !eligible.isEmpty {
                let allSelected = eligible.isSubset(of: selectedTabIDs)
                let title = allSelected ? "Deselect All" : (isFiltering || hasQuery ? "Select Matches" : "Select All")
                Button(title, systemImage: allSelected ? "circle" : "checkmark.circle") {
                    if allSelected { selectedTabIDs.subtract(eligible) }
                    else { selectedTabIDs.formUnion(eligible) }
                }
                .accessibilityHint("\(eligible.count) eligible tabs in this view")
            }
            Section {
                if grid {
                    if !pinned.isEmpty {
                        groupTitle("Pinned")
                        cardGrid(pinned, eligible: eligible, sameTitleIndices: sameTitleIndices, recent: shelf.recent)
                    }
                    if !others.isEmpty {
                        if !pinned.isEmpty { groupTitle(tabSort == "recent" ? "Recently Used" : "Tabs") }
                        cardGrid(others, eligible: eligible, sameTitleIndices: sameTitleIndices, recent: shelf.recent)
                    }
                } else {
                    tabRows(pinned, eligible: eligible, sameTitleIndices: sameTitleIndices, recent: shelf.recent)
                    tabRows(others, eligible: eligible, sameTitleIndices: sameTitleIndices, recent: shelf.recent)
                }
                if visibleTabs.isEmpty && (isSelecting || otherMatches.isEmpty) {
                    emptyTabResults
                }
            }
            if !isSelecting { WorkspaceTabResults(matches: otherMatches, onOpen: { dismiss() }) }
            if !isSelecting, !hasQuery, !isFiltering, !shelfEditMode.isEditing {
                let elsewhere = app.recentWorkspaceTabs(excludingCurrent: true, limit: 3)
                WorkspaceTabResults(title: "Recent in Other Workspaces", matches: elsewhere,
                                    onOpen: { dismiss() })
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            if width > 0 { shelfWidth = width }
        }
        .environment(\.editMode, $shelfEditMode)
        .onChange(of: app.currentSessionId, initial: true) { _, _ in
            openingCount = ordered.count
            requestCurrentTab()
        }
        .onChange(of: layout) { _, _ in requestCurrentTab() }
        .onChange(of: tabSort) { _, _ in requestCurrentTab() }
        .onScrollGeometryChange(for: Bool.self) {
            $0.containerSize.height > 0 && $0.contentSize.height > 0
        } action: { _, ready in
            listReady = ready
        }
        .onScrollPhaseChange { _, phase in
            if phase == .tracking || phase == .interacting { revealRequest = nil }
        }
        .task(id: listReady ? revealRequest : nil) {
            // List can mount before it has measured its rows. Request only
            // once after layout, never again as preview text loads.
            guard listReady, let request = revealRequest else { return }
            await Task.yield()
            guard !Task.isCancelled, request == revealRequest,
                  request.workspace == app.currentSessionId, request.active == app.activeTab?.id,
                  !isSelecting, !searchFocused, !isFiltering, !hasQuery, !shelfEditMode.isEditing,
                  let target = IOSTabShelf.target(request.active, pinned: pinned, ordinary: others,
                                                  columns: grid ? gridColumns : 1),
                  request.explicit || target.shouldRevealOnOpen ||
                    (target.row > 0 && (grid || dynamicTypeSize.isAccessibilitySize)) else { return }
            var transaction = Transaction(animation: request.explicit && !reduceMotion ? .snappy : nil)
            transaction.disablesAnimations = !request.explicit || reduceMotion
            withTransaction(transaction) { proxy.scrollTo(target.id, anchor: .center) }
            if revealRequest == request { revealRequest = nil }
        }
        .contentMargins(.top, 12, for: .scrollContent)
        .contentMargins(.bottom, bottomClearance, for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: eligible) { _, eligible in selectedTabIDs.formIntersection(eligible) }
        .overlay(alignment: .bottom) { if !shelfEditMode.isEditing { bottomDock } }
        .onChange(of: showsTabSearch) { _, shown in
            if !shown { searchFocused = false }
        }
        .sheet(isPresented: $showTabCleanup) { TabCleanupView(onOpen: { dismiss() }) }
        .navigationTitle("Tabs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { shelfTools(grid: grid, eligible: !eligible.isEmpty, total: ordered.count, visible: visibleTabs.count) }
    }

    @ToolbarContentBuilder
    private func shelfTools(grid: Bool, eligible: Bool, total: Int, visible: Int) -> some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            if isSelecting {
                Button("Cancel", action: finishSelection)
            } else if !shelfEditMode.isEditing {
                tabActions(grid: grid, eligible: eligible)
            }
        }
        ToolbarItem(placement: .principal) {
            if shelfEditMode.isEditing {
                Text("Reorder Tabs").font(.headline)
            } else if isSelecting {
                Text("Select Tabs").font(.headline)
            } else {
                workspaceTitle(total: total, visible: visible)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            if !isSelecting && !shelfEditMode.isEditing {
                Button("New Tab", systemImage: "plus") {
                    searchFocused = false
                    onNewTab()
                }
                .labelStyle(.iconOnly)
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            if shelfEditMode.isEditing {
                Button("Done") { shelfEditMode = .inactive }
            } else if !isSelecting {
                Button("Done", systemImage: "checkmark") { dismiss() }
                    .labelStyle(.iconOnly)
            }
        }
    }

    private func workspaceTitle(total: Int, visible: Int) -> some View {
        let title = WorkspaceItem(session: app.session, preferredSpace: app.activeSpace, titles: .destination).displayName
        let count = isFiltering || hasQuery ? "\(visible) of \(total) tabs" : "\(total) tab\(total == 1 ? "" : "s")"
        return Button {
            searchFocused = false
            showWorkspaces = true
        } label: {
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    Text(title).font(.headline).lineLimit(1).truncationMode(.middle)
                    Image(systemName: "chevron.down.circle.fill")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if !dynamicTypeSize.isAccessibilitySize {
                    Text(count).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .accessibilityLabel("Workspaces, \(title)")
        .accessibilityValue(count)
        .accessibilityHint("Switch, create or manage workspaces")
    }

    private var bottomDock: some View {
        Group {
            if isSelecting {
                batchArchiveBar
            } else if let movedTabsNotice {
                moveReceipt(movedTabsNotice)
            } else if let undoArchiveGroup {
                archiveReceipt(undoArchiveGroup)
            } else {
                floatingTabSearch
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            if !showsTabSearch { actionDockHeight = height }
        }
    }

    private var floatingTabSearch: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search tabs", text: $query)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .focused($searchFocused)
                    .submitLabel(.search)
                    .onSubmit { searchFocused = false }
                if !query.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") { query = "" }
                        .labelStyle(.iconOnly)
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                        .buttonStyle(.interactivePlain)
                }
                tabFilterMenu
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .frame(minHeight: dockMetrics.controlHeight)
            .glassEffectCompat(interactive: true)

            if searchFocused {
                Button("Dismiss keyboard", systemImage: "keyboard.chevron.compact.down") { searchFocused = false }
                    .labelStyle(.iconOnly)
                    .font(.system(size: 19, weight: .medium))
                    .frame(width: 44, height: 44)
                    .contentShape(.circle)
                    .buttonStyle(.interactivePlain)
                    .glassEffectCompat(interactive: true)
            } else if (openingCount ?? 0) >= IOSTabShelf.listThreshold || hasQuery || isFiltering {
                Button("Show Current Tab", systemImage: "scope") { requestCurrentTab(explicit: true) }
                    .labelStyle(.iconOnly)
                    .font(.system(size: 20, weight: .medium))
                    .frame(width: dockMetrics.controlHeight, height: dockMetrics.controlHeight)
                    .contentShape(.circle)
                    .buttonStyle(.interactivePlain)
                    .glassEffectCompat(interactive: true)
                    .accessibilityHint(hasQuery || isFiltering ? "Clears search and filters" : "Scrolls to the tab you’re reading")
            }
        }
        .padding(.horizontal, dockMetrics.horizontalPadding)
        .padding(.bottom, dockMetrics.bottomGap)
    }

    private var tabFilterMenu: some View {
        Menu {
            Menu(spaceFilter.map { "Space: \($0.title)" } ?? "Space", systemImage: "square.stack") {
                Picker("Tab Space", selection: $spaceFilter) {
                    Text("All Spaces").tag(nil as SpaceId?)
                    ForEach(SpaceId.allCases) { space in
                        Text(space.title).tag(Optional(space))
                    }
                }
                .pickerStyle(.inline)
            }
            Menu(typeFilter.map { "Type: \($0.navigationTitle)" } ?? "Tab Type", systemImage: "square.grid.2x2") {
                Picker("Tab Type", selection: $typeFilter) {
                    Text("All Types").tag(nil as TabType?)
                    ForEach(TabType.allCases, id: \.self) { type in
                        Text(type.navigationTitle).tag(Optional(type))
                    }
                }
                .pickerStyle(.inline)
            }
            Toggle("Repeated Titles", isOn: $repeatedTitlesOnly)
            if isFiltering {
                Button("Clear Filters", systemImage: "xmark", action: clearTabFilters)
            }
        } label: {
            Label("Filter Tabs", systemImage: isFiltering ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
                .labelStyle(.iconOnly)
                .font(.system(size: 19, weight: .medium))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .menuIndicator(.hidden)
        .accessibilityValue([spaceFilter?.title, typeFilter?.navigationTitle, repeatedTitlesOnly ? "Repeated Titles" : nil]
            .compactMap { $0 }.joined(separator: ", "))
    }

    private var batchArchiveBar: some View {
        let count = selectedTabIDs.count
        let destinations = app.tabMoveDestinations
        return HStack(spacing: 8) {
            Text("\(count) selected").font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            if !destinations.isEmpty {
                Menu {
                    ForEach(destinations) { workspace in
                        Button(workspace.moveMenuLabel) { moveSelection(to: workspace) }
                    }
                } label: {
                    Label("Move", systemImage: "square.stack")
                        .labelStyle(.iconOnly)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .menuIndicator(.hidden)
                .accessibilityLabel("Move selected tabs to a workspace")
                .disabled(count == 0)
            }
            Button("Archive", systemImage: "archivebox") {
                recordArchive(app.archiveInactiveTabs(Array(selectedTabIDs.intersection(selectableIDs))))
                finishSelection()
            }
            .buttonStyle(.borderedProminent)
            .disabled(count == 0)
        }
        .padding(6)
        .padding(.leading, 8)
        .glassEffectCompat(interactive: true)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .accessibilityElement(children: .contain)
    }

    private func moveSelection(to workspace: WorkspaceItem) {
        let ids = Array(selectedTabIDs.intersection(selectableIDs))
        let count = app.moveInactiveTabs(ids, to: workspace, duplicatesOnly: false, keepingRecent: false)
        let message = count == 0 ? "No selected tabs were moved."
            : "Moved \(count) tab\(count == 1 ? "" : "s") to \(workspace.displayName)."
        movedTabsNotice = message
        AccessibilityNotification.Announcement(message).post()
        finishSelection()
    }

    private func moveReceipt(_ message: String) -> some View {
        HStack(spacing: 8) {
            Label(message, systemImage: "square.stack")
                .font(.subheadline.weight(.medium))
            Button("Dismiss move notice", systemImage: "xmark") { movedTabsNotice = nil }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .frame(minWidth: 44, minHeight: 44)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 2)
        .glassEffectCompat(interactive: true)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private func recordArchive(_ group: ArchivedGroup?) {
        guard let group else { return }
        movedTabsNotice = nil
        undoArchiveID = group.id
        let count = group.tabs.count
        AccessibilityNotification.Announcement("\(count) tab\(count == 1 ? "" : "s") archived. Undo is available.").post()
    }

    private func archiveReceipt(_ group: ArchivedGroup) -> some View {
        let count = group.tabs.count
        let hasSource = app.canRestoreArchiveToSource(group.id)
        return HStack(spacing: 10) {
            Label("\(count) archived", systemImage: "archivebox")
                .font(.subheadline.weight(.medium))
            Button(hasSource ? "Undo" : "Restore Here") {
                app.restoreArchived(group.id, toSource: hasSource)
                if !app.archivedGroups.contains(where: { $0.id == group.id }) {
                    undoArchiveID = nil
                    AccessibilityNotification.Announcement("Tabs restored").post()
                }
            }
            .buttonStyle(.bordered)
            Button("Dismiss archive notice", systemImage: "xmark") { undoArchiveID = nil }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .frame(minWidth: 44, minHeight: 44)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 2)
        .glassEffectCompat(interactive: true)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private func selectionMark(_ tab: BereanWorkspace.Tab) -> some View {
        Image(systemName: selectedTabIDs.contains(tab.id) ? "checkmark.circle.fill" : "circle")
            .font(.body)
            .foregroundStyle(selectedTabIDs.contains(tab.id) ? Color.accentColor : Color.secondary)
            .accessibilityHidden(true)
    }

    private var emptyTabResults: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(hasQuery || isFiltering ? "No matching tabs" : "No open tabs in this workspace.")
                .foregroundStyle(.secondary)
            if hasQuery || isFiltering {
                Button("Show All Tabs") {
                    query = ""
                    clearTabFilters()
                }
                .buttonStyle(.borderless)
                .frame(minHeight: 44)
            }
        }
    }

    private func clearTabFilters() {
        spaceFilter = nil
        typeFilter = nil
        repeatedTitlesOnly = false
    }

    private func requestCurrentTab(explicit: Bool = false) {
        guard let active = app.activeTab else { return }
        if explicit {
            searchFocused = false
            query = ""
            clearTabFilters()
        }
        revealRequest = RevealRequest(workspace: app.currentSessionId, active: active.id, explicit: explicit)
    }

    private func tabActions(grid: Bool, eligible: Bool) -> some View {
        Menu {
            Button("Select Tabs", systemImage: "checkmark.circle") {
                searchFocused = false
                isSelecting = true
            }
            .disabled(!eligible)
            if !grid && canReorder {
                Button("Reorder Tabs", systemImage: "arrow.up.arrow.down") {
                    searchFocused = false
                    shelfEditMode = .active
                }
            }
            Button("Show Current Tab", systemImage: "scope") { requestCurrentTab(explicit: true) }
            Divider()
            Menu("Sort", systemImage: "arrow.up.arrow.down") {
                Picker("Sort", selection: $tabSort) {
                    Text("My Order").tag("custom")
                    Text("Recently Used").tag("recent")
                }
                .pickerStyle(.inline)
            }
            Menu("View", systemImage: "rectangle.grid.2x2") {
                Picker("Layout", selection: $layout) {
                    Text("Automatic").tag("automatic")
                    Text("Grid").tag("grid")
                    Text("List").tag("list")
                }
                .pickerStyle(.inline)
            }
            Divider()
            Button("Workspaces", systemImage: "square.stack") {
                searchFocused = false
                showWorkspaces = true
            }
            if !app.inactiveTabs.isEmpty {
                Button("Review Tabs & Duplicates", systemImage: "rectangle.on.rectangle") {
                    searchFocused = false
                    showTabCleanup = true
                }
            }
            if !app.archivedGroups.isEmpty {
                Button("Archived Tabs", systemImage: "archivebox") {
                    searchFocused = false
                    showArchivedTabs = true
                }
                .badge(app.archivedGroups.count)
            }
        } label: {
            Label("Tab Actions", systemImage: "ellipsis")
        }
        .labelStyle(.iconOnly)
    }

    @ViewBuilder
    private var activeFilters: some View {
        if let spaceFilter {
            filterChip(spaceFilter.title, category: "Space") { self.spaceFilter = nil }
        }
        if let typeFilter {
            filterChip(typeFilter.navigationTitle, category: "Type") { self.typeFilter = nil }
        }
        if repeatedTitlesOnly {
            filterChip("Repeated Titles", category: "Tabs") { repeatedTitlesOnly = false }
        }
    }

    private func filterChip(_ title: String, category: String, clear: @escaping () -> Void) -> some View {
        Button(action: clear) {
            HStack(spacing: 6) {
                Text(title).font(.subheadline.weight(.medium))
                Image(systemName: "xmark").font(.caption2.weight(.semibold))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.quaternary, in: .capsule)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Remove \(category) filter: \(title)")
    }

    private func groupTitle(_ title: String) -> some View {
        Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    @ViewBuilder private func tabRows(_ tabs: [BereanWorkspace.Tab], eligible: Set<String>,
                                      sameTitleIndices: [String: Int], recent: Set<String>) -> some View {
        let rows = ForEach(tabs) { tab in
            row(tab, eligible: eligible.contains(tab.id), sameTitleIndex: sameTitleIndices[tab.id],
                recent: recent.contains(tab.id))
        }
        if canReorder {
            rows.onMove { app.moveTabs(tabs.map(\.id), from: $0, to: $1) }
        } else {
            rows
        }
    }

    private func row(_ tab: BereanWorkspace.Tab, eligible: Bool, sameTitleIndex: Int?, recent: Bool) -> some View {
        let current = tab.id == app.activeTab?.id
        return Button { openOrSelect(tab, eligible: eligible) } label: {
            HStack(spacing: 10) {
                Image(systemName: tab.symbol).foregroundStyle(tab.tint).frame(width: 24)
                    .accessibilityLabel(tab.documentKind)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(tab.navigationLabel).foregroundStyle(.primary)
                            .fontWeight(current ? .semibold : .regular)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                        if let sameTitleIndex {
                            Text("Tab \(sameTitleIndex)").font(.caption).foregroundStyle(.secondary)
                                .fixedSize()
                        }
                    }
                    TabCardPreview(tab: tab, style: .list, copyNumber: sameTitleIndex)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if tab.isPinned {
                    Image(systemName: "pin.fill").font(.caption).foregroundStyle(.secondary)
                        .accessibilityLabel("Pinned")
                } else if recent && !isSelecting {
                    Image(systemName: "clock").font(.caption).foregroundStyle(.secondary)
                        .accessibilityLabel("Recently used")
                }
                if isSelecting && eligible {
                    selectionMark(tab)
                } else if current {
                    Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityLabel("Current tab")
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .disabled(isSelecting && !eligible)
        .listRowBackground(current && !isSelecting ? Color.accentColor.opacity(0.10) : Color(uiColor: .secondarySystemGroupedBackground))
        .accessibilityAddTraits((isSelecting ? selectedTabIDs.contains(tab.id) : current) ? .isSelected : [])
        .swipeActions(edge: .trailing) {
            if !isSelecting {
                Button("Close", role: .destructive) { app.close(tab.id) }
                Button("Archive") { recordArchive(app.archive([tab.id])) }.tint(.indigo)
            }
        }
        .swipeActions(edge: .leading) {
            if !isSelecting { Button(tab.isPinned ? "Unpin" : "Pin") { app.togglePin(tab.id) }.tint(.orange) }
        }
        .contextMenu { if !isSelecting { tabMenu(tab) } } preview: {
            if !isSelecting { peek(tab, copyNumber: sameTitleIndex) }
        }
    }

    /// A custom preview keeps UIKit from taking a snapshot of the whole List row.
    private func peek(_ tab: BereanWorkspace.Tab, copyNumber: Int?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(tab.documentKind, systemImage: tab.symbol)
                .font(.subheadline.weight(.medium)).foregroundStyle(tab.tint)
            Text(tab.navigationLabel).font(.headline).lineLimit(3)
            TabCardPreview(tab: tab, style: .peek, copyNumber: copyNumber)
            if copyNumber == nil, let place = tab.shelfReadingPlace(), place.hasSelection {
                Text(place.detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .frame(width: 278, alignment: .leading)
        .background(.background)
        .environment(app)
    }

    private func cardGrid(_ tabs: [BereanWorkspace.Tab], eligible: Set<String>,
                          sameTitleIndices: [String: Int], recent: Set<String>) -> some View {
        let columns = gridColumns
        return ForEach(IOSTabShelf.strips(tabs, columns: columns)) { strip in
            let row = strip.tabs
            HStack(alignment: .top, spacing: 12) {
                ForEach(row) { tab in
                    card(tab, eligible: eligible.contains(tab.id), sameTitleIndex: sameTitleIndices[tab.id],
                         recent: recent.contains(tab.id))
                        .frame(maxWidth: .infinity)
                }
                ForEach(0..<(columns - row.count), id: \.self) { _ in
                    Color.clear.frame(maxWidth: .infinity).frame(height: 1).accessibilityHidden(true)
                }
            }
            .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
    }

    private func card(_ tab: BereanWorkspace.Tab, eligible: Bool, sameTitleIndex: Int?, recent: Bool) -> some View {
        let current = isSelecting ? selectedTabIDs.contains(tab.id) : tab.id == app.activeTab?.id
        return Button { openOrSelect(tab, eligible: eligible) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: tab.symbol).font(.caption.weight(.semibold))
                    let viewing = !isSelecting && current
                    Text(viewing ? "Current" : recent ? "Recent" : tab.documentKind)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(viewing ? Color.accentColor : Color.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if tab.isPinned {
                        Image(systemName: "pin.fill").font(.caption2).accessibilityLabel("Pinned")
                    }
                }
                .foregroundStyle(tab.tint)
                .padding(.leading, 12).padding(.trailing, isSelecting ? 42 : 44)
                .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                VStack(alignment: .leading, spacing: 4) {
                    Text(tab.navigationLabel).font(.headline).foregroundStyle(.primary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    TabCardPreview(tab: tab, style: .grid, copyNumber: sameTitleIndex)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12).padding(.bottom, 12)
                .frame(maxWidth: .infinity, minHeight: cardBodyHeight, alignment: .topLeading)
            }
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 20))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(current ? Color.accentColor.opacity(0.85) : Color.secondary.opacity(0.12), lineWidth: current ? 1.8 : 0.7)
            }
            .shadow(color: Color.black.opacity(current ? 0.07 : 0.035), radius: 8, y: 3)
            .contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(.interactivePlain)
        .disabled(isSelecting && !eligible)
        .overlay(alignment: .topTrailing) {
            if isSelecting {
                if eligible {
                    selectionMark(tab).padding(8).allowsHitTesting(false)
                }
            } else {
                Button {
                    if UserLibrary.defaults.object(forKey: "berean.haptics.enabled") as? Bool ?? true {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    withAnimation(reduceMotion ? nil : .snappy) { app.close(tab.id) }
                } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        .frame(width: 28, height: 28).glassEffectCompat(interactive: true)
                        .frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(.interactivePlain)
                .accessibilityLabel("Close \(tab.navigationLabel)" + (sameTitleIndex.map { ", tab \($0)" } ?? ""))
            }
        }
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 20))
        .contextMenu { if !isSelecting { tabMenu(tab) } } preview: {
            if !isSelecting { peek(tab, copyNumber: sameTitleIndex) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    @ViewBuilder func tabMenu(_ tab: BereanWorkspace.Tab) -> some View {
            if let active = app.activeTab, active.id != tab.id,
               !(tab.tabType == .note && active.tabType == .note && active.state["noteId"]?.stringValue != nil &&
                 active.state["noteId"]?.stringValue == tab.state["noteId"]?.stringValue) {
                Button("Pair with Current Tab", systemImage: "rectangle.split.2x1") { onPair(tab) }
            }
            Button("Duplicate Tab", systemImage: "plus.square.on.square") { app.duplicate(tab.id) }
            Button(tab.isPinned ? "Unpin Tab" : "Pin Tab", systemImage: "pin") { app.togglePin(tab.id) }
            TabMoveMenu(source: app.currentSessionId, tabID: tab.id)
            Button("Archive Tab", systemImage: "archivebox") { recordArchive(app.archive([tab.id])) }
            Button("Close Other Tabs", systemImage: "xmark.square") { app.closeOthers(tab.id) }
            Button("Close Tab", systemImage: "xmark", role: .destructive) { app.close(tab.id) }
    }
}

/// Workspaces (ADR-0011): one list — live workspaces, then saved ones not open — with switch, new, rename, duplicate,
/// delete; "Save Snapshot" is a secondary action on the current workspace.
private struct WorkspaceTabResults: View {
    @Environment(AppModel.self) private var app
    var title = "Open Tabs in Other Workspaces"
    let matches: [AppModel.WorkspaceTabMatch]
    let onOpen: () -> Void

    var body: some View {
        if !matches.isEmpty {
            Section(title) {
                ForEach(matches) { match in
                    Button {
                        if app.openWorkspaceTab(match) { onOpen() }
                    } label: {
                        Label {
                            VStack(alignment: .leading) {
                                Text(match.tab.navigationLabel)
                                Text(match.searchDetail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: match.tab.symbol).foregroundStyle(match.tab.tint)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .multilineTextAlignment(.leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.interactivePlain)
                }
            }
        }
    }
}

struct SessionsPage: View {
    @Environment(AppModel.self) private var app
    let closeTabs: () -> Void
    @State private var renaming: WorkspaceItem?
    @State private var deleting: WorkspaceItem?
    @State private var name = ""
    @State private var saving = false
    @State private var query = ""
    @State private var browsingWorkspace: WorkspaceItem?
    private var dockMetrics = IOSBrowserSearchDockMetrics()

    init(closeTabs: @escaping () -> Void) {
        self.closeTabs = closeTabs
    }

    private func beginRenaming(_ workspace: WorkspaceItem) {
        name = workspace.name
        renaming = workspace
    }

    var body: some View {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = app.workspaceItems.filter { $0.matches(search) }
        // Keep the current workspace visible when browsing a long list.
        let workspaces = search.isEmpty
            ? matches.filter(app.isCurrent) + matches.filter { !app.isCurrent($0) }
            : matches
        let tabs = app.matchingWorkspaceTabs(search)
        let submit = AppModel.workspaceSearchSubmission(query: search, workspaces: workspaces, tabs: tabs)
        return List {
            switch submit {
            case .chooseWorkspace:
                Text("Choose a workspace below.").font(.caption).foregroundStyle(.secondary)
            case .chooseTab:
                Text("Choose a tab below.").font(.caption).foregroundStyle(.secondary)
            default:
                EmptyView()
            }
            if workspaces.isEmpty && tabs.isEmpty && !search.isEmpty {
                ContentUnavailableView.search(text: search)
            }
            if search.isEmpty || !workspaces.isEmpty {
                Section {
                    ForEach(workspaces) { w in
                        Button { if app.open(w) { closeTabs() } } label: {
                            HStack {
                                Image(systemName: w.icon.map { WorkspaceIcon.symbol($0) } ?? (w.isSaved ? "square.stack.3d.up" : "square.stack")).foregroundStyle(.secondary).frame(width: 24)
                                VStack(alignment: .leading) {
                                    Text(w.displayName).font(.body.weight(.medium)).foregroundStyle(.primary).lineLimit(2)
                                    Text(w.switcherDetail(matching: query))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                                Spacer()
                                if app.isCurrent(w) { Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityLabel("Current workspace") }
                            }
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.interactivePlain)
                        .accessibilityAddTraits(app.isCurrent(w) ? .isSelected : [])
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            if !w.isSaved {
                                Button("Browse Tabs", systemImage: "rectangle.on.rectangle") { browsingWorkspace = w }
                                    .tint(.indigo)
                            }
                        }
                        .swipeActions { if app.canDelete(w) { Button("Delete", role: .destructive) { deleting = w } } }
                        .contextMenu {
                            if !w.isSaved {
                                Button("Browse Tabs", systemImage: "rectangle.on.rectangle") { browsingWorkspace = w }
                            }
                            Button("Rename…", systemImage: "pencil") { beginRenaming(w) }
                            Button("Duplicate", systemImage: "plus.square.on.square") { app.duplicate(w) }
                            if app.isCurrent(w) {
                                Button("Save Snapshot…", systemImage: "square.and.arrow.down.on.square") { name = w.name; saving = true }
                                Button("Archive All Tabs", systemImage: "archivebox") { app.archiveAllTabs() }
                                Menu("Icon", systemImage: WorkspaceIcon.symbol(w.icon)) {
                                    ForEach(WorkspaceIcon.all, id: \.name) { icon in
                                        Button(WorkspaceIcon.label(icon.name), systemImage: icon.symbol) { app.setSessionIcon(app.currentSessionId, icon.name) }
                                    }
                                    Button("Default") { app.setSessionIcon(app.currentSessionId, nil) }
                                }
                            }
                            if app.canDelete(w) { Button("Delete…", systemImage: "trash", role: .destructive) { deleting = w } }
                        }
                    }
                } header: {
                    if !search.isEmpty { Text("Workspaces") }
                } footer: {
                    if search.isEmpty { Text("Touch and hold a workspace for more actions.") }
                }
            }
            WorkspaceTabResults(title: "Open Tabs", matches: tabs, onOpen: closeTabs)
        }
        .contentMargins(.bottom, dockMetrics.clearance, for: .scrollContent)
        .overlay(alignment: .bottom) {
            IOSModalSearchDock(prompt: "Workspace, passage, or tab title", query: $query, metrics: dockMetrics) {
                switch submit {
                case .workspace(let workspace): guard app.open(workspace) else { return }
                case .tab(let tab): guard app.openWorkspaceTab(tab) else { return }
                case .chooseWorkspace, .chooseTab, .noMatch: return
                }
                closeTabs()
            }
        }
        .navigationTitle("Workspaces")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $browsingWorkspace) { workspace in
            WorkspaceTabsPage(workspace: workspace, onOpen: closeTabs)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if let current = app.currentWorkspace {
                    Button { beginRenaming(current) } label: {
                        Label("Rename Current Workspace", systemImage: "pencil")
                    }
                    .labelStyle(.iconOnly)
                    .accessibilityHint("Rename the workspace you are using.")
                }
                Button("New Workspace", systemImage: "plus") {
                    if app.newWorkspace() { closeTabs() }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .alert("Rename Workspace", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $name)
            Button("Rename") { if let r = renaming { app.rename(r, to: name) }; renaming = nil }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .alert("Save a Snapshot", isPresented: $saving) {
            TextField("Name", text: $name)
            Button("Save") { app.saveWorkspace(named: name) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Keeps a frozen copy of these tabs that you can reopen later.") }
        .confirmationDialog("Delete “\(deleting?.name ?? "")”?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete Workspace", role: .destructive) { if let d = deleting { app.delete(d) }; deleting = nil }
        } message: { Text("Its tabs are closed. This cannot be undone.") }
    }
}

/// Browse archived tabs and restore a group or an individual tab.
struct ArchivedTabsPage: View {
    @Environment(AppModel.self) private var app
    let onOpen: () -> Void
    @State private var query = ""
    private var dockMetrics = IOSBrowserSearchDockMetrics()

    init(onOpen: @escaping () -> Void) {
        self.onOpen = onOpen
    }

    var body: some View {
        let archive = app.archivedTabsDisplay(query: query)
        List {
            ForEach(archive.groups) { group in
                Section(group.title) {
                    ForEach(group.tabs) { tab in
                        Button {
                            app.restoreArchivedTab(tab.id, from: group.id)
                            onOpen()
                        } label: {
                            Label {
                                VStack(alignment: .leading) {
                                    Text(tab.navigationLabel)
                                    Text(tab.navigationDetail).font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: tab.symbol).foregroundStyle(tab.tint)
                            }
                            .accessibilityHint("Restore and open this tab")
                        }
                        .contextMenu {
                            Button("Restore and Open Here", systemImage: "archivebox") {
                                app.restoreArchivedTab(tab.id, from: group.id)
                                onOpen()
                            }
                            if let source = group.sourceName {
                                Button("Restore and Open in \(source)", systemImage: "square.stack") {
                                    app.restoreArchivedTab(tab.id, from: group.id, toSource: true)
                                    onOpen()
                                }
                            }
                        }
                        .swipeActions(allowsFullSwipe: false) {
                            if let source = group.sourceName {
                                Button("Restore to \(source)", systemImage: "square.stack") {
                                    app.restoreArchived(group.id, toSource: true, only: tab.id)
                                }
                                .tint(.indigo)
                            }
                        }
                    }
                    if !archive.isSearching {
                        Menu("Group Actions", systemImage: "ellipsis.circle") {
                            if group.restorableCount > 0, let source = group.sourceName {
                                Button("Restore to \(source)", systemImage: "square.stack") {
                                    app.restoreArchived(group.id, toSource: true)
                                }
                            }
                            if group.restorableCount > 1 {
                                Button("Restore All \(group.restorableCount) Tabs", systemImage: "archivebox") {
                                    app.restoreArchived(group.id)
                                }
                            }
                            if group.restorableCount > 0 && !archive.destinations.isEmpty {
                                Menu("Restore All to Workspace", systemImage: "square.stack") {
                                    ForEach(archive.destinations) { workspace in
                                        Button(workspace.moveMenuLabel) { app.restoreArchived(group.id, to: workspace) }
                                    }
                                }
                            }
                            Button("Remove from Archive", systemImage: "trash", role: .destructive) {
                                app.dismissArchived(group.id)
                            }
                        }
                    }
                }
            }
            if !archive.hasArchivedGroups {
                ContentUnavailableView("No Archived Tabs", systemImage: "archivebox")
            } else if archive.isSearching && archive.groups.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .contentMargins(.bottom, archive.hasArchivedGroups ? dockMetrics.clearance : nil, for: .scrollContent)
        .overlay(alignment: .bottom) {
            if archive.hasArchivedGroups {
                IOSModalSearchDock(prompt: "Search archived tabs", query: $query, metrics: dockMetrics)
            }
        }
        .navigationTitle("Archived Tabs")
        .scrollDismissesKeyboard(.interactively)
    }
}

/// Preview text is limited to the tab being viewed. An updated note, a
/// different reading location or a recycled row invalidates its prior content.
private struct TabCardPreview: View {
    enum Style { case list, grid, peek }
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var previewFontSize: CGFloat = 14
    let tab: BereanWorkspace.Tab
    let style: Style
    let copyNumber: Int?
    @State private var loaded: (request: IOSTabExcerpt.Request, excerpt: IOSTabExcerpt)?

    var body: some View {
        let request = IOSTabExcerpt.request(for: tab, app: app, distinguishCopy: copyNumber != nil)
        let excerpt = loaded?.request == request ? loaded?.excerpt : nil
        let compact = style == .list
        let lines = compact ? (dynamicTypeSize.isAccessibilitySize ? 2 : 1) : style == .peek ? 8 : 3
        VStack(alignment: .leading, spacing: 3) {
            if !compact {
                let copy = copyNumber.map { "Tab \($0)" }
                let source = excerpt?.caption ?? ""
                if copy != nil || !source.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        if let copy {
                            Text(copy).foregroundStyle(.secondary).fixedSize()
                        }
                        if !source.isEmpty {
                            Text(source).foregroundStyle(tab.tint).lineLimit(2)
                        }
                    }
                    .font(.caption.weight(.medium))
                }
            }
            if let excerpt {
                let prefix = compact && !excerpt.caption.isEmpty ? excerpt.caption + " · " : ""
                Text(AttributedString(prefix) + excerpt.text)
                    .font(compact ? .subheadline : tab.tabType == .bible
                          ? ScriptureFont.font(app.scriptureFontFamily, size: Double(previewFontSize)) : .subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(lines)
                    .multilineTextAlignment(.leading)
            } else {
                Text(" ").font(.subheadline).accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: request) {
            guard loaded?.request != request else { return }
            // Avoid disk reads while a tab flashes past during a fast fling.
            if style != .peek { try? await Task.sleep(for: .milliseconds(35)) }
            guard !Task.isCancelled else { return }
            let excerpt = await IOSTabExcerpt.load(request, app: app)
            guard !Task.isCancelled, IOSTabExcerpt.request(for: tab, app: app, distinguishCopy: copyNumber != nil) == request else { return }
            loaded = (request, excerpt)
        }
    }
}


/// One app-level alert queue. Keep its displayed value stable while model
/// failures/retries change; dismissing an old alert must not clear a newer one.
private struct IOSAppNoticePresenter: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    let canPresent: Bool
    @State private var shown: Presentation?
    @State private var acknowledgedFailure: FailureKey?
    @State private var dismissedAt: ContinuousClock.Instant?
    @State private var waitsForModalDismissal = false
    @State private var presentationContext = AppNoticePresentationContext()

    private struct FailureKey: Equatable {
        let id: UUID
        let presentation: Int
        init(_ failure: WorkspaceSaveRecovery.Failure) {
            id = failure.id; presentation = failure.presentation
        }
    }
    private enum Notice: Equatable {
        case workspace(WorkspaceSaveRecovery.Failure)
        case library(String)
        case message(String)

        var title: String {
            switch self {
            case .workspace: return "Workspace Not Saved"
            case .library: return "Library"
            case .message: return "Berean"
            }
        }
        var message: String {
            switch self {
            case .workspace(let failure):
                return failure.message + "\n\nYour open tabs and workspace changes are still available in this app."
            case .library(let text), .message(let text): return text
            }
        }
    }
    private struct Presentation: Equatable {
        let id = UUID()
        let notice: Notice
    }
    private struct Routing: Equatable {
        let canPresent: Bool
        let next: Notice?
        let shown: Presentation?
        let currentFailureID: UUID?
    }
    private var next: Notice? {
        if let error = app.libraryError, !app.libraryErrorIsWorkspaceSaveFailure { return .library(error) }
        if let failure = app.workspaceSaveFailure, acknowledgedFailure != FailureKey(failure) { return .workspace(failure) }
        if let message = app.userMessage { return .message(message) }
        return nil
    }
    private var routing: Routing {
        Routing(canPresent: canPresent && scenePhase == .active, next: next, shown: shown,
                currentFailureID: app.workspaceSaveFailure?.id)
    }
    private var isPresented: Binding<Bool> {
        let snapshot = shown
        return Binding(get: { snapshot != nil && shown?.id == snapshot?.id }, set: {
            if !$0, let snapshot { dismiss(snapshot) }
        })
    }

    func body(content: Content) -> some View {
        content
            .background { AppNoticeWindowReader(owner: presentationContext).allowsHitTesting(false) }
            .alert(shown?.notice.title ?? "Berean", isPresented: isPresented, presenting: shown) { presentation in
                if case .workspace = presentation.notice {
                    Button("Retry") { app.retryWorkspaceSave(presentError: true) }
                    Button("Later", role: .cancel) {}
                } else {
                    Button("OK", role: .cancel) {}
                }
            } message: { presentation in Text(presentation.notice.message) }
            .task(id: routing) { [request = routing] in
                guard !Task.isCancelled else { return }
                if case .workspace(let failure)? = shown?.notice,
                   shown?.id == request.shown?.id, app.workspaceSaveFailure?.id != failure.id {
                    shown = nil
                    dismissedAt = ContinuousClock.now
                    return
                }
                guard request.canPresent else { waitsForModalDismissal = true; return }
                guard shown == nil, let notice = request.next else { return }
                var delay = waitsForModalDismissal ? Duration.milliseconds(350) : .zero
                if let dismissedAt {
                    delay = max(delay, .milliseconds(350) - dismissedAt.duration(to: ContinuousClock.now))
                }
                if delay > .zero { try? await Task.sleep(for: delay) }
                // Child sheets (Search Options, passage picker, note tools…)
                // need not close or lose their draft to show a root notice.
                while !Task.isCancelled, routing.canPresent, next == notice, presentationContext.isBlocked {
                    try? await Task.sleep(for: .milliseconds(200))
                }
                guard !Task.isCancelled, shown == nil, routing.canPresent, next == notice else { return }
                waitsForModalDismissal = false
                if case .workspace(let failure) = notice { acknowledgedFailure = FailureKey(failure) }
                shown = Presentation(notice: notice)
            }
    }

    private func dismiss(_ presentation: Presentation) {
        guard shown?.id == presentation.id else { return }
        shown = nil
        dismissedAt = ContinuousClock.now
        switch presentation.notice {
        case .workspace(let failure): app.dismissWorkspaceSaveNotice(failure)
        case .library(let text):
            if app.libraryError == text, !app.libraryErrorIsWorkspaceSaveFailure { app.libraryError = nil }
        case .message(let text):
            if app.userMessage == text { app.userMessage = nil }
        }
    }
}


/// Scope presentation checks to this root's actual window, including sheets
/// owned by child views. Only public UIKit presentation/containment is inspected.
@MainActor
private final class AppNoticePresentationContext {
    weak var window: UIWindow?

    var isBlocked: Bool {
        guard let window, !window.isHidden, let root = window.rootViewController else { return true }
        return hasPresentation(root)
    }
    private func hasPresentation(_ controller: UIViewController) -> Bool {
        controller.presentedViewController != nil || controller.isBeingPresented || controller.isBeingDismissed
            || controller.children.contains(where: hasPresentation)
    }
}

private struct AppNoticeWindowReader: UIViewRepresentable {
    let owner: AppNoticePresentationContext
    func makeUIView(context: Context) -> Host { Host(owner: owner) }
    func updateUIView(_ view: Host, context: Context) { view.owner = owner; owner.window = view.window }

    final class Host: UIView {
        var owner: AppNoticePresentationContext
        init(owner: AppNoticePresentationContext) {
            self.owner = owner
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            accessibilityElementsHidden = true
        }
        required init?(coder: NSCoder) { nil }
        override func didMoveToWindow() { super.didMoveToWindow(); owner.window = window }
    }
}

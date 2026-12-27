import SwiftUI
import BereanWorkspace

/// The Mac sidebar (ADR-0010 organisation, Arc/Yab-style rows — ADR-0012):
/// Workspace switcher · location field · New Tab · pinned tabs · tabs (the user's order) · archived tabs.
/// Empty areas drag the window; rows reorder by drag and drop (drop on a pinned row to pin).
struct BereanSidebar: View {
    @Environment(AppModel.self) private var app
    @AppStorage("sidebarGroupBySpace") private var groupBySpace = false
    @AppStorage("sidebarArchiveExpanded") private var archiveExpanded = false
    let browseArchive: () -> Void
    @State private var undoArchiveID: String?
    let panes: MacStudyPanes
    @Binding var dragging: SidebarTabDrag?
    @State private var dragMap = SidebarDragMap()
    @State private var dragEdge = 0
    @GestureState private var trackingTab = false
    @Environment(\.controlActiveState) private var windowActivity
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tabRowsHeight: CGFloat = 0
    @State private var tabPosition = ScrollPosition(idType: String.self)
    @State private var renaming: WorkspaceItem?
    @State private var deleting: WorkspaceItem?
    @State private var savingSnapshot: WorkspaceItem?
    @State private var showsWorkspaceSwitcher = false
    @State private var pendingWorkspaceAction: WorkspaceAction?

    private enum WorkspaceAction {
        case rename(WorkspaceItem), snapshot(WorkspaceItem), delete(WorkspaceItem)
    }
    @State private var showTabCleanup = false
    @State private var browseAfterReview = false
    @State private var name = ""
    @State private var showsWorkspaceSearch = false
    @State private var workspaceQuery = ""
    @State private var browsingWorkspace: WorkspaceItem?
    @FocusState private var workspaceSearchFocused: Bool
    @State private var showsTabFilter = false
    @State private var tabQuery = ""
    @State private var tabTypeFilter: TabType?
    @State private var repeatedTitlesOnly = false
    @FocusState private var tabFilterFocused: Bool

    private struct TabFilterState {
        let query: String
        let type: TabType?
        let repeatedTitlesOnly: Bool
    }

    @State private var workspaceTabFilters: [String: TabFilterState] = [:]

    private var sidebarTabs: some View {
        // Both modes use one reconciled order and one selection lookup per
        // update. Resolving the active document separately for every row made
        // selecting a tab near the end of a large workspace quadratic.
        let ordered = app.orderedTabs
        let filtering = isFilteringTabs
        let duplicates = filtering ? AppModel.sameTitleTabIndices(ordered) : [:]
        let matches = matchingTabs(ordered, filtering: filtering, duplicates: duplicates)
        let active = app.activeTabId(in: app.activeSpace)
        let displayed = TabRows(workspace: app.currentSessionId, tabs: matches, active: active,
                                duplicates: duplicates, filtering: filtering)
        return GeometryReader { geo in
            tabList(displayed, height: geo.size.height)
        }
        .onChange(of: active, initial: true) { _, id in
            guard let id, dragging == nil, !dragMap.fullyVisible(id),
                  matches.contains(where: { $0.id == id }) else { return }
            // Reveal offscreen selections after keyboard navigation, Go or a
            // workspace change. Never follow scrolling, hovering or a drag.
            tabPosition.scrollTo(id: id, anchor: .center)
        }
    }

    private struct TabListScroll: Equatable {
        let maximum: CGFloat
        let offset: CGFloat
    }

    private struct TabRows {
        let workspace: String
        let tabs: [BereanWorkspace.Tab]
        let active: String?
        let duplicates: [String: Int]
        let filtering: Bool
    }

    private func tabList(_ displayed: TabRows, height: CGFloat) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                if groupBySpace {
                    groupedTabs(displayed)
                } else {
                    orderedTabs(displayed)
                }
                if displayed.filtering && displayed.tabs.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("No matching tabs").font(.callout).foregroundStyle(.secondary)
                        Button("Show All Tabs", action: closeTabFilter)
                            .buttonStyle(OptionButtonStyle())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                }
                if !displayed.filtering && !app.archivedGroups.isEmpty { archive.padding(.top, 14) }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, alignment: .top)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tabRowsHeight = $0 }
            .frame(minHeight: height, alignment: .top)
            .overlay(alignment: .bottom) {
                // A background under the hosting scroll view can lose its mouseDown.
                // Give only genuinely empty space a direct native drag target.
                let available = height
                if tabRowsHeight > 0, available > tabRowsHeight {
                    WindowDragArea(onDoubleClick: { app.showCommandPalette(newTab: true) })
                        .frame(height: available - tabRowsHeight)
                        .accessibilityHidden(true)
                }
            }
            // Empty sidebar space (between and below rows) moves the window; rows and buttons take their own clicks.
            .background(WindowDragArea(onDoubleClick: { app.showCommandPalette(newTab: true) }).clickableCursor(false))
        }
        .scrollIndicators(.never)
        .scrollPosition($tabPosition)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { dragMap.bounds = $0 }
        // The list owns tracking. Moving a row between pinned and regular
        // sections can destroy that row's view before the mouse comes up.
        .simultaneousGesture(tabDragGesture)
        .onScrollGeometryChange(for: TabListScroll.self) { geometry in
            TabListScroll(maximum: max(0, geometry.contentSize.height - geometry.containerSize.height),
                          offset: max(0, geometry.contentOffset.y + geometry.contentInsets.top))
        } action: { _, state in
            dragMap.lastY = state.maximum
            dragMap.scrollY = state.offset
        }
        .task(id: dragEdge) { await scrollDuringDrag(toward: dragEdge) }
    }

    private var tabDragGesture: some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .global)
            .updating($trackingTab) { _, active, _ in active = true }
            .onChanged { value in
                if !dragMap.attempted {
                    dragMap.attempted = true
                    guard let id = dragMap.row(at: value.startLocation), app.findTab(id) != nil else { return }
                    let payload = PaneTabDragPayload(windowID: panes.window, workspaceID: app.currentSessionId, tabID: id)
                    dragging = SidebarTabDrag(payload: payload, order: .init(rows: app.orderedTabs.sidebarRows(grouped: groupBySpace), source: id))
                }
                guard let drag = dragging else { return }
                drag.point = value.location
                let edge = isFilteringTabs ? 0 : dragMap.edge(at: value.location)
                if edge != dragEdge { dragEdge = edge }
                let target = isFilteringTabs ? nil : dragMap.row(at: value.location)
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.16)) { drag.enter(target) }
                panes.previewDrag(drag, at: value.location, app: app)
            }
            .onEnded { value in
                defer { endTabGesture() }
                guard let drag = dragging else { return }
                if panes.pageFrame.contains(value.location) {
                    panes.finishDrag(drag, at: value.location, app: app)
                } else if !isFilteringTabs, drag.acceptsRelease(over: dragMap.row(at: value.location)) {
                    commitReorder(drag)
                }
            }
    }

    /// Dwell at either boundary to reach distant rows. Keep the gesture on
    /// the list so that recycling the source row cannot lose a long drag.
    private func scrollDuringDrag(toward edge: Int) async {
        guard edge != 0, let drag = dragging else { return }
        try? await Task.sleep(for: .milliseconds(300))
        while !Task.isCancelled, dragging === drag, dragEdge == edge,
              let next = dragMap.nextOffset(toward: edge) {
            withAnimation(reduceMotion ? nil : .linear(duration: 0.14)) { tabPosition.scrollTo(y: next) }
            try? await Task.sleep(for: .milliseconds(175))
            guard !Task.isCancelled, dragging === drag, dragEdge == edge else { return }
            drag.enter(dragMap.row(at: drag.point))
        }
    }

    private func cancelTabDrag() {
        guard dragging != nil else { return }
        panes.cancel()
        dragEdge = 0
        dragging = nil
    }

    private func endTabGesture() {
        cancelTabDrag()
        dragMap.attempted = false
    }

    private func commitReorder(_ drag: SidebarTabDrag) {
        let live = app.orderedTabs.sidebarRows(grouped: groupBySpace)
        guard drag.payload.isValid(windowID: panes.window, workspaceID: app.currentSessionId, liveTabIDs: Set(live.map(\.id))),
              let move = drag.order.move(ifCurrent: live, displayOrder: app.displayOrder(for: app.currentSessionId)),
              let tab = app.findTab(drag.payload.tabID) else { return }
        if tab.isPinned != move.pinned {
            app.update(tab.id, recordHistory: false) { $0.isPinned = move.pinned }
        }
        app.moveTabs(move.siblings, from: IndexSet(integer: move.from), to: move.destination)
    }

    private var sidebarContent: some View {
        VStack(spacing: 0) {
            header
            sidebarTabs
            if let undoArchiveID, let group = app.archivedGroups.first(where: { $0.id == undoArchiveID }) {
                archiveNotice(group)
            }
            Divider().padding(.horizontal, 12)
            HStack(spacing: 2) {
                Button { app.showStudyTools = true } label: {
                    Label("Study Tools", systemImage: "books.vertical")
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .contentShape(.rect)
                }
                .help("Open Study Tools")
                Button { app.showStudyTrail = true } label: {
                    Label("Study Trail", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .contentShape(.rect)
                }
                .help("Open Study Trail")
                Button { app.chatWindowRequest += 1 } label: {
                    Label("Messages", systemImage: "bubble.left.and.text.bubble.right")
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .contentShape(.rect)
                }
                .help("Open Messages (⌃⌘C)")
                PresenterLaunchButton(expands: true)
            }
            .labelStyle(.iconOnly)
            .font(.system(size: 15))
            .lineLimit(1)
            .buttonStyle(SidebarRowButtonStyle())
            .padding(.horizontal, 8).padding(.vertical, 6)
        }
        .background {
            Rectangle().fill(.regularMaterial)
                .ignoresSafeArea(.container, edges: .top)
        }
        .onChange(of: trackingTab) { if !trackingTab { endTabGesture() } }
        .onChange(of: windowActivity) { if windowActivity == .inactive { cancelTabDrag() } }
        .onChange(of: groupBySpace) { cancelTabDrag() }
        .onChange(of: isFilteringTabs) { cancelTabDrag() }
        .onChange(of: app.commandPaletteShown) { if app.commandPaletteShown { cancelTabDrag() } }
        .onDisappear { endTabGesture() }
        .onExitCommand(perform: dragging == nil ? nil : { cancelTabDrag() })
        .onChange(of: app.currentSessionId) { previous, destination in
            cancelTabDrag()
            workspaceTabFilters[previous] = isFilteringTabs
                ? TabFilterState(query: tabQuery, type: tabTypeFilter, repeatedTitlesOnly: repeatedTitlesOnly) : nil
            let saved = workspaceTabFilters[destination]
            tabQuery = saved?.query ?? ""
            tabTypeFilter = saved?.type
            repeatedTitlesOnly = saved?.repeatedTitlesOnly ?? false
            showsTabFilter = saved != nil
            tabFilterFocused = false
        }
        .contextMenu {
            Toggle("Group Tabs by Space", isOn: $groupBySpace)
            Button("Review Tabs & Duplicates…") { showTabCleanup = true }.disabled(app.inactiveTabs.isEmpty)
            Button("Archive All Tabs") { archiveWithUndo(app.orderedTabs.map(\.id)) }
                .disabled(app.orderedTabs.isEmpty)
        }
    }

    var body: some View {
        sidebarContent
        .sheet(isPresented: $showsWorkspaceSearch, onDismiss: {
            browsingWorkspace = nil
            presentPendingWorkspaceAction()
        }) {
            if let workspace = browsingWorkspace {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Button("Workspaces", systemImage: "chevron.left") { browsingWorkspace = nil }
                            .buttonStyle(.interactivePlain)
                        Spacer()
                        Text(workspace.displayName).font(.headline).lineLimit(1)
                        Spacer()
                        Button("Cancel") { showsWorkspaceSearch = false }
                            .keyboardShortcut(.cancelAction)
                    }
                    Divider()
                    WorkspaceTabsPage(workspace: workspace, onOpen: { showsWorkspaceSearch = false })
                        .id(workspace.id)
                }
                .padding(16)
                .frame(width: 460, height: 390)
            } else {
                workspaceTabSearch
            }
        }
        .sheet(isPresented: $showTabCleanup, onDismiss: {
            if browseAfterReview { browseAfterReview = false; browseArchive() }
        }) {
            TabCleanupView(onOpen: { browseAfterReview = true }).frame(minWidth: 430, minHeight: 470)
        }
        .alert("Rename Workspace", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $name)
            Button("Rename") { if let r = renaming { app.rename(r, to: name) }; renaming = nil }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .confirmationDialog("Delete the workspace “\(deleting?.name ?? "")”?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Delete Workspace", role: .destructive) { if let d = deleting { app.delete(d) }; deleting = nil }
        } message: { Text("Its tabs are closed. This cannot be undone.") }
        .alert("Save a Snapshot", isPresented: Binding(get: { savingSnapshot != nil }, set: { if !$0 { savingSnapshot = nil } })) {
            TextField("Name", text: $name)
            Button("Save") {
                if let workspace = savingSnapshot { app.saveSnapshot(of: workspace, named: name) }
                savingSnapshot = nil
            }
            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) { savingSnapshot = nil }
        } message: { Text("Keeps a frozen copy of this workspace's tabs that you can reopen later, even after the tabs change.") }
    }

    // MARK: header

    var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            workspaceSwitcher
            Button { app.showCommandPalette() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    Text(app.locationTitle.space).foregroundStyle(.secondary)
                    Image(systemName: "chevron.compact.right").foregroundStyle(.tertiary)
                    Text(app.locationTitle.title).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .font(.callout)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(.quaternary.opacity(0.55), in: .rect(cornerRadius: 9))
                .contentShape(.rect)
            }
            .buttonStyle(.interactivePlain)
            .help("Go to a passage, Strong's number, note or search (⌘K)")
            .accessibilityLabel("Location: \(app.locationTitle.space), \(app.locationTitle.title). Open reference or search")
            HStack(spacing: 2) {
                Button { app.showCommandPalette(newTab: true) } label: {
                    Label("New Tab", systemImage: "plus")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .contentShape(.rect)
                }
                .buttonStyle(SidebarRowButtonStyle())
                .help("New tab (⌘T)")

                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        if showsTabFilter {
                            closeTabFilter()
                        } else {
                            showsTabFilter = true
                            tabFilterFocused = true
                        }
                    }
                } label: {
                    Label(showsTabFilter ? "Close Tab Filter" : "Filter Tabs",
                          systemImage: showsTabFilter ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
                        .labelStyle(.iconOnly)
                        .frame(width: 30, height: 26)
                        .background(showsTabFilter ? Color.primary.opacity(0.08) : Color.clear, in: .rect(cornerRadius: 6))
                        .contentShape(.rect)
                }
                .buttonStyle(SidebarRowButtonStyle())
                .help(showsTabFilter ? "Close and clear tab filters" : "Filter tabs in this workspace")
            }
            .foregroundStyle(.secondary)

            if showsTabFilter {
                tabFilterControls
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 8).padding(.top, 4).padding(.bottom, 8)
        .background(WindowDragArea().clickableCursor(false))   // below the title bar only, so the toolbar's own buttons keep their clicks
    }

    private var tabFilterControls: some View {
        let tabs = app.orderedTabs
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search tabs", text: $tabQuery)
                    .textFieldStyle(.plain)
                    .focused($tabFilterFocused)
                if !tabQuery.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") {
                        tabQuery = ""
                        tabFilterFocused = true
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.interactivePlain)
                    .foregroundStyle(.secondary)
                }
                Menu {
                    Picker("Tab Type", selection: $tabTypeFilter) {
                        Text("All Types").tag(nil as TabType?)
                        ForEach(TabType.allCases.filter { type in
                            tabs.contains { $0.tabType == type } || tabTypeFilter == type
                        }, id: \.self) { type in
                            Text(type.navigationTitle).tag(Optional(type))
                        }
                    }
                    .pickerStyle(.inline)
                    Toggle("Repeated Titles", isOn: $repeatedTitlesOnly)
                } label: {
                    Label("Tab Filters", systemImage: "line.3.horizontal.decrease")
                        .labelStyle(.iconOnly)
                        .frame(width: 28, height: 28)
                        .contentShape(.rect)
                }
                .menuStyle(.borderlessButton)
                .optionHover(active: tabTypeFilter != nil || repeatedTitlesOnly)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Filter by tab type or repeated title")
            }
            .padding(.leading, 8)
            .padding(.trailing, 4)
            .padding(.vertical, 3)
            .background(.quaternary.opacity(0.55), in: .rect(cornerRadius: 8))

            if repeatedTitlesOnly {
                Button("Repeated Titles", systemImage: "xmark") { repeatedTitlesOnly = false }
                    .font(.caption)
                    .buttonStyle(.interactivePlain)
                    .accessibilityLabel("Remove repeated titles filter")
            }
            if let type = tabTypeFilter {
                Button {
                    tabTypeFilter = nil
                } label: {
                    HStack(spacing: 5) {
                        Text(type.navigationTitle)
                        Image(systemName: "xmark").font(.caption2.weight(.semibold))
                    }
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.quaternary, in: .capsule)
                    .contentShape(.capsule)
                }
                .buttonStyle(.interactivePlain)
                .accessibilityLabel("Remove \(type.navigationTitle) filter")
            }
        }
        .onExitCommand { closeTabFilter() }
    }

    private func closeTabFilter() {
        tabQuery = ""
        tabTypeFilter = nil
        repeatedTitlesOnly = false
        tabFilterFocused = false
        showsTabFilter = false
    }

    private var workspaceTabSearch: some View {
        let query = workspaceQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let workspaces = app.workspaceItems.filter { $0.matches(query) }
        let matches = app.matchingWorkspaceTabs(query)
        let submit = AppModel.workspaceSearchSubmission(query: query, workspaces: workspaces, tabs: matches)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Workspace, passage, or tab title", text: $workspaceQuery)
                    .textFieldStyle(.plain)
                    .focused($workspaceSearchFocused)
                    .onSubmit {
                        switch submit {
                        case .workspace(let workspace): openWorkspaceSearchResult(workspace)
                        case .tab(let tab): openWorkspaceTab(tab)
                        case .chooseWorkspace, .chooseTab, .noMatch: return
                        }
                    }
                Button("Cancel") { showsWorkspaceSearch = false }
                    .keyboardShortcut(.cancelAction)
            }
            Divider()
            switch submit {
            case .chooseWorkspace:
                Text("Choose a workspace below.").font(.caption).foregroundStyle(.secondary)
            case .chooseTab:
                Text("Choose a tab below.").font(.caption).foregroundStyle(.secondary)
            default:
                EmptyView()
            }
            if workspaces.isEmpty && matches.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                List {
                    if !workspaces.isEmpty {
                        Section("Workspaces") {
                            ForEach(workspaces) { workspace in
                                HStack(spacing: 8) {
                                    Button { openWorkspaceSearchResult(workspace) } label: {
                                        searchResultLabel(title: Text(workspace.displayName), detail: workspace.switcherDetail(matching: query),
                                                          symbol: workspace.isSaved ? "square.stack.3d.up" : WorkspaceIcon.symbol(workspace.icon),
                                                          tint: .secondary, showsArrow: workspace.isSaved)
                                    }
                                    .buttonStyle(.interactivePlain)
                                    if !workspace.isSaved {
                                        Button {
                                            browsingWorkspace = workspace
                                        } label: {
                                            Image(systemName: "rectangle.on.rectangle")
                                                .frame(width: 30, height: 30)
                                                .contentShape(.rect)
                                        }
                                        .buttonStyle(.interactivePlain)
                                        .accessibilityLabel("Browse Tabs in \(workspace.displayName)")
                                        .help("Browse Tabs in \(workspace.displayName)")
                                    }
                                }
                                .contextMenu { workspaceActions(workspace) }
                                .accessibilityActions {
                                    Button("Rename Workspace") { beginRename(workspace) }
                                    Button("Duplicate Workspace") { app.duplicate(workspace, openCopy: false) }
                                    if !workspace.isSaved {
                                        Button("Browse Tabs") { browsingWorkspace = workspace }
                                    }
                                }
                            }
                        }
                    }
                    if !matches.isEmpty {
                        Section("Open Tabs") {
                            ForEach(matches) { match in
                                Button { openWorkspaceTab(match) } label: {
                                    searchResultLabel(title: match.tab.navigationLabelText,
                                                      detail: match.searchDetail,
                                                      symbol: match.tab.symbol, tint: match.tab.tint)
                                }
                                .buttonStyle(.interactivePlain)
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .padding(16)
        .frame(width: 460, height: 390)
        .onAppear { workspaceSearchFocused = true }
    }

    private func searchResultLabel(title: Text, detail: String, symbol: String, tint: Color, showsArrow: Bool = true) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(tint).frame(width: 20)
            VStack(alignment: .leading) {
                title.lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if showsArrow { Image(systemName: "arrow.right").foregroundStyle(.secondary) }
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
    }

    private func openWorkspaceSearchResult(_ workspace: WorkspaceItem) {
        if app.open(workspace) { showsWorkspaceSearch = false }
    }

    private func openWorkspaceTab(_ match: AppModel.WorkspaceTabMatch) {
        if app.openWorkspaceTab(match) { showsWorkspaceSearch = false }
    }

    /// Real rows own their context menus; native NSMenu items cannot host reliable right-click actions.
    var workspaceSwitcher: some View {
        let current = app.currentWorkspace
        let currentLabel = current?.displayName ?? app.session.name
        return Button { showsWorkspaceSwitcher.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: WorkspaceIcon.symbol(app.session.icon))
                Text(currentLabel).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.down").font(.caption2).foregroundStyle(.secondary)
            }
            .fontWeight(.semibold)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.quaternary.opacity(0.35), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.interactivePlain)
        .help("Workspace: \(current?.menuLabel ?? app.session.name) — right-click a workspace to manage it")
        .accessibilityLabel("Workspace \(currentLabel), \(current?.displayDetail ?? "")")
        .popover(isPresented: $showsWorkspaceSwitcher, arrowEdge: .trailing) {
            VStack(alignment: .leading, spacing: 8) {
                if let previous = app.recentWorkspaceTabs(limit: 1).first {
                    let title = previous.tab.navigationLabel
                    let label = previous.workspaceID == app.currentSessionId ? title : "\(title) · \(previous.workspaceName)"
                    Button("Return to \(label)", systemImage: "arrow.uturn.backward") {
                        if app.openWorkspaceTab(previous) { showsWorkspaceSwitcher = false }
                    }
                    .lineLimit(1)
                }
                Button("Find Workspace or Tab…", systemImage: "magnifyingglass") {
                    showsWorkspaceSwitcher = false
                    workspaceQuery = ""
                    showsWorkspaceSearch = true
                }
                Divider()
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(app.workspaceItems) { workspace in
                            Button {
                                if app.open(workspace) { showsWorkspaceSwitcher = false }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: app.isCurrent(workspace) ? "checkmark" : WorkspaceIcon.symbol(workspace.icon))
                                        .frame(width: 18)
                                    Text(workspace.displayName)
                                    if let duplicate = workspace.matchingNameLabel {
                                        Text(duplicate).font(.caption).foregroundStyle(.secondary).fixedSize()
                                    }
                                    Spacer(minLength: 0)
                                    if workspace.isSaved {
                                        Image(systemName: "bookmark").foregroundStyle(.secondary).help("Saved workspace")
                                    }
                                    Text(workspace.tabCountLabel)
                                        .font(.callout).monospacedDigit().foregroundStyle(.secondary).fixedSize()
                                }
                                .lineLimit(1)
                                .padding(.horizontal, 6).frame(minHeight: 32)
                                .contentShape(.rect)
                            }
                            .buttonStyle(SidebarRowButtonStyle())
                            .help(workspace.menuLabel + " — Right-click to manage")
                            .accessibilityLabel("\(workspace.displayName), \(workspace.displayDetail)\(app.isCurrent(workspace) ? ", current workspace" : "")")
                            .contextMenu { workspaceActions(workspace) }
                            .accessibilityActions {
                                Button("Rename Workspace") { beginRename(workspace) }
                                Button("Duplicate Workspace") { app.duplicate(workspace, openCopy: false) }
                            }
                        }
                    }
                }
                .frame(maxHeight: 330)
                Divider()
                Button("New Workspace", systemImage: "plus") {
                    if app.newWorkspace() { showsWorkspaceSwitcher = false }
                }
                Button("Review Tabs & Duplicates…", systemImage: "square.on.square") {
                    showsWorkspaceSwitcher = false
                    showTabCleanup = true
                }.disabled(app.inactiveTabs.isEmpty)
                if !app.archivedGroups.isEmpty {
                    Button("Restore Tabs…", systemImage: "archivebox") {
                        showsWorkspaceSwitcher = false
                        browseArchive()
                    }
                }
            }
            .buttonStyle(.interactivePlain)
            .padding(12)
            .frame(width: 390)
            .onDisappear { presentPendingWorkspaceAction() }
        }
    }

    private func beginRename(_ workspace: WorkspaceItem) {
        requestWorkspaceAction(.rename(workspace))
    }

    private func requestWorkspaceAction(_ action: WorkspaceAction) {
        pendingWorkspaceAction = action
        if showsWorkspaceSwitcher {
            showsWorkspaceSwitcher = false
        } else if showsWorkspaceSearch {
            showsWorkspaceSearch = false
        } else {
            presentPendingWorkspaceAction()
        }
    }

    private func presentPendingWorkspaceAction() {
        guard let action = pendingWorkspaceAction else { return }
        pendingWorkspaceAction = nil
        switch action {
        case .rename(let workspace): name = workspace.name; renaming = workspace
        case .snapshot(let workspace): name = workspace.name; savingSnapshot = workspace
        case .delete(let workspace): deleting = workspace
        }
    }

    @ViewBuilder private func workspaceActions(_ workspace: WorkspaceItem) -> some View {
        Button("Rename Workspace…", systemImage: "pencil") { beginRename(workspace) }
        Button("Duplicate Workspace", systemImage: "plus.square.on.square") {
            app.duplicate(workspace, openCopy: false)
        }
        Menu("Icon") {
            ForEach(WorkspaceIcon.all, id: \.name) { icon in
                Button(WorkspaceIcon.label(icon.name), systemImage: icon.symbol) { app.setIcon(icon.name, for: workspace) }
            }
            Divider()
            Button("Default") { app.setIcon(nil, for: workspace) }
        }
        if !workspace.isSaved {
            Button("Save Snapshot…", systemImage: "square.stack.3d.up") {
                requestWorkspaceAction(.snapshot(workspace))
            }
        }
        Divider()
        Button("Delete Workspace…", role: .destructive) {
            requestWorkspaceAction(.delete(workspace))
        }.disabled(!app.canDelete(workspace))
    }

    // MARK: tabs

    private var isFilteringTabs: Bool {
        repeatedTitlesOnly || tabTypeFilter != nil || !tabQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func matchingTabs(_ tabs: [BereanWorkspace.Tab], filtering: Bool,
                              duplicates: [String: Int]) -> [BereanWorkspace.Tab] {
        if !filtering {
            guard let order = dragging?.order, order.original == tabs.sidebarRows(grouped: groupBySpace) else { return tabs }
            let byID = Dictionary(uniqueKeysWithValues: tabs.map { ($0.id, $0) })
            return order.rows.compactMap { row in
                guard var tab = byID[row.id] else { return nil }
                tab.isPinned = row.pinned
                return tab
            }
        }
        let query = tabQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return app.matchingOpenTabs(query, among: tabs).filter {
            (tabTypeFilter == nil || $0.tabType == tabTypeFilter) && (!repeatedTitlesOnly || duplicates[$0.id] != nil)
        }
    }

    @ViewBuilder private func orderedTabs(_ displayed: TabRows) -> some View {
        let pinned = displayed.tabs.filter(\.isPinned), others = displayed.tabs.filter { !$0.isPinned }
        if !pinned.isEmpty {
            sectionLabel("Pinned")
            ForEach(pinned) { row($0, in: displayed) }
            Divider().padding(.vertical, 6).padding(.horizontal, 6)
        }
        ForEach(others) { row($0, in: displayed) }
        if !displayed.filtering && displayed.tabs.isEmpty {
            Text("No tabs. Press ⌘T to open a passage, a Strong's number or a search.").font(.callout).foregroundStyle(.secondary).padding(10)
        }
    }

    @ViewBuilder private func groupedTabs(_ displayed: TabRows) -> some View {
        let groups = Dictionary(grouping: displayed.tabs, by: \.spaceId)
        ForEach(SpaceId.allCases) { space in
            if let tabs = groups[space] {
                sectionLabel(space.title)
                ForEach(tabs) { row($0, in: displayed) }
            }
        }
    }

    func sectionLabel(_ s: String) -> some View {
        Text(s).font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 10).padding(.top, 6).padding(.bottom, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func row(_ tab: BereanWorkspace.Tab, in displayed: TabRows) -> some View {
        SidebarDocumentRow(tab: tab, workspace: displayed.workspace, isActive: displayed.active == tab.id,
                           isDragging: dragging?.payload.tabID == tab.id, sameTitleIndex: displayed.duplicates[tab.id],
                           panes: panes, undoArchiveID: $undoArchiveID)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { rect in
                dragMap.rows[tab.id] = rect
            }
            .onDisappear { dragMap.rows.removeValue(forKey: tab.id) }
    }

    // MARK: archive

    private func archiveWithUndo(_ tabIDs: [String]) {
        if let group = app.archive(tabIDs) { undoArchiveID = group.id }
    }

    private func archiveNotice(_ group: ArchivedGroup) -> some View {
        let hasSource = app.canRestoreArchiveToSource(group.id)
        return HStack(spacing: 6) {
            Label("\(group.tabs.count) archived", systemImage: "archivebox")
                .font(.caption)
                .fixedSize()
            Spacer(minLength: 0)
            Button(hasSource ? "Undo" : "Restore Here") {
                app.restoreArchived(group.id, toSource: hasSource)
                if !app.archivedGroups.contains(where: { $0.id == group.id }) {
                    undoArchiveID = nil
                }
            }
            .buttonStyle(OptionButtonStyle())
            Button("Dismiss archive notice", systemImage: "xmark") { undoArchiveID = nil }
                .labelStyle(.iconOnly)
                .buttonStyle(OptionButtonStyle())
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.quaternary, in: .rect(cornerRadius: 8))
        .padding(8)
    }

    var archive: some View {
        let archive = archiveExpanded ? app.archivedTabsDisplay() : nil
        return VStack(alignment: .leading, spacing: 2) {
            Button { withAnimation(.snappy(duration: 0.18)) { archiveExpanded.toggle() } } label: {
                HStack {
                    Text("Archived").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.secondary).rotationEffect(.degrees(archiveExpanded ? 90 : 0))
                }.padding(.horizontal, 10).padding(.vertical, 4).contentShape(.rect)
            }.buttonStyle(.interactivePlain)
            if let archive {
                Button(action: browseArchive) {
                    Label("Browse Archived Tabs…", systemImage: "magnifyingglass")
                        .padding(.horizontal, 10).padding(.vertical, 6)
                }
                .buttonStyle(.interactivePlain)
                ForEach(archive.groups) { group in
                    Button { app.restoreArchived(group.id) } label: {
                        Label(group.title, systemImage: "archivebox").lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 6).contentShape(.rect)
                    }
                    .buttonStyle(SidebarRowButtonStyle())
                    .help("Restore \(group.restorableCount) tab(s)")
                    .contextMenu {
                        Button("Restore All") { app.restoreArchived(group.id) }
                        if group.restorableCount > 0, let source = group.sourceName {
                            Button("Restore to \(source)") { app.restoreArchived(group.id, toSource: true) }
                        }
                        if group.restorableCount > 0 && !archive.destinations.isEmpty {
                            Menu("Restore All to Workspace", systemImage: "square.stack") {
                                ForEach(archive.destinations) { workspace in
                                    Button(workspace.moveMenuLabel) { app.restoreArchived(group.id, to: workspace) }
                                }
                            }
                        }
                        Menu("Restore One Tab") {
                            ForEach(group.tabs) { tab in
                                Button(tab.navigationLabel + " · " + tab.navigationDetail, systemImage: tab.symbol) {
                                    app.restoreArchivedTab(tab.id, from: group.id)
                                }
                            }
                        }
                        Button("Remove from Archive", role: .destructive) { app.dismissArchived(group.id) }
                    }
                }
            }
        }
    }
}

private extension Array where Element == BereanWorkspace.Tab {
    func sidebarRows(grouped: Bool) -> [SidebarReorder.Row] {
        map { .init(id: $0.id, pinned: $0.isPinned, group: grouped ? $0.spaceId.rawValue : "") }
    }
}

/// Only changes to this document, its badge, selection or drag state should
/// rebuild its controls. Capturing the sidebar in every action also captured
/// the full selection and filter state for every visible row.
private struct SidebarDocumentRow: View {
    @Environment(AppModel.self) private var app
    let tab: BereanWorkspace.Tab
    let workspace: String
    let isActive: Bool
    let isDragging: Bool
    let sameTitleIndex: Int?
    let panes: MacStudyPanes
    @Binding var undoArchiveID: String?

    var body: some View {
        SidebarTabRow(tab: tab, isActive: isActive, isDragging: isDragging,
                      onSelect: { app.requestTab(tab.id) }, onClose: { app.close(tab.id) },
                      onUnpin: { app.togglePin(tab.id) }, sameTitleIndex: sameTitleIndex)
            .contextMenu { tabMenu }
    }

    @ViewBuilder private var tabMenu: some View {
        if !isActive { TabSplitCommands(id: tab.id, panes: panes) }
        Button("Duplicate Tab") { app.duplicate(tab.id) }
        Button("Close Other Tabs") { app.closeOthers(tab.id) }
        Menu("Change Tab To") {
            ForEach(AppModel.TabKind.allCases, id: \.self) { kind in Button(kind.rawValue) { app.switchTab(tab.id, to: kind) } }
        }
        Button(tab.isPinned ? "Unpin Tab" : "Pin Tab") { app.togglePin(tab.id) }
        TabMoveMenu(source: workspace, tabID: tab.id)
        Button("Archive Tab") {
            if let group = app.archive([tab.id]) { undoArchiveID = group.id }
        }
        Divider()
        Button("Close Tab", role: .destructive) { app.close(tab.id) }
    }
}

/// Resolving both prospective layouts inside the row builder makes every
/// visible row depend on the canvas geometry, even with its menu closed.
private struct TabSplitCommands: View {
    let id: String
    let panes: MacStudyPanes
    @Environment(AppModel.self) private var app

    var body: some View {
        Button("Split Right", systemImage: "rectangle.righthalf.inset.filled") { panes.split(id, .right, app) }
            .disabled(!panes.canSplit(id, .right, app))
        Button("Split Below", systemImage: "rectangle.bottomhalf.inset.filled") { panes.split(id, .bottom, app) }
            .disabled(!panes.canSplit(id, .bottom, app))
    }
}

/// Arc/Yab-style tab row: a raised rounded card for the active tab, a soft fill on hover, close button on hover.
struct SidebarTabRow: View {
    @Environment(\.colorScheme) private var scheme
    let tab: BereanWorkspace.Tab
    let isActive: Bool
    let isDragging: Bool
    let onSelect: () -> Void
    let onClose: () -> Void
    var onUnpin: () -> Void = {}
    var sameTitleIndex: Int? = nil
    @State private var hovering = false

    var body: some View {
        let comparing = tab.tabType == .bible && BibleState(tab.state).compareMode
        let title = tab.navigationLabel
        let reading = tab.shelfReadingPlace()
        let tabNumber = sameTitleIndex.map { "Tab \($0)" }
        let showsEdition = tab.scriptureEditionLabel == "LXX"
        let badgeWidth: CGFloat = showsEdition ? (tab.isPinned ? 52 : 26) : (tab.isPinned ? 18 : 0)
        HStack(spacing: 8) {
            Image(systemName: comparing ? "rectangle.split.2x1" : tab.symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(tab.tint).frame(width: 18)
            let name = tab.navigationLabelText
                .font(.system(size: 13, weight: isActive ? .medium : .regular))
                .foregroundStyle(isActive ? .primary : .secondary)
                .lineLimit(1)
            Group {
                if let reading {
                    // Let the hint go before abbreviating the actual tab title.
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            // Measure with the active weight in both states so a
                            // click cannot make an otherwise fitting hint blink.
                            Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                .hidden().overlay(alignment: .leading) { name }
                            Text(reading.shortLabel).font(.system(size: 11).monospacedDigit())
                                .foregroundStyle(.secondary).lineLimit(1)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        name
                    }
                } else {
                    name
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let tabNumber {
                Text(tabNumber)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            ZStack(alignment: .trailing) {
                HStack(spacing: 8) {
                    if showsEdition {
                        Text("LXX")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                            .frame(width: 26, height: 18)
                    }
                    if tab.isPinned {
                        Button(action: onUnpin) {
                            Image(systemName: "pin.fill").font(.system(size: 10))
                                .frame(width: 18, height: 18)
                        }
                        .buttonStyle(SidebarCloseButtonStyle())
                        .foregroundStyle(hovering ? .secondary : .tertiary)
                        .help("Unpin Tab")
                        .accessibilityLabel("Unpin \(tab.navigationLabel)")
                    }
                }
                .offset(x: hovering ? -26 : 0)
                if hovering {
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).frame(width: 18, height: 18)
                    }
                    .buttonStyle(SidebarCloseButtonStyle())
                    .help("Close Tab (⌘W)")
                    .accessibilityLabel("Close \(tab.navigationLabel)")
                }
            }
            // Keep the title width stable. Edition/pin badges rest at the far
            // right and slide together only when the close control is revealed.
            .frame(width: badgeWidth > 0 ? badgeWidth + 26 : 18, height: 18, alignment: .trailing)
        }
        .padding(.leading, 10).padding(.trailing, 6)
        .frame(height: 34)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isActive ? (scheme == .dark ? Color.white.opacity(0.13) : Color.white.opacity(0.92)) : (hovering ? Color.primary.opacity(0.06) : .clear))
                .shadow(color: isActive ? .black.opacity(scheme == .dark ? 0.35 : 0.10) : .clear, radius: isActive ? 1.5 : 0, y: isActive ? 0.5 : 0)
        }
        .opacity(isDragging ? 0.35 : 1)
        .contentShape(.rect)
        .onTapGesture(perform: onSelect)
        .onHover { hovering = $0 }
        .clickableCursor()
        .help([title, tab.navigationDetail, reading?.detail, tabNumber].compactMap { $0 }.joined(separator: " · "))
        .animation(.easeOut(duration: 0.12), value: hovering)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel([title, tab.navigationDetail, reading?.detail, tabNumber, tab.isPinned ? "Pinned" : nil]
            .compactMap { $0 }.joined(separator: ", "))
        .accessibilityAction { onSelect() }
    }
}

struct SidebarRowButtonStyle: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(configuration.isPressed ? 0.10 : hovering ? 0.06 : 0)))
            .clickableCursor()
            .onHover { hovering = $0 }
    }
}

struct SidebarCloseButtonStyle: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.secondary)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(configuration.isPressed ? 0.16 : hovering ? 0.09 : 0)))
            .clickableCursor()
            .onHover { hovering = $0 }
    }
}

/// An AppKit area that moves the window when dragged (`NSWindow.performDrag`), placed behind sidebar content.
struct WindowDragArea: NSViewRepresentable {
    var onDoubleClick: (() -> Void)?

    final class DragView: NSView {
        var onDoubleClick: (() -> Void)?

        override func resetCursorRects() {
            super.resetCursorRects()
            // Do not let the empty-sidebar arrow rectangle cover the native
            // split divider's wider resize hit area at either horizontal edge.
            let interior = visibleRect.insetBy(dx: 6, dy: 0)
            if !interior.isEmpty { addCursorRect(interior, cursor: .arrow) }
        }

        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 {
                if let onDoubleClick { onDoubleClick() }
                else { window?.performZoom(nil) }
                return
            }
            window?.performDrag(with: event)
        }

        override var mouseDownCanMoveWindow: Bool { true }
    }

    func makeNSView(context: Context) -> DragView {
        let view = DragView()
        view.onDoubleClick = onDoubleClick
        return view
    }

    func updateNSView(_ nsView: DragView, context: Context) {
        nsView.onDoubleClick = onDoubleClick
    }
}

struct MacArchivedTabsSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var archiveQuery = ""
    @FocusState private var archiveSearchFocused: Bool

    var body: some View {
        let archive = app.archivedTabsDisplay(query: archiveQuery)
        let groups = archive.groups.filter { !$0.tabs.isEmpty }
        return VStack(spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search archived tabs", text: $archiveQuery)
                    .textFieldStyle(.plain)
                    .focused($archiveSearchFocused)
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            List {
                ForEach(groups) { group in
                    Section(group.title) {
                        ForEach(group.tabs) { tab in
                            Button {
                                app.restoreArchivedTab(tab.id, from: group.id)
                                dismiss()
                            } label: {
                                HStack {
                                    Label { tab.navigationLabelText } icon: { Image(systemName: tab.symbol) }
                                    Spacer()
                                    Text(tab.navigationDetail).foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 4)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.interactivePlain)
                            .help("Restore and open this tab")
                            .contextMenu {
                                Button("Restore and Open Here", systemImage: "archivebox") {
                                    app.restoreArchivedTab(tab.id, from: group.id)
                                    dismiss()
                                }
                                if let source = group.sourceName {
                                    Button("Restore and Open in \(source)", systemImage: "square.stack") {
                                        app.restoreArchivedTab(tab.id, from: group.id, toSource: true)
                                        dismiss()
                                    }
                                    Divider()
                                    Button("Restore to \(source) in Background", systemImage: "arrow.down.to.line") {
                                        app.restoreArchived(group.id, toSource: true, only: tab.id)
                                    }
                                }
                            }
                        }
                        if !archive.isSearching, group.restorableCount > 1 {
                            Menu("Restore Group", systemImage: "archivebox") {
                                Button("Restore All \(group.restorableCount) Tabs Here") {
                                    app.restoreArchived(group.id)
                                }
                                if let source = group.sourceName {
                                    Button("Restore to \(source)") {
                                        app.restoreArchived(group.id, toSource: true)
                                    }
                                }
                                if !archive.destinations.isEmpty {
                                    Menu("Restore All to Workspace", systemImage: "square.stack") {
                                        ForEach(archive.destinations) { workspace in
                                            Button(workspace.moveMenuLabel) { app.restoreArchived(group.id, to: workspace) }
                                        }
                                    }
                                }
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()
                            .clickableCursor()
                            .optionHover()
                        }
                    }
                }
            }
            .overlay {
                if groups.isEmpty {
                    if !archive.isSearching {
                        ContentUnavailableView("No Restorable Tabs", systemImage: "archivebox")
                    } else {
                        ContentUnavailableView.search(text: archiveQuery)
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 440, height: 350)
        .onAppear { archiveSearchFocused = true }
    }
}


/// A window-level tool, kept beside the other study tools rather than tab actions.
struct PresenterLaunchButton: View {
    var expands = false

    var body: some View {
        PresenterOperatorButton(expands: expands)
    }
}

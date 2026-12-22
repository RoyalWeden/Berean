import SwiftUI
import BereanWorkspace
import UniformTypeIdentifiers

@MainActor @Observable final class MacStudyPanes {
    let window = UUID().uuidString
    var viewport = PaneLayout.Size(width: 0, height: 0)
    var saved: WindowPanes?
    var preview: PaneDropSession.Preview?
    @ObservationIgnored var session: PaneDropSession?
    @ObservationIgnored var marker: UTType?

    func preferred(_ app: AppModel) -> WindowPanes? {
        guard let active = app.activeTab?.id else { return nil }
        return try? WindowPanes(workspace: app.currentSessionId, tabs: app.session.allTabs, active: active, previous: saved)
    }

    func current(_ app: AppModel) -> WindowPanes? {
        guard var state = preferred(app) else { return nil }
        if let fit = try? state.layout.fitted(in: viewport, minimums: state.minimums), fit.layout != state.layout {
            state.history = PaneLayoutHistory(fit.layout, capacity: 1)
        }
        return state
    }

    func resize(_ handle: PaneLayout.Handle, to fraction: Double, app: AppModel) {
        guard session == nil, var state = preferred(app),
              let result = try? state.layout.fitted(in: viewport, minimums: state.minimums,
                                                    moving: (handle.id, fraction)),
              result.layout != state.layout else { return }
        state.history = PaneLayoutHistory(result.layout, capacity: 1)
        saved = state
    }

    func cancel() {
        session?.cancel()
        session = nil
        marker = nil
        preview = nil
    }

    private func proposal(_ tab: String, _ edge: PaneLayout.Edge, _ app: AppModel) throws -> (PaneDropSession, PaneDropSession.Preview) {
        guard let state = current(app), let target = state.layout.focusedPaneID else { throw PaneLayout.Failure.missingPane }
        let session = PaneDropSession(payload: .init(windowID: window, workspaceID: state.workspace, tabID: tab), layout: state.layout)
        return try (session, session.preview(beside: target, edge: edge, history: state.history,
                                             context: state.context(window: window, viewport: viewport)))
    }

    func canSplit(_ tab: String, _ edge: PaneLayout.Edge, _ app: AppModel) -> Bool {
        (try? proposal(tab, edge, app)) != nil
    }

    func split(_ tab: String, _ edge: PaneLayout.Edge, _ app: AppModel) {
        guard let (session, proposal) = try? proposal(tab, edge, app) else { return }
        _ = commit(session, proposal, app)
    }

    func commit(_ session: PaneDropSession, _ proposal: PaneDropSession.Preview, _ app: AppModel) -> Bool {
        guard app.mayChangePane(), var state = current(app),
              let tab = app.findTab(proposal.destination.tabID) else { return false }
        let context = state.context(window: window, viewport: viewport)
        do { try session.drop(proposal, history: &state.history, context: context) }
        catch { return false }
        saved = state
        app.select(tab.id, in: tab.spaceId)
        return true
    }

    func remove(_ id: String, _ app: AppModel) {
        guard app.mayChangePane(), var state = current(app) else { return }
        do { try state.remove(id) } catch { return }
        guard let focus = state.layout.panes.first(where: { $0.id == state.layout.focusedPaneID }),
              let tab = app.findTab(focus.tabID) else { return }
        saved = state.layout.panes.count > 1 ? state : nil
        app.select(tab.id, in: tab.spaceId)
    }
}

struct MacPaneCanvas: View {
    let active: String
    let panes: MacStudyPanes
    @Binding var dragging: SidebarTabDrag?
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activity

    var body: some View {
        let state = panes.saved == nil ? nil : panes.preferred(app)
        let layout = state?.layout
        Group {
            if let state, state.layout.panes.count > 1 {
                if let fit = try? state.layout.fitted(in: panes.viewport, minimums: state.minimums),
                   let frames = try? fit.layout.frames(in: panes.viewport, minimums: state.minimums) {
                    GeometryReader { _ in
                        ForEach(frames, id: \.paneID) { frame in
                            pane(frame).frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                                .frame(width: frame.size.width, height: frame.size.height)
                                .clipShape(.rect(cornerRadius: 12))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 12)
                                        .strokeBorder(frame.tabID == active ? Color.accentColor.opacity(0.65) : Color.secondary.opacity(0.25))
                                        .allowsHitTesting(false)
                                }
                                .offset(x: frame.x, y: frame.y)
                        }
                        ForEach(fit.handles) { handle in
                            PaneResizeHandle(handle: handle) { fraction in
                                panes.resize(handle, to: fraction, app: app)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    // A narrow window or inspector hides siblings, without losing the layout.
                    VStack(spacing: 0) {
                        ScrollView(.horizontal) {
                            HStack { ForEach(state.layout.panes, id: \.id) { item in header(item.id, item.tabID) } }
                        }
                        MacTabContentHost(tabID: active)
                    }
                }
            } else {
                MacTabContentHost(tabID: active)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
            panes.cancel()
            panes.viewport = .init(width: size.width, height: size.height)
        }
        .onChange(of: layout, initial: true) {
            panes.cancel()
            panes.saved = (layout?.panes.count ?? 0) > 1 ? state : nil
        }
        .onChange(of: dragging?.marker) {
            if panes.marker != dragging?.marker { panes.cancel() }
        }
        .onChange(of: activity) { if activity == .inactive { panes.cancel() } }
        .onDisappear { panes.cancel(); panes.saved = nil }
        .onDrop(of: [SidebarTabDrag.type], delegate: PageDrop(panes: panes, app: app, dragging: $dragging))
        .overlay(alignment: .topLeading) {
            if let drag = dragging {
                Color.clear.contentShape(.rect)
                    .overlay(alignment: .topLeading) {
                        if let frame = panes.preview?.destination, let tab = app.findTab(drag.payload.tabID) {
                            RoundedRectangle(cornerRadius: 18)
                                .fill(Color.accentColor.opacity(0.16).gradient)
                                .strokeBorder(Color.accentColor.opacity(0.85), lineWidth: 2)
                                .overlay {
                                    Label(tab.title, systemImage: tab.symbol)
                                        .font(.headline).lineLimit(1).padding(.horizontal, 18).padding(.vertical, 10)
                                        .background(.regularMaterial, in: Capsule()).shadow(color: .black.opacity(0.12), radius: 8)
                                        .padding()
                                }
                                .padding(5)
                                .frame(width: frame.size.width, height: frame.size.height)
                                .offset(x: frame.x, y: frame.y)
                                .allowsHitTesting(false)
                        }
                    }
                    .allowsHitTesting(false)
                    .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: panes.preview?.destination)
            }
        }
    }

    private func header(_ pane: String, _ id: String) -> some View {
        HStack(spacing: 6) {
            if let tab = app.findTab(id) {
                Button { focus(id) } label: {
                    Label(tab.title, systemImage: tab.symbol).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                }
                .foregroundStyle(id == active ? Color.primary : Color.secondary)
                Button { panes.remove(pane, app) } label: { Image(systemName: "xmark").frame(width: 24, height: 24) }
                    .help("Remove from Split (keep tab open)").accessibilityLabel("Remove from Split")
            }
        }
        .buttonStyle(.borderless).padding(.leading, 12).padding(.trailing, 6).frame(height: 34).background(.bar)
    }

    private func focus(_ id: String) {
        guard active != id, app.mayChangePane(), let tab = app.findTab(id) else { return }
        app.select(id, in: tab.spaceId)
    }

    private func pane(_ frame: PaneLayout.Frame) -> some View {
        VStack(spacing: 0) {
            header(frame.paneID, frame.tabID)
            if active == frame.tabID {
                MacTabContentHost(tabID: frame.tabID)
            } else {
                // A separate hosting boundary keeps other toolbars, focused values and
                // editor commands out of the active window. First click takes focus.
                SecondaryDocument(tabID: frame.tabID, app: app).id(frame.tabID)
                    .allowsHitTesting(false)
                    .overlay { Color.clear.contentShape(.rect).onTapGesture { focus(frame.tabID) } }
            }
        }
    }
}

private struct PaneResizeHandle: View {
    let handle: PaneLayout.Handle
    let apply: (Double) -> Void
    @State private var hovered = false
    @GestureState private var start: PaneLayout.Handle?
    private var across: Bool { handle.axis == .horizontal }

    var body: some View {
        let active = hovered || start != nil
        Capsule()
            .fill(active ? Color.accentColor : Color.secondary.opacity(0.4))
            .frame(width: across ? 3 : 38, height: across ? 38 : 3)
            .frame(width: handle.size.width, height: handle.size.height)
            .contentShape(.rect)
            .pointerStyle(across ? .columnResize : .rowResize)
            .onHover { hovered = $0 }
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .updating($start) { _, origin, _ in if origin == nil { origin = handle } }
                .onChanged { drag in
                    let origin = start ?? handle
                    let distance = across ? drag.translation.width : drag.translation.height
                    apply(origin.moved(by: distance))
                })
            .onTapGesture(count: 2) { apply(0.5) }
            .accessibilityElement()
            .accessibilityLabel(across ? "Resize columns" : "Resize rows")
            .accessibilityValue("\(Int((handle.fraction * 100).rounded())) percent")
            .accessibilityAdjustableAction { adjustment in
                switch adjustment {
                case .increment: apply(handle.moved(by: 24))
                case .decrement: apply(handle.moved(by: -24))
                @unknown default: break
                }
            }
            .accessibilityAction(named: "Equal sizes") { apply(0.5) }
            .help("Drag to resize. Double-click for equal sizes.")
            .offset(x: handle.x, y: handle.y)
    }
}

private struct SecondaryDocument: NSViewRepresentable {
    let tabID: String
    let app: AppModel
    private var content: AnyView { AnyView(MacTabContentHost(tabID: tabID).environment(app).disabled(true)) }
    func makeNSView(context: Context) -> NSHostingView<AnyView> {
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        return host
    }
    func updateNSView(_ view: NSHostingView<AnyView>, context: Context) {}
}

private struct PageDrop: DropDelegate {
    let panes: MacStudyPanes
    let app: AppModel
    @Binding var dragging: SidebarTabDrag?

    func validateDrop(info: DropInfo) -> Bool {
        guard let drag = dragging else { return false }
        return info.hasItemsConforming(to: [drag.marker]) && drag.payload.windowID == panes.window &&
            drag.payload.workspaceID == app.currentSessionId
    }

    func dropEntered(info: DropInfo) {
        if let drag = dragging {
            dragging?.order = SidebarReorder(rows: drag.order.original, source: drag.payload.tabID)
        }
        update(info)
    }

    func dropExited(info: DropInfo) { panes.cancel() }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        update(info)
        return DropProposal(operation: panes.preview == nil ? .forbidden : .move)
    }

    private func update(_ info: DropInfo) {
        guard validateDrop(info: info), let drag = dragging, let state = panes.current(app) else { panes.cancel(); return }
        if panes.marker != drag.marker {
            panes.cancel()
            panes.marker = drag.marker
            panes.session = PaneDropSession(payload: drag.payload, layout: state.layout)
        }
        let next = try? panes.session?.hover(x: info.location.x, y: info.location.y, history: state.history,
                                              context: state.context(window: panes.window, viewport: panes.viewport))
        if next != panes.preview { panes.preview = next }
    }

    func performDrop(info: DropInfo) -> Bool {
        defer { panes.cancel(); dragging = nil }
        guard let preview = panes.preview, let session = panes.session else { return false }
        update(info)
        guard panes.preview == preview else { return false }
        return panes.commit(session, preview, app)
    }
}

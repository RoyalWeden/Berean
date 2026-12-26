import SwiftUI
import BereanWorkspace

@MainActor @Observable final class MacStudyPanes {
    let window = UUID().uuidString
    var viewport = PaneLayout.Size(width: 0, height: 0)
    var saved: WindowPanes?
    var preview: PaneDropSession.Preview?
    @ObservationIgnored var session: PaneDropSession?
    @ObservationIgnored var marker: UUID?
    @ObservationIgnored var pageFrame = CGRect.zero

    func preferred(_ app: AppModel) -> WindowPanes? {
        app.windowPanes(previous: saved)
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

    func previewDrag(_ drag: SidebarTabDrag, at point: CGPoint, app: AppModel) {
        guard pageFrame.contains(point), drag.payload.windowID == window,
              drag.payload.workspaceID == app.currentSessionId, let state = current(app) else {
            cancel()
            return
        }
        if marker != drag.marker {
            cancel()
            marker = drag.marker
            session = PaneDropSession(payload: drag.payload, layout: state.layout)
        }
        let next = try? session?.hover(x: point.x - pageFrame.minX, y: point.y - pageFrame.minY,
                                       history: state.history, context: state.context(window: window, viewport: viewport))
        if next != preview { preview = next }
    }

    /// Revalidate the release against the last displayed proposal. Never
    /// infer a drop from a pointer exit, a cancelled gesture or a stale pane.
    func finishDrag(_ drag: SidebarTabDrag, at point: CGPoint, app: AppModel) {
        defer { cancel() }
        guard marker == drag.marker, let expected = preview, let session else { return }
        previewDrag(drag, at: point, app: app)
        guard preview == expected else { return }
        _ = commit(session, expected, app)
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
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            panes.cancel()
            panes.pageFrame = frame
            if panes.viewport.width != frame.width || panes.viewport.height != frame.height {
                panes.viewport = .init(width: frame.width, height: frame.height)
            }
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
        .overlay(alignment: .topLeading) {
            if let preview = panes.preview, let drag = dragging, let tab = app.findTab(drag.payload.tabID) {
                PaneDropOutline(preview: preview, tab: tab,
                                moving: layout?.panes.contains(where: { $0.tabID == tab.id }) == true)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.identity)
                    .animation(reduceMotion ? nil : .snappy(duration: 0.14), value: preview.destination)
            }
        }
    }

    private func header(_ pane: String, _ id: String) -> some View {
        HStack(spacing: 6) {
            if let tab = app.findTab(id) {
                Button { focus(id) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: tab.symbol).foregroundStyle(tab.tint)
                        Text(tab.navigationLabel).lineLimit(1)
                        if tab.scriptureEditionLabel == "LXX" {
                            Text("LXX").font(.caption).foregroundStyle(.secondary).fixedSize()
                        }
                    }
                    .font(.system(size: 13, weight: id == active ? .semibold : .regular))
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                    .padding(.horizontal, 7)
                    .contentShape(.rect)
                }
                .optionHover()
                .help("Focus " + tab.navigationLabel)
                .accessibilityAddTraits(id == active ? .isSelected : [])
                Button { panes.remove(pane, app) } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary).frame(width: 26, height: 26).contentShape(.rect)
                }
                .optionHover()
                .help("Remove from Split (keep tab open)").accessibilityLabel("Remove from Split")
                .accessibilityHint("Keeps " + tab.navigationLabel + " open in the sidebar")
            }
        }
        .buttonStyle(.plain).padding(.horizontal, 6).frame(height: 36).background(.bar)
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

/// Draw the actual post-drop frames without mounting speculative readers,
/// loading note bodies or taking over the focused document's commands.
private struct PaneDropOutline: View {
    let preview: PaneDropSession.Preview
    let tab: BereanWorkspace.Tab
    let moving: Bool
    @Environment(\.accessibilityReduceTransparency) private var solid

    private var action: String {
        switch preview.edge {
        case .left: moving ? "Move Left" : "Split Left"
        case .right: moving ? "Move Right" : "Split Right"
        case .top: moving ? "Move Above" : "Split Above"
        case .bottom: moving ? "Move Below" : "Split Below"
        }
    }

    var body: some View {
        let incoming = preview.destination, kept = preview.neighbor
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        ZStack(alignment: .topLeading) {
            shape.strokeBorder(.primary.opacity(0.28), lineWidth: 1)
                .padding(4)
                .frame(width: kept.size.width, height: kept.size.height)
                .offset(x: kept.x, y: kept.y)
            shape.fill(solid ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor)) : AnyShapeStyle(.ultraThinMaterial))
                .overlay { shape.fill(Color.accentColor.opacity(0.12).gradient) }
                .overlay { shape.strokeBorder(Color.accentColor, lineWidth: 2) }
                .overlay {
                    HStack(spacing: 10) {
                        Image(systemName: tab.symbol).font(.title2).foregroundStyle(tab.tint)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tab.navigationLabel).font(.headline)
                            Text(action).font(.callout).foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                    }
                    .padding(.horizontal, 20).padding(.vertical, 10)
                    .foregroundStyle(Color(nsColor: .labelColor))
                    .background(Color(nsColor: .windowBackgroundColor).opacity(solid ? 1 : 0.90), in: .capsule)
                    .background(.regularMaterial, in: .capsule)
                    .overlay { Capsule().strokeBorder(.primary.opacity(0.12)) }
                    .shadow(color: .black.opacity(0.1), radius: 10, y: 3)
                    .padding(16)
                }
                .padding(4)
                .frame(width: incoming.size.width, height: incoming.size.height)
                .offset(x: incoming.x, y: incoming.y)
        }
    }
}

/// Keep the moving label separate from the sidebar and the detail. Only this
/// small view reads pointer changes. The split itself owns the edge preview.
struct SidebarDragLabel: View {
    let drag: SidebarTabDrag
    let tab: BereanWorkspace.Tab

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .global)
            let width = min(204, frame.width)
            if frame.contains(drag.point) {
                HStack(spacing: 8) {
                    Image(systemName: tab.symbol).foregroundStyle(tab.tint)
                    Text(tab.navigationLabel).lineLimit(1)
                }
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 14).frame(height: 34)
                .frame(maxWidth: width, alignment: .leading)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                .shadow(color: .black.opacity(0.17), radius: 8, y: 3)
                .position(x: min(frame.width - width / 2, max(width / 2, drag.point.x - frame.minX)),
                          y: min(frame.height - 17, max(17, drag.point.y - frame.minY + 19)))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
    private var content: AnyView {
        AnyView(MacTabContentHost(tabID: tabID)
            .environment(app)
            .environment(\.isSecondaryStudyPane, true)
            .disabled(true))
    }
    func makeNSView(context: Context) -> NSHostingView<AnyView> {
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        return host
    }
    func updateNSView(_ view: NSHostingView<AnyView>, context: Context) {}
}

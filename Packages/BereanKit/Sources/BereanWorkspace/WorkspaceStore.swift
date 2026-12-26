import Observation
import OSLog
import BereanCore

/// The canonical live workspace and its one durable writer. Window navigation
/// facades must share this object rather than hydrate and save competing copies.
/// Per-window projections must never replace these arrays with stale snapshots.
@MainActor @Observable
public final class WorkspaceStore {
    public var sessions: [Session] {
        // A navigation can replace the note being edited without changing
        // tab ID, count or order. Invalidate on every canonical write.
        didSet { paneIndex = nil }
    }
    @ObservationIgnored private var paneIndex: WindowPanes.Index?
    public var displayOrders: [String: [String]]
    public var archivedGroups: [ArchivedGroup]
    public private(set) var orderKeys: TabPersistence.OrderKeyMaps
    @ObservationIgnored private let service: SessionsService?
    @ObservationIgnored private let signposter = OSSignposter(subsystem: "com.berean.native", category: "WorkspacePersistence")

    public init(service: SessionsService? = nil, sessions: [Session] = [],
                displayOrders: [String: [String]] = [:], archivedGroups: [ArchivedGroup] = [],
                orderKeys: TabPersistence.OrderKeyMaps = .init()) {
        self.service = service
        self.sessions = sessions
        self.displayOrders = displayOrders
        self.archivedGroups = archivedGroups
        self.orderKeys = orderKeys
    }

    public var canPersist: Bool { service != nil }

    /// Retain at most one workspace's index across drag samples. Reading
    /// sessions on each call preserves observation even on a cache hit. The
    /// current layout and drop context are always reconciled from scratch.
    public func windowPanes(workspace: String, active: String, previous: WindowPanes?) throws -> WindowPanes {
        guard let source = sessions.first(where: { $0.id == workspace }) else {
            throw PaneLayout.Failure.staleTab
        }
        if let index = paneIndex, index.workspace == workspace {
            return try WindowPanes(index: index, active: active, previous: previous)
        }
        let index = try WindowPanes.Index(workspace: workspace, tabs: source.allTabs)
        paneIndex = index
        return try WindowPanes(index: index, active: active, previous: previous)
    }

    /// One synchronous actor turn: construct from current canonical state,
    /// commit rows and device-local selection together, then accept new keys.
    /// A failed commit leaves the edited live state available for retry.
    @discardableResult public func save() throws -> Bool {
        guard let service else { return false }
        let built = stage("Build workspace snapshot") {
            TabPersistence.buildSnapshot(sessions: sessions, displayOrders: displayOrders,
                                         archivedGroups: archivedGroups, previous: orderKeys)
        }
        var local: [String: JSObject] = [:]
        for (sessionID, active) in built.localState {
            var object = JSObject()
            for space in SpaceId.allCases {
                if let value = active[space] {
                    object[JSString(space.rawValue)] = value.map { .string(JSString($0)) } ?? .null
                }
            }
            local[sessionID] = object
        }
        _ = try stage("Apply workspace snapshot") {
            try service.applySnapshot(built.snapshot, localState: local)
        }
        orderKeys = built.keys
        return true
    }

    private func stage<T>(_ name: StaticString, _ action: () throws -> T) rethrows -> T {
        let interval = signposter.beginInterval(name)
        defer { signposter.endInterval(name, interval) }
        return try action()
    }
}

public extension Session {
    /// Preview the preferred Space's active tab first, then the other active tabs and remaining tabs.
    func previewTabs(preferredSpace: SpaceId? = nil) -> [Tab] {
        let preferredTab = preferredSpace.flatMap { space in
            self.tabs(in: space).first { $0.id == (activeTabId[space] ?? nil) }
        }
        let activeIDs = Set(activeTabId.values.compactMap { $0 })
        let tabs = allTabs
        let active = tabs.filter { activeIDs.contains($0.id) }
        let remaining = tabs.filter { !activeIDs.contains($0.id) }
        var seen = Set<String>()
        return ((preferredTab.map { [$0] } ?? []) + active + remaining).filter { seen.insert($0.id).inserted }
    }
}

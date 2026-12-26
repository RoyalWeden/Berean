extension NotesBrowseSnapshot {
    /// The caller must use a successful read for the active visit before correcting its location.
    public func requiresFolderRecovery(at location: String?) -> Bool {
        guard let location, location != "all", location != "trash", !location.hasPrefix("sys:") else {
            return false
        }
        return !folders.contains { $0.id == location }
    }
}

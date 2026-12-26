import SwiftUI
import BereanWorkspace

struct TabCleanupView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    var onOpen: () -> Void = {}
    @State private var included: Set<String> = []
    @State private var review: WorkspaceTabReview?
    private var reviewingSelection: Bool { review != nil }
    @State private var query = ""
    @State private var duplicatesOnly = false
    @State private var keepingRecent = true
    @State private var tabType: TabType?
    @State private var archivedGroupID: String?
    @State private var nothingArchived = false
    @State private var moveMessage: String?

    var body: some View {
        let originals = duplicatesOnly ? app.inactiveDuplicateOriginals(keepingRecent: keepingRecent) : [:]
        let recentIDs = app.recentCleanupTabIDs
        let candidates = app.inactiveTabs.filter { !duplicatesOnly || originals[$0.id] != nil }
        let protectedCount = candidates.filter { recentIDs.contains($0.id) }.count
        let tabs = candidates.filter { !keepingRecent || !recentIDs.contains($0.id) }
        let selected = tabs.filter { included.contains($0.id) }
        let kinds = TabType.allCases.filter { kind in tabs.contains { $0.tabType == kind } || tabType == kind }
        let receipt = app.archivedGroups.first { $0.id == archivedGroupID }
        let destinations = app.tabMoveDestinations
        let terms = query.replacingOccurrences(of: "–", with: "-").split(whereSeparator: \.isWhitespace)
        let matches = tabs.filter { tab in
            (tabType == nil || tab.tabType == tabType)
                && terms.allSatisfy { tab.navigationSearchText.localizedStandardContains(String($0)) }
        }
        let displayedTabs = review?.selected ?? matches
        let indices = AppModel.sameTitleTabIndices(app.orderedTabs)
        let proposed = WorkspaceTabReview(workspaceID: app.currentSessionId, selected: selected, originals: originals)
        let changed = review.map { $0 != proposed } ?? false
        let visibleIDs = Set(displayedTabs.map(\.id))
        let hiddenSelection = selected.filter { !visibleIDs.contains($0.id) }
        NavigationStack {
            List {
                if let moveMessage { Text(moveMessage).foregroundStyle(.secondary) }
                if let receipt {
                    Section {
                        Label("Archived \(receipt.tabs.count) tab\(receipt.tabs.count == 1 ? "" : "s")", systemImage: "archivebox")
                        let canRestoreToSource = app.canRestoreArchiveToSource(receipt.id)
                        if !canRestoreToSource {
                            Text("Original workspace unavailable. You can restore these tabs here.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Button(canRestoreToSource ? "Undo Archive" : "Restore Here", systemImage: "arrow.uturn.backward") {
                            app.restoreArchived(receipt.id, toSource: canRestoreToSource)
                            if !app.archivedGroups.contains(where: { $0.id == receipt.id }) { archivedGroupID = nil }
                        }
                        .disabled(receipt.tabs.isEmpty)
                        .buttonStyle(.borderless)
                        .clickableCursor()
                    }
                }
                if nothingArchived {
                    Text("No selected tabs are still eligible to archive.").foregroundStyle(.secondary)
                }
                Section {
                    if !reviewingSelection {
                        Picker("Review", selection: $duplicatesOnly) {
                            Text("Inactive Tabs").tag(false)
                            Text("Duplicates").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: duplicatesOnly) {
                            included.removeAll()
                            tabType = nil
                        }
                        HStack {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                            TextField("Filter inactive tabs", text: $query)
                                .textFieldStyle(.plain)
                        }
                        if !kinds.isEmpty {
                            Picker("Tab Type", selection: $tabType) {
                                Text("All Types").tag(nil as TabType?)
                                ForEach(kinds, id: \.self) { kind in
                                    let count = tabs.count { $0.tabType == kind }
                                    Text("\(kind.navigationTitle) (\(count))")
                                        .tag(Optional(kind))
                                }
                            }
                            .pickerStyle(.menu)
                            .clickableCursor()
                        }
                        Toggle("Keep Recently Used Tabs", isOn: $keepingRecent)
                            .clickableCursor()
                            .onChange(of: keepingRecent) { _, enabled in
                                if duplicatesOnly { included.removeAll() }
                                else if enabled { included.subtract(recentIDs) }
                            }
                        Button(terms.isEmpty && tabType == nil ? "Select All" : "Select Matches", systemImage: "checkmark.circle") {
                            included.formUnion(matches.map(\.id))
                        }
                        .buttonStyle(.borderless)
                        .clickableCursor()
                        .disabled(matches.allSatisfy { included.contains($0.id) })
                        if !selected.isEmpty {
                            Button("Clear Selection", systemImage: "xmark.circle") { included.removeAll() }
                                .buttonStyle(.borderless).clickableCursor()
                        }
                        if !hiddenSelection.isEmpty {
                            Button("Deselect Hidden Tabs", systemImage: "eye.slash") {
                                included.subtract(hiddenSelection.map(\.id))
                            }
                            .buttonStyle(.borderless).clickableCursor()
                        }
                        if !app.archivedGroups.isEmpty {
                            #if os(macOS)
                            Button("Restore Tabs…", systemImage: "archivebox") { onOpen(); dismiss() }
                                .buttonStyle(.borderless).clickableCursor()
                            #else
                            NavigationLink {
                                ArchivedTabsPage(onOpen: { dismiss(); onOpen() })
                            } label: { Label("Restore Tabs", systemImage: "archivebox") }
                            #endif
                        }
                    } else if let review {
                        Button("Edit Selection", systemImage: "chevron.backward") { self.review = nil }
                            .buttonStyle(.interactivePlain)
                        if changed {
                            Label("The open tabs changed. Review your selection again.", systemImage: "exclamationmark.triangle")
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(app.currentWorkspace?.displayName ?? app.session.name).font(.headline)
                                Text("\(app.orderedTabs.count - selected.count) of \(app.orderedTabs.count) tabs will stay open.")
                                if review.keptCount > 0 {
                                    Text(review.keptCount == 1 ? "One matching copy stays open."
                                         : "\(review.keptCount) matching copies stay open.")
                                }
                                Text("Archived tabs can be restored together or individually.")
                            }
                            .font(.callout).foregroundStyle(.secondary)
                            if !destinations.isEmpty {
                                Menu("Move Instead of Archiving", systemImage: "square.stack") {
                                    ForEach(destinations) { workspace in
                                        Button(workspace.moveMenuLabel) {
                                            if validate(review) { move(review.ids, to: workspace) }
                                        }
                                    }
                                }
                                .clickableCursor()
                            }
                        }
                    }
                }
                Section {
                    if displayedTabs.isEmpty {
                        if reviewingSelection {
                            Text("No tabs selected").foregroundStyle(.secondary)
                        } else if keepingRecent && protectedCount > 0 && tabs.isEmpty {
                            Text("Only recently used tabs match this cleanup mode.")
                                .foregroundStyle(.secondary)
                        } else {
                            Text(tabs.isEmpty ? (duplicatesOnly ? "No exact duplicates" : "No inactive tabs") : "No matching tabs")
                                .foregroundStyle(.secondary)
                        }
                    }
                    ForEach(displayedTabs) { tab in
                        let original = (review?.kept ?? originals)[tab.id]
                        let label = tabLabel(tab, original: original, indices: indices, recentIDs: recentIDs)
                        Group {
                            if reviewingSelection {
                                label
                            } else {
                                Toggle(isOn: Binding(
                                    get: { included.contains(tab.id) },
                                    set: { include in
                                        if include { included.insert(tab.id) } else { included.remove(tab.id) }
                                    }
                                )) { label }
                                .clickableCursor()
                            }
                        }
                        .contextMenu {
                            if let original, !changed {
                                Button("Show Tab Kept Open", systemImage: "square.on.square") {
                                    guard app.findTab(original.id) != nil else { return }
                                    app.select(original.id, in: original.spaceId)
                                    dismiss()
                                }
                            }
                        }
                    }
                } header: {
                    if let review {
                        Text("Reviewing \(review.selected.count) selected")
                    } else if hiddenSelection.isEmpty {
                        Text("\(selected.count) selected")
                    } else {
                        Text("\(selected.count) selected · \(hiddenSelection.count) hidden by filters")
                    }
                } footer: {
                    if keepingRecent && protectedCount > 0 {
                        Text("\(protectedCount) recently used tab\(protectedCount == 1 ? "" : "s") kept open.")
                    }
                    if duplicatesOnly {
                        Text("Exact duplicates share the same tab settings and saved browsing position. Tabs with Back or Forward history are kept.")
                    }
                    Text("Pinned and active tabs stay open. You can restore archived tabs together.")
                }
            }
            .id(reviewingSelection)
            .navigationTitle(reviewingSelection ? "Review Selection" : "Manage Tabs")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack {
                    Button(receipt == nil && moveMessage == nil ? "Cancel" : "Done") { dismiss() }
                        .buttonStyle(.bordered)
                    Button(reviewingSelection ? "Archive \(selected.count)" : "Review \(selected.count)",
                           systemImage: reviewingSelection ? "archivebox" : "checklist") {
                        confirm(proposed)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(selected.isEmpty || changed)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .glassEffectCompat(interactive: true)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            #else
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(receipt == nil && moveMessage == nil ? "Cancel" : "Done") { dismiss() }.clickableCursor()
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(reviewingSelection ? "Archive \(selected.count)" : "Review \(selected.count)") {
                        confirm(proposed)
                    }
                    .disabled(selected.isEmpty || changed)
                }
            }
            #endif
        }
        .onChange(of: app.currentSessionId) {
            included.removeAll()
            review = nil
        }
    }

    private func tabLabel(_ tab: BereanWorkspace.Tab, original: BereanWorkspace.Tab?,
                          indices: [String: Int], recentIDs: Set<String>) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 3) {
                Text(tab.navigationLabel).lineLimit(2)
                let number = indices[tab.id].map { "Tab \($0)" }
                let detail = [number, tab.navigationDetail].compactMap { $0 }.joined(separator: " · ")
                Text(detail).font(.caption).foregroundStyle(.secondary)
                if let original {
                    let kept = indices[original.id].map { "Tab \($0)" } ?? original.navigationLabel
                    let reason = original.isPinned ? "Pinned" : keepingRecent && recentIDs.contains(original.id) ? "Recent" : nil
                    let label = [kept + " stays open", reason].compactMap { $0 }.joined(separator: " · ")
                    Label(label, systemImage: original.isPinned ? "pin" : "square.on.square")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        } icon: { Image(systemName: tab.symbol).foregroundStyle(tab.tint) }
        .padding(.vertical, 3)
    }

    private func confirm(_ proposed: WorkspaceTabReview) {
        guard !proposed.selected.isEmpty else { return }
        guard let review else { self.review = proposed; return }
        if validate(review) { archive(review.ids) }
    }

    private func validate(_ review: WorkspaceTabReview) -> Bool {
        let originals = duplicatesOnly ? app.inactiveDuplicateOriginals(keepingRecent: keepingRecent) : [:]
        let recent = app.recentCleanupTabIDs
        let current = app.inactiveTabs.filter {
            included.contains($0.id) && (!keepingRecent || !recent.contains($0.id))
                && (!duplicatesOnly || originals[$0.id] != nil)
        }
        guard review == WorkspaceTabReview(workspaceID: app.currentSessionId, selected: current, originals: originals)
        else { self.review = nil; nothingArchived = true; return false }
        return true
    }

    private func archive(_ ids: [String]) {
        let group = app.archiveInactiveTabs(ids, duplicatesOnly: duplicatesOnly, keepingRecent: keepingRecent)
        if let group { archivedGroupID = group.id }
        nothingArchived = group == nil
        included.removeAll()
        review = nil
    }

    private func move(_ ids: [String], to workspace: WorkspaceItem) {
        let count = app.moveInactiveTabs(ids, to: workspace, duplicatesOnly: duplicatesOnly, keepingRecent: keepingRecent)
        moveMessage = count == 0 ? "No selected tabs were moved."
            : "Moved \(count) tab\(count == 1 ? "" : "s") to \(workspace.displayName)."
        included.removeAll()
        review = nil
    }
}

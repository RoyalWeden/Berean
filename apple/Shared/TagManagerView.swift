import SwiftUI
import BereanNotes

/// Tags (the existing Tags tab, as a native manager): every verse tag with its colour and how much it covers;
/// open a tag's verses, recolour, rename, merge into another tag, delete (refused while notes still mention "#tag").
struct TagManagerView: View {
    @Environment(AppModel.self) private var app
    let tabID: String
    @State private var failed = false
    @State private var tags: [VerseTagSummary] = []
    @State private var filter = ""
    @State private var renaming: VerseTagSummary?
    @State private var name = ""
    @State private var deleting: VerseTagSummary?
    @State private var blocked: (VerseTagSummary, Int)?
    @State private var newTag = false
    @AppStorage("tags.mode") private var mode = "list"

    var shown: [VerseTagSummary] { filter.isEmpty ? tags : tags.filter { $0.name.localizedCaseInsensitiveContains(filter) } }

    var body: some View {
        Group {
            if mode == "graph" { TagGraphView(tabID: tabID) } else { list }
        }
        .navigationTitle("Tags")
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("View", selection: $mode) {
                    Label("List", systemImage: "list.bullet").tag("list")
                    Label("Graph", systemImage: "point.3.connected.trianglepath.dotted").tag("graph")
                }
                .pickerStyle(.segmented)
                .labelStyle(.iconOnly)
                .help("Show tags as a list or a graph")
            }
            ToolbarItem { Button { name = ""; newTag = true } label: { Label("New Tag", systemImage: "plus") }.help("New tag") }
        }
        .alert("New Tag", isPresented: $newTag) {
            TextField("Name", text: $name)
            Button("Create") { change("create") { try $0.create(name) } }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) {}
        }
    }

    private func refresh() {
        guard !Task.isCancelled, let service = app.verseTags else { failed = true; return }
        do { tags = try service.list(); failed = false }
        catch { failed = true }
    }

    private func change(_ action: String, _ operation: (VerseTagsService) throws -> Void) {
        guard app.activeTab?.id == tabID, app.activeTab?.tabType == .tags else { return }
        guard let service = app.verseTags else { failed = true; return }
        app.attempt("Couldn’t " + action + " the tag") { try operation(service) }
    }

    private func showVerses(_ tag: VerseTagSummary) {
        guard app.activeTab?.id == tabID, app.activeTab?.tabType == .tags else { return }
        app.openSearch("#" + tag.name, intent: .currentTab)
    }

    private var list: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Filter tags", text: $filter).textFieldStyle(.plain)
            }
            .padding(.horizontal, 10).padding(.vertical, 7).background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 9))
            .padding(.horizontal, 16).padding(.vertical, 10)
            Divider()
            List {
                if failed {
                    ReaderAnnotationWarning(unavailable: ["Tags"], retry: refresh)
                } else if !tags.isEmpty && shown.isEmpty {
                    ContentUnavailableView.search(text: filter)
                } else if tags.isEmpty {
                    ContentUnavailableView("No tags yet", systemImage: "tag", description: Text("Select verses and tap the tag button (Tag Selected Verses…), or create a tag here."))
                }
                ForEach(shown) { t in
                    Button { showVerses(t) } label: {
                        HStack {
                            TagChip(name: t.name, color: t.color, slot: t.colorSlot)
                            Spacer()
                            Text(summary(t)).font(.caption).foregroundStyle(.secondary)
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }.contentShape(.rect)
                    }
                    .buttonStyle(.interactivePlain)
                    .contextMenu { menu(t) }
                    #if os(iOS)
                    .swipeActions { Button("Delete", role: .destructive) { attemptDelete(t) } }
                    #endif
                }
            }
        }
        .task(id: app.tagsRevision) { refresh() }
        .alert("Rename Tag", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $name)
            Button("Rename") {
                if let t = renaming { change("rename") { try $0.rename(t.id, to: name) } }
                renaming = nil
            }
            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .confirmationDialog("Delete #\(deleting?.name ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete Tag", role: .destructive) { if let t = deleting { attemptDelete(t, confirmed: true) }; deleting = nil }
        } message: { Text("The tag is removed from every verse it marks.") }
        .confirmationDialog("#\(blocked?.0.name ?? "") is used in \(blocked?.1 ?? 0) note(s)", isPresented: Binding(get: { blocked != nil }, set: { if !$0 { blocked = nil } }), titleVisibility: .visible) {
            Button("Delete Anyway", role: .destructive) { if let b = blocked { change("delete") { _ = try $0.delete(b.0.id, force: true) } }; blocked = nil }
        } message: { Text("Notes keep their “#\(blocked?.0.name ?? "")” text; it just won't link to a tag.") }
    }

    func summary(_ t: VerseTagSummary) -> String {
        var parts: [String] = []
        if t.verseCount > 0 { parts.append("\(t.verseCount) verse\(t.verseCount == 1 ? "" : "s")") }
        if t.chapterCount > 0 { parts.append("\(t.chapterCount) chapter\(t.chapterCount == 1 ? "" : "s")") }
        return parts.isEmpty ? "Unused" : parts.joined(separator: " · ")
    }

    @ViewBuilder func menu(_ t: VerseTagSummary) -> some View {
        Button("Show Verses") { showVerses(t) }
        Button("Rename…") { name = t.name; renaming = t }
        Menu("Colour") {
            ForEach(0..<VerseTagsService.slotCount, id: \.self) { slot in
                Button { change("recolor") { try $0.setColorSlot(t.id, Double(slot)) } } label: {
                    Label("Colour \(slot + 1)", systemImage: t.colorSlot == slot && t.color == nil ? "checkmark.circle.fill" : "circle.fill")
                }
            }
        }
        Menu("Merge Into") {
            ForEach(tags.filter { $0.id != t.id }) { other in
                Button("#\(other.name)") { change("merge") { try $0.merge(t.id, into: other.id) } }
            }
        }
        Divider()
        Button("Delete…", role: .destructive) { deleting = t }
    }

    func attemptDelete(_ t: VerseTagSummary, confirmed: Bool = false) {
        guard confirmed else { deleting = t; return }
        change("delete") { service in
            if case .blocked(let n, _) = try service.delete(t.id) { blocked = (t, n) }
        }
    }
}

import SwiftUI
import BereanWorkspace

/// The active reader owns one bottom overlay. Only its actions change, so a
/// selection never changes the scroll view's safe area or moves the last line.
@MainActor
struct IOSReaderDock {
    let navigation: AnyView?
    let notice: AnyView?
    let clearance: CGFloat
    let openGo: () -> Void
    let openTabs: () -> Void

    var goButton: some View {
        Button(action: openGo) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .buttonStyle(.interactivePlain)
        .accessibilityLabel("Go to a passage or search")
        .accessibilityIdentifier("reader-selection-go")
        .accessibilityAction(named: "Tabs and Workspaces", openTabs)
        .contextMenu {
            Button("Go to a Passage or Search", systemImage: "magnifyingglass", action: openGo)
            Button("Tabs and Workspaces", systemImage: "square.on.square", action: openTabs)
        }
    }
}

/// Both the reader and Compare identify which column supplied these actions.
struct IOSSelectionStudyLabel: View {
    let source: String
    var partial = false
    var body: some View {
        Image(systemName: "books.vertical")
            .modifier(VerseActionControlAppearance())
            .overlay(alignment: .topTrailing) {
                if partial {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.caption2).foregroundStyle(.orange)
                        .padding(3).accessibilityHidden(true)
                }
            }
            .accessibilityLabel("Study \(source)")
            .accessibilityHint("Notes, words, references, tags and sharing")
    }
}

/// Keep the same actions in the same order, including in a non-primary Compare column.
struct IOSSelectionStudyActions: View {
    let open: (InspectorTool) -> Void
    var body: some View {
        Button("Verse Notes", systemImage: "note.text") { open(.notes) }
        Button("Study Words", systemImage: "character.book.closed") { open(.lexicon) }
        Button("Cross References", systemImage: "arrow.triangle.branch") { open(.crossrefs) }
    }
}

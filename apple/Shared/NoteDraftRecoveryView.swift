import SwiftUI
import BereanNotes
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Read-only review. Saving is explicit and always uses the draft's original baseline.
struct NoteDraftRecoveryView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if !app.noteDraftRecoveryIssues.isEmpty {
                    Section("Recovery Needs Attention") {
                        Text("Some checkpoints could not be read. They have been kept; other drafts remain available.")
                            .foregroundStyle(.secondary)
                        ForEach(app.noteDraftRecoveryIssues, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
                    }
                }
                Section {
                    ForEach(app.recoverableNoteDrafts) { record in
                        NavigationLink {
                            NoteDraftRecoveryDetail(record: record)
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(record.title.isEmpty ? "Untitled Draft" : record.title).font(.headline).lineLimit(2)
                                Text(Date(timeIntervalSince1970: Double(record.updatedAt) / 1000), style: .relative)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 5)
                        }
                    }
                } footer: {
                    Text("Drafts stay on this device until they are saved. Nothing is restored automatically, and newer saved notes are never overwritten.")
                }
            }
            .overlay {
                if app.recoverableNoteDrafts.isEmpty && app.noteDraftRecoveryIssues.isEmpty {
                    ContentUnavailableView("No Unsaved Drafts", systemImage: "checkmark.circle", description: Text("Your notes have been saved."))
                }
            }
            .navigationTitle("Unsaved Drafts")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Retry Recovery", systemImage: "arrow.clockwise") { app.prepareNoteDraftRecovery() }
                        .labelStyle(.iconOnly)
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 600, idealWidth: 720, minHeight: 460, idealHeight: 620)
        #endif
    }
}

private struct NoteDraftRecoveryDetail: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let record: NoteDraftRecord
    @State private var error: String?
    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(record.title.isEmpty ? "Untitled Draft" : record.title).font(.largeTitle.bold())
                Text("Review this unsaved version before saving. If the original note changed, you can copy the draft without replacing the saved note.")
                    .font(.callout).foregroundStyle(.secondary)
                if let fields = record.idiomFields {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Meaning").font(.headline)
                        if let meaning = fields.meaning, !meaning.isEmpty {
                            RichNotePreview(source: meaning, identity: record.id.uuidString + "-meaning", interactive: false)
                        } else { Text("No meaning").foregroundStyle(.secondary) }
                        if let aliases = fields.aliases, !aliases.isEmpty {
                            Text("Also matches: " + aliases.joined(separator: ", ")).font(.callout).foregroundStyle(.secondary)
                        }
                        Text(fields.automaticVariants ? "Plurals and possessives included" : "Exact forms only")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Divider()
                }
                if record.content.isEmpty { Text("No body text").foregroundStyle(.secondary) }
                else { RichNotePreview(source: record.content, identity: record.id.uuidString, interactive: false) }
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.callout).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding().background(.quaternary, in: .rect(cornerRadius: 12))
                        .accessibilityLabel("Draft not saved. \(error)")
                }
            }
            .frame(maxWidth: 720, alignment: .leading).padding(24)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .navigationTitle("Review Draft")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        #if os(macOS)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 10) {
                Spacer()
                recoveryActions
            }
            .buttonStyle(.bordered)
            .padding(16).background(.bar)
        }
        #else
        .toolbar { ToolbarItemGroup(placement: .primaryAction) { recoveryActions } }
        #endif
    }

    @ViewBuilder private var recoveryActions: some View {
                Button(copied ? "Copied" : "Copy Draft", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    var text = record.title
                    if let fields = record.idiomFields {
                        text += "\n\nMeaning\n" + (fields.meaning ?? "")
                        if let aliases = fields.aliases, !aliases.isEmpty { text += "\n\nAlso matches: " + aliases.joined(separator: ", ") }
                        text += fields.automaticVariants ? "\nPlurals and possessives included" : "\nExact forms only"
                    }
                    if !record.content.isEmpty { text += "\n\n" + record.content }
                    #if os(macOS)
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
                    #else
                    UIPasteboard.general.string = text
                    #endif
                    copied = true
                }
                Button("Save Draft", systemImage: "square.and.arrow.down") {
                    do {
                        try app.saveRecoveredNoteDraft(record)
                        if app.noteDraftRecords[record.id] == nil { dismiss() }
                        else { error = "The note saved, but its recovery checkpoint could not be cleared. The draft is still available." }
                    } catch { self.error = error.localizedDescription }
                }
    }
}

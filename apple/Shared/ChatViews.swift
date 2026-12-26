import SwiftUI
import BereanNotes
import BereanReference
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Messages supports conversations and the Unfiled stream, pins, folders and replies.
/// Preserve previously saved questions, answers and citations as conversation history.
/// Only ordinary messages can be composed or edited.
struct ChatView: View {
    @Environment(AppModel.self) private var app
    /// iPhone sheet: a Done button in the list's toolbar.
    var onDone: (() -> Void)? = nil
    enum Selection: Hashable { case all, chat(String) }
    @State private var selection: Selection? = .all
    @State private var compactColumn: NavigationSplitViewColumn = .sidebar
    @State private var chats: [ChatsService.Chat] = []
    @State private var search = ""
    @State private var renaming: ChatsService.Chat?
    @State private var newTitle = ""
    @State private var foldering: ChatsService.Chat?
    @State private var folderName = ""
    @State private var deleting: ChatsService.Chat?
    /// Folder-wide Rename / Delete (original Rename Folder… / Delete Folder… → aiChats.renameFolder).
    @State private var renamingFolder: String?
    @State private var deletingFolder: String?
    @State private var failure: String?

    private var filteredConversations: [ChatsService.Chat] {
        chats.filter { chat in
            !chat.isUnfiled && (search.isEmpty || chat.title.localizedCaseInsensitiveContains(search)
                || chat.messages.contains { $0.displayPreview.localizedCaseInsensitiveContains(search) })
        }
    }

    var body: some View {
        let conversations = filteredConversations
        let pinned = conversations.filter { $0.pinnedAt != nil }.sorted { ($0.pinnedAt ?? "") > ($1.pinnedAt ?? "") }
        let unpinned = conversations.filter { $0.pinnedAt == nil }
        let folders = Set(unpinned.compactMap(\.folder)).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        let loose = unpinned.filter { $0.folder == nil }
        NavigationSplitView(preferredCompactColumn: $compactColumn) {
            List(selection: $selection) {
                Label("All Messages", systemImage: "tray.full")
                    .font(.body.weight(.medium)).padding(.vertical, 6).tag(Selection.all)
                if !pinned.isEmpty { Section("Pinned") { ForEach(pinned) { row($0, folders: folders) } } }
                ForEach(folders, id: \.self) { f in
                    Section {
                        ForEach(unpinned.filter { $0.folder == f }) { row($0, folders: folders) }
                    } header: {
                        Text(f).contextMenu { folderActions(f) }
                    }
                }
                Section("Conversations") {
                    if loose.isEmpty && pinned.isEmpty && folders.isEmpty {
                        Text(search.isEmpty ? "No conversations yet" : "No conversations match").foregroundStyle(.secondary)
                    }
                    ForEach(loose) { row($0, folders: folders) }
                }
            }
            .navigationTitle("Messages")
            #if os(iOS)
            .searchable(text: $search, prompt: "Find a conversation")
            .listStyle(.insetGrouped)
            .scrollDismissesKeyboard(.interactively)
            #else
            .listStyle(.sidebar)
            // Only the thread owns a search toolbar item. Two .searchable
            // columns can create duplicate NSToolbar search identifiers.
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Find conversation", text: $search).textFieldStyle(.plain)
                    if !search.isEmpty {
                        Button("Clear conversation search", systemImage: "xmark.circle.fill") { search = "" }
                            .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                }
                .font(.callout).padding(.horizontal, 10).frame(minHeight: 34)
                .glassEffectCompat(interactive: true)
                .padding(10)
            }
            #endif
            .toolbar {
                if let onDone {
                    ToolbarItem(id: "chat-done", placement: .cancellationAction) { Button("Done", action: onDone) }
                }
                ToolbarItem(id: "chat-new-conversation", placement: .primaryAction) {
                    Button("New Conversation", systemImage: "square.and.pencil") { newConversation() }
                        .help("Start a conversation")
                }
            }
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 200, ideal: 240)
            #endif
        } detail: {
            switch selection {
            case .chat(let id): ChatThreadView(chatId: id).id(id)
            default: ChatThreadView(chatId: nil)
            }
        }
        #if os(iOS)
        .onAppear {
            if app.studyMessageDraft?.pending(in: app.currentSessionId).first != nil {
                if selection == nil { selection = .all }
                compactColumn = .detail
            }
        }
        #endif
        .task(id: app.chatsRevision) { chats = (try? app.chats?.all()) ?? [] }
        .alert("Rename Conversation", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Title", text: $newTitle)
            Button("Rename") { if let c = renaming { attempt("rename the conversation") { try app.chats?.rename(c.id, newTitle) } }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .alert("Move to Folder", isPresented: Binding(get: { foldering != nil }, set: { if !$0 { foldering = nil } })) {
            TextField("Folder name", text: $folderName)
            Button("Move") { if let c = foldering { attempt("move the conversation") { try app.chats?.organize(c.id, folder: .some(folderName)) } }; foldering = nil }
            Button("Cancel", role: .cancel) { foldering = nil }
        }
        .alert("Rename Folder", isPresented: Binding(get: { renamingFolder != nil }, set: { if !$0 { renamingFolder = nil } })) {
            TextField("Folder name", text: $folderName)
            Button("Rename") {
                if let from = renamingFolder {
                    attempt("rename the folder") {
                        if try app.chats?.renameFolder(from, to: folderName) == nil { failure = "A folder needs a name." }
                    }
                }
                renamingFolder = nil
            }
            Button("Cancel", role: .cancel) { renamingFolder = nil }
        } message: { Text("Every conversation in “\(renamingFolder ?? "")” moves with it.") }
        .confirmationDialog("Delete Folder “\(deletingFolder ?? "")”?", isPresented: Binding(get: { deletingFolder != nil }, set: { if !$0 { deletingFolder = nil } }),
                            titleVisibility: .visible) {
            Button("Delete Folder", role: .destructive) {
                if let f = deletingFolder { attempt("delete the folder") { try app.chats?.renameFolder(f, to: nil) } }
                deletingFolder = nil
            }
        } message: { Text("Its conversations stay, unfiled.") }
        .alert("Couldn’t Update Messages", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) { failure = nil }
        } message: { Text(failure ?? "") }
        .confirmationDialog("Delete “\(deleting?.title ?? "")”?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Delete Conversation", role: .destructive) {
                if let c = deleting {
                    attempt("delete the conversation") { try app.chats?.delete(c.id) }
                    if failure == nil, selection == .chat(c.id) { selection = .all }
                }
                deleting = nil
            }
        } message: { Text("Its messages are deleted too.") }
    }

    private func row(_ c: ChatsService.Chat, folders: [String]) -> some View {
        let isSelected = selection == .chat(c.id)
        #if os(macOS)
        let selectedBadge = Color(nsColor: .controlBackgroundColor)
        #else
        let selectedBadge = Color(uiColor: .secondarySystemGroupedBackground)
        #endif
        return HStack(spacing: 12) {
            Image(systemName: c.pinnedAt == nil ? "bubble.left.and.text.bubble.right" : "pin.fill")
                .font(.body.weight(.medium))
                .foregroundStyle(isSelected ? Color.primary : Color.accentColor)
                .frame(width: 36, height: 36)
                .background(isSelected ? selectedBadge : Color.accentColor.opacity(0.10), in: .rect(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(c.title).font(.body.weight(.medium)).lineLimit(1)
                    Spacer(minLength: 4)
                    if let date = ChatsService.time(c.updatedAt) {
                        let updated = Date(timeIntervalSince1970: date / 1000)
                        Text(updated.formatted(Calendar.current.isDateInToday(updated)
                                               ? .dateTime.hour().minute() : .dateTime.month(.abbreviated).day()))
                            .font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                            .accessibilityLabel(updated.formatted(date: .complete, time: .shortened))
                    }
                }
                Text(c.messages.last?.displayPreview ?? "Start the conversation")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
        .contentShape(.rect)
        .tag(Selection.chat(c.id))
        .contextMenu {
            Button(c.pinnedAt == nil ? "Pin" : "Unpin", systemImage: c.pinnedAt == nil ? "pin" : "pin.slash") { attempt("pin the conversation") { try app.chats?.organize(c.id, pinned: c.pinnedAt == nil) } }
            Button("Rename…", systemImage: "pencil") { newTitle = c.title; renaming = c }
            Menu("Folder") {
                ForEach(folders.filter { $0 != c.folder }, id: \.self) { f in Button(f) { attempt("move the conversation") { try app.chats?.organize(c.id, folder: .some(f)) } } }
                Button("New Folder…") { folderName = ""; foldering = c }
                if let current = c.folder {
                    Divider()
                    Button("Remove from Folder") { attempt("move the conversation") { try app.chats?.organize(c.id, folder: .some(nil)) } }
                    Divider()
                    folderActions(current)
                }
            }
            Divider()
            Button("Delete…", systemImage: "trash", role: .destructive) { deleting = c }
        }
    }

    @ViewBuilder private func folderActions(_ folder: String) -> some View {
        Button("Rename Folder…", systemImage: "pencil") { folderName = folder; renamingFolder = folder }
        Button("Delete Folder…", systemImage: "trash", role: .destructive) { deletingFolder = folder }
    }

    /// Runs a store change and reports a failure in plain words instead of dropping it.
    private func attempt(_ action: String, _ body: () throws -> Void) {
        do { try body() } catch { failure = "Berean couldn’t \(action). \(error.localizedDescription)" }
    }

    private func newConversation() {
        guard let created = try? app.chats?.upsert(chatId: nil, title: "New Conversation", messages: []) else { return }
        selection = .chat(created.id)
    }
}

/// One conversation (or All Messages across conversations) with a composer.
struct ChatThreadView: View {
    @Environment(AppModel.self) private var app
    #if os(macOS)
    @Environment(\.dismissWindow) private var dismissWindow
    #endif
    let chatId: String?
    @State private var items: [ChatsService.StreamItem] = []
    @State private var scrollTarget: ChatsService.MessageAddress?
    @State private var title = "All Messages"
    @SceneStorage private var draft: String
    @State private var replyTo: ChatsService.StreamItem?
    @State private var destinationID = ChatsService.unfiledId
    @State private var destinations: [ChatsService.Chat] = []
    @State private var saveError: String?
    @State private var editing: ChatsService.StreamItem?
    @State private var editText = ""
    @State private var search = ""
    @State private var showingSearch = false
    @FocusState private var searchFocused: Bool
    /// A reply's quote asks to show its original (original ChatReplyQuote "Show the original message").
    @State private var jumpTarget: ChatsService.MessageAddress?
    @State private var highlighted: ChatsService.MessageAddress?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @State private var focusRequest: UInt64 = 0
    @ScaledMetric(relativeTo: .body) private var scaledComposerRowHeight: CGFloat = 34
    #else
    @State private var composerFocused = false
    @State private var editingFocused = false
    #endif

    init(chatId: String?) {
        self.chatId = chatId
        _draft = SceneStorage(wrappedValue: "", "berean.chat.draft." + (chatId ?? "all"))
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        VStack(alignment: .leading, spacing: 16) {
                            if index == 0 || !Calendar.current.isDate(Date(timeIntervalSince1970: item.message.time / 1000),
                                                                      inSameDayAs: Date(timeIntervalSince1970: items[index - 1].message.time / 1000)) {
                                Text(Date(timeIntervalSince1970: item.message.time / 1000).formatted(date: .complete, time: .omitted))
                                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity).padding(.top, 8)
                            }
                            bubble(item.chat, item.message)
                                .background(highlighted == item.id ? Color.accentColor.opacity(0.14) : .clear, in: .rect(cornerRadius: 24))
                        }
                        .id(item.id)
                    }
                }
                .scrollTargetLayout()
                .padding(16)
                .frame(maxWidth: 760).frame(maxWidth: .infinity)
            }
            // A bound target survives the first lazy layout after the asynchronous load.
            // An imperative scrollTo can run before the message has a laid-out frame.
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .scrollPosition(id: $scrollTarget, anchor: .bottom)
            .overlay {
                if items.isEmpty {
                    ContentUnavailableView(search.isEmpty ? "No Messages" : "No Results", systemImage: "bubble.left.and.text.bubble.right",
                                           description: Text(search.isEmpty ? "Keep your thoughts and references on this device. No one else receives them." : "Try another word."))
                }
            }
            .onChange(of: items.last?.id) { previous, id in
                if previous == nil { scrollTarget = id }
                else { withAnimation(.smooth) { scrollTarget = id } }
            }
            .onChange(of: jumpTarget) { _, target in
                guard let target, items.contains(where: { $0.id == target }) else { return }
                jumpTarget = nil
                if reduceMotion { proxy.scrollTo(target, anchor: .center) }
                else { withAnimation(.smooth) { proxy.scrollTo(target, anchor: .center) } }
                withAnimation(.easeOut(duration: 0.2)) { highlighted = target }
                Task {
                    try? await Task.sleep(for: .seconds(1.6))
                    if highlighted == target { withAnimation(.easeOut(duration: 0.4)) { highlighted = nil } }
                }
            }
            .onChange(of: items.map(\.id)) { _, _ in
                // The original was hidden by a message search that has now been cleared.
                if let target = jumpTarget { jumpTarget = nil; DispatchQueue.main.async { jumpTarget = target } }
            }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            composer.padding(.horizontal, 16).padding(.vertical, 5)
        }
        .navigationTitle(title)
        #if os(iOS)
        .safeAreaInset(edge: .top, spacing: 0) {
            if showingSearch {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search messages", text: $search).textFieldStyle(.plain).focused($searchFocused)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                    Button("Close message search", systemImage: "xmark.circle.fill") {
                        showingSearch = false; search = ""; searchFocused = false
                    }
                    .labelStyle(.iconOnly).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16).frame(minHeight: 48)
                .glassEffectCompat(interactive: true)
                .padding(.horizontal, 16).padding(.vertical, 8)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Search messages", systemImage: "magnifyingglass") {
                    showingSearch = true; searchFocused = true
                }
            }
        }
        #else
        .searchable(text: $search, prompt: "Search messages")
        #endif
        .task(id: "\(app.chatsRevision)|\(search)") { reload() }
        .alert(messageErrorTitle, isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            Button("OK") { saveError = nil }
        } message: { Text(saveError ?? "Your message is still in the composer. Try again.") }
    }

    private var messageErrorTitle: String {
        if saveError?.hasPrefix("The message wasn’t deleted") == true { return "Message Couldn’t Be Deleted" }
        if saveError?.hasPrefix("Messages couldn’t be loaded") == true { return "Messages Couldn’t Be Loaded" }
        return "Message Couldn’t Be Saved"
    }

    private func reload() {
        guard let svc = app.chats else {
            saveError = "Messages couldn’t be loaded. The message library is unavailable."
            return
        }
        do {
            let loadedDestinations = try svc.all().filter { !$0.isUnfiled }
            let loadedTitle: String
            let loadedItems: [ChatsService.StreamItem]
            if let chatId {
                guard let conversation = try svc.chat(chatId) else {
                    items = []
                    title = "Conversation Unavailable"
                    saveError = "Messages couldn’t be loaded. This conversation is no longer available."
                    return
                }
                loadedTitle = conversation.title
                let needle = search.lowercased()
                loadedItems = conversation.messages.filter {
                    needle.isEmpty || $0.content.lowercased().contains(needle) || $0.preview.lowercased().contains(needle)
                }.map { .init(chat: conversation, message: $0) }
            } else {
                loadedTitle = "All Messages"
                loadedItems = try svc.stream(search: search)
            }
            destinations = loadedDestinations
            if destinationID != ChatsService.unfiledId && !destinations.contains(where: { $0.id == destinationID }) {
                destinationID = ChatsService.unfiledId
            }
            title = loadedTitle
            items = loadedItems
        } catch {
            // Retain the displayed conversation and destination on a transient
            // read failure instead of silently switching to All Messages.
            saveError = "Messages couldn’t be loaded. " + error.localizedDescription
        }
    }

    private func showOriginal(_ address: ChatsService.MessageAddress) {
        if !items.contains(where: { $0.id == address }), !search.isEmpty { search = "" }
        jumpTarget = address
    }

    @ViewBuilder private func bubble(_ chat: ChatsService.Chat, _ m: ChatsService.Message) -> some View {
        let note = m.kind == .note
        let mine = m.role == "user"
        VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
            if chatId == nil, !chat.isUnfiled {
                Text(chat.title).font(.caption2).foregroundStyle(.secondary)
            }
            if let parentId = m.inReplyTo {
                let parent = chat.messages.first { $0.id == parentId }
                let quote = Label(parent.map { String($0.displayPreview.prefix(80)) } ?? "Original message deleted", systemImage: "arrowshape.turn.up.left")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                if let parent {
                    // Like the original quote button: show the message this replies to.
                    Button { showOriginal(ChatsService.MessageAddress(chatID: chat.id, messageID: parent.id)) } label: { quote }
                        .buttonStyle(.plain).clickableCursor()
                        .help("Show the original message")
                        .accessibilityLabel("Replying to: \(String(parent.displayPreview.prefix(80)))")
                        .accessibilityHint("Shows the original message")
                } else {
                    quote
                }
            }
            if editing?.id == ChatsService.MessageAddress(chatID: chat.id, messageID: m.id) {
                #if os(macOS)
                MessageComposer(text: $editText.readableStudyLinks, focused: $editingFocused) { saveEdit(chat) }
                    .padding(.horizontal, 8).background(.quaternary, in: .rect(cornerRadius: 10))
                #else
                TextField("Local message", text: $editText.readableStudyLinks, axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(1...8)
                #endif
                HStack {
                    Button("Cancel") { editing = nil }
                    Button("Save") { saveEdit(chat) }.buttonStyle(.borderedProminent)
                }.controlSize(.small)
            } else {
                MarkdownText(ChatReferenceLinks.markdown(m.content.isEmpty ? m.preview : m.content, hermas: app.hermasEdition), expands: false)
                    .font(.body).textSelection(.enabled)
                    .environment(\.openURL, messageLinkAction)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .foregroundStyle(.primary)
                    .background(mine ? Color.accentColor.opacity(0.13) : Color.secondary.opacity(0.09), in: .rect(cornerRadius: 22))
                    .frame(maxWidth: 560, alignment: mine ? .trailing : .leading)
                    .accessibilitySortPriority(1)
            }
            if m.kind == .aiReply, let verses = m.raw["results"]?.arrayValue, !verses.isEmpty {
                // Verses the answer found (original results / visibleCount), as tappable references.
                let shown = verses.prefix(max(1, Int(m.raw["visibleCount"]?.numberValue ?? 6)))
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { _, r in
                        if let book = r["bookId"]?.stringValue?.string, let ch = r["chapter"]?.numberValue, let v = r["verse"]?.numberValue {
                            Button {
                                app.openBereanLink(.verse(bookId: book, chapter: Int(ch), verse: Int(v), textId: r["textId"]?.stringValue?.string))
                                revealMainDocument()
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(r["bookName"]?.stringValue?.string ?? book) \(Int(ch)):\(Int(v))").font(.caption.weight(.semibold)).foregroundStyle(.tint)
                                    Text(r["text"]?.stringValue?.string ?? "").font(.callout).foregroundStyle(.primary).lineLimit(3)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                #if os(macOS)
                                .modifier(MessageCitationHover())
                                #endif
                            }
                            .buttonStyle(.interactivePlain)
                        }
                    }
                }
                .padding(10)
                .background(Color.secondary.opacity(0.08), in: .rect(cornerRadius: 12))
                .frame(maxWidth: 560, alignment: .leading)
            }
            HStack(spacing: 6) {
                if !note { Text(m.kind == .aiReply ? "Saved answer" : "Saved question") }
                Text(Date(timeIntervalSince1970: m.time / 1000).formatted(date: .omitted, time: .shortened))
                if m.editedAt != nil { Text("Edited") }
            }
            .font(.caption2).foregroundStyle(.secondary)
            // Read who/when first, as one phrase, then the message (was three loose fragments after it).
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(messageMetaLabel(m, note: note))
            .accessibilitySortPriority(2)
        }
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        .accessibilityElement(children: .contain)
        .accessibilityActions {
            Button("Reply") { replyTo = .init(chat: chat, message: m); focusComposer() }
            Button("Copy") { Clipboard.copy(StudyMessageDraft.readable(m.content.isEmpty ? m.preview : m.content)) }
            if note { Button("Edit") { editText = m.content; editing = .init(chat: chat, message: m) } }
            Button("Delete") { deleteMessage(chat, m) }
        }
        .contextMenu {
            Button("Reply", systemImage: "arrowshape.turn.up.left") { replyTo = .init(chat: chat, message: m); focusComposer() }
            Button("Copy", systemImage: "doc.on.doc") { Clipboard.copy(StudyMessageDraft.readable(m.content.isEmpty ? m.preview : m.content)) }
            if note {
                Button("Edit", systemImage: "pencil") { editText = m.content; editing = .init(chat: chat, message: m) }
            }
            Divider()
            Button("Delete", systemImage: "trash", role: .destructive) { deleteMessage(chat, m) }
        }
    }

    private func messageMetaLabel(_ m: ChatsService.Message, note: Bool) -> String {
        let who = note ? "You" : (m.kind == .aiReply ? "Saved answer" : "Your saved question")
        let time = Date(timeIntervalSince1970: m.time / 1000).formatted(date: .omitted, time: .shortened)
        return [who, time, m.editedAt != nil ? "edited" : nil].compactMap { $0 }.joined(separator: ", ")
    }

    private var composerRowHeight: CGFloat {
        #if os(iOS)
        max(44, scaledComposerRowHeight)
        #else
        36
        #endif
    }

    private var destinationMenu: some View {
        let destination = destinations.first { $0.id == destinationID }
        let title = destination?.title ?? "Unfiled"
        return Menu {
            Picker("Conversation", selection: $destinationID) {
                Label("Unfiled", systemImage: "tray").tag(ChatsService.unfiledId)
                ForEach(destinations) { chat in
                    Text(chat.title).tag(chat.id)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: destination == nil ? "tray" : "bubble.left")
                    .foregroundStyle(.secondary)
                Text(title).lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .contentShape(.rect)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden)
        .accessibilityLabel("Message destination")
        .accessibilityValue(title)
        .help("Choose a local conversation")
    }

    private func focusComposer() {
        #if os(iOS)
        focusRequest &+= 1
        #else
        composerFocused = true
        #endif
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let replyTo {
                HStack {
                    Label("Replying to: \(String(replyTo.message.displayPreview.prefix(60)))", systemImage: "arrowshape.turn.up.left").font(.caption).lineLimit(1)
                    Spacer()
                    Button("Cancel Reply", systemImage: "xmark.circle.fill") { self.replyTo = nil }.labelStyle(.iconOnly).buttonStyle(.plain)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9).padding(.vertical, 5)
            } else if chatId == nil {
                destinationMenu
            }
            if let pending = app.studyMessageDraft?.pending(in: app.currentSessionId), let first = pending.first {
                StudyMessageOffer(passage: first, count: pending.count, workspace: app.currentSessionId) { passage in
                    draft = StudyMessageDraft.appending(passage, to: draft)
                    focusComposer()
                }
            }
            HStack(alignment: .bottom, spacing: 4) {
                composerInput
                    .frame(maxWidth: .infinity, minHeight: composerRowHeight)
                Button(action: send) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 27)).foregroundStyle(.tint)
                        .frame(width: min(composerRowHeight, 44), height: composerRowHeight)
                        .contentShape(.rect)
                }
                .buttonStyle(.interactivePlain)
                .accessibilityLabel("Save message on this device")
                .help("Save to this local conversation")
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                #if os(iOS)
                .keyboardShortcut(.return, modifiers: .command)
                #endif
            }
            .padding(.leading, 11)
            .background(.quaternary.opacity(0.45), in: .rect(cornerRadius: composerRowHeight / 2))
        }
        .padding(5)
        .modifier(ChatComposerSurface())
    }

    @ViewBuilder private var composerInput: some View {
        #if os(iOS)
        ChatMessageEditor(text: $draft.readableStudyLinks, focusRequest: focusRequest, minimumHeight: composerRowHeight)
            .overlay(alignment: .leading) {
                if draft.isEmpty {
                    Text("Local message").foregroundStyle(.tertiary)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .font(.body)
        #else
        MessageComposer(text: $draft.readableStudyLinks, focused: $composerFocused, submit: send)
            .overlay(alignment: .leading) {
                if draft.isEmpty { Text("Local message").foregroundStyle(.tertiary).allowsHitTesting(false).accessibilityHidden(true) }
            }
            .help("Return saves on this device. Shift-Return inserts a new line.")
        #endif
    }

    private var messageLinkAction: OpenURLAction {
        OpenURLAction { url in
            if let route = DeepLink.parse(url.absoluteString, hermas: app.hermasEdition) {
                app.openBereanLink(route)
                if case .chat = route { return .handled }
                revealMainDocument()
                return .handled
            }
            if let video = YouTubeLink.parse(url.absoluteString) {
                app.openYouTubeVideo(video.videoId, startMs: video.startMs)
                revealMainDocument()
                return .handled
            }
            // Match the original Chat renderer's external-link policy. Custom
            // and file schemes do not leave Chat through the system opener.
            return ["https", "http", "mailto"].contains(url.scheme?.lowercased() ?? "") ? .systemAction : .discarded
        }
    }

    private func revealMainDocument() {
        #if os(macOS)
        dismissWindow(id: "chat")
        #else
        app.chatShown = false
        #endif
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let svc = app.chats else { return }
        let target = replyTo?.id.chatID ?? chatId ?? destinationID
        do {
            try svc.upsert(chatId: target, messages: [svc.noteMessage(text, inReplyTo: replyTo?.id.messageID)])
            draft = ""; replyTo = nil
            reload()
        } catch {
            saveError = "Your message is still in the composer. " + error.localizedDescription
        }
    }

    /// Deleting used to ignore failures; now a failed delete says so and the message stays.
    private func deleteMessage(_ chat: ChatsService.Chat, _ m: ChatsService.Message) {
        guard let service = app.chats else {
            saveError = "The message wasn’t deleted. The message library is unavailable."
            return
        }
        do {
            try service.deleteMessage(chatId: chat.id, messageId: m.id)
            reload()
        } catch {
            saveError = "The message wasn’t deleted. " + error.localizedDescription
        }
    }

    private func saveEdit(_ chat: ChatsService.Chat) {
        guard let item = editing, item.chat.id == chat.id else { return }
        let text = editText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let service = app.chats else { return }
        do {
            try service.editMessage(chatId: item.id.chatID, messageId: item.id.messageID, text: text)
            editing = nil
            reload()
        } catch { saveError = "Your edit is still open. " + error.localizedDescription }
    }
}

#if os(macOS)
private struct MessageCitationHover: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovered = false

    func body(content: Content) -> some View {
        content
            .contentShape(.rect)
            .background(Color.accentColor.opacity(hovered && isEnabled ? 0.10 : 0), in: .rect(cornerRadius: 4))
            .onHover { hovered = $0 }
    }
}
#endif

/// A single quiet glass group, with an opaque accessibility fallback.
private struct ChatComposerSurface: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(.background, in: .rect(cornerRadius: 24))
                .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(.secondary.opacity(0.2)).allowsHitTesting(false) }
        } else if #available(macOS 26.0, iOS 26.0, *) {
            content.glassEffect(.regular, in: .rect(cornerRadius: 24))
        } else {
            content.background(.regularMaterial, in: .rect(cornerRadius: 24))
        }
    }
}

#if os(iOS)
/// A compact native message input. Smart punctuation must not rewrite Markdown
/// table separators or code while the user is composing a message.
private struct ChatMessageEditor: UIViewRepresentable {
    @Binding var text: String
    let focusRequest: UInt64
    let minimumHeight: CGFloat

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.font = .preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.textContainer.lineFragmentPadding = 0
        updateInsets(view)
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.accessibilityLabel = "Message"
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        updateInsets(view)
        let coordinator = context.coordinator
        let request = focusRequest
        let needsFocus = coordinator.handledRequest != request
        if view.text != text {
            view.text = text
            if needsFocus { view.selectedRange = NSRange(location: text.utf16.count, length: 0) }
            view.invalidateIntrinsicContentSize()
        }
        guard needsFocus else { return }
        coordinator.handledRequest = request
        // Inserting a passage removes the offer in this same update. Entering
        // UIKit's responder chain synchronously here can cycle SwiftUI's graph.
        // Reply and Insert each request focus once. Normal taps and keyboard
        // dismissal belong to UIKit and never write a second focus binding.
        DispatchQueue.main.async { [weak view, weak coordinator] in
            guard let view, let coordinator, view.delegate === coordinator,
                  coordinator.handledRequest == request, view.window?.isKeyWindow == true,
                  !view.isFirstResponder else { return }
            view.becomeFirstResponder()
        }
    }

    static func dismantleUIView(_ view: UITextView, coordinator: Coordinator) {
        view.delegate = nil
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let line = uiView.font?.lineHeight ?? 20
        let insets = uiView.textContainerInset.top + uiView.textContainerInset.bottom
        let height = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: width, height: min(ceil(8 * line + insets), max(minimumHeight, height)))
    }

    private func updateInsets(_ view: UITextView) {
        let line = view.font?.lineHeight ?? 20
        let inset = max(6, (minimumHeight - line) / 2)
        let insets = UIEdgeInsets(top: inset, left: 0, bottom: inset, right: 0)
        if view.textContainerInset != insets { view.textContainerInset = insets }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: ChatMessageEditor
        var handledRequest: UInt64
        init(_ parent: ChatMessageEditor) {
            self.parent = parent
            handledRequest = parent.focusRequest
        }
        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
            textView.invalidateIntrinsicContentSize()
        }
    }
}
#endif


private extension ChatsService.Message {
    /// A presentation-only excerpt. Keep the legacy service preview/title grammar
    /// and saved source intact, while hiding image payloads and link destinations.
    var displayPreview: String {
        let source = content.isEmpty ? preview : content
        let plain = MarkdownLiveSpans.plainText(source).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if !plain.isEmpty { return plain }
        if source.contains("![") && !NoteImages.find(in: source).isEmpty { return "Image" }
        return preview
    }
}

private extension Binding where Value == String {
    var readableStudyLinks: Binding<String> {
        Binding(get: { StudyMessageDraft.readable(wrappedValue) },
                set: { wrappedValue = StudyMessageDraft.editing($0, previous: wrappedValue) })
    }
}

private struct StudyMessageOffer: View {
    @Environment(AppModel.self) private var app
    let passage: StudyToolsPassage
    let count: Int
    let workspace: String
    let insert: (StudyToolsPassage) -> Void

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(count == 1 ? "From Scripture" : "\(count) references waiting")
                    .font(.caption).foregroundStyle(.secondary)
                Text(passage.label).font(.subheadline.weight(.medium)).lineLimit(2)
            }
            Spacer(minLength: 0)
            Button("Insert") { consume(adding: true) }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .accessibilityHint("Append to this draft without saving the message")
            Button("Discard reference", systemImage: "xmark.circle.fill") { consume(adding: false) }
                .labelStyle(.iconOnly).buttonStyle(.interactivePlain).foregroundStyle(.secondary)
                .help("Discard this reference")
                #if os(iOS)
                .frame(width: 44, height: 44)
                #endif
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(Color.accentColor.opacity(0.075), in: .rect(cornerRadius: 16))
    }

    private func consume(adding: Bool) {
        guard app.currentSessionId == workspace,
              app.studyMessageDraft?.pending(in: workspace).first == passage else { return }
        if adding { insert(passage) }
        app.studyMessageDraft?.remove(passage, in: workspace)
    }
}

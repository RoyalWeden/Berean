import SwiftUI
#if os(macOS)
import AppKit
#endif

struct OnboardingView: View {
    var body: some View { GettingStartedGuide(opensChecklist: false) }
}

struct GettingStartedGuide: View {
    @Environment(AppModel.self) private var app
    let opensChecklist: Bool
    @State private var showsChecklist: Bool
    @State private var firstVisit = false
    @State private var finishing = false

    init(opensChecklist: Bool) {
        self.opensChecklist = opensChecklist
        _showsChecklist = State(initialValue: opensChecklist)
    }

    var body: some View {
        NavigationStack {
            Group {
                if showsChecklist {
                    GettingStartedTasks { showsChecklist = false }
                } else {
                    StartingTasks(firstVisit: firstVisit, onFinish: finish) { showsChecklist = true }
                }
            }
            .disabled(finishing)
            .navigationTitle(showsChecklist ? "Getting Started" : "")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(firstVisit ? "Skip for Now" : "Done", action: finish)
                        .keyboardShortcut(.cancelAction)
                        .accessibilityHint("Return to the current tab. You can resume from Getting Started.")
                        .accessibilityIdentifier("getting-started-dismiss")
                }
            }
            .navigationDestination(for: SetupDestination.self) { destination in
                switch destination {
                case .preferences: ReadingPreferences()
                case .texts: StartingTextPicker()
                }
            }
        }
        .onAppear {
            firstVisit = !opensChecklist && app.settingValue("onboardingCompleted")?.boolValue != true
        }
        #if os(macOS)
        .frame(width: 510, height: 530)
        .background(GuideWindowHost().frame(width: 0, height: 0))
        #endif
    }

    private func finish() {
        guard !finishing else { return }
        finishing = true
        if opensChecklist { app.gettingStartedShown = false }
        else { app.completeOnboarding() }
    }
}

private enum SetupDestination: Hashable { case preferences, texts }

private struct StartingTasks: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    let firstVisit: Bool
    let onFinish: () -> Void
    let showChecklist: () -> Void
    @State private var checkedText: String?
    @State private var passage: ResolvedPassage?
    @State private var issue: String?
    @State private var running = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 19) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(firstVisit ? "Welcome to Berean" : "Getting Started")
                        .font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Text("Choose a starting point. Each opens in your current tab.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                if let issue {
                    Label(issue, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                }
                VStack(spacing: 0) {
                    reading
                    Divider().padding(.leading, 54)
                    Button { run(.search) } label: {
                        guideRow("magnifyingglass", "Search for “\(GettingStartedPlan.sampleQuery)”",
                                 "See matching verses across all texts.")
                    }
                    .accessibilityIdentifier("getting-started-search")
                    Divider().padding(.leading, 54)
                    if app.notes != nil {
                        Button { run(.note) } label: {
                            guideRow("square.and.pencil", "Write a note", "Open a new, blank note.")
                        }
                        .accessibilityIdentifier("getting-started-note")
                    } else {
                        guideRow("note.text", "Notes unavailable", "Reopen Berean to retry opening the library.", actionable: false)
                    }
                }
                .background(.quaternary.opacity(0.45), in: .rect(cornerRadius: 18))
                VStack(spacing: 0) {
                    NavigationLink(value: SetupDestination.preferences) {
                        guideRow("textformat.size", "Text and appearance", textInfo(app.defaultText).name)
                    }
                    .accessibilityIdentifier("getting-started-options")
                    Button(action: showChecklist) {
                        guideRow("checklist", "Full checklist", "Explore more tools at your own pace.")
                    }
                    .accessibilityIdentifier("getting-started-checklist")
                }
                #if os(macOS)
                Text("To resume, choose Getting Started in the Help menu.")
                    .font(.callout).foregroundStyle(.secondary)
                #else
                Text("Resume anytime from More → Study Tools → Getting Started.")
                    .font(.callout).foregroundStyle(.secondary)
                #endif
            }
            .buttonStyle(.interactivePlain)
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .frame(maxWidth: 550, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .task(id: Lookup(text: app.defaultText, lastChecked: checkedText)) {
            let text = app.defaultText
            guard checkedText != text else { return }
            let first = await GettingStartedPlan.firstPassage(in: text, bible: app.bible)
            guard !Task.isCancelled, app.defaultText == text else { return }
            passage = first
            checkedText = text
        }
    }

    private struct Lookup: Equatable { let text: String; let lastChecked: String? }

    @ViewBuilder private var reading: some View {
        let edition = textInfo(app.defaultText).name
        if checkedText != app.defaultText {
            guideRow("book", "Finding your first chapter…", edition, actionable: false)
        } else if let passage {
            Button { run(.read(passage)) } label: {
                guideRow("book", "Read \(passage.label)", "\(edition) · Choose any book from the chapter title.")
            }
            .accessibilityIdentifier("getting-started-read")
        } else if GettingStartedPlan.supportsReading(app.defaultText) {
            Button { checkedText = nil } label: {
                guideRow("arrow.clockwise", "Retry \(edition)", "No chapter was found. You can also choose another text below.")
            }
            .accessibilityIdentifier("getting-started-retry")
        } else {
            NavigationLink(value: SetupDestination.texts) {
                guideRow("book", "Choose a starting text", "\(edition) isn’t available on this device.")
            }
        }
    }

    @ViewBuilder private func guideRow(_ symbol: String, _ title: String, _ subtitle: String, actionable: Bool = true) -> some View {
        let row = HStack(spacing: 12) {
            if !typeSize.isAccessibilitySize {
                Image(systemName: symbol).font(.title3).foregroundStyle(.tint)
                    .frame(width: 25).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(subtitle).font(.callout).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if actionable {
                Image(systemName: "chevron.forward").font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
        .contentShape(.rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        #if os(macOS)
        if actionable { row.optionHover() } else { row }
        #else
        row
        #endif
    }

    private func run(_ action: GettingStartedPlan.Action) {
        guard !running else { return }
        running = true
        if let error = app.performStartingTask(action) {
            issue = error
            running = false
        } else { onFinish() }
    }
}

private struct ReadingPreferences: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Form {
            Section {
                NavigationLink(value: SetupDestination.texts) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Default text").font(.headline)
                        Text(textInfo(app.defaultText).name).foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44)
                }
            } footer: {
                Text("Choose a starting text for Scripture. You can switch texts in the passage picker at any time.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section("Appearance") {
                appearance("system", "System", "circle.lefthalf.filled")
                appearance("light", "Light", "sun.max")
                appearance("dark", "Dark", "moon")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Text and Appearance")
    }

    private func appearance(_ id: String, _ label: String, _ icon: String) -> some View {
        choiceRow(label, symbol: icon, selected: app.theme == id) {
            if app.theme != id { app.theme = id }
        }
    }
}

private struct StartingTextPicker: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        let texts = GettingStartedPlan.choices(current: app.defaultText, matching: query)
        List {
            if texts.isEmpty {
                ContentUnavailableView {
                    Label("No matching texts", systemImage: "magnifyingglass")
                } actions: {
                    Button("Clear Search") { query = "" }
                }
            }
            let sections = texts.reduce(into: [String]()) { keys, text in
                if !keys.contains(text.section) { keys.append(text.section) }
            }
            ForEach(sections, id: \.self) { section in
                let choices = texts.filter { $0.section == section }
                if !choices.isEmpty {
                    Section(section) {
                        ForEach(choices) { text in
                            choiceRow(text.name, selected: app.defaultText == text.id) {
                                if app.defaultText != text.id { app.defaultText = text.id }
                                dismiss()
                            }
                            .accessibilityIdentifier("getting-started-text-" + text.id)
                        }
                    }
                }
            }
        }
        .navigationTitle("Default Text")
        .searchable(text: $query, prompt: "Find a text")
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively)
        #endif
    }
}

@MainActor @ViewBuilder private func choiceRow(_ title: String, symbol: String? = nil, selected: Bool,
                                             action: @escaping () -> Void) -> some View {
    Button(action: action) {
        HStack(spacing: 12) {
            if let symbol { Image(systemName: symbol).frame(width: 22).accessibilityHidden(true) }
            Text(title).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if selected { Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityHidden(true) }
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(.rect)
    }
    .buttonStyle(.interactivePlain)
    #if os(macOS)
    .optionHover()
    #endif
    .accessibilityAddTraits(selected ? .isSelected : [])
}

#if os(macOS)
/// Settings is a separate window. Raise the guide's actual parent when the
/// sheet attaches, so AppKit returns focus to that study when the sheet ends.
private struct GuideWindowHost: NSViewRepresentable {
    final class Host: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            DispatchQueue.main.async { [weak self] in
                guard NSApp.isActive, let sheet = self?.window, let parent = sheet.sheetParent,
                      parent.attachedSheet === sheet, NSApp.keyWindow !== sheet else { return }
                parent.orderFront(nil)
                sheet.makeKeyAndOrderFront(nil)
            }
        }
    }
    func makeNSView(context: Context) -> Host { Host() }
    func updateNSView(_ view: Host, context: Context) {}
}
#endif

// Appended to IOSRootView.swift in the disposable simulator target only.
// A pair must mount exactly one real document, even when switching editors.
#if DEBUG && targetEnvironment(simulator)
import SwiftUI
import UIKit

struct StudyPhonePaneProbe: UIViewRepresentable {
    final class Marker: UIView {
        var tab = ""
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
    }

    let tab: String
    func makeUIView(context: Context) -> Marker { Marker() }
    func updateUIView(_ view: Marker, context: Context) { view.tab = tab }

    static func mounted(in window: UIWindow) -> [String] {
        var remaining = window.subviews
        var ids: [String] = []
        while let view = remaining.popLast() {
            guard !view.isHidden, view.alpha > 0 else { continue }
            if let marker = view as? Marker, marker.window === window, !marker.bounds.isEmpty,
               window.bounds.intersects(marker.convert(marker.bounds, to: window)) {
                ids.append(marker.tab)
            }
            remaining.append(contentsOf: view.subviews)
        }
        return ids
    }

    static func diagnostics(in window: UIWindow) -> String {
        var remaining = window.subviews
        var labels: [String] = []
        var count = 0
        while let view = remaining.popLast() {
            count += 1
            if let marker = view as? Marker {
                labels.append("\(marker.tab) \(marker.convert(marker.bounds, to: window)) hidden=\(marker.isHidden) alpha=\(marker.alpha)")
            }
            if let text = view as? UITextView, let reader = text.delegate as? IOSChapterTextView.Coordinator {
                labels.append("reader \(reader.passageId ?? "-")")
            }
            remaining.append(contentsOf: view.subviews)
        }
        return "\(count) views, \(labels)"
    }
}

extension IOSRootView {
    @MainActor func runStudyPairs(log: @MainActor (String) -> Void) async {
        StudyNavigationDebugHost.requireSimulator()
        guard ProcessInfo.processInfo.arguments.contains("--pairs-74"),
              let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first
        else { log("FAIL missing QA window"); return }
        app.completeOnboarding()
        let initial = app.currentSessionId
        guard app.newSession(named: "Phone pair testing"), app.currentSessionId != initial else {
            log("FAIL creating temporary workspace")
            return
        }
        let workspace = app.currentSessionId
        let gate = UUID()
        defer {
            app.paneDeparture[gate] = nil
            paired = nil
            app.switchSession(initial)
            if app.currentSessionId == initial { app.deleteSession(workspace) }
        }
        guard let documents = StudyPaneDocuments.make(app, log: log) else { return }
        let order = app.orderedTabs.map(\.id)
        func verify(_ active: String, expected: [String]) async -> Bool {
            for _ in 0..<50 {
                try? await Task.sleep(for: .milliseconds(35))
                guard !Task.isCancelled, app.currentSessionId == workspace, app.activeTab?.id == active,
                      app.orderedTabs.map(\.id) == order else { return false }
                let state = livePair
                let focused = state?.layout.focusedPaneID
                let panes = state?.layout.panes ?? []
                if panes.map(\.tabID) == expected,
                   expected.isEmpty || panes.first(where: { $0.id == focused })?.tabID == active,
                   StudyPhonePaneProbe.mounted(in: window) == [active] { return true }
            }
            log("Expected \(expected), focused \(active), mounted \(StudyPhonePaneProbe.mounted(in: window))")
            log(StudyPhonePaneProbe.diagnostics(in: window))
            return false
        }

        var count = 0
        for source in documents {
            for target in documents where source.id != target.id {
                let name = "\(source.name) → \(target.name)"
                paired = nil
                guard app.requestTab(source.id), await verify(source.id, expected: []),
                      let other = app.findTab(target.id) else { log("FAIL start \(name)"); return }
                if count == 0 {
                    app.paneDeparture[gate] = { false }
                    pair(other)
                    guard livePair == nil, app.activeTab?.id == source.id else {
                        log("FAIL blocked departure")
                        return
                    }
                    app.paneDeparture[gate] = nil
                }
                pair(other)
                let ids = [source.id, target.id]
                guard await verify(target.id, expected: ids) else { log("FAIL pairing \(name)"); return }
                if count == 0 {
                    app.paneDeparture[gate] = { false }
                    focusPair(source.id)
                    guard app.activeTab?.id == target.id else { log("FAIL blocked side switch"); return }
                    app.paneDeparture[gate] = nil
                }
                focusPair(source.id)
                guard await verify(source.id, expected: ids) else { log("FAIL return \(name)"); return }
                focusPair(target.id)
                guard await verify(target.id, expected: ids) else { log("FAIL reselect \(name)"); return }
                unpairTabs()
                guard await verify(target.id, expected: []) else { log("FAIL unpair \(name)"); return }
                count += 1
            }
            log("PASS \(source.name) · \(count) pairs")
        }
        log("PAIRS \(count) ordered pairs · \(documents.count) documents · single live host · blocked departures")
    }
}
#endif

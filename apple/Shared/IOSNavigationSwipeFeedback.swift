#if os(iOS)
import SwiftUI
import UIKit

/// Preserve total finger travel across UIKit's recognition transition. Fast
/// coalesced input can reset UIPan's translation at .began/.ended; raw touch
/// locations still include the distance that made the recognizer begin.
final class NavigationPanGestureRecognizer: UIPanGestureRecognizer {
    private var origin: CGPoint?
    private var latest: CGPoint?

    static func travel(of pan: UIPanGestureRecognizer) -> CGPoint {
        if let tracked = pan as? NavigationPanGestureRecognizer,
           let origin = tracked.origin, let latest = tracked.latest {
            return CGPoint(x: latest.x - origin.x, y: latest.y - origin.y)
        }
        return pan.translation(in: pan.view?.window)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch = touches.first {
            let point = touch.location(in: view?.window)
            origin = point
            latest = point
        }
        super.touchesBegan(touches, with: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch = touches.first { latest = touch.location(in: view?.window) }
        super.touchesMoved(touches, with: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch = touches.first { latest = touch.location(in: view?.window) }
        super.touchesEnded(touches, with: event)
        // Keep the final sample through action dispatch/reset. The next touch
        // replaces both points; no travel can leak into the next gesture.
    }
}

/// Explicit simulator-only diagnostics. Aggregate recognizer reasons, never
/// reading/note content; write only at touch/recognizer completion, not per frame.
@MainActor
enum IOSNavigationGestureDiagnostics {
    #if DEBUG && targetEnvironment(simulator)
    private static var enabled: Bool {
        Bundle.main.bundleIdentifier == "com.berean.native.ios.dev"
            && ProcessInfo.processInfo.arguments.contains("--qa-navigation-gestures")
    }
    private static var counts: [String: Int] = [:]
    private static var measurements: [String: Double] = [:]
    #endif

    static func mark(_ reason: String) {
        #if DEBUG && targetEnvironment(simulator)
        guard enabled, counts.count < 64 || counts[reason] != nil else { return }
        counts[reason, default: 0] += 1
        #endif
    }

    static func measure(_ key: String, _ value: CGFloat) {
        #if DEBUG && targetEnvironment(simulator)
        guard enabled, value.isFinite, measurements.count < 32 || measurements[key] != nil else { return }
        measurements[key] = Double(value)
        #endif
    }

    static func flush() {
        #if DEBUG && targetEnvironment(simulator)
        guard enabled,
              let data = try? JSONSerialization.data(withJSONObject: ["counts": counts, "measurements": measurements],
                  options: [.sortedKeys]) else { return }
        try? data.write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("berean-navigation-gestures.json"), options: .atomic)
        #endif
    }
}

struct IOSNavigationSwipeFeedback: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let progress: CGFloat
    let title: String
    let symbol: String
    let leading: Bool

    var body: some View {
        glassCue
            .frame(maxWidth: 264)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: leading ? .leading : .trailing)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var glassCue: some View {
        if reduceTransparency {
            cue.background(Color(uiColor: .systemBackground), in: .rect(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.18)) }
        } else if #available(iOS 26.0, *) {
            cue.glassEffect(.regular, in: .rect(cornerRadius: 18))
        } else {
            cue.background(.regularMaterial, in: .rect(cornerRadius: 18))
        }
    }

    private var cue: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(title, systemImage: symbol)
                .font(.callout.weight(.semibold))
            ProgressView(value: progress)
            Text(progress >= 1 ? "Release to open" : "Swipe further · release to cancel")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
#endif

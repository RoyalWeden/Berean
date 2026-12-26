#if os(iOS)
import SwiftUI
import UIKit

/// SwiftUI can keep a completion pending after the card has reached its
/// destination. Bound that wait without committing a visit twice. Callers
/// still check the visit token, so replacement drags invalidate old work.
@MainActor
func settleNavigationCard(duration: Double, reduceMotion: Bool, changes: () -> Void,
                          completion: @escaping () -> Void) {
    if reduceMotion {
        changes()
        completion()
        return
    }

    var pending: (() -> Void)? = completion
    func finish() {
        let action = pending
        pending = nil
        action?()
    }
    withAnimation(.smooth(duration: duration), completionCriteria: .logicallyComplete, changes) {
        finish()
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.05) { finish() }
}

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
    private static var heldHistoryPreview = false
    #endif

    /// One-shot Simulator visual check; never enabled in an installed phone/release build.
    static func holdHistoryPreviewForQA() -> Bool {
        #if DEBUG && targetEnvironment(simulator)
        guard enabled, !heldHistoryPreview,
              ProcessInfo.processInfo.arguments.contains("--qa-history-preview-hold") else { return false }
        heldHistoryPreview = true
        mark("history-preview-held")
        flush()
        return true
        #else
        return false
        #endif
    }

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

/// Keep continuous gesture updates local to the overlay. The current reader
/// stays mounted and owns its gesture, selection and reading position.
@MainActor @Observable final class ChapterSwipeDeck {
    struct Page {
        let title: String
        let lines: [Line]
        let style: ReaderStyle
        let background: Color
    }
    struct Line: Identifiable {
        let id: Int
        let label: String
        let body: String
    }
    /// The preview may retract before a cold chapter finishes loading. Carry
    /// just this frame through the read, never the view or a second snapshot.
    struct SourceFrame {
        let image: UIImage
        let visit: NavigationGestureVisit
        let position: ScriptureReadingPosition
    }
    @ObservationIgnored private(set) var sourceFrame: SourceFrame?
    @ObservationIgnored private(set) var historySource: UIImage?

    // Only the step that began this gesture may reuse its pixels. An ordinary
    // navigation while a card is retracting must not inherit its snapshot.
    func withHistorySource(_ frame: SourceFrame?, for visit: NavigationGestureVisit,
                           position: ScriptureReadingPosition?, perform: () -> Void) {
        guard let frame, frame.visit == visit, frame.position == position else { perform(); return }
        historySource = frame.image
        defer { historySource = nil }
        perform()
    }
    private(set) var page: Page?
    private(set) var cue: NavigationSwipeProgress?
    private(set) var completing = false
    private var visit = UUID()
    @ObservationIgnored var arrival: ChapterSwipeArrival?
    @ObservationIgnored private var began = 0.0
    private var retracting = false
    private var load: Task<Void, Never>?
    @ObservationIgnored private var afterLoad: (() -> Void)?

    // After a memory warning the neighbor can be cold even though the
    // displayed chapter is still mounted. Don't require another finger move.
    func loadIfEmpty(_ fetch: @escaping @MainActor () async -> Page?) {
        guard page?.lines.isEmpty == true, load == nil else { return }
        let token = visit
        load = Task { [weak self] in
            let result = await fetch()
            guard !Task.isCancelled, let self, self.visit == token, !self.retracting else { return }
            self.load = nil
            guard let result else { self.reset(); return }
            // A released gesture needs the actual reader, not a single frame
            // of imitation text before the reader replaces it.
            if let complete = self.afterLoad {
                self.afterLoad = nil
                complete()
            } else {
                self.page = result
            }
        }
    }

    private func invalidate() {
        visit = UUID()
        load?.cancel()
        load = nil
        afterLoad = nil
    }

    func update(_ next: NavigationSwipeProgress, capture: () -> SourceFrame?, page makePage: () -> Page) {
        guard !completing else { return }
        if cue == nil { sourceFrame = capture() }
        if cue?.direction != next.direction || retracting {
            invalidate()
            retracting = false
            completing = false
            page = makePage()
            began = CACurrentMediaTime()
        }
        cue = next
    }

    func reset() {
        invalidate()
        retracting = false
        page = nil
        sourceFrame = nil
        cue = nil
        completing = false
    }

    func finish(commit: Bool, reduceMotion: Bool, isCurrent: @escaping (SourceFrame) -> Bool = { _ in false },
                action: @escaping () -> Void = {}) {
        guard !completing, let cue else { return }
        if commit, page?.lines.isEmpty == true, load != nil {
            // Keep the destination label over the readable source until the
            // coalesced read completes. Reset/background cancels just this intent.
            completing = true
            afterLoad = { [weak self] in
                guard let self else { return }
                if let frame = self.sourceFrame, isCurrent(frame) {
                    action()
                    self.reset()
                } else {
                    // Deceleration changed the page. Clear the overlay before
                    // its replacement snapshot, without reviving a stale swipe.
                    self.reset()
                    let token = self.visit
                    DispatchQueue.main.async {
                        DispatchQueue.main.async {
                            guard self.visit == token else { return }
                            action()
                        }
                    }
                }
            }
            return
        }
        guard !reduceMotion, HorizontalNavigationIntent.needsSettlement(began: began, ended: CACurrentMediaTime()) else {
            // The warm path records history synchronously. Reuse the source
            // captured at finger-down instead of drawing the entire window twice.
            if commit { action() }
            reset()
            return
        }
        let token = visit
        retracting = !commit
        let duration = HorizontalNavigationIntent.settleDuration(reveal: cue.reveal, commit: commit)
        settleNavigationCard(duration: duration, reduceMotion: reduceMotion) {
            self.completing = commit
            self.cue = NavigationSwipeProgress(direction: cue.direction, progress: commit ? 1 : 0)
        } completion: {
            guard self.visit == token else { return }
            guard commit else { self.reset(); return }
            action()
            // Keep the destination visible until the reader applies its new visit.
            // A rejected navigation must also clear, without cancelling a fresh drag.
            DispatchQueue.main.async {
                DispatchQueue.main.async {
                    if self.visit == token { self.reset() }
                }
            }
        }
    }
}

struct ChapterSwipeCard: View {
    let deck: ChapterSwipeDeck
    let bottomInset: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            if let cue = deck.cue, let page = deck.page {
                let fraction = cue.reveal
                ZStack {
                    if page.lines.isEmpty {
                        // Loading should never cover the source with a blank page.
                        HStack {
                            if cue.direction > 0 { Spacer() }
                            LinearGradient(colors: [.clear, .accentColor.opacity(0.14)],
                                           startPoint: cue.direction > 0 ? .leading : .trailing,
                                           endPoint: cue.direction > 0 ? .trailing : .leading)
                                .frame(width: min(54, proxy.size.width * fraction))
                            if cue.direction < 0 { Spacer() }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        Color.black.opacity(0.16 * fraction)
                        VStack(alignment: .leading, spacing: 14) {
                            // Reserve the same height as the floating label at every text size.
                            destinationLabel(page.title, cue).hidden()
                            GeometryReader { viewport in
                                VStack(alignment: .leading, spacing: 12) {
                                    ForEach(page.lines) { line in
                                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                                            if page.style.showVerseNumbers {
                                                Text(line.label).font(.caption2.weight(.semibold)).foregroundStyle(.tint)
                                            }
                                            Text(line.body).font(ScriptureFont.font(page.style.family, size: page.style.fontSize))
                                                .lineSpacing(page.style.lineSpacing).fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                }
                                .frame(width: viewport.size.width, alignment: .topLeading)
                            }
                            .clipped()
                            .mask {
                                LinearGradient(stops: [.init(color: .black, location: 0.89), .init(color: .clear, location: 1)],
                                               startPoint: .top, endPoint: .bottom)
                            }
                        }
                        .padding(.horizontal, 18).padding(.top, 20)
                        .padding(.bottom, ReaderFloatingControls.readerDockHeight + bottomInset)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                        .foregroundStyle(page.style.themeText.map { ReaderTheme.color($0) } ?? .primary)
                        .background(page.background)
                        .clipShape(.rect(cornerRadius: 20))
                        .shadow(color: .black.opacity(0.2), radius: 14)
                        .offset(x: reduceMotion ? 0 : CGFloat(cue.direction) * proxy.size.width * (1 - fraction))
                        .opacity(reduceMotion ? fraction : 1)
                    }
                }
                .overlay(alignment: .top) {
                    // The release threshold is much narrower than the chapter title.
                    // Keep the decision visible even when only a sliver is exposed.
                    destinationLabel(page.title, cue)
                        .glassEffectCompat(backingOpacity: 0.94)
                        .padding(.horizontal, 18).padding(.top, 20)
                        .opacity(min(1, fraction * 9))
                }
                .clipped()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func destinationLabel(_ title: String, _ cue: NavigationSwipeProgress) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().stroke(.secondary.opacity(0.22), lineWidth: 2)
                Circle().trim(from: 0, to: cue.progress)
                    .stroke(.tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: cue.ready || deck.completing ? "checkmark" : cue.direction < 0 ? "arrow.left" : "arrow.right")
                    .font(.caption.weight(.semibold)).foregroundStyle(.tint)
            }
            .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline).lineLimit(2).truncationMode(.middle)
                // Reserve both translations so arming never changes the capsule width.
                ZStack(alignment: .leading) {
                    Text("Release to open").opacity(cue.ready && !deck.completing ? 1 : 0)
                    Text("Release to cancel").opacity(!cue.ready && !deck.completing ? 1 : 0)
                    Text("Opening…").opacity(deck.completing ? 1 : 0)
                }
                .font(.caption).foregroundStyle(.primary.opacity(0.78))
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 9)
    }
}

/// Captures only this scene's rendered root view. No library write, background rendering,
/// speculative navigation, or second live editor is involved in a history preview.
@MainActor
final class IOSHistorySnapshotController {
    let id = UUID()
    weak var anchor: UIView?
    private(set) var renderedGeneration: UInt64?
    var frozenOutgoing: UIImage?
    var presentedSource: UIImage?

    func didDisplay(_ generation: UInt64) {
        // A sheet may disappear in the same run-loop turn as its source.
        // Its undimmed preview belongs to exactly one visit.
        if renderedGeneration != generation { presentedSource = nil }
        renderedGeneration = generation
    }

    func capture() -> UIImage? {
        guard let window = anchor?.window, !window.isHidden,
              window.windowScene?.activationState == .foregroundActive,
              let root = window.rootViewController?.view,
              root.bounds.width > 0, root.bounds.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.preferredRange = .standard
        format.scale = HorizontalNavigationIntent.snapshotScale(size: root.bounds.size, screenScale: window.screen.scale)
        format.opaque = true
        return UIGraphicsImageRenderer(bounds: root.bounds, format: format).image { context in
            UIColor.systemBackground.resolvedColor(with: root.traitCollection).setFill()
            context.fill(root.bounds)
            if !root.drawHierarchy(in: root.bounds, afterScreenUpdates: false) {
                root.layer.render(in: context.cgContext)
            }
        }
    }
}

struct IOSHistorySnapshotSource: UIViewRepresentable {
    let controller: IOSHistorySnapshotController
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        controller.anchor = view
        return view
    }
    func updateUIView(_ view: UIView, context: Context) { controller.anchor = view }
}

/// Only the moving card observes progress. A drag should not reconstruct the
/// navigation stack, reconfigure the recognizer or lay out the live reader
/// for every change of the finger position.
@MainActor @Observable
final class IOSHistorySwipePreview {
    let id = UUID()
    private let began = CACurrentMediaTime()
    let forward: Bool
    var progress: CGFloat
    let title: String
    let outgoing: UIImage?
    let destination: UIImage?

    init(forward: Bool, progress: CGFloat, title: String, outgoing: UIImage?, destination: UIImage?) {
        self.forward = forward
        self.progress = progress
        self.title = title
        self.outgoing = outgoing
        self.destination = destination
    }

    var needsSettlement: Bool {
        HorizontalNavigationIntent.needsSettlement(began: began, ended: CACurrentMediaTime())
    }
}

/// Interactive cards use the actual page image at the stored reading/search position.
/// Only the foreground image moves during a drag. The model remains on its source visit.
struct IOSHistoryPageTransition: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    let preview: IOSHistorySwipePreview

    var body: some View {
        let progress = preview.progress
        let direction: CGFloat = (preview.forward ? -1 : 1) * (layoutDirection == .rightToLeft ? -1 : 1)
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack {
                Color(uiColor: .systemBackground)
                page(preview.destination, size: geometry.size)
                    .offset(x: reduceMotion ? 0 : -direction * width * 0.22 * (1 - progress))
                    .overlay { Color.black.opacity(reduceMotion ? 0 : 0.12 * (1 - progress)) }
                page(preview.outgoing, size: geometry.size)
                    .clipShape(.rect(cornerRadius: !reduceMotion && progress > 0 ? 18 : 0))
                    .shadow(color: .black.opacity(reduceMotion ? 0 : 0.22), radius: reduceMotion ? 0 : 14, x: -direction * 4)
                    .offset(x: reduceMotion ? 0 : direction * width * progress)
                    .opacity(reduceMotion ? 1 - progress : 1)
            }
            .clipped()
        }
    }

    @ViewBuilder private func page(_ image: UIImage?, size: CGSize) -> some View {
        if let image {
            Image(uiImage: image).resizable()
                .scaledToFill().frame(width: size.width, height: size.height).clipped()
        } else {
            // A page that never rendered (or whose bounded image expired) has no honest screenshot.
            VStack(spacing: 12) {
                Image(systemName: "rectangle.on.rectangle").font(.largeTitle).foregroundStyle(.secondary)
                Text(preview.title).font(.headline).multilineTextAlignment(.center)
                Text("Page preview unavailable").font(.callout).foregroundStyle(.secondary)
            }
            .padding(24).frame(width: size.width, height: size.height)
            .background(Color(uiColor: .systemBackground))
        }
    }
}
#endif

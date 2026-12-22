import CoreGraphics

struct NavigationSwipeProgress: Equatable {
    let direction: Int
    let progress: CGFloat

    let reveal: CGFloat
    var ready: Bool { progress >= 1 }

    init(direction: Int, progress: CGFloat, reveal: CGFloat? = nil) {
        self.direction = direction
        self.progress = progress
        self.reveal = reveal ?? progress
    }
}

enum HorizontalNavigationIntent {
    // A dashed verse group is passive. Only text handles and zoom own the touch.
    static func permitsChapterNavigation(nativeSelectionLength: Int, isPinching: Bool) -> Bool {
        nativeSelectionLength == 0 && !isPinching
    }

    // Preview frames update the representable repeatedly. A stable selection
    // must survive those updates, but a second action invalidates the touch.
    static func invalidatesChapterTouch(newArrival: Bool, visitChanged: Bool,
                                        previousSelection: Set<Int>, selection: Set<Int>) -> Bool {
        newArrival || visitChanged || previousSelection != selection
    }

    /// UIKit can report zero velocity at recognition after a coalesced/slow
    /// move. Once travel is meaningful it is the stable direction signal.
    static func initialDirection(translation: CGPoint, velocity: CGPoint) -> Int? {
        guard translation.x.isFinite, translation.y.isFinite,
              velocity.x.isFinite, velocity.y.isFinite else { return nil }
        let vector = max(abs(translation.x), abs(translation.y)) >= 6 ? translation : velocity
        guard abs(vector.x) > 1.5 * abs(vector.y) else { return nil }
        return vector.x < 0 ? 1 : -1
    }

    static func progress(distance: CGFloat, width: CGFloat) -> CGFloat {
        guard distance.isFinite, width.isFinite, width > 0 else { return 0 }
        let threshold = min(120, max(72, width * 0.24))
        return min(1, max(0, distance / threshold))
    }

    // Keep following the finger through diagonal travel. Crossing the release
    // angle changes readiness, never the position of the entire page.
    static func preview(inward: CGFloat, width: CGFloat) -> CGFloat {
        guard inward.isFinite, width.isFinite, width > 0 else { return 0 }
        return min(1, max(0, inward / width))
    }

    static func chapterPreview(direction: Int, inward: CGFloat, vertical: CGFloat, width: CGFloat) -> NavigationSwipeProgress {
        let horizontal = inward >= 1.5 * abs(vertical)
        return .init(direction: direction,
                     progress: horizontal ? progress(distance: inward, width: width) : 0,
                     reveal: preview(inward: inward, width: width))
    }

    // UIKit can deliver recognition and release in one display pass. There's
    // no visible card to settle then. Waiting would consume the following flick.
    static func needsSettlement(began: Double, ended: Double) -> Bool {
        ended - began >= 1.0 / 60.0
    }

    // Short reversals and almost-finished drags need less settling time.
    static func settleDuration(reveal: CGFloat, commit: Bool) -> Double {
        let remaining = commit ? 1 - reveal : reveal
        return 0.075 + 0.115 * Double(min(1, max(0, remaining)))
    }

    // Limit transient decoded preview memory on big windows and landscape screens.
    static func snapshotScale(size: CGSize, screenScale: CGFloat) -> CGFloat {
        let area = size.width * size.height
        guard area.isFinite, area > 0 else { return 1 }
        return min(1.5, screenScale, (1_200_000 / area).squareRoot())
    }

    static func shouldCommit(inward: CGFloat, vertical: CGFloat, width: CGFloat) -> Bool {
        progress(distance: inward, width: width) >= 1 && inward >= 1.5 * abs(vertical)
    }
}

/// A page visit is distinct from its display title, and a return to the same
/// location after intervening navigation is still a new visit.
struct NavigationGestureVisit: Equatable {
    let workspaceID: String
    let tabID: String?
    let kind: String
    let location: String
    let generation: UInt64
    static let empty = Self(workspaceID: "", tabID: nil, kind: "", location: "", generation: 0)
}

struct NavigationGestureLease<Visit: Equatable> {
    private(set) var origin: Visit?
    mutating func begin(_ visit: Visit) { origin = visit }
    mutating func cancel() { origin = nil }
    /// Once invalidated, A→B→A cannot revive the original touch.
    @discardableResult mutating func validate(_ current: Visit) -> Bool {
        guard let origin, origin == current else { cancel(); return false }
        return true
    }
}

/// SwiftUI dismisses sheets asynchronously. Consume once, even if the user
/// changed documents and returned to the same tab before dismissal finished.
/// Take the closure before invoking it so a new presentation can queue work.
struct DeferredTabDestination {
    private var pending: (visit: NavigationGestureVisit, action: () -> Void)?

    @discardableResult
    mutating func enqueue(from tabID: String, visit: NavigationGestureVisit,
                          action: @escaping () -> Void) -> Bool {
        guard visit.tabID == tabID, pending == nil else { return false }
        pending = (visit, action)
        return true
    }

    mutating func take(at visit: NavigationGestureVisit) -> (() -> Void)? {
        defer { pending = nil }
        guard let pending, pending.visit == visit else { return nil }
        return pending.action
    }
}


/// A second finger-down can reach the outgoing UIKit view after the model
/// has already advanced. Authorize only the exact chapter step that just won.
struct ChapterSwipeArrival {
    let visit: NavigationGestureVisit
    let time: Double

    func accepts(_ current: NavigationGestureVisit, at now: Double) -> Bool {
        current == visit && now >= time && now - time <= 0.45
    }
}

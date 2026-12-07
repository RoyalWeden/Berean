import CoreGraphics

struct NavigationSwipeProgress: Equatable {
    let direction: Int
    let progress: CGFloat

    var ready: Bool { progress >= 1 }
}

enum HorizontalNavigationIntent {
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

    static func shouldCommit(inward: CGFloat, vertical: CGFloat, width: CGFloat) -> Bool {
        progress(distance: inward, width: width) >= 1 && inward >= 1.5 * abs(vertical)
    }
}

import CoreGraphics

struct NavigationSwipeProgress: Equatable {
    let direction: Int
    let progress: CGFloat

    var ready: Bool { progress >= 1 }
}

enum HorizontalNavigationIntent {
    static func progress(distance: CGFloat, width: CGFloat) -> CGFloat {
        guard distance.isFinite, width.isFinite, width > 0 else { return 0 }
        let threshold = min(120, max(72, width * 0.24))
        return min(1, max(0, distance / threshold))
    }

    static func shouldCommit(inward: CGFloat, vertical: CGFloat, width: CGFloat) -> Bool {
        progress(distance: inward, width: width) >= 1 && inward >= 1.5 * abs(vertical)
    }
}

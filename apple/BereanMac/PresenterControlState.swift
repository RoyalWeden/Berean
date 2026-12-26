import Foundation

/// A saved note may be presented during one explicit visit. Returning to the
/// same ID later must not silently grant permission to show a different draft.
struct PresenterNoteTarget: Equatable {
    let workspace: String
    let tab: String
    let visit: UInt64
    let note: String
}

struct PresenterSharedNote<Snapshot> {
    let id = UUID()
    let target: PresenterNoteTarget
    let snapshot: Snapshot

    func matches(_ current: PresenterNoteTarget?) -> Bool { target == current }
}

/// Timing applies only to consecutive, live viewport samples. A regular jump
/// across chapters or to an explicit location must still be placed immediately.
enum PresenterFollowTiming {
    static func duration(distance: CGFloat, viewport: CGFloat, approachingEnd: Bool) -> TimeInterval? {
        guard distance.isFinite, viewport.isFinite, viewport > 0 else { return nil }
        let screens = abs(distance) / viewport
        guard approachingEnd || screens <= 0.5 else { return nil }
        // A few points on a barely scrollable source can span an entire audience
        // page. Ease across that page instead of dropping out of the display
        // link at the ordinary half-screen jump threshold.
        let base = 1.0 / 24
        return approachingEnd ? min(0.26, base + max(0, Double(screens) - 0.08) * 0.16) : base
    }
}

/// An operator page request belongs to one mounted audience viewport, even
/// when several comparison columns render exactly the same chapter.
struct PresenterPageControl: Equatable {
    let viewport: UUID
    let canGoBack: Bool
    let canAdvance: Bool

    init?(viewport: UUID, offset: CGFloat, extent: CGFloat) {
        guard offset.isFinite, extent.isFinite, extent > 1 else { return nil }
        self.viewport = viewport
        canGoBack = offset > 1
        canAdvance = offset < extent - 1
    }

    struct Step: Equatable {
        let id = UUID()
        let viewport: UUID
        let forward: Bool

        func destination(in current: UUID, offset: CGFloat, extent: CGFloat, height: CGFloat) -> CGFloat? {
            guard current == viewport, offset.isFinite, extent.isFinite, height.isFinite,
                  extent > 1, height > 0 else { return nil }
            let current = min(extent, max(0, offset))
            let target = min(extent, max(0, current + (forward ? 1 : -1) * height * 0.85))
            return abs(target - current) > 1 ? target : nil
        }
    }
}

/// Blanking is temporary. When the source still points at the same passage,
/// preserve a page reached by the operator or by short-source wheel relay.
/// Resuming an explicit Hold always follows the study window again.
struct PresenterBlankReturn<Intent: Equatable> {
    private var suspended: Intent?

    mutating func keepsLocalPosition(from old: Intent?, to next: Intent?, local: Bool,
                                     held: Bool, visible: Bool) -> Bool {
        let previous = suspended
        suspended = local && !held && !visible ? old : nil
        return local && !held && visible && next != nil && next == previous
    }
}

enum PresenterPreviewLabel {
    /// Use displayed numbering for Psalm superscriptions and combined records.
    static func verses(first: ClosedRange<Int>, last: ClosedRange<Int>) -> String {
        let start = first.lowerBound, end = last.upperBound
        return start == end ? "v. \(start)" : "vv. \(start)–\(end)"
    }
}

/// A click on Blank leaves the pointer exactly over Show Screen. Wait for a
/// fresh approach before making those audience controls visible and clickable.
enum PresenterTrayPointer {
    case outside, inside, awaitingExit

    mutating func hover(_ active: Bool) {
        if !active { self = .outside }
        else if self == .outside { self = .inside }
    }

    mutating func blankChanged(_ blank: Bool) {
        guard self != .outside else { return }
        self = blank ? .awaitingExit : .inside
    }

    func revealsControls(quiet: Bool, introductory: Bool, focused: Bool, voiceOver: Bool) -> Bool {
        (introductory && !quiet) || self == .inside || focused || voiceOver
    }
}

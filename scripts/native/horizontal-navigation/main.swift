import CoreGraphics

// A gesture is a visible choice: short pulls, retracting, reverse travel and
// vertical scrolling must never silently commit navigation.
precondition(!HorizontalNavigationIntent.shouldCommit(inward: 90, vertical: 0, width: 390))
precondition(HorizontalNavigationIntent.shouldCommit(inward: 96, vertical: 5, width: 390))
precondition(!HorizontalNavigationIntent.shouldCommit(inward: 30, vertical: 0, width: 390))
precondition(!HorizontalNavigationIntent.shouldCommit(inward: -150, vertical: 0, width: 390))
precondition(!HorizontalNavigationIntent.shouldCommit(inward: 120, vertical: 100, width: 390))
precondition(HorizontalNavigationIntent.shouldCommit(inward: 120, vertical: 20, width: 900))
precondition(!HorizontalNavigationIntent.shouldCommit(inward: 71, vertical: 0, width: 200))
precondition(HorizontalNavigationIntent.progress(distance: 400, width: 390) == 1)
precondition(HorizontalNavigationIntent.progress(distance: -10, width: 390) == 0)
precondition(!HorizontalNavigationIntent.shouldCommit(inward: .infinity, vertical: 0, width: 390))
precondition(!HorizontalNavigationIntent.shouldCommit(inward: 120, vertical: .nan, width: 390))
precondition(!HorizontalNavigationIntent.shouldCommit(inward: 120, vertical: 0, width: 0))
print("Horizontal navigation passed: deliberate release, retract/reverse cancel, vertical rejection, size bounds and invalid input")

precondition(HorizontalNavigationIntent.initialDirection(translation: CGPoint(x: -40, y: 1), velocity: .zero) == 1)
precondition(HorizontalNavigationIntent.initialDirection(translation: CGPoint(x: 40, y: 1), velocity: .zero) == -1)
precondition(HorizontalNavigationIntent.initialDirection(translation: CGPoint(x: -40, y: 1), velocity: CGPoint(x: 12, y: 0)) == 1)
precondition(HorizontalNavigationIntent.initialDirection(translation: CGPoint(x: 1, y: 1), velocity: CGPoint(x: -90, y: 1)) == 1)
precondition(HorizontalNavigationIntent.initialDirection(translation: CGPoint(x: 1, y: 40), velocity: CGPoint(x: -90, y: 1)) == nil)
precondition(HorizontalNavigationIntent.initialDirection(translation: .zero, velocity: .zero) == nil)
precondition(HorizontalNavigationIntent.initialDirection(translation: CGPoint(x: CGFloat.nan, y: 0), velocity: CGPoint(x: -90, y: 1)) == nil)
print("Swipe direction passed: zero-velocity travel, stable direction, early velocity fallback and vertical/invalid rejection")

let visitA = NavigationGestureVisit(workspaceID: "study", tabID: "tab", kind: "note", location: "editor:one", generation: 1)
let visitB = NavigationGestureVisit(workspaceID: "study", tabID: "tab", kind: "note", location: "editor:two", generation: 2)
let revisitA = NavigationGestureVisit(workspaceID: "study", tabID: "tab", kind: "note", location: "editor:one", generation: 3)
var lease = NavigationGestureLease<NavigationGestureVisit>()
precondition(!lease.validate(visitA))
lease.begin(visitA)
precondition(lease.validate(visitA))
precondition(!lease.validate(visitB))
precondition(!lease.validate(visitA), "A→B→A must not revive a cancelled touch")
lease.begin(visitA)
precondition(!lease.validate(revisitA), "The same destination after a new visit is a new owner")
lease.begin(visitA)
lease.cancel()
precondition(!lease.validate(visitA))
let otherWorkspace = NavigationGestureVisit(workspaceID: "other", tabID: "tab", kind: "note", location: "editor:one", generation: 1)
lease.begin(visitA)
precondition(!lease.validate(otherWorkspace))
print("Navigation visit leases passed: exact owner, same-title destinations, irreversible invalidation, revisits and workspaces")

for length in [0, 1, 120] {
    for pinch in [true, false] {
        precondition(HorizontalNavigationIntent.permitsChapterNavigation(nativeSelectionLength: length,
            isPinching: pinch) == (length == 0 && !pinch))
    }
}
print("Chapter navigation passed: native text handles and pinch retain ownership")

let selections: [Set<Int>] = [[], [1], [1, 2], [1, 3]]
for start in selections {
    for end in selections {
        for arrival in [false, true] {
            for changed in [false, true] {
                let cancel = HorizontalNavigationIntent.invalidatesChapterTouch(newArrival: arrival,
                    visitChanged: changed, previousSelection: start, selection: end)
                precondition(cancel == (arrival || changed || start != end))
            }
        }
    }
}
print("64 chapter update cases passed: stable groups survive, changes and navigation cancel")

var deferred = DeferredTabDestination()
precondition(!deferred.enqueue(from: "wrong", visit: visitA) {})
precondition(!deferred.enqueue(from: "tab", visit: .empty) {})
precondition(deferred.enqueue(from: "tab", visit: visitA) {})
precondition(!deferred.enqueue(from: "tab", visit: visitA) {})
precondition(deferred.take(at: visitA) != nil)
precondition(deferred.take(at: visitA) == nil)
for changed in [visitB, revisitA, .empty,
                .init(workspaceID: "other", tabID: "tab", kind: "note", location: "editor:one", generation: 1),
                .init(workspaceID: "study", tabID: "tab", kind: "bible", location: "editor:one", generation: 1),
                .init(workspaceID: "study", tabID: "other", kind: "note", location: "editor:one", generation: 1)] {
    precondition(deferred.enqueue(from: "tab", visit: visitA) {})
    precondition(deferred.take(at: changed) == nil)
    precondition(deferred.take(at: visitA) == nil)
}
print("Deferred routes passed: single use, competing requests, tab, type, location, workspace and round-trip isolation")

// Reversing across the angle and commit thresholds should never teleport the card.
for width: CGFloat in [320, 390, 430, 768, 1024] {
    for direction in [-1, 1] {
        for x in stride(from: CGFloat(-8), through: width + 8, by: 1) {
            for y: CGFloat in [0, x * 0.66, x * 0.67, -x] {
                let card = HorizontalNavigationIntent.chapterPreview(direction: direction, inward: x, vertical: y, width: width)
                precondition(card.ready == HorizontalNavigationIntent.shouldCommit(inward: x, vertical: y, width: width))
                precondition(card.direction == direction)
                precondition(abs(card.reveal * width - min(width, max(0, x))) < 0.001)
            }
        }
    }
}
print("Chapter and history previews track finger travel across orientation and release thresholds")

for n in 0...100 {
    let fraction = CGFloat(n) / 100
    let settle = HorizontalNavigationIntent.settleDuration(reveal: fraction, commit: true)
    let cancel = HorizontalNavigationIntent.settleDuration(reveal: 1 - fraction, commit: false)
    precondition(abs(settle - cancel) < 0.0001 && (0.074...0.191).contains(settle))
}
for size in [CGSize(width:402,height:874), CGSize(width:1366,height:1024), CGSize(width:3840,height:2160)] {
    let scale = HorizontalNavigationIntent.snapshotScale(size: size, screenScale: 3)
    precondition(scale <= 1.5 && scale * scale * size.width * size.height <= 1_200_001)
    if size.width == 402 { precondition(scale == 1.5) }
}
print("Gesture settling symmetry and decoded image budgets passed")
precondition(!HorizontalNavigationIntent.needsSettlement(began: 1, ended: 1))
precondition(!HorizontalNavigationIntent.needsSettlement(began: 1, ended: 1.005))
precondition(HorizontalNavigationIntent.needsSettlement(began: 1, ended: 1.025))

let arrivalVisit = NavigationGestureVisit(workspaceID: "study", tabID: "reading", kind: "bible", location: "GEN|2", generation: 7)
let arrival = ChapterSwipeArrival(visit: arrivalVisit, time: 5)
precondition(arrival.accepts(arrivalVisit, at: 5))
precondition(arrival.accepts(arrivalVisit, at: 5.2))
precondition(!arrival.accepts(arrivalVisit, at: 4.99))
precondition(!arrival.accepts(arrivalVisit, at: 5.46))
for workspace in ["study", "other"] {
    for id in ["reading", "duplicate"] {
        for generation: UInt64 in [6, 7, 8] {
            for location in ["GEN|2", "GEN|3"] {
                let candidate = NavigationGestureVisit(workspaceID: workspace, tabID: id, kind: "bible", location: location, generation: generation)
                precondition(arrival.accepts(candidate, at: 5.05) == (candidate == arrivalVisit))
            }
        }
    }
}
print("Fresh chapter flicks require the exact recent workspace, tab, destination and visit")

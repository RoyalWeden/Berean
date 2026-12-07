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

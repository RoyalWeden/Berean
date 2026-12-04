// Pure geometry checks: compile with apple/Shared/ReaderVerse.swift.
import Foundation

func close(_ actual: CGFloat, _ expected: CGFloat, tolerance: CGFloat = 1 / 256) {
    precondition(abs(actual - expected) <= tolerance, "Expected \(expected), received \(actual)")
}

let audience = [
    1: CGRect(x: 0, y: 0, width: 300, height: 100),
    4: CGRect(x: 0, y: 120, width: 300, height: 120),
    9: CGRect(x: 0, y: 300, width: 300, height: 100)
]
let range = PresenterVisibleRange.measure(frames: audience,
    viewport: CGRect(x: 0, y: 50, width: 300, height: 275))!
precondition(range.first.verse == 1 && range.last.verse == 9)
close(range.first.fraction, 0.5)
close(range.last.fraction, 0.25)

// The source can wrap to completely different row heights and spacing.
let source = [1: CGRect(x: 20, y: 10, width: 600, height: 40),
              9: CGRect(x: 20, y: 400, width: 600, height: 80)]
let projected = range.projectedVerticalRange(in: source)!
close(projected.lowerBound, 30)
close(projected.upperBound, 420)
precondition(range.projectedVerticalRange(in: [1: source[1]!]) == nil,
             "Missing endpoint must not produce guessed native coverage")

// Lazy/stacked Compare can draw interior mounted rows without either endpoint.
let middle = CGRect(x: 30, y: 100, width: 250, height: 60)
precondition(range.portion(of: 4, in: middle) == middle)
precondition(range.portion(of: 10, in: middle) == nil)
let firstPart = range.portion(of: 1, in: source[1]!)!
close(firstPart.minY, 30); close(firstPart.height, 20)
let lastPart = range.portion(of: 9, in: source[9]!)!
close(lastPart.minY, 400); close(lastPart.height, 20)

let single = PresenterVisibleRange.measure(frames: audience,
    viewport: CGRect(x: 0, y: 20, width: 300, height: 40))!
precondition(single.first.verse == 1 && single.last.verse == 1)
close(single.portion(of: 1, in: audience[1]!)!.height, 40, tolerance: 100 / 128)
let whole = PresenterVisibleRange.measure(frames: audience,
    viewport: CGRect(x: 0, y: -100, width: 300, height: 600))!
precondition(whole.first.fraction == 0 && whole.last.fraction == 1)
precondition(PresenterVisibleRange.measure(frames: audience,
    viewport: CGRect(x: 0, y: 100, width: 300, height: 20)) == nil,
    "The gap between rows is not verse coverage")
precondition(PresenterVisibleRange.measure(frames: audience, viewport: .zero) == nil)
precondition(PresenterVisibleRange.measure(frames: [:], viewport: middle) == nil)
let invalid = PresenterVisibleRange(first: .init(verse: 1, fraction: .nan),
                                    last: .init(verse: 9, fraction: 1))
precondition(invalid.projectedVerticalRange(in: source) == nil)
precondition(invalid.portion(of: 1, in: source[1]!) == nil)
print("Presenter coverage passed: partial edges, independent wrapping, sparse verse IDs, lazy interiors, gaps and invalid geometry")

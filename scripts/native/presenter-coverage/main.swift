// Pure geometry checks: compile with apple/Shared/ReaderVerse.swift.
import Foundation

func close(_ actual: CGFloat, _ expected: CGFloat, tolerance: CGFloat = 1 / 256) {
    precondition(abs(actual - expected) <= tolerance, "Expected \(expected), received \(actual)")
}

// Observed top/bottom bounds for Compare with its floating controls.
for (content, container, bottom) in [(CGFloat(536), CGFloat(650), CGFloat(0)),
                                     (650, 650, 0), (9_994, 650, 9_344),
                                     (968, 568, 400), (19_492, 568, 18_924),
                                     (569.5, 568, 1.5), (.infinity, 568, 0), (500, 0, 0)] {
    close(ReaderScrollRange.extent(content: content, container: container), bottom)
}
print("Reader scroll extents passed: short, exact, long, fractional and incomplete viewports")

let ordinarySize = CGSize(width: 823, height: 540)
let four = presenterPaneFrames(in: ordinarySize, count: 4, minimumWidth: 260)
precondition(four == [CGRect(x: 8, y: 8, width: 399.5, height: 258),
                      CGRect(x: 415.5, y: 8, width: 399.5, height: 258),
                      CGRect(x: 8, y: 274, width: 399.5, height: 258),
                      CGRect(x: 415.5, y: 274, width: 399.5, height: 258)])
let three = presenterPaneFrames(in: ordinarySize, count: 3, minimumWidth: 260)
precondition(three.count == 3 && three.allSatisfy { $0.height == 524 && $0.minY == 8 })
let wrappedThree = presenterPaneFrames(in: CGSize(width: 800, height: 540), count: 3, minimumWidth: 260)
precondition(wrappedThree[0].minY == wrappedThree[1].minY && wrappedThree[2].minY > wrappedThree[1].maxY)
let two = presenterPaneFrames(in: ordinarySize, count: 2, minimumWidth: 260)
precondition(two.count == 2 && two.allSatisfy { $0.height == 524 && $0.minY == 8 })

// Four columns require four target widths, three gaps and two insets.
let justBelow = presenterPaneFrames(in: CGSize(width: 1079, height: 540), count: 4, minimumWidth: 260)
let atThreshold = presenterPaneFrames(in: CGSize(width: 1080, height: 540), count: 4, minimumWidth: 260)
precondition(justBelow[3].minY > justBelow[0].minY)
precondition(atThreshold.allSatisfy { $0.width == 260 && $0.height == 524 })
let largerText = presenterPaneFrames(in: CGSize(width: 1080, height: 540), count: 4, minimumWidth: 360)
precondition(largerText[2].minY > largerText[0].minY)

for size in [CGSize(width: 220, height: 390), CGSize(width: 11, height: 7)] {
    let bounds = CGRect(origin: .zero, size: size)
    let frames = presenterPaneFrames(in: size, count: 4, minimumWidth: 260)
    precondition(frames.count == 4 && frames.allSatisfy { bounds.contains($0) && !$0.isEmpty })
    for index in 1..<frames.count {
        precondition(frames[index].minX == frames[0].minX && frames[index].minY > frames[index - 1].maxY)
    }
}
precondition(presenterPaneFrames(in: ordinarySize, count: 0, minimumWidth: 260).isEmpty)
precondition(presenterPaneFrames(in: .zero, count: 4, minimumWidth: 260).isEmpty)
precondition(presenterPaneFrames(in: CGSize(width: CGFloat.infinity, height: 540), count: 4, minimumWidth: 260).isEmpty)
precondition(presenterPaneFrames(in: ordinarySize, count: 4, minimumWidth: .nan).isEmpty)
print("Presenter pane grid passed: row-major order, two to four panes, wrap thresholds and small or invalid geometry")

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


// Source gaps belong to the preceding verse; map through independently wrapped
// audience spans without freezing at the end of the source's text rectangle.
let gapFraction = PresenterFollowSpan.fraction(at: 110, start: 0, end: 120)
close(gapFraction, 11 / 12)
close(PresenterFollowSpan.offset(start: 10, span: 240, fraction: gapFraction), 230)
close(PresenterFollowSpan.offset(start: 10, span: 240,
    fraction: PresenterFollowSpan.fraction(at: 120, start: 0, end: 120)), 250)
close(PresenterFollowSpan.fraction(at: 500, start: 300, end: 400), 1)
close(PresenterFollowSpan.fraction(at: .nan, start: 0, end: 100), 0)
close(PresenterFollowSpan.offset(start: 10, span: 0, fraction: 0.5), 10)
close(PresenterFollowSpan.openingLead(offset: 2, readableHeight: 800), 2)
close(PresenterFollowSpan.openingLead(offset: 300, readableHeight: 800), 240)
print("Presenter follow spans passed: gap continuity, independent wrap, terminal clamp and opening ramp")

struct FollowRequest: Equatable {
    let column: String
    let verse: Int
}

var deferred = PresenterDeferredFollow<FollowRequest>()
let firstFollow = FollowRequest(column: "KJV", verse: 4)
let latestFollow = FollowRequest(column: "KJV", verse: 9)
precondition(deferred.take(ifCurrent: firstFollow, isUserScrolling: false) == nil,
             "A local scroll alone must keep its position")
deferred.intent = firstFollow
deferred.intent = latestFollow
precondition(deferred.take(ifCurrent: latestFollow, isUserScrolling: true) == nil)
precondition(deferred.take(ifCurrent: latestFollow, isUserScrolling: false) == latestFollow)
precondition(deferred.take(ifCurrent: latestFollow, isUserScrolling: false) == nil)
deferred.intent = latestFollow
precondition(deferred.take(ifCurrent: nil, isUserScrolling: false) == nil)
precondition(deferred.take(ifCurrent: latestFollow, isUserScrolling: false) == nil,
             "A request deferred before hiding or pausing cannot replay")
deferred.intent = latestFollow
precondition(deferred.take(ifCurrent: .init(column: "LXX", verse: 9), isUserScrolling: false) == nil,
             "The same verse from a replacement column cannot replay an old request")
print("Presenter deferred follow passed: latest request, local ownership, pause and source change")

// A short source must still control a larger audience without changing its
// own saved scroll position. Long sources retain normal semantic following.
precondition(PresenterRelativeScroll.canRelay(sourceHeight: 700, viewportHeight: 900))
precondition(PresenterRelativeScroll.canRelay(sourceHeight: 900.5, viewportHeight: 900))
precondition(!PresenterRelativeScroll.canRelay(sourceHeight: 902, viewportHeight: 900))
precondition(!PresenterRelativeScroll.canRelay(sourceHeight: .nan, viewportHeight: 900))
precondition(!PresenterRelativeScroll.canRelay(sourceHeight: 0, viewportHeight: 0))
close(PresenterRelativeScroll(delta: 12.5, unit: .points).distance(lineHeight: 20, pageHeight: 500), 12.5)
close(PresenterRelativeScroll(delta: -3, unit: .lines).distance(lineHeight: 20, pageHeight: 500), -60)
close(PresenterRelativeScroll(delta: 1, unit: .pages).distance(lineHeight: 20, pageHeight: 500), 500)
close(PresenterRelativeScroll(delta: .infinity, unit: .points).distance(lineHeight: 20, pageHeight: 500), 0)
print("Presenter relative scrolling passed: short-source eligibility, precise/line/page units, reverse and invalid input")

// A final pixel should not advance the audience by the unread part of a page.
// Check long and just-overflowing chapters and large differences in font size.
for extent: CGFloat in [12, 120, 800, 6000] {
    for audience: CGFloat in [0, 360, 4800, 18300] {
        var previous: CGFloat = 0
        for step in 0...2000 {
            let progress = CGFloat(step) / 2000
            let blend = PresenterFollowSpan.endBlend(offset: extent * progress, extent: extent, readableHeight: 720)
            let target = PresenterFollowSpan.destination(semantic: 0.65 * audience * progress, end: audience, blend: blend)
            precondition(target >= previous && target <= audience)
            if step == 2000 { precondition(target - previous < 0.01) }
            previous = target
        }
        close(previous, audience)
    }
}
close(PresenterFollowSpan.endBlend(offset: 10, extent: 0, readableHeight: 300), 0)
close(PresenterFollowSpan.endBlend(offset: 100, extent: 5000, readableHeight: 700), 0)
let sourceText = "In the beginning"
let selection = PresenterTextRange(source: sourceText, start: 3, end: 6)
let spaced = "In  the beginning"
precondition(selection.range(in: spaced).map { String(spaced[$0]) } == "the")
precondition(selection.range(in: sourceText).map { String(sourceText[$0]) } == "the")
precondition(selection.range(in: "In his beginning") == nil)
precondition(PresenterTextRange(source: "🕊️ love", start: 1, end: 4).range(in: "🕊️ love") == nil)
precondition(PresenterTextRange(source: "λόγος", start: 0, end: 5).range(in: "λόγος") != nil)
print("Presenter end blend and UTF-16 selection projection passed")

typealias Reveal = PresenterSelectionTarget
precondition(Reveal.verse(in: [1, 9], focus: 9)?.verse == 9)
precondition(Reveal.verse(in: [1, 9], focus: 1)?.verse == 1)
precondition(Reveal.verse(in: [1, 9], focus: 5)?.verse == 1)
precondition(Reveal.verse(in: [], focus: 9) == nil)
let initial = PresenterTextRange(source: "In the beginning", start: 3, end: 6)
let dragged = PresenterTextRange(source: "In the beginning", start: 3, end: 16)
let more = PresenterTextRange(source: "🕊️ love", start: 0, end: "🕊️ love".utf16.count)
let texts = [1: "In  the beginning", 9: "🕊️ love"]
func reveal(_ old: [Int: PresenterTextRange], _ next: [Int: PresenterTextRange]) -> Reveal? {
    Reveal.text(from: old, to: next, displayed: { texts[$0] })
}
close(reveal([:], [1: initial])!.fraction, 4 / 17)
precondition(reveal([1: initial], [1: dragged, 9: more])?.verse == 9)
precondition(reveal([9: more], [1: dragged, 9: more])?.verse == 1)
precondition(reveal([1: initial], [:]) == nil)
precondition(reveal([:], [4: initial]) == nil)
precondition(reveal([:], [9: initial]) == nil)
precondition(reveal([:], [9: .init(source: "🕊️ love", start: 1, end: 4)]) == nil)
let ninth = Reveal.verse(in: [1, 9], focus: 9)!
let row = CGRect(x: 0, y: 832, width: 440, height: 90)
let destination = ninth.destination(row: row, offset: 0, height: 350, extent: 1000, header: 40)!
close(destination, 780)
precondition(ninth.destination(row: row, offset: destination, height: 350, extent: 1000, header: 40) == nil)
precondition(ninth.destination(row: row, offset: 0, height: 350, extent: 0, header: 40) == nil)
precondition(ninth.destination(row: row, offset: .nan, height: 350, extent: 1000, header: 40) == nil)
close(ninth.destination(row: row, offset: 0, height: 350, extent: 680, header: 40)!, 680)
let tall = CGRect(x: 0, y: 64, width: 440, height: 2600)
let tail = reveal([1: initial], [1: dragged])!
let tailOffset = tail.destination(row: tall, offset: 0, height: 350, extent: 2400, header: 40)!
precondition(tailOffset > 2100 && tailOffset <= 2400)
precondition(tail.destination(row: tall, offset: tailOffset, height: 350, extent: 2400, header: 40) == nil)
print("Presenter reveal passed active verse, backwards drag, text identity, visible and oversized rows")

import Foundation

// Minimal app types needed by the standalone motion store. These checks
// exercise the same scope equality and publication code as the Mac app.
struct ChapterEdition: Equatable {
    let book: String
    let chapter: Int
    let text: String
}

struct ComparePresentationConfiguration: Equatable {
    let passage: String
    let syncScrolling: Bool
    var columnOrder: [UUID?] = []
}

typealias Bracket = ComparePresenterBracket

for viewport: CGFloat in [325, 650, 844, 1200] {
    for row: CGFloat in [18, 49.5, 73, 126] {
        for crop: CGFloat in [-16, -8, -2, 0, 0.5, 9.5, row] {
            guard let unit = CompareRowPlacement.anchorY(crop: crop, row: row, viewport: viewport) else {
                fatalError("expected a usable measured row")
            }
            precondition(abs(unit * viewport - unit * row + crop) < 0.0001)
        }
    }
}
for (crop, row, height): (CGFloat, CGFloat, CGFloat) in
    [(0, 0, 600), (18, 18, 18), (1, 610, 600), (10, 599, 600), (50, 25, 600),
     (-33, 25, 600), (.nan, 18, 600), (0, .nan, 600), (0, 18, .infinity)] {
    precondition(CompareRowPlacement.anchorY(crop: crop, row: row, viewport: height) == nil)
}
print("Compare row placement passed 112 crop alignments and nine point fallbacks")

// At the top on macOS a 44 pt picker sits below 52 pt of system chrome.
// The coordinate space can see just the picker, neither inset, or both.
for header in [CGFloat(44), 56, 64, 88] {
    let inset = header + 52
    for offset in [CGFloat(0), 16, 480, 1_200, -18] {
        for origin in [0, header, inset] {
            for drift in [CGFloat(0), 0.5, -0.5] {
                precondition(Bracket.readingOrigin(frameOrigin: origin - offset + drift,
                                                    offset: offset, topInset: inset, header: header) == origin)
            }
            precondition(Bracket.readingOrigin(frameOrigin: origin - offset + 9,
                                                offset: offset, topInset: inset, header: header) == nil)
        }
    }
}
for invalid in [CGFloat.nan, .infinity, -.infinity] {
    precondition(Bracket.readingOrigin(frameOrigin: invalid, offset: 0, topInset: 96, header: 44) == nil)
    precondition(Bracket.readingOrigin(frameOrigin: 44, offset: invalid, topInset: 96, header: 44) == nil)
    precondition(Bracket.readingOrigin(frameOrigin: 44, offset: 0, topInset: invalid, header: 44) == nil)
    precondition(Bracket.readingOrigin(frameOrigin: 44, offset: 0, topInset: 96, header: invalid) == nil)
}
print("Compare reading line: 180 layouts and offsets, 60 stale frames, 12 invalid metrics")

let installed = [2, 8, 15]
let frames: [Int: Bracket.Frame] = [
    2: .init(start: 10, end: 35),
    8: .init(start: 50, end: 90),
    15: .init(start: 105, end: 125),
]

func sample(at line: CGFloat, verses: [Int] = installed, measured: [Int: Bracket.Frame] = frames,
            opening: Bool = false, end: Bool = false, height: CGFloat = 150) -> Bracket.Position? {
    Bracket.position(at: line, viewportHeight: height, orderedVerses: verses,
                     frames: measured, atOpening: opening, atEnd: end)
}

func expectVerse(_ verse: Int, fraction: CGFloat, at line: CGFloat) {
    guard case .verse(let actualVerse, let actualFraction, 0) = sample(at: line) else {
        preconditionFailure("Missing verse at reading line \(line)")
    }
    precondition(actualVerse == verse && abs(actualFraction - fraction) < 0.0001)
}

expectVerse(2, fraction: 0, at: 10)
expectVerse(2, fraction: 0.25, at: 20)
expectVerse(2, fraction: 0.5, at: 30)
expectVerse(2, fraction: 0.875, at: 45) // Spacing and empty aligned cells belong to this span.
expectVerse(8, fraction: 0, at: 50)
expectVerse(8, fraction: 0.8, at: 94)
expectVerse(15, fraction: 0.5, at: 115)
expectVerse(15, fraction: 1, at: 125)
precondition(sample(at: 130) == nil)
precondition(sample(at: 130, end: true) == .end)
precondition(sample(at: 5, opening: true) == .opening)
precondition(sample(at: 5) == nil)
precondition(sample(at: 60, measured: [8: frames[8]!], end: true) == nil)
precondition(sample(at: 35, measured: [2: frames[2]!, 15: frames[15]!]) == nil,
             "A mounted later cell cannot substitute for the missing immediate neighbor")
precondition(sample(at: 60, measured: [8: frames[8]!, 15: frames[15]!]) == .verse(8, fraction: 10 / 55),
             "A missing earlier cell cannot invalidate a complete visible bracket")
precondition(sample(at: 55, verses: [8, 2, 15]) == nil)
precondition(sample(at: 55, verses: [2, 8, 8, 15]) == nil)
precondition(sample(at: 55, verses: [-1, 2, 8, 15]) == nil)
precondition(sample(at: 55, verses: [8, 15]) == nil, "Uninstalled frame must be rejected")
precondition(sample(at: 55, measured: [
    2: .init(start: 10, end: 60),
    8: .init(start: 50, end: 90),
]) == nil, "Overlapping frames must be rejected")
precondition(sample(at: 55, measured: [8: .init(start: .nan, end: 90)]) == nil)
precondition(sample(at: 55, measured: [8: .init(start: 50, end: 50)]) == nil)
precondition(sample(at: .infinity) == nil)
precondition(sample(at: 155) == nil)
precondition(sample(at: 130, measured: [
    15: .init(start: -25, end: -5),
], end: true, height: 140) == nil, "An offscreen terminal cell cannot move the audience to the end")

precondition(Bracket.position(at: 5, viewportHeight: 150, orderedVerses: installed, frames: frames,
                              atOpening: false, atEnd: false, stackedSection: true) == .opening)
precondition(Bracket.position(at: 130, viewportHeight: 150, orderedVerses: installed, frames: frames,
                              atOpening: false, atEnd: false, stackedSection: true) == .end,
             "A stacked pane can reach its end before the shared viewport reaches its own scroll edge")

let owner = UUID()
let column = UUID()
let otherColumn = UUID()
let edition = ChapterEdition(book: "PSA", chapter: 119, text: "kjva")
let configuration = ComparePresentationConfiguration(passage: "psa119", syncScrolling: true)

func scope(workspace: String = "workspace", tab: String = "tab", owner: UUID = owner,
           visit: UInt64 = 3, config: ComparePresentationConfiguration = configuration,
           layout: String = "aligned", rendering: String = "wide", column: UUID = column,
           destination: String = "psa119", edition: ChapterEdition = edition) -> ComparePresenterMotionScope {
    ComparePresenterMotionScope(workspaceID: workspace, tabID: tab, owner: owner, navigationGeneration: visit,
        configuration: config, layout: layout, rendering: rendering, columnIdentity: column,
        columnDestination: destination, edition: edition)
}

let motion = ComparePresenterMotion()
let active = scope()
let sibling = scope(column: otherColumn)
let live = Bracket.Position.verse(8, fraction: 0.5)
motion.activate([active, sibling], owner: owner)
motion.publish([.init(scope: active, position: live), .init(scope: sibling, position: .opening)])
precondition(motion.samples[column]?.position == live)
precondition(motion.samples[otherColumn]?.position == .opening,
             "Duplicate editions must publish independently")
motion.publish(live, in: active, restoring: true)
precondition(motion.samples[column]?.restoring == true && motion.samples[otherColumn]?.restoring == false)
motion.publish(live, in: active)
precondition(motion.samples[column]?.restoring == false, "A fresh operator movement must end restoration, even at the same position")
for stale in [
    scope(workspace: "other"), scope(tab: "other"), scope(owner: UUID()), scope(visit: 2),
    scope(config: .init(passage: "psa119", syncScrolling: false)), scope(layout: "stacked"),
    scope(rendering: "narrow"), scope(column: UUID()), scope(destination: "psa120"),
    scope(edition: .init(book: "PSA", chapter: 118, text: "lxx")),
] {
    motion.publish(.end, in: stale)
    precondition(motion.samples[column]?.scope == active && motion.samples[column]?.position == live)
    precondition(motion.samples[otherColumn]?.position == .opening)
}
motion.activate([sibling, active], owner: owner)
precondition(motion.samples[column]?.position == live && motion.samples[otherColumn]?.position == .opening,
             "A harmless reorder keeps valid samples by stable ID")
motion.activate([active, active], owner: owner)
precondition(motion.scopes.count == 2, "Duplicate IDs cannot replace the active scopes")
motion.activate([], owner: UUID())
precondition(motion.scopes.count == 2, "A disappearing unrelated owner cannot clear active panes")
let replacement = scope(column: otherColumn, destination: "psa120")
motion.activate([active, replacement], owner: owner)
precondition(motion.samples[column]?.position == live && motion.samples[otherColumn] == nil,
             "Retargeting must clear only the changed pane")
motion.publish([.init(scope: sibling, position: .end), .init(scope: active, position: .end)])
precondition(motion.samples[otherColumn] == nil && motion.samples[column]?.position == .end,
             "A batch rejects stale entries while accepting its current sibling")
motion.activate([replacement], owner: owner)
motion.publish(.end, in: active)
precondition(motion.samples.isEmpty && motion.scopes[column] == nil, "A removed pane cannot publish again")
motion.publish(.opening, in: replacement)
precondition(motion.samples[otherColumn]?.position == .opening)
let successor = UUID()
let successorScope = scope(owner: successor, column: otherColumn, destination: "psa120")
motion.activate([successorScope], owner: successor)
motion.activate([], owner: owner)
motion.publish(.end, in: replacement)
precondition(motion.scopes[otherColumn] == successorScope && motion.samples.isEmpty)
motion.publish(.end, in: successorScope)
precondition(motion.samples[otherColumn]?.position == .end)
motion.activate([], owner: successor)
precondition(motion.scopes.isEmpty && motion.samples.isEmpty)

print("Compare presenter passed: rendered spans, lazy gaps, invalid measurements, chapter edges and per-column scope ownership")

let firstOrder = ComparePresentationConfiguration(passage: "duplicate", syncScrolling: true, columnOrder: [column, otherColumn])
let swappedOrder = ComparePresentationConfiguration(passage: "duplicate", syncScrolling: true, columnOrder: [otherColumn, column])
let oldFirst = scope(config: firstOrder)
let oldSecond = scope(config: firstOrder, column: otherColumn)
let swappedFirst = scope(config: swappedOrder)
let swappedSecond = scope(config: swappedOrder, column: otherColumn)
motion.activate([oldFirst, oldSecond], owner: owner)
motion.publish([.init(scope: oldFirst, position: live), .init(scope: oldSecond, position: .end)])
motion.activate([swappedFirst, swappedSecond], owner: owner)
precondition(motion.samples.isEmpty, "A duplicate-edition swap must invalidate old-order samples")
motion.publish([.init(scope: oldFirst, position: .opening), .init(scope: oldSecond, position: .opening)])
precondition(motion.samples.isEmpty, "Late duplicate-order geometry cannot publish into the new visit")
motion.publish([.init(scope: swappedFirst, position: live), .init(scope: swappedSecond, position: .end)])
precondition(motion.samples[column]?.position == live && motion.samples[otherColumn]?.position == .end)
print("Compare Presenter duplicate-order callback isolation passed")

// A 30-point extent can leave the entire reading line above the first
// verse. Forward the actual progress here instead of missing every sample
// from the initial opening until a single jump at the bottom.
func shortSource(offset: CGFloat, blend: CGFloat, stacked: Bool = false) -> Bracket.Position? {
    let sourceFrames: [Int: Bracket.Frame] = [
        1: .init(start: 96 - offset, end: 400 - offset),
        2: .init(start: 410 - offset, end: 790 - offset)
    ]
    return Bracket.position(at: offset, viewportHeight: 800, orderedVerses: [1, 2], frames: sourceFrames,
                            atOpening: offset <= 0, atEnd: offset >= 30, stackedSection: stacked, endBlend: blend)
}
for n in Array(0...300) + Array((0...300).reversed()) {
    let offset = CGFloat(n) / 10
    let blend = offset / 30
    let expected: Bracket.Position = n == 0 ? .opening : n == 300 ? .end : .verse(1, fraction: 0, endBlend: blend)
    precondition(shortSource(offset: offset, blend: blend) == expected)
}
precondition(shortSource(offset: 15, blend: 0.5, stacked: true) == .opening,
             "Do not scroll a later stacked section before the reader reaches it")
for invalid: CGFloat in [-0.1, 1.01, .nan, .infinity] {
    precondition(shortSource(offset: 15, blend: invalid) == nil)
}
precondition(Bracket.position(at: 20, viewportHeight: 150, orderedVerses: installed, frames: frames,
                              atOpening: false, atEnd: false, endBlend: 0.625)
             == .verse(2, fraction: 0.25, endBlend: 0.625))
precondition(Bracket.position(at: 5, viewportHeight: 150, orderedVerses: installed, frames: [8: frames[8]!],
                              atOpening: false, atEnd: false, endBlend: 0.5) == nil,
             "An absent first verse must not be inferred from a later mounted one")
precondition(Bracket.position(at: 5, viewportHeight: 150, orderedVerses: installed,
                              frames: [2: .init(start: 190, end: 240)],
                              atOpening: false, atEnd: false, endBlend: 0.5) == nil,
             "An offscreen first verse is not a visible chapter header")
print("Compare Presenter passed 602 short-source samples, stacked sections, missing rows and end-blend validation")

// A wheel roll has no lifetime. Trackpad packets do, even across momentum,
// layout transfers and an intervening navigation back to the same passage.
// Measured in a 1190 x 800 Mac window with a 240 pt sidebar. The
// NSView's visibleRect includes both columns even when bounds does not.
let columnBounds = CGRect(x: 0, y: 0, width: 469, height: 748)
func hits(_ windowX: CGFloat, origin: CGFloat) -> Bool {
    ComparePresenterWheel.contains(.init(x: windowX - origin, y: 417), in: columnBounds,
                                   visible: CGRect(x: -origin, y: 0, width: 1190, height: 800))
}
for (x, left, right) in [(228, false, false), (460, true, false), (714, false, false),
                         (951, false, true), (1191, false, false)] {
    precondition(hits(CGFloat(x), origin: 240) == left)
    precondition(hits(CGFloat(x), origin: 721) == right)
}
precondition(!ComparePresenterWheel.contains(.init(x: 120, y: 32), in: columnBounds,
                                             visible: columnBounds.insetBy(dx: 0, dy: 50)))

var wheel = ComparePresenterWheel()
let independent = scope(layout: "independent")
var deliveries = 0
precondition(!wheel.handle(.wheel, from: nil, vertical: true) { fatalError("no scope") })
precondition(!wheel.handle(.wheel, from: independent, vertical: false) { fatalError("horizontal") })
precondition(!wheel.handle(.wheel, from: independent, vertical: true) { false })
precondition(wheel.handle(.wheel, from: independent, vertical: true) { true })
precondition(!wheel.handle(.changed, from: independent, vertical: true) { fatalError("missing finger-down") })
for next in [scope(workspace: "other", layout: "independent"), scope(tab: "sibling", layout: "independent"),
             scope(owner: UUID(), layout: "independent"), scope(visit: 4, layout: "independent"),
             scope(layout: "independent", rendering: "new width"), scope(layout: "stacked"),
             scope(layout: "independent", column: otherColumn), scope(layout: "independent", destination: "next")] {
    precondition(!wheel.handle(.began, from: independent, vertical: false) { fatalError("zero phase") })
    precondition(wheel.handle(.changed, from: independent, vertical: true) { deliveries += 1; return true })
    precondition(wheel.handle(.changed, from: next, vertical: true) { fatalError("wrong source") })
    precondition(wheel.handle(.finished, from: independent, vertical: true) { fatalError("resurrected") })
    precondition(!wheel.handle(.changed, from: next, vertical: true) { fatalError("after end") })
}
precondition(deliveries == 8)
precondition(!wheel.handle(.began, from: independent, vertical: true) { false })
precondition(!wheel.handle(.changed, from: independent, vertical: true) { fatalError("stealing a native scroll") })
precondition(wheel.handle(.began, from: independent, vertical: true) { true })
precondition(wheel.handle(.changed, from: independent, vertical: true) { false })
precondition(wheel.handle(.finished, from: independent, vertical: true) { fatalError("stale after hold") })
print("Presenter wheel and momentum ownership passed, including eight invalidations")

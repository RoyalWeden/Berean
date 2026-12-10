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
}

typealias Bracket = ComparePresenterBracket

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
    guard case .verse(let actualVerse, let actualFraction) = sample(at: line) else {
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
let live = Bracket.Position.verse(8, fraction: 0.5)
motion.activate(active, owner: owner)
motion.publish(live, in: active)
precondition(motion.sample?.position == live)
for stale in [
    scope(workspace: "other"), scope(tab: "other"), scope(owner: UUID()), scope(visit: 2),
    scope(config: .init(passage: "psa119", syncScrolling: false)), scope(layout: "stacked"),
    scope(rendering: "narrow"), scope(column: otherColumn), scope(destination: "psa120"),
    scope(edition: .init(book: "PSA", chapter: 118, text: "lxx")),
] {
    motion.publish(.end, in: stale)
    precondition(motion.sample?.scope == active && motion.sample?.position == live)
}
motion.activate(active, owner: owner)
precondition(motion.sample?.position == live, "A gap keeps the last valid sample in the same scope")
motion.activate(nil, owner: UUID())
precondition(motion.scope == active)
let replacement = scope(column: otherColumn)
motion.activate(replacement, owner: owner)
precondition(motion.scope == replacement && motion.sample == nil)
motion.publish(.end, in: active)
precondition(motion.sample == nil)
motion.publish(.opening, in: replacement)
precondition(motion.sample?.position == .opening)
motion.activate(nil, owner: owner)
precondition(motion.scope == nil && motion.sample == nil)

print("Compare presenter passed: rendered spans, lazy gaps, invalid measurements, chapter edges and stale scopes")

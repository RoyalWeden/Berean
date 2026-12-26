// Compile with apple/BereanMac/PresenterControlState.swift.
import Foundation

let here = PresenterNoteTarget(workspace: "one", tab: "source", visit: 1, note: "study")
var saved = "The beginning"
let shared = PresenterSharedNote(target: here, snapshot: saved)
saved = "A private edit"
precondition(shared.snapshot != saved)
precondition(shared.matches(here))
precondition(!shared.matches(nil))
precondition(!shared.matches(.init(workspace: "two", tab: "source", visit: 1, note: "study")))
precondition(!shared.matches(.init(workspace: "one", tab: "elsewhere", visit: 1, note: "study")))
precondition(!shared.matches(.init(workspace: "one", tab: "source", visit: 2, note: "study")))
precondition(!shared.matches(.init(workspace: "one", tab: "source", visit: 1, note: "other")))
precondition(shared.id != PresenterSharedNote(target: here, snapshot: saved).id)
print("Presenter snapshots passed explicit refresh and visit, note, tab and workspace isolation")

for height: CGFloat in [50, 320, 960, 1800] {
    var previous = 0.0
    for i in 0...300 {
        let dy = CGFloat(i) / 100 * height
        let forward = PresenterFollowTiming.duration(distance: dy, viewport: height, approachingEnd: true)!
        precondition(forward >= previous && forward <= 0.26)
        precondition(i == 0 || forward - previous < 0.002)
        precondition(PresenterFollowTiming.duration(distance: -dy, viewport: height, approachingEnd: true) == forward)
        let ordinary = PresenterFollowTiming.duration(distance: dy, viewport: height, approachingEnd: false)
        if i > 50 { precondition(ordinary == nil) } else { precondition(ordinary == 1.0 / 24) }
        previous = forward
    }
}
precondition(PresenterFollowTiming.duration(distance: .nan, viewport: 100, approachingEnd: true) == nil)
precondition(PresenterFollowTiming.duration(distance: 50, viewport: 0, approachingEnd: true) == nil)
print("Presenter follow timing passed 1,204 end-of-chapter deltas, reverse, ordinary jumps and invalid geometry")

let paneA = UUID(), paneB = UUID()
let down = PresenterPageControl.Step(viewport: paneA, forward: true)
let up = PresenterPageControl.Step(viewport: paneA, forward: false)
precondition(PresenterPageControl(viewport: paneA, offset: 0, extent: 0) == nil)
precondition(PresenterPageControl(viewport: paneA, offset: 0, extent: 20)?.canGoBack == false)
precondition(PresenterPageControl(viewport: paneA, offset: 20, extent: 20)?.canAdvance == false)
precondition(down.destination(in: paneB, offset: 0, extent: 1000, height: 300) == nil)
precondition(down.destination(in: paneA, offset: 0, extent: 1000, height: 300) == 255)
precondition(down.destination(in: paneA, offset: 860, extent: 1000, height: 300) == 1000)
precondition(down.destination(in: paneA, offset: 1001, extent: 1000, height: 300) == nil)
precondition(up.destination(in: paneA, offset: 1000, extent: 1000, height: 300) == 745)
precondition(up.destination(in: paneA, offset: 125, extent: 1000, height: 300) == 0)
precondition(up.destination(in: paneA, offset: 125, extent: 1000, height: .infinity) == nil)
precondition(up.destination(in: paneA, offset: .nan, extent: 1000, height: 300) == nil)
precondition(down != PresenterPageControl.Step(viewport: paneA, forward: true))
print("Presenter page controls passed viewport isolation, forward, reverse, clamping, repeated presses and invalid geometry")

struct TestAnchor: Equatable {
    let pane: UUID
    let offset: Int
}

let same = TestAnchor(pane: paneA, offset: 0)
let moved = TestAnchor(pane: paneA, offset: 1)
let differentPane = TestAnchor(pane: paneB, offset: 0)
for local in [false, true] {
    for held in [false, true] {
        for returnTo in [same, moved, differentPane] {
            var resume = PresenterBlankReturn<TestAnchor>()
            precondition(!resume.keepsLocalPosition(from: same, to: nil, local: local, held: held, visible: false))
            let preserved = resume.keepsLocalPosition(from: nil, to: returnTo, local: local, held: false, visible: true)
            precondition(preserved == (local && !held && returnTo == same))
            precondition(!resume.keepsLocalPosition(from: returnTo, to: same, local: local, held: false, visible: true),
                         "Blank can preserve one return only")
        }
    }
}
var held = PresenterBlankReturn<TestAnchor>()
precondition(!held.keepsLocalPosition(from: same, to: nil, local: true, held: true, visible: true))
precondition(!held.keepsLocalPosition(from: nil, to: same, local: true, held: false, visible: true),
             "Explicit Hold → Follow must return to the source")
print("Presenter blank return passed local paging, hold, movement and pane isolation")

precondition(PresenterPreviewLabel.verses(first: 1...1, last: 1...1) == "v. 1")
precondition(PresenterPreviewLabel.verses(first: 1...1, last: 4...5) == "vv. 1–5")
precondition(PresenterPreviewLabel.verses(first: 4...5, last: 4...5) == "vv. 4–5")
precondition(PresenterPreviewLabel.verses(first: 4...5, last: 8...8) == "vv. 4–8")
print("Presenter preview passed displayed numbering and combined LXX rows")

var tray = PresenterTrayPointer.outside
func visible(_ pointer: PresenterTrayPointer, quiet: Bool = true, intro: Bool = false,
             focused: Bool = false, voiceOver: Bool = false) -> Bool {
    pointer.revealsControls(quiet: quiet, introductory: intro, focused: focused, voiceOver: voiceOver)
}
precondition(!visible(tray, intro: true))
precondition(visible(tray, quiet: false, intro: true))
precondition(!visible(tray, quiet: false))
tray.hover(true)
precondition(visible(tray))
tray.blankChanged(true)
precondition(!visible(tray), "Blank suppresses the audience tray under the stationary cursor")
tray.hover(true)
precondition(!visible(tray), "A duplicate hover event cannot reveal Show Screen")
precondition(visible(tray, focused: true))
precondition(visible(tray, voiceOver: true))
tray.hover(false)
precondition(!visible(tray))
tray.hover(true)
precondition(visible(tray), "Re-entering the corner must reveal Show Screen")
tray.blankChanged(true)
tray.blankChanged(false)
precondition(visible(tray, quiet: false), "An operator can also restore output from the main window")
tray.hover(false)
tray.blankChanged(true)
precondition(!visible(tray))
tray.hover(true)
precondition(visible(tray), "Blanking from the main window must keep the audience corner accessible")
print("Presenter tray passed Blank, operator restore, hover re-entry, keyboard focus and VoiceOver state")

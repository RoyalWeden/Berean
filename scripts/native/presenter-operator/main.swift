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

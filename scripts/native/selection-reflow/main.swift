import Foundation

let held = ReaderSelectionReflow(lines: [350...420, 390...420], top: 110, bottom: 470)!
precondition(held.adjustment(lines: [438...535, 500...535], top: 110, bottom: 470, gap: 8) == 73)
precondition(held.adjustment(lines: [350...420, 390...420], top: 110, bottom: 470, gap: 8) == 0)
precondition(held.adjustment(lines: [100...620, 555...620], top: 110, bottom: 470, gap: 8) == 158)
precondition(held.adjustment(lines: [80...312], top: 110, bottom: 470, gap: 8) == -38)
precondition(held.adjustment(lines: [nil], top: 110, bottom: 470, gap: 8) == 0)
precondition(held.adjustment(lines: [40...540], top: 110, bottom: 470, gap: 8) == 0)
precondition(held.adjustment(lines: [40...55], top: .nan, bottom: 470, gap: 8) == 0)
precondition(ReaderSelectionReflow(lines: [700...800], top: 110, bottom: 470) == nil)
precondition(ReaderSelectionReflow(lines: [nil, 0...90], top: 110, bottom: 470) == nil)
let focus = ReaderSelectionReflow(lines: [20...420, 390...420], top: 110, bottom: 470)!
precondition(focus.adjustment(lines: [100...300, 172...202], top: 110, bottom: 470, gap: 8) == 0)
var checks = 0
for size in stride(from: 160, through: 1280, by: 40) {
    for start in stride(from: -75, through: size + 512, by: 3) {
        let lo = CGFloat(start), hi = lo + 73, bottom = CGFloat(size)
        let delta = held.adjustment(lines: [lo...hi], top: 30, bottom: bottom, gap: 8)
        precondition(lo >= 38 + delta && hi <= bottom - 8 + delta)
        if lo >= 38 && hi <= bottom - 8 { precondition(delta == 0) }
        checks += 1
    }
}
print("Selection after changing Strong’s display: focused verse, offscreen and oversized ranges plus \(checks) geometry checks passed")

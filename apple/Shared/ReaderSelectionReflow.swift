import Foundation

/// When toggling word codes, preserve the selected run if it was fully
/// visible. Fall back to just the focused verse when the run grows too tall.
/// An offscreen selection must never pull the user away from their reading.
struct ReaderSelectionReflow {
    private let visibleIndices: [Int]

    init?(lines: [ClosedRange<CGFloat>?], top: CGFloat, bottom: CGFloat) {
        guard top.isFinite, bottom.isFinite, top < bottom else { return nil }
        visibleIndices = lines.indices.filter { index in
            guard let span = lines[index] else { return false }
            return span.lowerBound >= top - 1 && span.upperBound <= bottom + 1
        }
        if visibleIndices.isEmpty { return nil }
    }

    func adjustment(lines: [ClosedRange<CGFloat>?], top: CGFloat, bottom: CGFloat, gap: CGFloat) -> CGFloat {
        guard top.isFinite, bottom.isFinite, top < bottom, gap.isFinite, gap >= 0 else { return 0 }
        for index in visibleIndices {
            guard lines.indices.contains(index), let span = lines[index],
                  let delta = selectionRevealOffset(lines: span, visible: top...bottom, gap: gap) else { continue }
            return delta
        }
        return 0
    }
}

func selectionRevealOffset(lines: ClosedRange<CGFloat>, visible: ClosedRange<CGFloat>, gap: CGFloat) -> CGFloat? {
    guard lines.upperBound - lines.lowerBound + 2 * gap <= visible.upperBound - visible.lowerBound else {
        return nil
    }
    if lines.lowerBound - gap < visible.lowerBound { return lines.lowerBound - gap - visible.lowerBound }
    if lines.upperBound + gap > visible.upperBound { return lines.upperBound + gap - visible.upperBound }
    return 0
}

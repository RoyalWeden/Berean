import CoreGraphics
import Foundation
import Observation

enum ComparePresenterBracket {
    struct Frame: Equatable {
        let start: CGFloat
        let end: CGFloat

        var isValid: Bool { start.isFinite && end.isFinite && start < end }
    }

    enum Position: Equatable {
        case opening
        case verse(Int, fraction: CGFloat)
        case end
    }

    static func position(at line: CGFloat, viewportHeight: CGFloat, orderedVerses: [Int],
                         frames: [Int: Frame], atOpening: Bool, atEnd: Bool) -> Position? {
        guard line.isFinite, line >= 0, viewportHeight.isFinite, viewportHeight > line,
              let first = orderedVerses.first, let last = orderedVerses.last else { return nil }
        let installed = Set(orderedVerses)
        guard installed.count == orderedVerses.count, installed.allSatisfy({ $0 >= 0 }),
              frames.keys.allSatisfy(installed.contains) else { return nil }

        var previousEnd: CGFloat?
        var containingIndex: Int?
        for (index, verse) in orderedVerses.enumerated() {
            guard let frame = frames[verse] else { continue }
            guard frame.isValid, previousEnd.map({ $0 <= frame.start }) ?? true else { return nil }
            previousEnd = frame.end
            if frame.start <= line { containingIndex = index }
        }

        if atOpening, let frame = frames[first], frame.start < viewportHeight, frame.end > 0 {
            return .opening
        }
        if atEnd, let frame = frames[last], frame.start < viewportHeight, frame.end > 0 {
            return .end
        }
        guard let index = containingIndex, let current = frames[orderedVerses[index]] else { return nil }
        let end: CGFloat
        if index + 1 < orderedVerses.count {
            // A lazy viewport can mount a later row while its intervening
            // neighbor is absent. That longer span cannot represent this verse.
            guard let next = frames[orderedVerses[index + 1]], line < next.start else { return nil }
            end = next.start
        } else {
            guard line <= current.end else { return nil }
            end = current.end
        }
        let span = end - current.start
        guard span.isFinite else { return nil }
        return .verse(orderedVerses[index], fraction: (line - current.start) / span)
    }
}

struct ComparePresenterMotionScope: Equatable {
    let workspaceID: String
    let tabID: String
    let owner: UUID
    let navigationGeneration: UInt64
    let configuration: ComparePresentationConfiguration
    let layout: String
    let rendering: String
    let columnIdentity: UUID
    let columnDestination: String
    let edition: ChapterEdition
}

#if os(macOS)
#if !COMPARE_PRESENTER_MOTION_TEST
@Observable
#endif
@MainActor
final class ComparePresenterMotion {
    struct Sample: Equatable {
        let scope: ComparePresenterMotionScope
        let position: ComparePresenterBracket.Position
    }

    private(set) var scope: ComparePresenterMotionScope?
    private(set) var sample: Sample?

    func activate(_ next: ComparePresenterMotionScope?, owner: UUID) {
        guard (next?.owner ?? scope?.owner) == owner, next != scope else { return }
        scope = next
        sample = nil
    }

    func publish(_ position: ComparePresenterBracket.Position, in scope: ComparePresenterMotionScope) {
        guard self.scope == scope else { return }
        let next = Sample(scope: scope, position: position)
        if sample != next { sample = next }
    }
}
#endif

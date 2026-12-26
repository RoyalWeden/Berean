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
        case verse(Int, fraction: CGFloat, endBlend: CGFloat = 0)
        case end
    }

    static func position(at line: CGFloat, viewportHeight: CGFloat, orderedVerses: [Int],
                         frames: [Int: Frame], atOpening: Bool, atEnd: Bool,
                         stackedSection: Bool = false, endBlend: CGFloat = 0) -> Position? {
        guard endBlend.isFinite, (0...1).contains(endBlend),
              line.isFinite, line >= 0, viewportHeight.isFinite, viewportHeight > line,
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

        if let frame = frames[first], frame.start < viewportHeight, frame.end > 0,
           atOpening || (stackedSection && line <= frame.start) {
            return .opening
        }
        if let frame = frames[last], frame.start < viewportHeight, frame.end > 0,
           atEnd || (stackedSection && line >= frame.end) {
            return .end
        }
        // On a barely scrollable page the reading line can remain in the
        // header until the very last pixel. Carry the source's end progress
        // while the real first row is in sight, even before reaching its text.
        if endBlend > 0, !stackedSection, let frame = frames[first],
           line < frame.start, frame.start < viewportHeight {
            return .verse(first, fraction: 0, endBlend: endBlend)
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
        return .verse(orderedVerses[index], fraction: (line - current.start) / span, endBlend: endBlend)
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

    private(set) var scopes: [UUID: ComparePresenterMotionScope] = [:]
    private(set) var samples: [UUID: Sample] = [:]
    private var owner: UUID?

    func activate(_ next: [ComparePresenterMotionScope], owner: UUID) {
        if next.isEmpty {
            guard self.owner == owner else { return }
            self.owner = nil
        } else {
            guard next.allSatisfy({ $0.owner == owner }),
                  Set(next.map(\.columnIdentity)).count == next.count else { return }
            self.owner = owner
        }
        let scopes = Dictionary(uniqueKeysWithValues: next.map { ($0.columnIdentity, $0) })
        guard scopes != self.scopes else { return }
        self.scopes = scopes
        samples = samples.filter { scopes[$0.key] == $0.value.scope }
    }

    func publish(_ position: ComparePresenterBracket.Position, in scope: ComparePresenterMotionScope) {
        let id = scope.columnIdentity
        guard scopes[id] == scope else { return }
        let next = Sample(scope: scope, position: position)
        if samples[id] != next { samples[id] = next }
    }

    func publish(_ batch: [Sample]) {
        var next = samples
        for sample in batch where scopes[sample.scope.columnIdentity] == sample.scope {
            next[sample.scope.columnIdentity] = sample
        }
        if next != samples { samples = next }
    }
}
#endif

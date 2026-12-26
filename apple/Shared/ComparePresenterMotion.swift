import CoreGraphics
import Foundation
import Observation

/// A ScrollPosition ID anchor aligns the same fraction of a measured row
/// and its viewport. This keeps the chosen verse attached as a lazy stack
/// revises its height estimate. A cropped row needs a negative fraction.
enum CompareRowPlacement {
    static func anchorY(crop: CGFloat, row: CGFloat, viewport: CGFloat) -> CGFloat? {
        guard row.isFinite, viewport.isFinite, crop.isFinite, row > 0, viewport > row,
              (-32...row).contains(crop) else { return nil }
        let unit = -crop / (viewport - row)
        return abs(unit) <= 1 ? unit : nil
    }
}

enum ComparePresenterBracket {
    /// Named content coordinates can exclude window chrome while ScrollGeometry
    /// includes it. Accept only a measured origin belonging to this layout,
    /// never a frame from the preceding scroll pass.
    static func readingOrigin(frameOrigin: CGFloat, offset: CGFloat, topInset: CGFloat, header: CGFloat) -> CGFloat? {
        guard frameOrigin.isFinite, offset.isFinite, topInset.isFinite, header.isFinite, header >= 0 else { return nil }
        let origin = frameOrigin + offset
        if abs(origin - header) <= 1 { return header }
        if abs(origin) <= 1 { return 0 }
        if topInset >= 0, abs(origin - topInset) <= 1 { return topInset }
        return nil
    }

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
/// A trackpad release may keep sending momentum after a pane changes. Only
/// the exact source at finger-down may start a relay. Once the audience owns
/// a gesture, its tail cannot also scroll the operator or a replacement pane.
struct ComparePresenterWheel {
    enum Packet { case wheel, began, changed, finished }

    /// Non-clipping AppKit hosts can report the entire window as visibleRect.
    /// A monitor must only act on the visible part of its own column.
    static func contains(_ point: CGPoint, in bounds: CGRect, visible: CGRect) -> Bool {
        bounds.contains(point) && visible.contains(point)
    }

    private var origin: ComparePresenterMotionScope?
    private var consumed = false

    mutating func handle(_ packet: Packet, from scope: ComparePresenterMotionScope?,
                         vertical: Bool, send: () -> Bool) -> Bool {
        if packet == .wheel {
            self = Self()
            return scope != nil && vertical && send()
        }
        if packet == .began {
            origin = scope
            consumed = false
        }
        defer { if packet == .finished { self = Self() } }
        guard let origin, origin == scope else {
            self.origin = nil
            return consumed
        }
        guard vertical else { return consumed }
        if send() { consumed = true }
        else { self.origin = nil }
        return consumed
    }
}

#if !COMPARE_PRESENTER_MOTION_TEST
@Observable
#endif
@MainActor
final class ComparePresenterMotion {
    struct Sample: Equatable {
        let scope: ComparePresenterMotionScope
        let position: ComparePresenterBracket.Position
        // Placing a saved row can emit several valid positions as it lays
        // out. None of those is an instruction to take back an audience pane.
        var restoring = false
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

    func publish(_ position: ComparePresenterBracket.Position, in scope: ComparePresenterMotionScope, restoring: Bool = false) {
        let id = scope.columnIdentity
        guard scopes[id] == scope else { return }
        let next = Sample(scope: scope, position: position, restoring: restoring)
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

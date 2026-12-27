import CryptoKit
import SwiftUI
import BereanCore
import BereanBible
import BereanText
import BereanReference
import BereanNotes
import BereanWorkspace
#if os(macOS)
import AppKit
#endif


private enum CompareIndependentScrollOrigin: Equatable {
    case restore, jump, peer, user
}

private struct CompareIndependentScrollCommand: Equatable {
    var id = UUID()
    let anchor: CompareBookmarkAnchor
    let origin: CompareIndependentScrollOrigin
}

private enum CompareSelectionViewportScope: Hashable {
    case shared
    case column(Int)
}

private struct CompareSelectionViewportFrames: PreferenceKey {
    static let defaultValue: [CompareSelectionViewportScope: CGRect] = [:]
    static func reduce(value: inout [CompareSelectionViewportScope: CGRect],
                       nextValue: () -> [CompareSelectionViewportScope: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

private struct CompareSelectionBarFrameKey: PreferenceKey {
    static let defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        if let next = nextValue() { value = next }
    }
}

/// Measure each scroll area for clipping selection and audience outlines.
private struct CompareOutlineViewport: ViewModifier {
    let coordinate: UUID
    var scope: CompareSelectionViewportScope = .shared
    @State private var viewport = CGRect.zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(coordinate)) } action: { viewport = $0 }
            .preference(key: CompareSelectionViewportFrames.self,
                        value: viewport.width > 0 && viewport.height > 0 ? [scope: viewport] : [:])
    }
}

private struct ComparePickedColumnReference {
    let columnID: Int
    let passage: ResolvedPassage
    let verses: Set<Int>

    func selection(for column: CompareColumn) -> JSValue? {
        guard let identity = column.selectionBookmarkColumn, let focus = passage.verse else { return nil }
        return CompareVerseSelectionBookmark(column: identity, pinned: column.isPinned,
            selectedChapter: column.chapter, focus: focus, verses: verses)?.value
    }
}

private struct ComparePickedColumnJump: Equatable {
    var id = UUID()
    let selection: JSValue
    let target: CompareSelectedPassage
    let verse: Int
    let navigationGeneration: UInt64
}

private struct ComparePresenterColumnFrames: Equatable {
    var scope: ComparePresenterMotionScope?
    var frames: [Int: ComparePresenterBracket.Frame] = [:]
    var origin: CGFloat?
    var invalid = false

    mutating func merge(_ value: Self) {
        guard let scope = value.scope else { return }
        guard !invalid, !value.invalid, self.scope == nil || self.scope == scope,
              value.frames.keys.allSatisfy({ frames[$0] == nil }), origin == nil || value.origin == nil else {
            invalid = true
            return
        }
        self.scope = scope
        frames.merge(value.frames, uniquingKeysWith: { original, _ in original })
        if let origin = value.origin { self.origin = origin }
    }
}

private struct ComparePresenterFrames: Equatable {
    var columns: [UUID: ComparePresenterColumnFrames] = [:]

    mutating func merge(_ value: Self) {
        for (id, frames) in value.columns {
            columns[id, default: .init()].merge(frames)
        }
    }
}

private struct ComparePresenterFramesKey: PreferenceKey {
    static let defaultValue = ComparePresenterFrames()

    static func reduce(value: inout ComparePresenterFrames, nextValue: () -> ComparePresenterFrames) {
        value.merge(nextValue())
    }
}

private struct ComparePresenterSource {
    let scope: ComparePresenterMotionScope
    let orderedVerses: [Int]
    let canReachOpening: Bool
    let canReachEnd: Bool
    let headerClearance: CGFloat
    var relay: ((PresenterRelativeScroll) -> Bool)?
    let publish: (ComparePresenterBracket.Position, _ restoring: Bool) -> Void

    func measure(_ geometry: GeometryProxy, in coordinate: UUID, verse: Int? = nil) -> ComparePresenterFrames {
        let frame = geometry.frame(in: .named(coordinate))
        if let verse {
            return ComparePresenterFrames(columns: [scope.columnIdentity: .init(scope: scope, frames: [verse: .init(start: frame.minY, end: frame.maxY)])])
        }
        return ComparePresenterFrames(columns: [scope.columnIdentity: .init(scope: scope, origin: frame.minY)])
    }

    func position(_ measured: ComparePresenterFrames, offset: CGFloat, end: CGFloat, viewportHeight: CGFloat,
                  topInset: CGFloat = 0, bottomInset: CGFloat = 0, actionClearance: CGFloat) -> ComparePresenterBracket.Position? {
        guard let measured = measured.columns[scope.columnIdentity], measured.scope == scope,
              !measured.invalid, let origin = measured.origin,
              offset.isFinite, end.isFinite, viewportHeight.isFinite, topInset.isFinite, bottomInset.isFinite,
              actionClearance.isFinite,
              let baseline = ComparePresenterBracket.readingOrigin(frameOrigin: origin, offset: offset,
                  topInset: topInset, header: headerClearance) else { return nil }
        let readableHeight = max(0, viewportHeight - max(0, actionClearance - bottomInset))
        guard readableHeight > 0 else { return nil }
        let line = baseline + PresenterFollowSpan.openingLead(offset: offset, readableHeight: readableHeight)
        return ComparePresenterBracket.position(at: line, viewportHeight: baseline + readableHeight,
            orderedVerses: orderedVerses, frames: measured.frames, atOpening: canReachOpening && offset <= 0,
            atEnd: canReachEnd && end > 1 && offset >= end, stackedSection: scope.layout == "stacked",
            endBlend: canReachEnd
                ? PresenterFollowSpan.endBlend(offset: offset, extent: end, readableHeight: readableHeight)
                : 0)
    }
}

/// Both SwiftUI scroll layouts report a container already reduced by the
/// content margins. Only the raw offset still includes the opening inset.
private struct CompareScrollViewport: Equatable {
    let offset: CGFloat
    let end: CGFloat
    let size: CGSize
    var height: CGFloat { size.height }
    let topInset: CGFloat
    let bottomInset: CGFloat

    init(_ geometry: ScrollGeometry, clampBounce: Bool = false) {
        size = geometry.containerSize
        topInset = geometry.contentInsets.top
        bottomInset = geometry.contentInsets.bottom
        let y = geometry.contentOffset.y + topInset
        offset = clampBounce ? max(0, y) : y
        end = ReaderScrollRange.extent(content: geometry.contentSize.height, container: size.height)
    }
}

private struct CompareIndependentRowFrame: Equatable {
    let verse: Int
    let minY: CGFloat
    let height: CGFloat

    var crossesTop: Bool { minY <= 0 && minY + height > 0 }
}

private struct CompareIndependentMeasurements: Equatable {
    struct Target: Equatable {
        let stamp: UUID
        let row: CompareIndependentRowFrame
    }

    struct Content: Equatable {
        let frame: CGRect
        let viewportHeight: CGFloat
    }

    var content: Content?
    var top: CompareIndependentRowFrame?
    var target: Target?
}

private struct CompareIndependentMeasurementKey: PreferenceKey {
    static let defaultValue = CompareIndependentMeasurements()

    static func reduce(value: inout Value, nextValue: () -> Value) {
        let next = nextValue()
        if let content = next.content { value.content = content }
        if let target = next.target { value.target = target }
        if let row = next.top {
            if let top = value.top {
                if row.crossesTop ? (!top.crossesTop || row.minY > top.minY)
                    : (!top.crossesTop && row.minY < top.minY) {
                    value.top = row
                }
            } else {
                value.top = row
            }
        }
    }
}

/// The scroll binding and restoration request belong to one pane. Measurements
/// move independently of Compare's observable state and only the top row and a
/// pending target publish frames. The content origin and row frames are reduced
/// together so they describe the same layout pass.
private struct CompareIndependentViewport<Scope: Equatable, Row: View>: View {
    let rows: [ChapterVerseRow]
    let compact: Bool
    let topMargin: CGFloat
    let bottomMargin: CGFloat
    let renderingKey: String
    let scope: Scope
    let jumpRevision: UUID?
    let currentJump: () -> CompareIndependentScrollCommand?
    let peer: CompareIndependentScrollCommand?
    let selectionCoordinate: UUID
    let selectionColumn: Int
    let isCurrent: () -> Bool
    let initialAnchor: () -> CompareBookmarkAnchor?
    let observe: (CompareBookmarkAnchor, CompareIndependentScrollOrigin) -> Void
    let userPhase: (Bool) -> Void
    let userMoved: () -> Void
    let beganWheel: () -> Void
    let presenterSource: ComparePresenterSource?
    @ViewBuilder let row: (ChapterVerseRow) -> Row

    @Environment(\.displayScale) private var displayScale
    @State private var position = ScrollPosition(idType: Int.self)
    @State private var coordinate = UUID()
    @State private var pending: Placement?
    @State private var reading = Reading()
    #if os(macOS)
    @State private var fitsSource = false

    private func relayToAudience(_ input: PresenterRelativeScroll) -> Bool {
        guard reading.current, isCurrent(), let native = reading.nativeViewport, native.height > 0,
              native.end <= 1, pending == nil || pending?.stamp == reading.settledStamp,
              let presenterSource else { return false }
        return presenterSource.relay?(input) == true
    }
    #endif

    private struct Placement: Equatable {
        var stamp = UUID()
        let command: CompareIndependentScrollCommand
        var correction: Correction?
        var corrections = 0
        var atStart = false
    }

    private struct Correction: Equatable {
        let fromOffset: CGFloat
        let fromCrop: CGFloat
    }

    @MainActor private final class Reading {
        var current = false
        var user = false
        var wheelUntil: TimeInterval = 0
        var latestMeasurement: CompareIndependentMeasurements?
        var presenterFrames = ComparePresenterFrames()
        var nativeViewport: CompareScrollViewport?
        var settledStamp: UUID?
        var acknowledgedCorrection: UUID?
        var lastJump: UUID?
        var lastAnchor: CompareBookmarkAnchor?
        var fingerprint: (key: String, width: CGFloat, scale: CGFloat, value: String)?
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if rows.isEmpty {
                    Text("No Text in This Passage").foregroundStyle(.secondary)
                }
                ForEach(rows, id: \.verseNum) { item in
                    row(item)
                        .id(item.verseNum)
                        .background {
                            GeometryReader { geometry in
                                Color.clear.preference(key: CompareIndependentMeasurementKey.self,
                                                       value: measurement(for: item.verseNum, geometry: geometry))
                                    .preference(key: ComparePresenterFramesKey.self,
                                        value: presenterCellFrame(item, geometry: geometry))
                            }
                            .allowsHitTesting(false)
                        }
                }
            }
            .scrollTargetLayout()
            .padding(compact ? 8 : 16)
            .background {
                GeometryReader { geometry in
                    let space = NamedCoordinateSpace.named(coordinate)
                    Color.clear.preference(key: CompareIndependentMeasurementKey.self,
                        value: .init(content: .init(frame: geometry.frame(in: space).offsetBy(dx: 0, dy: -topMargin),
                                                   viewportHeight: max(0, (geometry.bounds(of: space)?.height ?? 0) - topMargin))))
                        .preference(key: ComparePresenterFramesKey.self,
                                    value: presenterSource?.measure(geometry, in: coordinate) ?? .init())
                }
                .allowsHitTesting(false)
            }
        }
        .coordinateSpace(name: coordinate)
        .contentMargins(.top, topMargin, for: .scrollContent)
        .contentMargins(.bottom, bottomMargin, for: .scrollContent)
        .scrollPosition($position, anchor: .top)
        .modifier(CompareOutlineViewport(coordinate: selectionCoordinate, scope: .column(selectionColumn)))
        .onScrollGeometryChange(for: CompareScrollViewport.self) { CompareScrollViewport($0) } action: { previous, viewport in
            reading.nativeViewport = viewport
            #if os(macOS)
            let fits = viewport.height > 0 && viewport.end <= 1
            if fitsSource != fits { fitsSource = fits }
            #endif
            if reading.current, isCurrent(), previous.offset != viewport.offset,
               reading.user || ProcessInfo.processInfo.systemUptime <= reading.wheelUntil {
                userMoved()
            }
            // Scroll geometry and the lazy row preference can arrive in
            // either order. Reconcile only a matching pair in didMeasure.
            if let measured = reading.latestMeasurement,
               pending != nil || reading.user || position.isPositionedByUser ||
                ProcessInfo.processInfo.systemUptime <= reading.wheelUntil {
                didMeasure(measured)
            }
            publishPresenterSample()
        }
        .onPreferenceChange(CompareIndependentMeasurementKey.self) { measured in
            didMeasure(measured)
            publishPresenterSample()
        }
        .onPreferenceChange(ComparePresenterFramesKey.self) { measured in
            reading.presenterFrames = measured
            publishPresenterSample()
        }
        .onScrollPhaseChange { _, phase in
            guard reading.current, isCurrent() else { return }
            switch phase {
            case .interacting, .decelerating:
                if !reading.user {
                    beginUserScroll()
                    reading.user = true
                    userPhase(true)
                }
            case .idle:
                if reading.user, let latest = reading.latestMeasurement { didMeasure(latest) }
                reading.user = false
                userPhase(false)
            default: break
            }
        }
        #if os(macOS)
        .background {
            CompareWheelRegion(scope: presenterSource?.scope, relay: relayToAudience) {
                guard reading.current, isCurrent() else { return }
                beginUserScroll()
                reading.wheelUntil = ProcessInfo.processInfo.systemUptime + 0.25
                beganWheel()
            }
            .allowsHitTesting(false)
        }
        .accessibilityActions {
            if fitsSource, let source = presenterSource, source.relay != nil,
               !PresenterSession.shared.held, !PresenterSession.shared.blank,
               let pages = PresenterSession.shared.preview.first(where: { $0.column == source.scope.columnIdentity })?.pages {
                if pages.canAdvance {
                    Button("Scroll Presenter Down") { _ = relayToAudience(.init(delta: 1, unit: .pages)) }
                }
                if pages.canGoBack {
                    Button("Scroll Presenter Up") { _ = relayToAudience(.init(delta: -1, unit: .pages)) }
                }
            }
        }
        #endif
        .onChange(of: jumpRevision) {
            guard reading.current, isCurrent(), let jump = currentJump(), reading.lastJump != jump.id else { return }
            place(jump)
        }
        .onChange(of: peer) {
            guard reading.current, isCurrent(), let peer, !reading.user,
                  ProcessInfo.processInfo.systemUptime > reading.wheelUntil,
                  pending?.command.origin != .jump || pending?.stamp == reading.settledStamp else { return }
            place(peer)
        }
        .onChange(of: renderingKey) {
            guard reading.current, isCurrent(), !reading.user else { return }
            if let pending, pending.command.origin == .jump, pending.stamp != reading.settledStamp { return }
            if let anchor = reading.lastAnchor, let semantic = CompareBookmarkAnchor(verse: anchor.verse) {
                place(.init(anchor: semantic, origin: .restore))
            }
        }
        .task(id: scope) {
            reading.current = false
            reading.lastAnchor = nil
            reading.latestMeasurement = nil
            reading.settledStamp = nil
            reading.acknowledgedCorrection = nil
            reading.user = false
            reading.wheelUntil = 0
            pending = nil
            await Task.yield()
            guard !Task.isCancelled, isCurrent() else { return }
            reading.current = true
            if let jump = currentJump(), reading.lastJump != jump.id {
                place(jump)
            } else if let anchor = initialAnchor() {
                place(.init(anchor: anchor, origin: .restore))
            } else if let verse = rows.first?.verseNum,
                      let anchor = CompareBookmarkAnchor(verse: verse) {
                let top = CompareIndependentScrollCommand(anchor: anchor, origin: .restore)
                place(top, atStart: true)
            }
        }
        .task(id: pending?.stamp) {
            guard let placement = pending, placement.correction != nil else { return }
            // The updated placement stamp asks the row to publish another
            // layout sample. Wait until SwiftUI processes that change before
            // retrying a point command that the ID placement may supersede.
            await Task.yield()
            guard !Task.isCancelled, reading.current, isCurrent(),
                  pending?.stamp == placement.stamp else { return }
            reading.acknowledgedCorrection = placement.stamp
            if let measured = reading.latestMeasurement { didMeasure(measured) }
            publishPresenterSample()
        }
        .onDisappear {
            reading.current = false
        }
    }

    private func publishPresenterSample() {
        guard reading.current, isCurrent(), let presenterSource, let native = reading.nativeViewport,
              pending == nil || pending?.stamp == reading.settledStamp else { return }
        if let sample = presenterSource.position(reading.presenterFrames, offset: native.offset, end: native.end,
            viewportHeight: native.height, topInset: native.topInset, bottomInset: native.bottomInset,
            actionClearance: bottomMargin) {
            presenterSource.publish(sample, pending?.command.origin == .restore)
        }
    }

    private func presenterCellFrame(_ row: ChapterVerseRow, geometry: GeometryProxy) -> ComparePresenterFrames {
        guard let presenterSource, row.bookId == presenterSource.scope.edition.book,
              row.chapter == presenterSource.scope.edition.chapter else { return .init() }
        return presenterSource.measure(geometry, in: coordinate, verse: row.verseNum)
    }

    private func measurement(for verse: Int, geometry: GeometryProxy) -> CompareIndependentMeasurements {
        let frame = geometry.frame(in: .named(coordinate))
        guard frame.minY.isFinite, frame.height.isFinite, frame.height > 0 else { return .init() }
        // ScrollGeometry's zero is the opening edge. In the named frame the
        // content margin belongs to the header and the first row starts below
        // it. Use the same reading line for a bookmark, its crop and the ID jump.
        let row = CompareIndependentRowFrame(verse: verse, minY: frame.minY - topMargin, height: frame.height)
        let top = row.crossesTop || (0...32).contains(row.minY) ? row : nil
        let target = pending.flatMap {
            $0.command.anchor.verse == verse ? CompareIndependentMeasurements.Target(stamp: $0.stamp, row: row) : nil
        }
        return .init(top: top, target: target)
    }

    private func place(_ command: CompareIndependentScrollCommand, atStart: Bool = false) {
        if command.origin == .jump { reading.lastJump = command.id }
        // SwiftUI's logical ID jump materializes the requested lazy row. The
        // exact correction, when supported by fresh measurements, follows it.
        reading.user = false
        reading.wheelUntil = 0
        reading.settledStamp = nil
        reading.acknowledgedCorrection = nil
        pending = Placement(command: command, atStart: atStart)
        if atStart {
            position.scrollTo(edge: .top)
        } else {
            position.scrollTo(id: command.anchor.verse, anchor: .top)
        }
    }

    private func beginUserScroll() {
        if pending != nil { pending = nil }
        reading.settledStamp = nil
        reading.acknowledgedCorrection = nil
    }

    private func layoutFingerprint(width: CGFloat) -> String {
        if let fingerprint = reading.fingerprint, fingerprint.key == renderingKey,
           fingerprint.width == width, fingerprint.scale == displayScale {
            return fingerprint.value
        }
        let key = JSON.stableJSON([.string(JSString(renderingKey)), .number(Double(width)), .number(Double(displayScale))])
        let fingerprint = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        reading.fingerprint = (renderingKey, width, displayScale, fingerprint)
        return fingerprint
    }


    private func didMeasure(_ measured: CompareIndependentMeasurements) {
        guard reading.current, isCurrent(), let content = measured.content,
              content.frame.width > 0, content.frame.width.isFinite, content.frame.minY.isFinite,
              content.frame.height.isFinite, content.viewportHeight.isFinite,
              displayScale > 0, displayScale.isFinite else { return }
        if let jump = currentJump(), jump.id != reading.lastJump {
            place(jump)
            return
        }
        reading.latestMeasurement = measured
        let origin = content.frame
        let fingerprint = layoutFingerprint(width: origin.width)
        if pending != nil, position.isPositionedByUser {
            beginUserScroll()
        }
        if var placement = pending {
            guard let target = measured.target, target.stamp == placement.stamp,
                  let native = reading.nativeViewport, native.offset.isFinite, native.end.isFinite else { return }
            let tolerance = 1 / displayScale
            let current = -origin.minY
            let rowCrop = -target.row.minY
            // SwiftUI can publish an estimated frame for a lazy row before the
            // ID request reaches it. A point request needs a live viewport
            // sample, and the initial ID needs to reach the top or a scroll edge.
            guard abs(current - native.offset) <= max(1, tolerance) else { return }
            if placement.corrections == 0, !placement.atStart, abs(rowCrop) > max(2, tolerance) {
                let visible = target.row.minY < content.viewportHeight
                    && target.row.minY + target.row.height > 0
                let atLeadingRow = target.row.verse == rows.first?.verseNum
                    && native.offset <= tolerance && (0...32).contains(target.row.minY)
                guard visible, native.offset >= native.end - tolerance || atLeadingRow else { return }
            }
            if let last = placement.correction,
               abs(last.fromOffset - native.offset) <= tolerance,
               abs(last.fromCrop - rowCrop) <= tolerance {
                guard reading.acknowledgedCorrection == placement.stamp else { return }
            }
            let cropCorrection = placement.command.anchor.precision?.correction(
                layout: fingerprint, rowHeight: Double(target.row.height), currentCrop: Double(rowCrop))
            let relativeCorrection = cropCorrection ?? Double(-rowCrop)
            // Native offset and row geometry now describe the same placement.
            // Adding the remaining row delta corrects for lazy-layout drift.
            let proposed = placement.atStart ? 0 : native.offset + CGFloat(relativeCorrection)
            let requested = min(native.end, max(0, proposed))
            if proposed.isFinite, abs(requested - native.offset) > tolerance, placement.corrections < 3 {
                placement.corrections += 1
                placement.correction = Correction(fromOffset: native.offset, fromCrop: rowCrop)
                placement.stamp = UUID()
                reading.acknowledgedCorrection = nil
                let crop = rowCrop + (requested - native.offset)
                if placement.corrections == 1,
                   let unit = CompareRowPlacement.anchorY(crop: crop, row: target.row.height, viewport: native.height) {
                    position.scrollTo(id: target.row.verse, anchor: UnitPoint(x: 0.5, y: unit))
                } else {
                    // Oversized rows and unresponsive ID jumps still have
                    // a bounded point-based fallback with fresh geometry.
                    position.scrollTo(y: requested)
                }
                pending = placement
                return
            }
            guard placement.stamp != reading.settledStamp else { return }
            reading.settledStamp = placement.stamp
            // Keep the target measurable for later lazy re-estimation. A newer
            // command, scope change or genuine user scroll drops this placement.
            publish(measured.top ?? target.row, fingerprint: fingerprint, origin: placement.command.origin)
            return
        }
        guard let row = measured.top, origin.minY <= 1 / displayScale,
              let native = reading.nativeViewport, abs(native.offset + origin.minY) <= 1 else { return }
        if reading.user || position.isPositionedByUser
            || ProcessInfo.processInfo.systemUptime <= reading.wheelUntil {
            publish(row, fingerprint: fingerprint, origin: .user)
        } else if reading.lastAnchor == nil {
            publish(row, fingerprint: fingerprint, origin: .restore)
        }
    }

    private func publish(_ row: CompareIndependentRowFrame, fingerprint: String, origin: CompareIndependentScrollOrigin) {
        let crop = (-row.minY * displayScale).rounded() / displayScale
        // Pixel rounding in a half-point line must not accumulate over
        // repeated Back and Forward visits to an unchanged layout.
        let precision: CompareBookmarkPrecision?
        if let target = pending?.command.anchor, target.verse == row.verse,
           let saved = target.precision,
           let delta = saved.correction(layout: fingerprint, rowHeight: Double(row.height), currentCrop: Double(-row.minY)),
           abs(delta) <= 1 {
            precision = saved
        } else {
            precision = CompareBookmarkPrecision(crop: Double(crop), rowHeight: Double(row.height), layout: fingerprint)
        }
        guard let anchor = CompareBookmarkAnchor(verse: row.verse, precision: precision),
              anchor != reading.lastAnchor || origin == .peer else { return }
        reading.lastAnchor = anchor
        observe(anchor, origin)
    }
}

/// A persisted Compare column. Keep the raw object so older clients retain their metadata.
struct CompareColumn: Identifiable {
    let id: Int
    let record: JSObject
    let text: String
    private let storedAddress: PassageAliases.Chapter
    let address: PassageAliases.Chapter
    var book: String { address.bookId }
    var chapter: Int { address.chapter }

    init?(id: Int, record: JSObject, anchor: BibleState) {
        guard let text = record["textId"]?.stringValue?.string else { return nil }
        self.id = id
        self.record = record
        self.text = text.lowercased()
        let fallback = Self.address(of: anchor, in: text)
        let savedChapter = record["chapter"]?.numberValue.flatMap(Int.init(exactly:))
        let savedBook = record["bookId"]?.stringValue?.string ?? (savedChapter == nil ? fallback.bookId : anchor.bookId)
        let chapter = savedChapter ?? (savedBook != fallback.bookId && savedBook == anchor.bookId ? anchor.chapter : fallback.chapter)
        storedAddress = PassageAliases.Chapter(bookId: savedBook, chapter: chapter)
        address = PassageAliases.resolve(savedBook, chapter: chapter, textId: self.text)
    }

    init(id: Int, text: String, anchor: BibleState) {
        let address = Self.address(of: anchor, in: text)
        var record = JSObject()
        record["textId"] = .string(JSString(text))
        record["bookId"] = .string(JSString(address.bookId))
        record["chapter"] = .number(Double(address.chapter))
        self.id = id
        self.record = record
        self.text = text.lowercased()
        storedAddress = address
        self.address = address
    }

    static func address(of anchor: BibleState, in text: String) -> PassageAliases.Chapter {
        PassageAliases.map(anchor.bookId, chapter: anchor.chapter, from: anchor.translation, to: text)
    }

    func mappedVerse(_ verse: Int, from source: BibleState) -> Int? {
        guard let mapped = PsalmSuperscription.verseCounterpart(source.bookId, chapter: source.chapter, verse: verse,
                                                               from: source.translation, to: text) else { return verse }
        return mapped.chapter == chapter ? mapped.verse : nil
    }

    func follows(_ anchor: BibleState) -> Bool {
        !isPinned && address == Self.address(of: anchor, in: text)
    }

    var isPinned: Bool { record["nativePinnedPassage"]?.boolValue == true }

    var legacyScrollVerse: Int? {
        record["scrollPos"]?.objectValue?["verseNum"]?.numberValue.flatMap(Int.init(exactly:))
    }

    static func followPassageChange(_ value: JSValue?, from old: BibleState, to new: BibleState) -> JSValue? {
        // Keep saved followers aligned during reader navigation while Compare is off.
        guard old.bookId != new.bookId || old.chapter != new.chapter || old.translation != new.translation,
              let records = value?.arrayValue else { return value }
        return .array(records.enumerated().map { index, value in
            guard var record = value.objectValue,
                  let column = CompareColumn(id: index, record: record, anchor: old),
                  !column.isPinned else { return value }
            guard column.follows(old) else {
                // Legacy records imply independence when they differ from the anchor.
                record["nativePinnedPassage"] = .bool(true)
                return .object(record)
            }
            let target = address(of: new, in: column.text)
            if column.address != target {
                record.remove("scrollPos")
            }
            if CompareColumn(id: index, record: record, anchor: new)?.address != target || column.address != target {
                record["bookId"] = .string(JSString(target.bookId))
                record["chapter"] = .number(Double(target.chapter))
            }
            return .object(record)
        })
    }

    static func resolved(in state: JSObject) -> [CompareColumn] {
        let saved = state["compareColumns"]?.arrayValue ?? []
        let anchor = BibleState(state)
        let valid = saved.enumerated().compactMap { index, value in
            value.objectValue.flatMap { CompareColumn(id: index, record: $0, anchor: anchor) }
        }
        if !valid.isEmpty { return valid }
        // Before the asynchronous availability check only the source is known.
        // History and Presenter must not see an invented translation meanwhile.
        return [CompareColumn(id: 0, text: anchor.translation, anchor: anchor)]
    }

    static func contains(_ origin: CompareBookmarkColumn, in state: JSObject) -> Bool {
        let matches = resolved(in: state).filter { $0.selectionBookmarkColumn?.id == origin.id }
        return matches.count == 1 && matches[0].selectionBookmarkColumn == origin
    }

    static func hasSavedColumns(in state: JSObject) -> Bool {
        state["compareColumns"]?.arrayValue?.contains {
            $0.objectValue?["textId"]?.stringValue != nil
        } == true
    }

    var bookmarkColumn: CompareBookmarkColumn? {
        guard let id = CompareViewports.columnID(in: record),
              let destination = CompareBookmarkDestination(textID: text, bookID: storedAddress.bookId,
                                                           chapter: storedAddress.chapter) else { return nil }
        return CompareBookmarkColumn(id: id, destination: destination)
    }

    /// Selection metadata uses the effective displayed alias, while viewport
    /// bookmarks keep their older stored-address identity for compatibility.
    var selectionBookmarkColumn: CompareBookmarkColumn? {
        guard let id = CompareViewports.columnID(in: record),
              let destination = CompareBookmarkDestination(textID: text, bookID: book, chapter: chapter) else { return nil }
        return CompareBookmarkColumn(id: id, destination: destination)
    }

    var historyKey: String { destinationKey + (isPinned ? ":pinned" : "") }

    var destinationKey: String { "\(text):\(book):\(chapter)" }

    static func passageKey(_ state: BibleState, _ columns: [CompareColumn]) -> String {
        let destinations = columns.map { "\($0.id):\($0.historyKey)" }.joined(separator: ",")
        return "\(state.translation)|\(state.bookId)|\(state.chapter)|\(destinations)"
    }

    var label: String {
        "\(Reference.readerChapterLabel(book, chapter, textId: text)) · \(textInfo(text).short)"
    }
}

struct ComparePresentationConfiguration: Hashable {
    let passage: String
    let syncScrolling: Bool
    let columnOrder: [UUID?]

    init(state: JSObject, columns: [CompareColumn]) {
        passage = CompareColumn.passageKey(BibleState(state), columns)
        // Duplicate passages still have distinct pane ownership. Their swap
        // invalidates old-order geometry without changing stored passage keys.
        columnOrder = columns.map { $0.bookmarkColumn?.id }
        syncScrolling = state["compareSyncScroll"]?.boolValue ?? true
    }
}

private struct CompareSelectionCell: Hashable {
    let column: Int
    let book: String
    let chapter: Int
    let verse: Int
}

/// A gap belongs to the alignment, never to a verse selection or clipboard.
private struct CompareGap: View {
    let title: String
    let detail: String
    @State private var explaining = false

    var body: some View {
        Button { explaining.toggle() } label: {
            Label(title, systemImage: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(minHeight: 32)
                .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .optionHover()
        .accessibilityHint(detail)
        .help(detail)
        .popover(isPresented: $explaining) {
            Text(detail).font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(idealWidth: 230, maxWidth: 245, alignment: .leading)
                .padding(14)
                #if os(iOS)
                .presentationCompactAdaptation(.popover)
                #endif
        }
    }
}

private struct CompareSelectionBounds: PreferenceKey {
    static var defaultValue: [CompareSelectionCell: [Anchor<CGRect>]] { [:] }
    static func reduce(value: inout [CompareSelectionCell: [Anchor<CGRect>]], nextValue: () -> [CompareSelectionCell: [Anchor<CGRect>]]) {
        value.merge(nextValue(), uniquingKeysWith: +)
    }
}

/// Evaluate the native selection menus after the overlay builds its view.
private struct DeferredCompareSelectionBar: View {
    let content: () -> AnyView

    var body: some View { content() }
}

#if os(macOS)
/// Keep the live audience measurement dependency in this small overlay, rather
/// than rebuilding every Compare row for each audience scroll sample.
private struct ComparePresenterCoverageOverlay: View {
    @Environment(AppModel.self) private var app
    let tabId: String
    let columns: [CompareColumn]
    let bounds: [CompareSelectionCell: [Anchor<CGRect>]]
    let viewports: [CompareSelectionViewportScope: CGRect]
    let coordinateSpace: UUID
    let liftedColumn: Int?

    var body: some View {
        GeometryReader { geometry in
            if app.presenterOpen, let presentation = app.comparePresentation,
               presentation.visit.tabID == tabId, presentation.visit.workspaceID == app.currentSessionId,
               presentation.visit.generation == app.navigationGestureGeneration,
               let tab = app.activeTab, tab.id == tabId,
               presentation.visit.configuration == ComparePresentationConfiguration(state: tab.state, columns: columns) {
                ForEach(presentation.panes.map(\.column)) { descriptor in
                    if let coverage = app.comparePresenterCoverage[descriptor.id], coverage.visit == presentation.visit,
                       coverage.column == descriptor, liftedColumn != descriptor.columnID {
                        outline(coverage, geometry: geometry)
                    }
                }
            }
        }
        .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }

    private func outline(_ coverage: AppModel.ComparePresenterCoverage, geometry: GeometryProxy) -> some View {
        let column = coverage.column
        let pieces = bounds.filter {
            $0.key.column == column.columnID && $0.key.book == column.edition.book
                && $0.key.chapter == column.edition.chapter
        }.flatMap { cell, anchors in
            anchors.compactMap { coverage.range.portion(of: cell.verse, in: geometry[$0]) }
        }
        let obstacles = bounds.filter { $0.key.column != column.columnID }.values
            .flatMap { $0.map { geometry[$0] } }
        let rectangles = readerJoinedSelectionRectangles(pieces, obstacles: obstacles)
        let origin = geometry.frame(in: .named(coordinateSpace)).origin
        let viewport = viewports[.column(column.columnID)] ?? viewports[.shared] ?? .zero
        let clip = viewport.offsetBy(dx: -origin.x, dy: -origin.y)
        let tint: Color = coverage.paused ? .orange : .secondary
        return ZStack {
            ForEach(Array(rectangles.enumerated()), id: \.offset) { _, rect in
                RoundedRectangle(cornerRadius: 10)
                    .fill(tint.opacity(0.025))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(tint.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [7, 5]))
                    }
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
            }
        }
        .mask { Path(clip).fill(.white) }
    }
}
#endif

struct CompareSelectedPassage: Equatable {
    let column: Int
    let destination: String
    let edition: ChapterEdition
    var scope: String { "\(column)|\(destination)|\(edition.key)" }
}

/// Match the incoming reader intent and history visit independently of the
/// loaded chapter, which can stay mounted when history restores an older selection.
private struct CompareReaderSelectionIntent: Equatable {
    let edition: ChapterEdition
    let verse: Int?
    let selection: Set<Int>
    let historyRevision: UUID?
    let savedSelection: JSValue?
    let manualSelection: JSValue?
}

private struct CompareLocalSelectionWrite {
    let passage: String
    let intent: CompareReaderSelectionIntent
    let jumpRevision: UUID?
}

struct CompareSelectionSnapshot: Equatable {
    let passage: String
    let readerVerse: Int?
    let readerSelection: Set<Int>
    let readerSavedSelection: JSValue?
    let manualSavedSelection: JSValue?
    let target: CompareSelectedPassage?
    let selection: ReaderVerseSelection
}

struct CompareView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.displayScale) private var displayScale
    let tabId: String
    #if os(iOS)
    var readerControls: AnyView? = nil
    var readerDock: IOSReaderDock? = nil
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var scriptureTypeScale = 1.0
    #endif

    private var hiddenAnnotations: Set<String> {
        Set((app.findTab(tabId)?.state["hiddenAnnotations"]?.arrayValue ?? []).compactMap { $0.stringValue?.string })
    }

    private var hideSuppliedWords: Bool { hiddenAnnotations.contains(AnnotationFilters.kjvaSuppliedWords) }

    private var scriptureFontSize: Double {
        #if os(iOS)
        app.fontSize * scriptureTypeScale
        #else
        app.fontSize
        #endif
    }

    private var prefersStackedComparison: Bool {
        #if os(iOS)
        dynamicTypeSize.isAccessibilitySize
        #else
        false
        #endif
    }
    @State private var rows: [Int: [Int: ChapterVerseRow]] = [:]
    @State private var independentRows: [Int: [ChapterVerseRow]] = [:]

    private struct ColumnBook: Hashable {
        let book: String
        let edition: String

        init(_ column: CompareColumn) {
            book = column.book
            edition = column.text
        }
    }

    @State private var chapterNumbers: [ColumnBook: [Int]] = [:]
    private struct EditionChapter: Hashable {
        let text: String
        let book: String
        let chapter: Int

        init(_ row: ChapterVerseRow, text: String) {
            self.text = text
            book = row.bookId
            chapter = row.chapter
        }
    }

    private struct TagChapter: Hashable {
        let book: String
        let chapter: Int

        init(_ row: ChapterVerseRow) {
            book = row.bookId
            chapter = row.chapter
        }
    }

    @State private var chapterTags = ChapterAnnotationSnapshot<TagChapter, [Int: [TagLite]]>()
    @State private var markerRetry = 0
    @State private var chapterNoteCounts = ChapterAnnotationSnapshot<EditionChapter, [Int: Int]>()
    @State private var chapterPersonalLinks = ChapterAnnotationSnapshot<EditionChapter, Set<Int>>()
    @State private var chapterHighlights = ChapterAnnotationSnapshot<EditionChapter, [Int: [Highlight]]>()
    @State private var loadedPassage: String?
    @State private var translationOptions: (source: ChapterEdition, ids: Set<String>)?

    private var eligibleComparisonEditions: Set<String> {
        guard let options = translationOptions, options.source == ChapterEdition(state) else { return [] }
        return options.ids
    }
    @State private var canLinkScrolling = false
    @State private var explainingMovement: String?
    @State private var compareWidth: CGFloat = 0
    @State private var compareHeight: CGFloat = 0
    @State private var comparisonSafeBottom: CGFloat = 0
    @State private var compareSelection = ReaderVerseSelection()
    @State private var localSelectionWrite: CompareLocalSelectionWrite?
    @State private var pickedReferenceRequestID = UUID()
    @State private var pickedColumnJump: ComparePickedColumnJump?
    @State private var handledPickedColumnJump: UUID?
    @State private var comparisonOverlayCoordinate = UUID()
    @State private var selectionBarFrame: CGRect?
    @State private var selectionViewportFrames: [CompareSelectionViewportScope: CGRect] = [:]
    @State private var selectedPassage: CompareSelectedPassage?
    @State private var copiedSelection = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(macOS)
    @FocusState private var selectionHasKeyboardFocus: Bool
    @State private var presentationOwner = UUID()
    @State private var presentationFocus: PresentationFocus?
    @State private var releasedPickedPresentation: UUID?

    private struct PresentationFocus {
        let target: CompareSelectedPassage
        let navigationGeneration: UInt64
    }
    #endif
    private enum ColumnPickerSurface: Equatable {
        case sheet
        case popover(Int)
    }

    private struct ColumnPickerOpening: Identifiable {
        let id = UUID()
        let surface: ColumnPickerSurface
        let adding: Bool
        let column: CompareColumn
        var target: CompareColumn
        var visit: UInt64
        var columnOrder: [CompareBookmarkColumn?]
    }

    @State private var columnPickerOpening: ColumnPickerOpening?
    @State private var tagging: VerseTagTarget?
    @State private var independentVisibleVerses: [Int: Int] = [:]
    @State private var independentScrollCommands: [Int: CompareIndependentScrollCommand] = [:]
    @State private var visibleStackedVerses: [Int: Set<Int>] = [:]
    @State private var scrollingColumn: Int?
    @State private var lastScrolledColumn: Int?
    @State private var visibleAlignedVerses: Set<Int> = []
    @State private var columnViewportArrival: ColumnViewportArrival?
    @State private var arrivingAlignedAnchor: (passage: String, verse: Int)?
    @State private var arrivingAlignedOffset: (passage: String, offset: CGFloat)?
    @State private var arrivingIndependentAnchors: (passage: String, anchors: [Int: CompareBookmarkAnchor])?
    @State private var sharedScrollPosition = ScrollPosition()
    @State private var restoredSharedScroll: SharedViewportScope?
    @State private var sharedUserScroll: SharedViewportScope?
    @State private var sharedCoordinateSpace = UUID()
    @State private var sharedPrecision = SharedPrecisionReading()
    @State private var sharedPrecisionPlacement: SharedPrecisionPlacement?

    private struct ViewportScope: Equatable {
        let passage: String
        let historyRevision: UUID?
    }

    private struct SharedViewportScope: Equatable {
        let viewport: ViewportScope
        let layout: ComparisonLayout
        let configuration: CompareActiveVisitContext?

        var key: String { "\(layout.rawValue)|\(viewport.passage)" }
    }

    private struct SharedViewportTaskScope: Equatable {
        let viewport: SharedViewportScope
        let ready: Bool
    }

    private struct SharedRowAddress: Equatable {
        let verse: Int
        var columnID: UUID?
    }

    private struct SharedRowFrame: Equatable {
        let address: SharedRowAddress
        let scope: SharedViewportScope
        let minY: CGFloat
        let height: CGFloat

        var crossesTop: Bool { minY <= 0 && minY + height > 0 }
    }

    private struct SharedMeasurements: Equatable {
        struct Content: Equatable {
            let scope: SharedViewportScope
            let originY: CGFloat
        }

        struct Target: Equatable {
            let stamp: UUID
            let row: SharedRowFrame
        }

        var content: Content?
        var top: SharedRowFrame?
        var target: Target?
    }

    private struct SharedMeasurementKey: PreferenceKey {
        static let defaultValue = SharedMeasurements()

        static func reduce(value: inout Value, nextValue: () -> Value) {
            let next = nextValue()
            if let content = next.content { value.content = content }
            if let target = next.target { value.target = target }
            if let row = next.top {
                if let top = value.top {
                    if row.crossesTop ? (!top.crossesTop || row.minY > top.minY)
                        : (!top.crossesTop && row.minY < top.minY) {
                        value.top = row
                    }
                } else {
                    value.top = row
                }
            }
        }
    }

    private struct SharedNativeSample: Equatable {
        let scope: SharedViewportScope
        let viewport: CompareScrollViewport
    }

    private struct SharedPrecisionPlacement: Equatable {
        let scope: SharedViewportScope
        let anchor: CompareBookmarkAnchor
        var stamp = UUID()
        var attempts = 0
    }

    @MainActor private final class SharedPrecisionReading {
        // Native scroll samples and wheel leases are imperative bookkeeping.
        // Updating them must not invalidate the comparison's rendered content.
        var restoringSource = false
        var sharedMeasuredOffset: (scope: SharedViewportScope, offset: CGFloat)?
        #if os(macOS)
        var sharedWheelDriver: (scope: SharedViewportScope, deadline: TimeInterval)?
        var wheelDriver: (deadline: TimeInterval, column: Int)?
        #endif
        var native: SharedNativeSample?
        var measured: SharedMeasurements?
        var presenterFrames = ComparePresenterFrames()
        var userOffset: CGFloat?
        var acknowledgedStamp: UUID?
        var rendering = CompareRenderingCache()
        var fingerprint: (layout: ComparisonLayout, rendering: String, width: CGFloat, scale: CGFloat, value: String)?
    }

    private struct ViewportTaskScope: Equatable {
        let viewport: ViewportScope
        let ready: Bool
    }

    private func viewportScope(_ passage: String) -> ViewportScope {
        ViewportScope(passage: passage, historyRevision: historyRevision(for: passage))
    }

    private func isCurrentViewport(_ scope: ViewportScope, layout: ComparisonLayout) -> Bool {
        scope == viewportScope(scope.passage) && isCurrentLoadedLayout(layout, passage: scope.passage)
    }

    private func sharedViewportScope(_ passage: String, layout: ComparisonLayout) -> SharedViewportScope {
        SharedViewportScope(viewport: viewportScope(passage), layout: layout,
                            configuration: app.compareVisitContext(for: tabId, layout: layout))
    }

    private func isCurrentSharedViewport(_ scope: SharedViewportScope) -> Bool {
        isCurrentViewport(scope.viewport, layout: scope.layout)
            && scope.configuration == app.compareVisitContext(for: tabId, layout: scope.layout)
    }
    #if os(macOS)
    @State private var columnDragToken = UUID()
    @State private var nativeColumnDrag = CompareColumnDragController()
    @State private var columnDropTarget: Int?
    @State private var liftedColumn: Int?
    @State private var columnWeights: [Int: CGFloat] = [:]
    @State private var resizeStart: [Int: CGFloat]?
    #endif

    #if os(macOS)
    @State private var separateStudy: PassageStudyPreview?
    #endif

    private struct VerseTagTarget: Identifiable {
        let id = UUID()
        let range: TagRange
        let label: String
    }
    @AppStorage("showVerseNumbers") private var showVerseNumbers = true

    var state: BibleState { BibleState(app.findTab(tabId)?.state ?? JSObject()) }
    var columns: [CompareColumn] {
        CompareColumn.resolved(in: app.findTab(tabId)?.state ?? JSObject())
    }

    private var syncScrolling: Bool {
        app.findTab(tabId)?.state["compareSyncScroll"]?.boolValue ?? true
    }

    private func canShowIndependentPanes(width: CGFloat, count: Int) -> Bool {
        #if os(iOS)
        count > 1
        #else
        guard count > 1, !prefersStackedComparison else { return false }
        return width >= CGFloat(count) * 260
        #endif
    }

    private typealias ComparisonLayout = CompareActiveVisitContext.Layout

    private struct ColumnViewportArrival {
        let viewport: ViewportScope
        var passage: String { viewport.passage }
        let verses: [Int: Int]
        let independent: [Int: CompareBookmarkAnchor]
        let preferredColumns: [Int]
        let alignedVerse: Int?
        let alignedOffset: CGFloat?
    }

    private func canAlign(_ column: CompareColumn, to source: BibleState) -> Bool {
        column.follows(source) && CompareEditionPolicy.compatibleSection(
            source.bookId, chapter: source.chapter, from: source.translation, to: column.text)
    }

    private func comparisonLayout(_ columns: [CompareColumn], source: BibleState, width: CGFloat,
                                  syncing: Bool? = nil) -> ComparisonLayout {
        let following = columns.allSatisfy { canAlign($0, to: source) }
        let linked = (syncing ?? syncScrolling) && (columns.count < 2 || canLinkScrolling)
        #if os(iOS)
        // Compact screens keep real columns; horizontal overflow supplies their
        // reading width instead of changing the comparison into stacked texts.
        return following && linked ? .aligned : .independent
        #else
        if canShowIndependentPanes(width: width, count: columns.count), !linked || !following {
            return .independent
        }
        return following ? .aligned : .stacked
        #endif
    }

    #if os(iOS)
    private var phoneColumnMinimum: CGFloat { dynamicTypeSize.isAccessibilitySize ? 280 : 180 }

    private func phoneCanvasWidth(count: Int, viewport: CGFloat) -> CGFloat {
        max(viewport, CGFloat(count) * phoneColumnMinimum + CGFloat(max(0, count - 1)) * 12 + 24)
    }

    private func phoneColumnWidth(count: Int) -> CGFloat {
        let count = max(1, count)
        return (phoneCanvasWidth(count: count, viewport: compareWidth) - 24 - CGFloat(count - 1) * 12) / CGFloat(count)
    }
    #endif

    #if os(iOS)
    // Keep the horizontal canvas separate from the full reader's lifecycle modifiers.
    // Older supported Swift compilers otherwise time out inferring this expression.
    private func phoneComparison(_ state: BibleState, _ columns: [CompareColumn], passage: String,
                                 width: CGFloat) -> some View {
        ScrollView(.horizontal) {
            phoneComparisonContent(state, columns, passage: passage, width: width)
                .frame(width: phoneCanvasWidth(count: columns.count, viewport: width))
                .frame(maxHeight: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    @ViewBuilder private func phoneComparisonContent(_ state: BibleState, _ columns: [CompareColumn],
                                                     passage: String, width: CGFloat) -> some View {
        if comparisonLayout(columns, source: state, width: width) == .aligned {
            alignedComparison(state, columns, passage: passage)
        } else {
            independentPanes(columns, passage: passage, compact: true)
        }
    }
    #endif

    private struct LoadRequest: Equatable {
        let passage: String
        let initialVisit: UInt64?
    }

    var body: some View {
        let st = state, cols = columns
        let passage = passageKey(st, cols)
        let isNew = app.activeTab?.id == tabId && !CompareColumn.hasSavedColumns(in: app.activeTab?.state ?? JSObject())
        let request = LoadRequest(passage: passage, initialVisit: isNew ? app.navigationGestureGeneration : nil)
        comparisonPresentation(st, cols, passage: passage)
            // The Add Translation menu can discover other installed
            // editions independently. It must never delay the visible panes.
            .task(id: ChapterEdition(st)) {
                let source = ChapterEdition(st)
                let ids = await app.bible.comparisonEditions(forBook: source.book, chapter: source.chapter,
                                                            from: source.text, candidates: availableTexts.map(\.id))
                guard !Task.isCancelled, ChapterEdition(state) == source else { return }
                translationOptions = (source, Set(ids))
            }
            .task(id: request) {
                if let visit = request.initialVisit {
                    await installInitialColumns(st, passage: passage, visit: visit)
                } else {
                    await load(st, cols, passage: passage)
                }
            }
            .task(id: "\(passage)|\(loadedPassage ?? "")|\(app.highlightsRevision)") {
                guard !Task.isCancelled, isLoadedComparison(passage) else { return }
                refreshChapterHighlights(cols)
            }
            .task(id: "\(passage)|\(loadedPassage ?? "")|\(app.notesRevision)|\(markerRetry)") {
                guard !Task.isCancelled, isLoadedComparison(passage) else { return }
                await refreshChapterNotes(cols, passage: passage)
            }
            .task(id: "\(passage)|\(loadedPassage ?? "")|\(app.tagsRevision)") {
                guard !Task.isCancelled, isLoadedComparison(passage) else { return }
                refreshChapterTags()
            }
    }

    // Separate inference of the canvas and its modifier groups for supported Swift compilers.
    private func comparisonCanvas(_ st: BibleState, _ cols: [CompareColumn], passage: String) -> some View {
        GeometryReader { geometry in
            if loadedPassage != passage {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let visible = cols.filter { availableColumnIDs.contains($0.id) }
                VStack(spacing: 0) {
                    unavailableColumns(cols)
                    annotationWarning(cols, passage: passage)
                    if visible.isEmpty {
                        ContentUnavailableView("Choose a Passage", systemImage: "book",
                                               description: Text("These saved chapters are unavailable in their editions."))
                    } else {
                        #if os(iOS)
                        phoneComparison(st, visible, passage: passage, width: geometry.size.width)
                        #else
                        switch comparisonLayout(visible, source: st, width: geometry.size.width) {
                        case .independent:
                            independentPanes(visible, passage: passage, compact: geometry.size.width < CGFloat(visible.count) * 260)
                        case .stacked:
                            stackedIndependentComparison(st, visible, passage: passage)
                        case .aligned:
                            alignedComparison(st, visible, passage: passage)
                        }
                        #endif
                    }
                }
            }
        }
    }

    private func comparisonLifecycle(_ st: BibleState, _ cols: [CompareColumn], passage: String) -> some View {
        comparisonCanvas(st, cols, passage: passage)
        #if os(macOS)
        .background { CompareDragCanvas(controller: nativeColumnDrag) }
        .onChange(of: presentation, initial: true) { _, value in
            guard value == presentation else { return }
            if let value {
                if app.comparePresentation != value { app.comparePresentation = value }
                app.comparePresenterMotion.activate(presenterMotionScopes, owner: presentationOwner)
            } else {
                clearPresentation()
                app.comparePresenterMotion.activate([], owner: presentationOwner)
            }
        }
        .onChange(of: presenterMotionScopes, initial: true) { _, value in
            guard value == presenterMotionScopes,
                  value.isEmpty || app.comparePresentation?.visit.owner == presentationOwner else { return }
            app.comparePresenterMotion.activate(value, owner: presentationOwner)
        }
        .onDisappear {
            clearPresentation()
            app.comparePresenterMotion.activate([], owner: presentationOwner)
        }
        #endif
        .onChange(of: app.activeTab?.id == tabId, initial: true) { _, active in
            if active { materializeBookmarkColumns() }
            else {
                pickedReferenceRequestID = UUID()
                pickedColumnJump = nil
            }
        }
        .onChange(of: app.findTab(tabId)?.state["compareColumns"]) {
            materializeBookmarkColumns()
        }
        .task(id: Set(cols.map(ColumnBook.init))) {
            let books = Set(cols.map(ColumnBook.init))
            var numbers = chapterNumbers.filter { books.contains($0.key) }
            for book in books where numbers[book] == nil {
                let installed = await app.bible.chapterNumbers(book.book, textId: book.edition)
                guard !Task.isCancelled else { return }
                numbers[book] = installed
            }
            guard !Task.isCancelled else { return }
            chapterNumbers = numbers
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: {
            compareWidth = $0.width
            compareHeight = $0.height
        }
    }

    private func comparisonSelection(_ st: BibleState, _ cols: [CompareColumn], passage: String) -> some View {
        comparisonLifecycle(st, cols, passage: passage)
        .overlayPreferenceValue(CompareSelectionBounds.self) { bounds in
            #if os(macOS)
            ComparePresenterCoverageOverlay(tabId: tabId, columns: cols, bounds: bounds,
                viewports: selectionViewportFrames, coordinateSpace: comparisonOverlayCoordinate, liftedColumn: liftedColumn)
            #endif
            selectionOutlines(bounds)
        }
        .overlay(alignment: .bottom) {
            #if os(iOS)
            if comparisonSelectedRows.isEmpty {
                readerDock?.navigation
            } else {
                VStack(spacing: 0) {
                    readerDock?.notice
                    DeferredCompareSelectionBar { AnyView(comparisonSelectionBar) }
                }
            }
            #else
            if !comparisonSelectedRows.isEmpty {
                GeometryReader { geometry in
                    DeferredCompareSelectionBar { AnyView(comparisonSelectionBar) }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, geometry.safeAreaInsets.bottom)
                }
            }
            #endif
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { comparisonSafeBottom = $0 }
        .coordinateSpace(name: comparisonOverlayCoordinate)
        .onPreferenceChange(CompareSelectionBarFrameKey.self) { selectionBarFrame = $0 }
        .onPreferenceChange(CompareSelectionViewportFrames.self) { selectionViewportFrames = $0 }
        .task(id: readyPickedColumnJump?.id) {
            guard let jump = readyPickedColumnJump, let passage = loadedPassage else { return }
            await Task.yield()
            guard !Task.isCancelled, readyPickedColumnJump == jump else { return }
            restoreComparisonSelection(state, columns: columns, passage: passage)
        }
        .onChange(of: CompareReaderSelectionIntent(edition: ChapterEdition(st), verse: st.verse,
                                                  selection: selectedVerses(in: st), historyRevision: historyRevision(for: passage),
                                                  savedSelection: app.findTab(tabId)?.state["nativeSelectedVerses"],
                                                  manualSelection: app.findTab(tabId)?.state[CompareVerseSelectionBookmark.field])) { _, intent in
            let ownWrite = localSelectionWrite
            localSelectionWrite = nil
            if let ownWrite, ownWrite.passage == passage, loadedPassage == passage,
               app.activeTab?.id == tabId, ownWrite.intent == intent,
               ownWrite.jumpRevision == app.scriptureJumpRequest?.revision { return }
            guard let tab = app.activeTab, tab.id == tabId, tab.tabType == .bible, loadedPassage == passage else { return }
            let current = BibleState(tab.state)
            let columns = CompareColumn.resolved(in: tab.state)
            guard current.compareMode, passageKey(current, columns) == passage else { return }
            #if os(macOS)
            presentationFocus = nil
            #endif
            restoreComparisonSelection(current, columns: columns, passage: passage)
        }
        .onChange(of: app.scriptureJumpRequest?.revision) {
            guard let jump = app.scriptureJumpRequest, jump.tabID == tabId else { return }
            pickedReferenceRequestID = UUID()
            pickedColumnJump = nil
            localSelectionWrite = nil
            guard jump.chapter == ChapterEdition(st), loadedPassage == passage else { return }
            compareSelection = ReaderVerseSelection()
            selectedPassage = nil
            seedComparisonSelection(st, columns: cols)
            #if os(macOS)
            if let target = selectedPassage {
                presentationFocus = PresentationFocus(target: target, navigationGeneration: app.navigationGestureGeneration)
            } else {
                presentationFocus = nil
            }
            #endif
            rememberComparisonSelection()
        }
        .onChange(of: viewportScope(passage)) { previous, current in
            comparisonViewportChanged(from: previous, to: current, passage: passage)
        }
        .onChange(of: loadedComparisonLayout) { _, layout in
            guard let layout else { return }
            if isCurrentLoadedPassage(passage) {
                app.rememberCompareVisitLayout(for: tabId, layout: layout)
            }
            if layout != .aligned {
                arrivingAlignedAnchor = nil
                arrivingAlignedOffset = nil
            }
            if layout != .independent { arrivingIndependentAnchors = nil }
            if layout != .stacked { arrivingStackedAnchor = nil }
        }
    }

    private func comparisonPresentation(_ st: BibleState, _ cols: [CompareColumn], passage: String) -> some View {
        comparisonSelection(st, cols, passage: passage)
        #if os(iOS)
        // Keep the clock and signal indicators legible in all scroll modes.
        // Only the status area fades. The glass controls still float above
        // the text and the scroll view retains its full viewport.
        .overlay(alignment: .top) {
            GeometryReader { viewport in
                ReaderStatusEdge(page: nil)
                    .frame(height: 96)
                    .offset(y: -viewport.safeAreaInsets.top)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .toolbar {
            if ownsCurrentCompareToolbar(passage) {
                ToolbarItem(placement: .principal) {
                    HStack(spacing: ScriptureView.readerBarSpacing) {
                        readerControls
                        movementControl(cols, passage: passage)
                        manageTranslations(st, cols)
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .tint(.accentColor)
                            .readerControlGlass()
                            .accessibilityAddTraits(.isSelected)
                    }
                }
            }
        }
        #endif
        #if os(macOS)
        .toolbar {
            if ownsMacToolbar(passage) {
                ToolbarItem(placement: .principal) { movementControl(cols, passage: passage) }
                ToolbarItem(placement: .primaryAction) { manageTranslations(st, cols) }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($selectionHasKeyboardFocus)
        .onCopyCommand {
            comparisonShare.map { [NSItemProvider(object: $0.formattedText as NSString)] } ?? []
        }
        .modifier(PassageStudySheet(tabID: tabId, presented: $separateStudy))
        #endif
        .sheet(item: columnPickerBinding(for: .sheet)) { opening in
            NavigationStack {
                #if os(iOS)
                columnPicker(opening, compact: true)
                    .navigationTitle("Go to")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { dismissColumnPicker(opening.id) }
                        }
                    }
                #else
                columnPicker(opening, compact: false)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { dismissColumnPicker(opening.id) }
                        }
                    }
                    .frame(minWidth: 800, minHeight: 540)
                #endif
            }
            #if os(iOS)
            .presentationDetents([.large])
            #endif
            .onDisappear { dismissColumnPicker(opening.id) }
        }
        .sheet(item: $tagging) { target in
            TagPickerView(ranges: [target.range], label: target.label, kind: "verses")
        }
    }

    private func comparisonViewportChanged(from previous: ViewportScope, to current: ViewportScope, passage: String) {
        guard current == viewportScope(passage) else { return }
        resetViewportTracking()
        if previous.passage != current.passage {
            compareSelection = ReaderVerseSelection()
            selectedPassage = nil
        }
        #if os(macOS)
        presentationFocus = nil
        #endif
        if current.historyRevision != nil {
            columnViewportArrival = nil
            arrivingAlignedAnchor = nil
            arrivingAlignedOffset = nil
            arrivingIndependentAnchors = nil
            arrivingStackedAnchor = nil
        }
        if columnViewportArrival?.passage != passage { columnViewportArrival = nil }
        if arrivingAlignedAnchor?.passage != passage { arrivingAlignedAnchor = nil }
        if arrivingAlignedOffset?.passage != passage { arrivingAlignedOffset = nil }
        if arrivingIndependentAnchors?.passage != passage { arrivingIndependentAnchors = nil }
        if arrivingStackedAnchor?.passage != passage { arrivingStackedAnchor = nil }
    }

    private func isLoadedComparison(_ passage: String) -> Bool {
        let current = state
        return current.compareMode && loadedPassage == passage && passageKey(current, columns) == passage
    }

    @ViewBuilder private func annotationWarning(_ cols: [CompareColumn], passage: String) -> some View {
        let unavailable = [
            chapterHighlights.unavailable.isEmpty ? nil : "Highlights",
            chapterNoteCounts.unavailable.isEmpty ? nil : "Notes",
            chapterPersonalLinks.unavailable.isEmpty ? nil : "References",
            chapterTags.unavailable.isEmpty ? nil : "Tags"
        ].compactMap { $0 }
        ReaderAnnotationWarning(unavailable: unavailable) {
            guard isLoadedComparison(passage) else { return }
            refreshChapterHighlights(cols)
            markerRetry &+= 1
            refreshChapterTags()
        }
    }

    private func refreshChapterHighlights(_ columns: [CompareColumn]) {
        let service = app.highlights
        chapterHighlights.refresh(Set(displayedVersesByChapter(columns).keys)) { key in
            try service?.readerChapter(key.book, key.chapter, textId: key.text)
        }
    }

    private func refreshChapterNotes(_ columns: [CompareColumn], passage: String) async {
        let revision = app.notesRevision
        let displayed = displayedVersesByChapter(columns)
        var markers: [EditionChapter: ReaderNoteMarkers] = [:]
        for (key, verses) in displayed {
            guard !Task.isCancelled, isLoadedComparison(passage), revision == app.notesRevision else { return }
            markers[key] = try? await app.studyNoteReader?.markers(book: key.book, chapter: key.chapter,
                                                                   text: key.text, verses: verses)
        }
        guard !Task.isCancelled, isLoadedComparison(passage), revision == app.notesRevision else { return }
        let keys = Set(displayed.keys)
        chapterNoteCounts.refresh(keys) { key in markers[key]?.attachments?.mapValues(\.count) }
        chapterPersonalLinks.refresh(keys) { key in
            markers[key]?.references?.rows.intersection(displayed[key] ?? [])
        }
    }

    private func refreshChapterTags() {
        let aligned: [ChapterVerseRow] = rows.values.flatMap { $0.values }
        let independent: [ChapterVerseRow] = independentRows.values.flatMap { $0 }
        let chapters = Set((aligned + independent).map(TagChapter.init))
        let service = app.verseTags
        chapterTags.refresh(chapters) { key in
            try service?.forReaderChapter(key.book, key.chapter).verseTags
        }
    }

    private func displayedVersesByChapter(_ columns: [CompareColumn]) -> [EditionChapter: Set<Int>] {
        var chapters: [EditionChapter: Set<Int>] = [:]
        for column in columns {
            let verses = independentRows[column.id] ?? rows.values.compactMap { $0[column.id] }
            for row in verses {
                chapters[EditionChapter(row, text: column.text), default: []].insert(row.verseNum)
            }
        }
        return chapters
    }

    private func chooseAnotherPassage(_ passage: String) {
        guard ownsCurrentCompareToolbar(passage) else { return }
        let current = columns
        guard current.count < 4 else { return }
        let column = CompareColumn(id: (current.map(\.id).max() ?? -1) + 1, text: state.translation, anchor: state)
        openColumnPicker(for: column, on: .sheet, adding: true)
    }

    /// The two pickers own their passages. One shared control owns scrolling.
    /// When only the source exists the same space goes to adding a passage.
    @ViewBuilder private func movementControl(_ columns: [CompareColumn], passage: String) -> some View {
        if loadedPassage == passage {
            let count = availableColumnIDs.count
            if count == 1 && columns.count == 1 {
                Button { chooseAnotherPassage(passage) } label: {
                    movementLabel("Choose Passage", systemImage: "plus")
                }
                .buttonStyle(.interactivePlain)
                .clickableCursor()
                .help("Choose another passage to read beside this chapter")
            } else if canShowIndependentPanes(width: compareWidth, count: count) {
                let linked = canLinkScrolling && syncScrolling
                let explanation = Binding(get: { explainingMovement == passage && !canLinkScrolling },
                                          set: { explainingMovement = $0 ? passage : nil })
                Button {
                    guard ownsCurrentCompareToolbar(passage) else { return }
                    if canLinkScrolling { setSyncScrolling(!syncScrolling) }
                    else { explanation.wrappedValue.toggle() }
                } label: {
                    movementLabel(linked ? "Linked" : "Independent",
                                  systemImage: !canLinkScrolling ? "info.circle" : linked ? "link" : "arrow.up.and.down")
                }
                .buttonStyle(.interactivePlain)
                .clickableCursor()
                .accessibilityLabel("Compare scrolling")
                .accessibilityValue(linked ? "Linked" : "Independent")
                .accessibilityHint(canLinkScrolling ? "Switch between linked and independent scrolling" : "Explain why these passages scroll separately")
                .help(!canLinkScrolling ? "Why these passages scroll separately"
                    : linked ? "Scroll each passage independently" : "Scroll matching verses together")
                .popover(isPresented: explanation) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Independent scrolling").font(.headline)
                        Text("These passages have no matching verses. Scroll each column separately, or choose matching passages to link them.")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .frame(idealWidth: 284, maxWidth: 320)
                    #if os(iOS)
                    .presentationCompactAdaptation(.popover)
                    #endif
                }
                .onDisappear { if explainingMovement == passage { explainingMovement = nil } }
            }
        }
    }

    private func movementLabel(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .labelStyle(.titleAndIcon)
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            #if os(iOS)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .contentShape(.capsule)
            .readerControlGlass()
            #else
            .padding(.horizontal, 8)
            .frame(minHeight: 30)
            .contentShape(.capsule)
            .optionHover()
            #endif
    }

    private func manageTranslations(_ st: BibleState, _ cols: [CompareColumn]) -> some View {
        let passage = passageKey(st, cols)
        let additions = availableTexts.filter { text in
            loadedPassage == passage && eligibleComparisonEditions.contains(text.id)
                && !cols.contains { $0.text == text.id && $0.follows(st) }
        }
        return Menu {
            #if os(iOS)
            Button("Exit Compare", systemImage: "rectangle") { exitCompareKeepingColumns(st, columns: cols) }
            Divider()
            #endif
            if !additions.isEmpty {
                Menu("Add Translation", systemImage: "plus") {
                    ForEach(additions) { text in
                        Button(text.name) { setColumns(cols + [CompareColumn(id: (cols.last?.id ?? -1) + 1, text: text.id, anchor: st)]) }
                    }
                }
                .disabled(cols.count >= 4)
            }
            Button("Add Another Passage…", systemImage: "book.badge.plus") {
                chooseAnotherPassage(passage)
            }
            .disabled(cols.count >= 4)
            Menu("Change Column Passage", systemImage: "book") {
                ForEach(cols) { column in
                    Button(column.label) { openColumnPicker(for: column, on: .sheet) }
                }
            }
            Menu("Column Navigation", systemImage: "pin") {
                ForEach(cols) { column in
                    let pinned = column.isPinned || !column.follows(st)
                    Button {
                        setPinned(!pinned, for: column)
                    } label: {
                        Label(pinned ? "Follow Main Passage · \(column.label)" : "Pin \(column.label)",
                              systemImage: pinned ? "pin.slash" : "pin")
                    }
                    .disabled(pinned && !eligibleComparisonEditions.contains(column.text))
                }
            }
            Button {
                setColumns(Array(cols.reversed()))
            } label: {
                Label(cols.count == 2 ? "Swap Columns" : "Reverse Column Order",
                      systemImage: "arrow.left.arrow.right")
            }
            .disabled(cols.count < 2)
            Menu(closeColumnTitle(count: cols.count), systemImage: "xmark") {
                ForEach(cols) { column in
                    Button("Column \(column.id + 1) · \(column.label)") {
                        closeColumn(column, in: passage)
                    }
                }
            }
            .disabled(cols.isEmpty)
            Section("Open in Reader") {
                ForEach(cols.filter { availableColumnIDs.contains($0.id) }) { column in
                    Button(column.label) { setColumns([column]) }
                }
            }
        } label: {
            Label("Manage Translations", systemImage: "rectangle.split.3x1")
                #if os(iOS)
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
                #endif
        }
        .clickableCursor()
        .help("Add a translation or open one in the reader")
    }

    private func exitCompareKeepingColumns(_ source: BibleState, columns: [CompareColumn]) {
        guard ownsCurrentCompareToolbar(passageKey(source, columns)) else { return }
        if !comparisonSelectedRows.isEmpty {
            openComparisonSelection()
            return
        }
        let edition = ChapterEdition(source)
        if let column = columns.first(where: { $0.text == source.translation && $0.follows(source) }),
           let reading = readingAnchor(in: column, source: source), reading.chapter == edition.address.chapter {
            app.scriptureReadingPositions[tabId, default: [:]][edition.key] =
                ScriptureReadingPosition(offset: 0, verse: reading.verse, selectedVerses: selectedVerses(in: source))
        }
        app.update(tabId) { $0.state.remove("compareMode") }
    }

    private func ownsCurrentCompareToolbar(_ passage: String) -> Bool {
        guard let tab = app.activeTab, tab.id == tabId, tab.tabType == .bible else { return false }
        let current = BibleState(tab.state)
        return current.compareMode && passageKey(current, CompareColumn.resolved(in: tab.state)) == passage
    }

    private func setSyncScrolling(_ enabled: Bool) {
        guard enabled != syncScrolling else { return }
        preserveSyncLayoutTransition(syncing: enabled)
        app.update(tabId, recordHistory: false) { tab in
            tab.state["compareSyncScroll"] = .bool(enabled)
        }
    }

    private func passageKey(_ state: BibleState, _ columns: [CompareColumn]) -> String {
        CompareColumn.passageKey(state, columns)
    }

    private func selectedVerses(in state: BibleState) -> Set<Int> {
        var reader = state
        reader.compareMode = false
        let selected = Set(app.readerSelectedVerses(in: tabId, state: reader))
        // Explicit location commands may retain an older empty native array.
        // Clear Selection clears verse itself, so this cannot resurrect it.
        return selected.isEmpty ? state.verse.map { [$0] } ?? [] : selected
    }

    // Clear only the opening content; the scrolling viewport continues beneath
    // the individual glass controls instead of beginning below a header band.
    #if os(iOS)
    @ScaledMetric(relativeTo: .subheadline) private var columnHeaderTitleHeight: CGFloat = 22
    #endif

    private var columnHeaderClearance: CGFloat {
        #if os(iOS)
        max(44, columnHeaderTitleHeight * 2) + 12
        #else
        44
        #endif
    }

    private func alignedHeaderClearance(_ columns: [CompareColumn]) -> CGFloat {
        let hasChapterQualifier = columns.contains { column in
            Set(rows.values.compactMap { $0[column.id]?.chapter }).count > 1
        }
        let height = columnHeaderClearance + (hasChapterQualifier ? 20 : 0)
        #if os(macOS)
        if prefersStackedComparison || compareWidth < CGFloat(columns.count) * 280 + 60 {
            return height * CGFloat(columns.count)
        }
        #endif
        return height
    }

    private func sharedColumnHeaders(_ columns: [CompareColumn]) -> some View {
        let available = availableColumnIDs
        #if os(macOS)
        let spacing: CGFloat = 18
        let stacked = prefersStackedComparison || compareWidth < CGFloat(columns.count) * 280 + 60
        let availableWidth = compareWidth - 48 - 18 * CGFloat(columns.count - 1)
        #else
        let spacing: CGFloat = 12
        let stacked = false
        #endif
        return Group {
            if stacked {
                VStack(spacing: 6) {
                    ForEach(columns) { column in
                        alignedColumnHeader(column, columns: columns, available: available.contains(column.id))
                    }
                }
            } else {
                HStack(alignment: .top, spacing: spacing) {
                    ForEach(columns) { column in
                        alignedColumnHeader(column, columns: columns, available: available.contains(column.id))
                        #if os(macOS)
                        .frame(width: columnWidth(column, columns: columns, space: availableWidth))
                        .modifier(columnDragBehavior(column, dimsSource: false))
                        .overlay(alignment: .trailing) {
                            if let next = nextColumn(after: column, in: columns) {
                                columnDivider(column, next, columns: columns, space: availableWidth).offset(x: 15)
                            }
                        }
                        #else
                        .frame(width: phoneColumnWidth(count: columns.count))
                        #endif
                    }
                }
            }
        }
        #if os(macOS)
        .padding(.horizontal, 24)
        #else
        .padding(.horizontal, 12)
        #endif
        .padding(.vertical, 6)
    }

    private func comparisonGrid(_ st: BibleState, _ cols: [CompareColumn], passage: String, topMargin: CGFloat) -> some View {
        let scope = sharedViewportScope(passage, layout: .aligned)
        #if os(macOS)
        let space = compareWidth - 48 - 18 * CGFloat(cols.count - 1)
        #endif
        #if os(iOS)
        let spacing: CGFloat = 12
        #else
        let spacing: CGFloat = 18
        #endif
        let presenter = presenterSources(for: .aligned)
        return LazyVStack(alignment: .leading, spacing: 10) {
            ForEach(rows.keys.sorted(), id: \.self) { v in
                HStack(alignment: .firstTextBaseline, spacing: spacing) {
                    ForEach(cols) { c in
                        comparisonText(v, text: c, state: st,
                                       presenterSource: presenter[c.id])
                            #if os(macOS)
                            .frame(width: columnWidth(c, columns: cols, space: space), alignment: .leading)
                            #else
                            .frame(width: phoneColumnWidth(count: cols.count), alignment: .leading)
                            #endif
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(v)
                .background { sharedRowMeasurement(.init(verse: v), scope: scope, topMargin: topMargin) }
                .onScrollVisibilityChange(threshold: 0.2) { visible in
                    trackAlignedVerse(v, scope: scope, visible: visible)
                }
                .onDisappear {
                    trackAlignedVerse(v, scope: scope, visible: false)
                }
            }
        }
        #if os(iOS)
        .padding(12)
        #else
        .padding(24)
        #endif
    }

    private func stackedComparison(_ state: BibleState, _ columns: [CompareColumn], passage: String, topMargin: CGFloat) -> some View {
        let available = availableColumnIDs
        let scope = sharedViewportScope(passage, layout: .aligned)
        let presenter = presenterSources(for: .aligned)
        return LazyVStack(alignment: .leading, spacing: 14) {
            ForEach(rows.keys.sorted(), id: \.self) { verse in
                VStack(alignment: .leading, spacing: 8) {
                    Divider()
                    ForEach(columns.filter { available.contains($0.id) }) { text in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 4) {
                                Text(textInfo(text.text).short)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Spacer(minLength: 4)
                                if let row = rows[verse]?[text.id] {
                                    comparisonVerseControls(row, column: text)
                                }
                            }
                            comparisonText(verse, text: text, state: state, showsControls: false, dimsDragSource: false,
                                           presenterSource: presenter[text.id])
                        }
                        #if os(macOS)
                        .modifier(columnDragBehavior(text))
                        #endif
                    }
                }
                .id(verse)
                .background { sharedRowMeasurement(.init(verse: verse), scope: scope, topMargin: topMargin) }
                .onScrollVisibilityChange(threshold: 0.2) { visible in
                    trackAlignedVerse(verse, scope: scope, visible: visible)
                }
                .onDisappear {
                    trackAlignedVerse(verse, scope: scope, visible: false)
                }
            }
        }
        .padding(16)
    }

    private var availableColumnIDs: Set<Int> {
        Set(independentRows.filter { !$0.value.isEmpty }.keys).union(rows.values.flatMap { $0.keys })
    }

    private var loadedComparisonLayout: ComparisonLayout? {
        let source = state
        let columns = self.columns
        guard source.compareMode, loadedPassage == passageKey(source, columns) else { return nil }
        let available = availableColumnIDs
        let visible = columns.filter { available.contains($0.id) }
        return comparisonLayout(visible, source: source, width: compareWidth)
    }

    @ViewBuilder private func unavailableColumns(_ columns: [CompareColumn]) -> some View {
        let unavailable = columns.filter { !availableColumnIDs.contains($0.id) }
        if !unavailable.isEmpty {
            VStack(spacing: 4) {
                ForEach(unavailable) { column in
                    HStack(spacing: 6) {
                        Text("\(column.label) unavailable")
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1).truncationMode(.middle)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("\(column.label) is unavailable")
                        Spacer(minLength: 0)
                        Button("Choose Passage") { openColumnPicker(for: column, on: .sheet) }
                            .font(.subheadline.weight(.medium))
                            .buttonStyle(.borderless)
                            .frame(minHeight: controlSize)
                            .accessibilityHint("This saved chapter is unavailable in its edition")
                        Button("Remove Unavailable Column", systemImage: "xmark") {
                            let remaining = columns.filter { $0.id != column.id }
                            if !remaining.isEmpty, remaining.allSatisfy({ !availableColumnIDs.contains($0.id) }) {
                                // Keep the repair UI instead of opening another
                                // unavailable saved chapter as a single reader.
                                let records = CompareViewports.repairColumnIDs(in: remaining.map(\.record))
                                app.update(tabId) { $0.state["compareColumns"] = .array(records.map(JSValue.object)) }
                            } else {
                                setColumns(remaining)
                            }
                        }
                        .labelStyle(.iconOnly).buttonStyle(.interactivePlain)
                        .frame(minWidth: controlSize, minHeight: controlSize)
                    }
                }
            }
            .padding(.horizontal, 14)
        }
    }

    private func alignedColumnHeader(_ column: CompareColumn, columns: [CompareColumn], available: Bool) -> some View {
        let heading = VStack(alignment: .leading, spacing: 2) {
            #if os(iOS)
            phoneColumnHeader(column, columns: columns)
            #else
            macColumnPassageControls(column, columns: columns)
            #endif
            let chapterNames = Set(rows.values.compactMap { $0[column.id]?.chapter }).sorted().map {
                Reference.readerChapterLabel(column.book, $0, textId: column.text)
            }
            if chapterNames.count > 1 {
                Text(chapterNames.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !available {
                Text("Passage unavailable in this edition")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        return heading
    }

    private func installInitialColumns(_ source: BibleState, passage: String, visit: UInt64) async {
        let edition = ChapterEdition(source)
        let companion: String?
        // The reader has normally verified the counterpart for its own
        // switcher already. A cold entry still checks installed chapters.
        if let books = ChapterEditionAvailability.Books(edition),
           let availability = app.readerEditionAvailability[books] {
            companion = availability.counterpart(of: edition)?.text
        } else {
            companion = await CompareEditionPolicy.companion(book: source.bookId, chapter: source.chapter,
                                                             source: source.translation, bible: app.bible)
        }
        guard !Task.isCancelled, app.navigationGestureGeneration == visit, ownsCurrentCompareToolbar(passage),
              let tab = app.activeTab, !CompareColumn.hasSavedColumns(in: tab.state) else { return }
        var defaults = CompareColumn.resolved(in: tab.state)
        if let companion { defaults.append(CompareColumn(id: 1, text: companion, anchor: source)) }
        var configured = tab.state
        let records = defaults.map { JSValue.object($0.record) } + (tab.state["compareColumns"]?.arrayValue ?? [])
        configured["compareColumns"] = .array(records)
        let repaired = CompareViewports.repairColumnIDs(in: configured)
        app.update(tabId, recordHistory: false) { $0.state["compareColumns"] = repaired["compareColumns"] }
    }

    private func materializeBookmarkColumns() {
        guard let tab = app.activeTab, tab.id == tabId, tab.tabType == .bible,
              BibleState(tab.state).compareMode, CompareColumn.hasSavedColumns(in: tab.state) else { return }
        let repaired = CompareViewports.repairColumnIDs(in: tab.state)
        guard let columns = repaired["compareColumns"], columns != tab.state["compareColumns"] else { return }
        app.update(tabId, recordHistory: false) { $0.state["compareColumns"] = columns }
    }

    private func independentVisitKey(_ column: CompareColumn, passage: String) -> AppModel.CompareIndependentVisitKey? {
        column.bookmarkColumn.map { .init(passage: passage, column: $0) }
    }

    private func initialIndependentAnchor(_ column: CompareColumn, scope: ViewportScope) -> CompareBookmarkAnchor? {
        app.rememberCompareVisitLayout(for: tabId, layout: .independent)
        app.resolveIndependentCompareJump(for: tabId)
        let rows = independentRows[column.id] ?? []
        let key = columnScrollKey(column.id, passage: scope.passage)
        let cached = app.compareColumnScrollVerses[tabId]?[key]
        let visit = independentVisitKey(column, passage: scope.passage).flatMap {
            app.compareIndependentVisitPositions[tabId]?[$0]
        }
        let durable = column.bookmarkColumn.flatMap {
            app.compareBookmarkPosition(for: tabId, scope: .independent($0))
        }
        let arrival = arrivingIndependentAnchors?.passage == scope.passage
            ? arrivingIndependentAnchors?.anchors[column.id] : nil
        if arrival != nil { arrivingIndependentAnchors?.anchors.removeValue(forKey: column.id) }
        func checked(_ anchor: CompareBookmarkAnchor?) -> CompareBookmarkAnchor? {
            guard let anchor, rows.contains(where: { $0.verseNum == anchor.verse }) else { return nil }
            return anchor
        }
        func semantic(_ verse: Int?) -> CompareBookmarkAnchor? {
            checked(verse.flatMap { CompareBookmarkAnchor(verse: $0) })
        }
        let selectedVisit: CompareViewports.IndependentVisit
        let historyLayout = app.compareHistoryRestore?.layout
        if scope.historyRevision != nil, app.compareHistoryRestore?.sourceJump == nil,
           historyLayout == nil || historyLayout == .independent {
            selectedVisit = .history(checked(visit) ?? semantic(cached))
        } else if let identity = column.bookmarkColumn, let activeVisit = app.compareActiveVisit(for: tabId) {
            let anchor = activeVisit[identity]
            selectedVisit = .active(checked(anchor) ?? semantic(anchor.flatMap { correspondingVerse($0.verse, in: column) }))
        } else {
            selectedVisit = .ordinary
        }
        let fallback = checked(visit) ?? semantic(cached)
            ?? semantic(selectedRows(in: column, source: state).first?.verseNum)
            ?? semantic(column.legacyScrollVerse.flatMap { correspondingVerse($0, in: column) })
        return CompareViewports.independentPosition(visit: selectedVisit, arrival: checked(arrival),
                                                    durable: checked(durable), fallback: fallback)
    }

    private func observeIndependentAnchor(_ anchor: CompareBookmarkAnchor, column: CompareColumn,
                                          scope: ViewportScope, origin: CompareIndependentScrollOrigin) {
        guard ownsIndependentColumn(column, scope: scope) else { return }
        if origin == .user, app.scriptureJumpRequest?.tabID == tabId {
            app.scriptureJumpRequest = nil
        }
        let pickedJump = origin == .jump ? pendingPickedColumnJump.flatMap { $0.target.column == column.id ? $0 : nil } : nil
        if let pickedJump { handledPickedColumnJump = pickedJump.id }
        let verse = anchor.verse
        let previous = independentVisibleVerses[column.id]
        if previous != verse { independentVisibleVerses[column.id] = verse }
        let key = columnScrollKey(column.id, passage: scope.passage)
        app.compareColumnScrollVerses[tabId, default: [:]][key] = verse
        if let visit = independentVisitKey(column, passage: scope.passage) {
            app.rememberCompareIndependentVisit(anchor, for: tabId, key: visit)
            if origin != .restore {
                app.recordCompareActiveVisitPane(anchor, for: tabId, column: visit.column)
            }
            if origin == .user || origin == .peer || pickedJump != nil {
                app.recordCompareBookmark(for: tabId, scope: .independent(visit.column), anchor: anchor)
            }
        }
        guard origin == .user, previous != verse, canLinkScrolling, syncScrolling, drivesScrollSync(column.id) else { return }
        for destination in columns where destination.id != column.id {
            guard let mapped = linkedVerse(verse, from: column, to: destination),
                  let match = CompareEditionPolicy.exactVerse(mapped, in: independentRows[destination.id] ?? []),
                  independentVisibleVerses[destination.id] != match,
                  let target = CompareBookmarkAnchor(verse: match) else { continue }
            independentScrollCommands[destination.id] = .init(anchor: target, origin: .peer)
        }
    }

    private func linkedVerse(_ verse: Int, from column: CompareColumn, to destination: CompareColumn) -> Int? {
        CompareEditionPolicy.linkedVerse(verse, source: column.address, from: column.text,
                                         destination: destination.address, to: destination.text)
    }

    private func hasLinkedVerses(_ cols: [CompareColumn], rows: [Int: [ChapterVerseRow]]) -> Bool {
        let available = rows.mapValues { Set($0.map(\.verseNum)) }
        for source in cols {
            guard let numbers = available[source.id], !numbers.isEmpty else { continue }
            for target in cols where source.id != target.id {
                guard let other = available[target.id], !other.isEmpty else { continue }
                if numbers.contains(where: { number in
                    linkedVerse(number, from: source, to: target).map(other.contains) == true
                }) { return true }
            }
        }
        return false
    }

    private func ownsIndependentColumn(_ column: CompareColumn, scope: ViewportScope) -> Bool {
        isCurrentViewport(scope, layout: .independent)
            && columns.contains { $0.id == column.id && $0.historyKey == column.historyKey
                && $0.bookmarkColumn == column.bookmarkColumn }
    }

    private func textRenderingProperties(compact: Bool) -> JSValue {
        [
            "compare-independent-layout-2", .number(scriptureFontSize), .number(Double(app.lineSpacing)),
            .string(JSString(app.scriptureFontFamily)), .bool(compact), .bool(state.showStrongs), .bool(showVerseNumbers),
            .array(hiddenAnnotations.sorted().map { .string(JSString($0)) }),
            app.wordReplacerEnabled ? app.wordReplacerRuleSet.stored : .bool(false),
        ]
    }

    private func sharedRenderingKey(_ scope: SharedViewportScope, includingViewportHeight: Bool = true) -> String? {
        guard compareWidth.isFinite, compareHeight.isFinite, compareWidth > 0, compareHeight > 0 else { return nil }
        let available = columns.filter { availableColumnIDs.contains($0.id) }
        #if os(macOS)
        let compact = scope.layout == .aligned && compareWidth < CGFloat(available.count) * 280 + 60
        let weights = available.map { Double(columnWeights[$0.id] ?? 1) }
        #else
        let compact = true
        let weights = [Double(phoneColumnMinimum)]
        #endif
        let keys = sharedPrecision.rendering.keys(text: textRenderingProperties(compact: compact),
            width: Double(compareWidth), height: Double(compareHeight), columns: available.map(\.id), weights: weights)
        return includingViewportHeight ? keys.viewport : keys.row
    }

    private func sharedRowMeasurement(_ address: SharedRowAddress, scope: SharedViewportScope, topMargin: CGFloat = 0) -> some View {
        GeometryReader { geometry in
            let frame = geometry.frame(in: .named(sharedCoordinateSpace))
            let row = SharedRowFrame(address: address, scope: scope, minY: frame.minY - topMargin, height: frame.height)
            let valid = frame.minY.isFinite && frame.height.isFinite && frame.height > 0
            let top = valid && (row.crossesTop || (0...32).contains(row.minY)) ? row : nil
            let target = sharedPrecisionPlacement.flatMap { placement -> SharedMeasurements.Target? in
                guard valid, placement.scope == scope, placement.anchor.verse == address.verse,
                      placement.anchor.columnID == address.columnID else { return nil }
                return .init(stamp: placement.stamp, row: row)
            }
            Color.clear.preference(key: SharedMeasurementKey.self, value: .init(top: top, target: target))
        }
        .allowsHitTesting(false)
    }

    private func sharedLayoutFingerprint(_ scope: SharedViewportScope, native: CompareScrollViewport) -> String? {
        guard native.size.width > 0, native.size.width.isFinite, native.size.height > 0, native.size.height.isFinite,
              native.topInset.isFinite, native.bottomInset.isFinite, displayScale > 0, displayScale.isFinite,
              let rendering = sharedRenderingKey(scope, includingViewportHeight: false) else { return nil }
        // A crop is relative to its row, whose text layout depends on width and
        // rendering inputs. Floating controls and viewport height affect scroll
        // limits, not that row's layout. The measured row height is also checked
        // before a saved crop is applied; destinations remain clamped to the end.
        if let last = sharedPrecision.fingerprint, last.layout == scope.layout, last.rendering == rendering,
           last.width == native.size.width, last.scale == displayScale {
            return last.value
        }
        let key = JSON.stableJSON([
            "compare-shared-row-crop-2", .string(JSString(scope.layout.rawValue)), .string(JSString(rendering)),
            .number(Double(native.size.width)), .number(Double(displayScale)),
        ])
        let fingerprint = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        sharedPrecision.fingerprint = (scope.layout, rendering, native.size.width, displayScale, fingerprint)
        return fingerprint
    }

    private func coherentSharedGeometry(_ scope: SharedViewportScope) -> (CompareScrollViewport, SharedMeasurements)? {
        guard displayScale > 0, displayScale.isFinite,
              let sample = sharedPrecision.native, sample.scope == scope, let measured = sharedPrecision.measured,
              let content = measured.content, content.scope == scope, sample.viewport.offset.isFinite else { return nil }
        let error = content.originY + sample.viewport.offset
        let tolerance = max(1, 1 / displayScale)
        guard abs(error) <= tolerance || abs(error - sample.viewport.topInset) <= tolerance else { return nil }
        return (sample.viewport, measured)
    }

    private func measuredSharedAnchor(_ scope: SharedViewportScope) -> CompareBookmarkAnchor? {
        guard let (native, measured) = coherentSharedGeometry(scope), let row = measured.top, row.scope == scope,
              let fingerprint = sharedLayoutFingerprint(scope, native: native) else { return nil }
        let crop = (-row.minY * displayScale).rounded() / displayScale
        guard let precision = CompareBookmarkPrecision(crop: Double(crop), rowHeight: Double(row.height), layout: fingerprint) else { return nil }
        return CompareBookmarkAnchor(verse: row.address.verse, columnID: row.address.columnID, precision: precision)
    }

    private func correctSharedCrop(_ scope: SharedViewportScope, proxy: ScrollViewProxy) {
        guard var placement = sharedPrecisionPlacement, placement.scope == scope, restoredSharedScroll == scope,
              isCurrentSharedViewport(scope), let precision = placement.anchor.precision,
              let (native, measured) = coherentSharedGeometry(scope), let target = measured.target,
              target.stamp == placement.stamp, target.row.scope == scope,
              native.end.isFinite, let fingerprint = sharedLayoutFingerprint(scope, native: native) else { return }
        if sharedScrollPosition.isPositionedByUser || isSharedUserScroll(scope) {
            sharedPrecisionPlacement = nil
            return
        }
        let row = target.row
        // A lazy row outside the actual viewport may still have an estimated frame.
        guard row.minY < native.size.height, row.minY + row.height > 0,
              sharedPrecision.acknowledgedStamp == placement.stamp else { return }
        let crop = -row.minY
        guard let correction = precision.correction(layout: fingerprint, rowHeight: Double(row.height), currentCrop: Double(crop)) else {
            sharedPrecisionPlacement = nil
            return
        }
        let tolerance = 1 / displayScale
        let requested = min(native.end, max(0, native.offset + CGFloat(correction)))
        guard abs(correction) > Double(tolerance), abs(requested - native.offset) > tolerance, placement.attempts < 3 else {
            sharedPrecisionPlacement = nil
            return
        }
        placement.attempts += 1
        placement.stamp = UUID()
        sharedPrecision.acknowledgedStamp = nil
        #if os(macOS)
        // A raw point command can be superseded by the lazy stack's original
        // ID request after the returned viewport has already been measured.
        // Keep the same row as the anchor for the initial correction.
        if placement.attempts == 1, scope.layout == .aligned,
           let unit = CompareRowPlacement.anchorY(crop: crop + requested - native.offset,
                                                  row: row.height, viewport: native.height) {
            proxy.scrollTo(row.address.verse, anchor: UnitPoint(x: 0.5, y: unit))
            sharedPrecisionPlacement = placement
            return
        }
        #endif
        sharedScrollPosition.scrollTo(y: requested)
        sharedPrecisionPlacement = placement
    }


    private func saveSharedBookmark(_ scope: SharedViewportScope) {
        guard restoredSharedScroll == scope, isCurrentSharedViewport(scope),
              let context = scope.configuration, let bookmarkScope = context.sharedBookmarkScope else { return }
        let semantic: CompareBookmarkAnchor?
        switch scope.layout {
        case .aligned:
            semantic = visibleAlignedVerses.min().flatMap { verse in
                rows[verse] != nil ? CompareBookmarkAnchor(verse: verse) : nil
            }
        case .stacked:
            semantic = topStackedVerse(in: columns).flatMap(stackedBookmark)
        case .independent:
            return
        }
        let measuredOffset = sharedPrecision.sharedMeasuredOffset.flatMap { $0.scope == scope ? $0.offset : nil }
        let atStart = measuredOffset == 0
        let precise = atStart ? nil : measuredSharedAnchor(scope)
        let anchor = precise ?? semantic
        if atStart || precise != nil { sharedPrecision.userOffset = nil }
        guard let visit = atStart ? CompareViewports.SharedVisit.empty : anchor.map(CompareViewports.SharedVisit.position) else { return }
        if app.scriptureJumpRequest?.tabID == tabId { app.scriptureJumpRequest = nil }
        let coordinate: AppModel.CompareSharedCoordinate?
        if case .position = visit, let offset = measuredOffset, let rendering = sharedRenderingKey(scope) {
            coordinate = .init(rendering: rendering, offset: offset)
        } else {
            coordinate = nil
        }
        app.rememberSharedCompareVisit(visit, for: tabId, context: context, coordinate: coordinate, updateActive: true)
        if let anchor { app.recordCompareBookmark(for: tabId, scope: bookmarkScope, anchor: anchor) }
    }

    private func rememberSharedVisit(_ visit: CompareViewports.SharedVisit, scope: SharedViewportScope,
                                     coordinate: AppModel.CompareSharedCoordinate? = nil, updateActive: Bool = false) {
        guard let context = scope.configuration else { return }
        app.rememberSharedCompareVisit(visit, for: tabId, context: context, coordinate: coordinate, updateActive: updateActive)
    }

    private func placeSharedAnchor(_ anchor: CompareBookmarkAnchor, scope: SharedViewportScope,
                                   proxy: ScrollViewProxy, coordinate: AppModel.CompareSharedCoordinate? = nil,
                                   updateActive: Bool = false) -> Bool {
        // A lazy stack re-estimates the heights of rows above the saved
        // verse. Even at identical window dimensions a raw Y coordinate can
        // drift by a whole row. Prefer a measured row and its saved crop.
        let compatible = anchor.precision == nil
            ? coordinate.flatMap { $0.rendering == sharedRenderingKey(scope) ? $0 : nil } : nil
        switch scope.layout {
        case .aligned:
            guard rows[anchor.verse] != nil else { return false }
            if let compatible { sharedScrollPosition.scrollTo(y: compatible.offset) }
            else { scrollAligned(to: anchor, scope: scope, proxy: proxy) }
        case .stacked:
            guard let target = stackedTarget(for: anchor) else { return false }
            if let compatible { sharedScrollPosition.scrollTo(y: compatible.offset) }
            else { proxy.scrollTo(target, anchor: .top) }
        case .independent:
            return false
        }
        sharedPrecisionPlacement = anchor.precision != nil
            ? SharedPrecisionPlacement(scope: scope, anchor: anchor) : nil
        sharedPrecision.userOffset = nil
        if updateActive {
            sharedPrecision.restoringSource = false
            sharedPrecision.sharedMeasuredOffset = nil
            app.compareScrollOffsets[tabId]?.removeValue(forKey: scope.key)
        }
        rememberSharedVisit(.position(anchor), scope: scope, coordinate: compatible, updateActive: updateActive)
        return true
    }

    private func placeSharedJump(_ verse: Int, scope: SharedViewportScope, proxy: ScrollViewProxy) {
        resetSharedScrollDrivers()
        let anchor: CompareBookmarkAnchor?
        switch scope.layout {
        case .aligned:
            anchor = rows[verse] != nil ? CompareBookmarkAnchor(verse: verse) : nil
        case .stacked:
            let visible = columns.filter { availableColumnIDs.contains($0.id) }
            anchor = stackedSelectionTarget(in: visible, state: state, explicitVerse: verse).flatMap(stackedBookmark)
        case .independent:
            return
        }
        let visit = anchor.map(CompareViewports.SharedVisit.position) ?? .empty
        if let context = scope.configuration {
            app.stageSharedCompareVisit(visit, for: tabId, context: context, resolvingJump: true)
        }
        if let anchor, placeSharedAnchor(anchor, scope: scope, proxy: proxy) { return }
        sharedScrollPosition.scrollTo(edge: .top)
    }

    private func placeSelectedSharedVisit(_ scope: SharedViewportScope, proxy: ScrollViewProxy) -> Bool {
        let active = scope.configuration.flatMap { app.compareSharedActiveVisit(for: tabId, context: $0) }
        let unconfiguredJump = scope.configuration == nil && isCurrentCompareJump(state) ? state.verse : nil
        let explicitVerse = app.pendingCompareJump(for: tabId) ?? unconfiguredJump
        if let explicitVerse {
            placeSharedJump(explicitVerse, scope: scope, proxy: proxy)
            return true
        }
        if let visit = active {
            switch visit {
            case .position(let anchor):
                let coordinate = scope.configuration.flatMap {
                    app.compareSharedCoordinate(for: tabId, context: $0, anchor: anchor)
                }
                if placeSharedAnchor(anchor, scope: scope, proxy: proxy, coordinate: coordinate) { return true }
            case .empty:
                break
            }
        } else if scope.viewport.historyRevision == nil || app.compareHistoryRestore?.layout != nil {
            return false
        }
        sharedScrollPosition.scrollTo(edge: .top)
        rememberSharedVisit(.empty, scope: scope)
        return true
    }

    private func topStackedVerse(in columns: [CompareColumn]) -> StackedVerseTarget? {
        for column in columns {
            if let verse = visibleStackedVerses[column.id]?.min(),
               independentRows[column.id]?.contains(where: { $0.verseNum == verse }) == true {
                return StackedVerseTarget(columnID: column.id, verse: verse)
            }
        }
        return nil
    }

    private func scrollAligned(to anchor: CompareBookmarkAnchor, scope: SharedViewportScope, proxy: ScrollViewProxy) {
        let verse = anchor.verse
        #if os(iOS)
        // The first row follows the column headers. Restoring that row at the
        // viewport edge would scroll the headers and opening lines under chrome.
        if verse == rows.keys.min() {
            sharedScrollPosition.scrollTo(edge: .top)
            return
        }
        #else
        // During lazy reflow AppKit can reapply the first ID request after a
        // later correction. Ask for the saved reading line on the first pass
        // when the new viewport already has the same row layout. The measured
        // placement below still handles clamping and late geometry.
        if let saved = anchor.precision, let sample = sharedPrecision.native, sample.scope == scope,
           sharedLayoutFingerprint(scope, native: sample.viewport) == saved.layout,
           let unit = CompareRowPlacement.anchorY(crop: CGFloat(saved.crop), row: CGFloat(saved.rowHeight),
                                                 viewport: sample.viewport.height) {
            proxy.scrollTo(verse, anchor: UnitPoint(x: 0.5, y: unit))
            return
        }
        #endif
        proxy.scrollTo(verse, anchor: .top)
    }

    private func alignedComparison(_ state: BibleState, _ columns: [CompareColumn], passage: String) -> some View {
        let scope = sharedViewportScope(passage, layout: .aligned)
        let topMargin = alignedHeaderClearance(columns)
        return ZStack(alignment: .top) {
            ScrollViewReader { proxy in
            restoredCompareScroll(scope, proxy: proxy, topMargin: topMargin, initialJump: {
                if placePickedColumnJump(scope, proxy: proxy) { return }
                if placeSelectedSharedVisit(scope, proxy: proxy) {
                    arrivingAlignedAnchor = nil
                    arrivingAlignedOffset = nil
                } else if let transfer = arrivingAlignedOffset, transfer.passage == passage {
                    arrivingAlignedOffset = nil
                    let anchor = arrivingAlignedAnchor.flatMap { CompareBookmarkAnchor(verse: $0.verse) }
                    arrivingAlignedAnchor = nil
                    if transfer.offset == 0 {
                        // The opening edge includes the headings above the first row.
                        sharedScrollPosition.scrollTo(edge: .top)
                        rememberSharedVisit(.empty, scope: scope)
                    } else {
                        sharedScrollPosition.scrollTo(y: transfer.offset)
                        rememberSharedVisit(anchor.map(CompareViewports.SharedVisit.position) ?? .empty, scope: scope)
                    }
                } else if let bookmark = arrivingAlignedAnchor, bookmark.passage == passage {
                    arrivingAlignedAnchor = nil
                    let target = rows.keys.filter { $0 >= bookmark.verse }.min() ?? rows.keys.max()
                    if let target, let anchor = CompareBookmarkAnchor(verse: target) {
                        _ = placeSharedAnchor(anchor, scope: scope, proxy: proxy)
                    }
                } else if let bookmarkScope = scope.configuration?.sharedBookmarkScope,
                          let bookmark = app.compareBookmarkPosition(for: tabId, scope: bookmarkScope),
                          placeSharedAnchor(bookmark, scope: scope, proxy: proxy) {
                    return
                } else if let verse = self.state.verse, let anchor = CompareBookmarkAnchor(verse: verse),
                          placeSharedAnchor(anchor, scope: scope, proxy: proxy) {
                    return
                } else {
                    sharedScrollPosition.scrollTo(edge: .top)
                    rememberSharedVisit(.empty, scope: scope)
                }
            }) {
                #if os(iOS)
                comparisonGrid(state, columns, passage: passage, topMargin: topMargin)
                #else
                if prefersStackedComparison || compareWidth < CGFloat(columns.count) * 280 + 60 {
                    stackedComparison(state, columns, passage: passage, topMargin: topMargin)
                } else {
                    comparisonGrid(state, columns, passage: passage, topMargin: topMargin)
                }
                #endif
            }
            .onChange(of: pendingPickedColumnJump?.id) {
                guard restoredSharedScroll == scope, isCurrentSharedViewport(scope) else { return }
                _ = placePickedColumnJump(scope, proxy: proxy)
            }
            .onChange(of: app.scriptureJumpRequest?.revision) {
                guard restoredSharedScroll == scope, isCurrentSharedViewport(scope), isCurrentCompareJump(self.state),
                      let verse = self.state.verse else { return }
                placeSharedJump(verse, scope: scope, proxy: proxy)
            }
            .onChange(of: state.showStrongs) { _, enabled in
                // A fixed pixel offset points at a different verse after inline
                // numbers add lines. Capture the old visible row before layout.
                guard let verse = alignedReflowVerse(),
                      (app.compareScrollOffsets[tabId]?[scope.key] ?? 0) > 1 else { return }
                let jumpRevision = app.scriptureJumpRequest?.revision
                Task { @MainActor in
                    await Task.yield()
                    guard self.state.compareMode, app.scriptureJumpRequest?.revision == jumpRevision,
                          self.state.showStrongs == enabled,
                          isCurrentSharedViewport(scope), restoredSharedScroll == scope else { return }
                    resetSharedScrollDrivers()
                    if let anchor = CompareBookmarkAnchor(verse: verse) {
                        _ = placeSharedAnchor(anchor, scope: scope, proxy: proxy, updateActive: true)
                    }
                }
            }
            }
            sharedColumnHeaders(columns)
        }
    }

    private func alignedReflowVerse() -> Int? {
        if let target = selectedPassage, let focus = compareSelection.focus,
           let row = rows.keys.sorted().first(where: { key in
               guard let row = rows[key]?[target.column] else { return false }
               return row.bookId == target.edition.book && row.chapter == target.edition.chapter && row.verseNum == focus
           }), visibleAlignedVerses.contains(row) {
            return row
        }
        return visibleAlignedVerses.min()
    }

    private func publishSharedPresenterSample(_ sources: [Int: ComparePresenterSource], scope: SharedViewportScope) {
        #if os(macOS)
        guard !sources.isEmpty, isCurrentSharedViewport(scope), restoredSharedScroll == scope,
              sharedPrecisionPlacement == nil, let sample = sharedPrecision.native, sample.scope == scope else { return }
        let viewport = sample.viewport
        let batch: [ComparePresenterMotion.Sample] = sources.values.compactMap { source in
            source.position(sharedPrecision.presenterFrames, offset: viewport.offset, end: viewport.end,
                            viewportHeight: viewport.size.height, topInset: viewport.topInset,
                            bottomInset: viewport.bottomInset, actionClearance: comparisonActionClearance)
                .map { .init(scope: source.scope, position: $0, restoring: sharedPrecision.restoringSource) }
        }
        guard !batch.isEmpty, app.comparePresentation?.visit.owner == presentationOwner else { return }
        let active = presenterMotionScopes
        guard active.count == sources.count, active.allSatisfy({ scope in
            sources.values.contains { $0.scope == scope }
        }) else { return }
        app.comparePresenterMotion.activate(active, owner: presentationOwner)
        app.comparePresenterMotion.publish(batch)
        #endif
    }

    private func restoredCompareScroll<Content: View>(_ scope: SharedViewportScope,
                                                      proxy: ScrollViewProxy, topMargin: CGFloat = 0,
                                                      initialJump: @escaping () -> Void,
                                                      @ViewBuilder content: () -> Content) -> some View {
        let taskScope = SharedViewportTaskScope(viewport: scope, ready: isCurrentSharedViewport(scope))
        let presenter = presenterSources(for: scope.layout)
        return ScrollView {
            content().background {
                GeometryReader { geometry in
                    // Measure the row crop and its content against the same
                    // reading line immediately below the floating pickers.
                    let origin = geometry.frame(in: .named(sharedCoordinateSpace)).minY - topMargin
                    Color.clear.preference(key: SharedMeasurementKey.self,
                        value: .init(content: .init(scope: scope, originY: origin)))
                        .preference(key: ComparePresenterFramesKey.self,
                                    value: presenter.values.reduce(into: ComparePresenterFrames()) { frames, source in
                                        frames.merge(source.measure(geometry, in: sharedCoordinateSpace))
                                    })
                }
                .allowsHitTesting(false)
            }
        }
            .coordinateSpace(name: sharedCoordinateSpace)
            .contentMargins(.top, topMargin, for: .scrollContent)
            .contentMargins(.bottom, comparisonActionClearance, for: .scrollContent)
            .scrollPosition($sharedScrollPosition)
            .modifier(CompareOutlineViewport(coordinate: comparisonOverlayCoordinate))
            .onScrollGeometryChange(for: SharedNativeSample.self) {
                SharedNativeSample(scope: scope, viewport: CompareScrollViewport($0, clampBounce: true))
            } action: { previous, sample in
                guard isCurrentSharedViewport(scope) else { return }
                sharedPrecision.native = sample
                guard restoredSharedScroll == scope else { return }
                let offset = sample.viewport.offset
                sharedPrecision.sharedMeasuredOffset = (scope, offset)
                app.compareScrollOffsets[tabId, default: [:]][scope.key] = offset
                if isSharedUserScroll(scope) {
                    sharedPrecision.restoringSource = false
                    #if os(macOS)
                    if previous.viewport.offset != offset { releasePresentationFocus() }
                    #endif
                    sharedPrecision.userOffset = offset
                    saveSharedBookmark(scope)
                }
                correctSharedCrop(scope, proxy: proxy)
                publishSharedPresenterSample(presenter, scope: scope)
            }
            .onPreferenceChange(ComparePresenterFramesKey.self) { measured in
                sharedPrecision.presenterFrames = measured
                publishSharedPresenterSample(presenter, scope: scope)
            }
            .onPreferenceChange(SharedMeasurementKey.self) { measurement in
                guard isCurrentSharedViewport(scope), measurement.content?.scope == scope else { return }
                sharedPrecision.measured = measurement
                correctSharedCrop(scope, proxy: proxy)
                if let userOffset = sharedPrecision.userOffset, userOffset == sharedPrecision.native?.viewport.offset,
                   coherentSharedGeometry(scope) != nil {
                    saveSharedBookmark(scope)
                }
                publishSharedPresenterSample(presenter, scope: scope)
            }
            #if os(macOS)
            .background {
                CompareWheelRegion {
                    guard restoredSharedScroll == scope, isCurrentSharedViewport(scope) else { return }
                    sharedPrecisionPlacement = nil
                    sharedPrecision.sharedWheelDriver = (scope, ProcessInfo.processInfo.systemUptime + 0.25)
                }
                .allowsHitTesting(false)
            }
            #endif
            .onScrollPhaseChange { _, phase in
                guard restoredSharedScroll == scope, isCurrentSharedViewport(scope) else { return }
                if phase == .interacting || phase == .decelerating {
                    sharedPrecisionPlacement = nil
                    sharedUserScroll = scope
                } else if phase == .idle, sharedUserScroll == scope {
                    sharedUserScroll = nil
                    sharedPrecision.userOffset = sharedPrecision.native?.viewport.offset
                    saveSharedBookmark(scope)
                }
            }
            .task(id: taskScope) {
                guard taskScope.ready, isCurrentSharedViewport(scope) else { return }
                app.rememberCompareVisitLayout(for: tabId, layout: scope.layout)
                restoredSharedScroll = nil
                resetSharedScrollDrivers()
                await Task.yield()
                guard !Task.isCancelled, isCurrentSharedViewport(scope) else { return }
                sharedPrecision.restoringSource = true
                initialJump()
                restoredSharedScroll = scope
                publishSharedPresenterSample(presenter, scope: scope)
            }
            .task(id: sharedPrecisionPlacement?.stamp) {
                guard let placement = sharedPrecisionPlacement, placement.scope == scope else { return }
                await Task.yield()
                guard !Task.isCancelled, sharedPrecisionPlacement?.stamp == placement.stamp,
                      restoredSharedScroll == scope, isCurrentSharedViewport(scope) else { return }
                sharedPrecision.acknowledgedStamp = placement.stamp
                correctSharedCrop(scope, proxy: proxy)
                publishSharedPresenterSample(presenter, scope: scope)
            }
    }

    private func resetSharedScrollDrivers() {
        sharedPrecision.restoringSource = false
        sharedUserScroll = nil
        sharedPrecisionPlacement = nil
        sharedPrecision.userOffset = nil
        sharedPrecision.acknowledgedStamp = nil
        #if os(macOS)
        sharedPrecision.sharedWheelDriver = nil
        #endif
    }

    private func isSharedUserScroll(_ scope: SharedViewportScope) -> Bool {
        #if os(macOS)
        if let sharedWheelDriver = sharedPrecision.sharedWheelDriver, sharedWheelDriver.scope == scope,
           ProcessInfo.processInfo.systemUptime <= sharedWheelDriver.deadline { return true }
        #endif
        return sharedUserScroll == scope
    }

    private func isCurrentLoadedPassage(_ passage: String) -> Bool {
        guard let tab = app.activeTab, tab.id == tabId, tab.tabType == .bible, loadedPassage == passage else { return false }
        let current = BibleState(tab.state)
        return current.compareMode && passageKey(current, CompareColumn.resolved(in: tab.state)) == passage
    }

    private func isCurrentLoadedLayout(_ layout: ComparisonLayout, passage: String) -> Bool {
        isCurrentLoadedPassage(passage) && loadedComparisonLayout == layout
    }

    // Native scroll samples and the matching row measurement already record a
    // precise bookmark. A fast flick may then deliver dozens of visibility
    // callbacks for that same sample. Only refine a pending semantic fallback.
    private func refineSharedBookmark(_ scope: SharedViewportScope) {
        guard sharedPrecision.userOffset != nil, restoredSharedScroll == scope, isSharedUserScroll(scope) else { return }
        saveSharedBookmark(scope)
    }

    private func trackAlignedVerse(_ verse: Int, scope: SharedViewportScope, visible: Bool) {
        guard visibleAlignedVerses.contains(verse) != visible, isCurrentSharedViewport(scope) else { return }
        if visible {
            visibleAlignedVerses.insert(verse)
        } else {
            visibleAlignedVerses.remove(verse)
        }
        refineSharedBookmark(scope)
    }

    private func independentPanes(_ columns: [CompareColumn], passage: String, compact: Bool) -> some View {
        #if os(macOS)
        let space = compareWidth - 12 * CGFloat(columns.count - 1)
        let spacing: CGFloat = 0
        #else
        let spacing: CGFloat = 12
        #endif
        let scope = viewportScope(passage)
        let renderingKey = JSON.stableJSON(textRenderingProperties(compact: compact))
        let taskScope = ViewportTaskScope(viewport: scope, ready: isCurrentLoadedLayout(.independent, passage: passage))
        let presenter = presenterSources(for: .independent)
        return HStack(spacing: spacing) {
            ForEach(columns) { column in
                ZStack(alignment: .top) {
                    CompareIndependentViewport(
                        rows: independentRows[column.id] ?? [], compact: compact,
                        topMargin: columnHeaderClearance, bottomMargin: comparisonActionClearance,
                        renderingKey: renderingKey, scope: taskScope,
                        jumpRevision: pendingPickedColumnJump.flatMap { $0.target.column == column.id ? $0.id : nil }
                            ?? app.scriptureJumpRequest?.revision,
                        currentJump: {
                            if let jump = pendingPickedColumnJump, jump.target.column == column.id,
                               let anchor = CompareBookmarkAnchor(verse: jump.verse) {
                                return .init(id: jump.id, anchor: anchor, origin: .jump)
                            }
                            let source = self.state
                            guard let request = app.scriptureJumpRequest, isCurrentCompareJump(source) else { return nil }
                            app.resolveIndependentCompareJump(for: tabId)
                            guard let target = independentJumpTarget(column, source: source),
                                  let anchor = CompareBookmarkAnchor(verse: target) else { return nil }
                            return .init(id: request.revision, anchor: anchor, origin: .jump)
                        },
                        peer: independentScrollCommands[column.id],
                        selectionCoordinate: comparisonOverlayCoordinate, selectionColumn: column.id,
                        isCurrent: { ownsIndependentColumn(column, scope: scope) },
                        initialAnchor: { initialIndependentAnchor(column, scope: scope) },
                        observe: { observeIndependentAnchor($0, column: column, scope: scope, origin: $1) },
                        userPhase: { scrolling in
                            if scrolling {
                                scrollingColumn = column.id
                                lastScrolledColumn = column.id
                            } else if scrollingColumn == column.id {
                                scrollingColumn = nil
                            }
                        },
                        userMoved: {
                            #if os(macOS)
                            releasePresentationFocus(in: column.id)
                            #endif
                        },
                        beganWheel: {
                            #if os(macOS)
                            sharedPrecision.wheelDriver = (ProcessInfo.processInfo.systemUptime + 0.25, column.id)
                            lastScrolledColumn = column.id
                            #endif
                        },
                        presenterSource: presenter[column.id]
                    ) { row in
                        independentVerseRow(row, column: column, compact: compact,
                                            selected: selectionNumbers(in: column).contains(row.verseNum))
                    }
                    .id(column.bookmarkColumn)
                    independentHeader(column, columns: columns, compact: compact)
                        .padding(.horizontal, compact ? 4 : 12)
                        .padding(.top, 6)
                }
                #if os(macOS)
                .frame(width: columnWidth(column, columns: columns, space: space))
                .frame(maxHeight: .infinity)
                .modifier(columnDragBehavior(column, dimsSource: false))
                #else
                .frame(width: phoneColumnWidth(count: columns.count))
                .frame(maxHeight: .infinity)
                .overlay(alignment: .trailing) {
                    if column.id != columns.last?.id {
                        Rectangle().fill(.separator).frame(width: 1).offset(x: 6)
                    }
                }
                #endif
                #if os(macOS)
                if let next = nextColumn(after: column, in: columns) {
                    columnDivider(column, next, columns: columns, space: space)
                }
                #endif
            }
        }
        #if os(iOS)
        .padding(.horizontal, 12)
        #endif
    }

    private func independentJumpTarget(_ column: CompareColumn, source: BibleState) -> Int? {
        guard column.follows(source), let verse = source.verse,
              let mapped = mappedVerse(verse, in: column, source: source) else { return nil }
        return CompareEditionPolicy.exactVerse(mapped, in: independentRows[column.id] ?? [])
    }

    private func drivesScrollSync(_ column: Int) -> Bool {
        #if os(macOS)
        if let wheelDriver = sharedPrecision.wheelDriver, ProcessInfo.processInfo.systemUptime <= wheelDriver.deadline {
            return wheelDriver.column == column
        }
        #endif
        return scrollingColumn == column
    }

    private func columnScrollKey(_ id: Int, passage: String) -> String {
        passage + "|column:\(id)"
    }

    private func correspondingVerse(_ verse: Int, in column: CompareColumn) -> Int? {
        guard let rows = independentRows[column.id] else { return nil }
        return rows.last(where: { $0.verseNum <= verse })?.verseNum ?? rows.first?.verseNum
    }

    @State private var arrivingStackedAnchor: (passage: String, target: StackedVerseTarget)?

    private struct StackedVerseTarget: Hashable {
        let columnID: Int
        let verse: Int
    }

    private func stackedBookmark(_ target: StackedVerseTarget) -> CompareBookmarkAnchor? {
        guard let id = columns.first(where: { $0.id == target.columnID })?.bookmarkColumn?.id else { return nil }
        return CompareBookmarkAnchor(verse: target.verse, columnID: id)
    }

    private func stackedTarget(for bookmark: CompareBookmarkAnchor) -> StackedVerseTarget? {
        guard let id = bookmark.columnID, let column = columns.first(where: { $0.bookmarkColumn?.id == id }),
              independentRows[column.id]?.contains(where: {
                  $0.verseNum == bookmark.verse && $0.bookId == column.book && $0.chapter == column.chapter
              }) == true else { return nil }
        return StackedVerseTarget(columnID: column.id, verse: bookmark.verse)
    }

    private func stackedIndependentComparison(_ state: BibleState, _ columns: [CompareColumn], passage: String) -> some View {
        let scope = sharedViewportScope(passage, layout: .stacked)
        return ScrollViewReader { proxy in
            restoredCompareScroll(scope, proxy: proxy, initialJump: {
                if placePickedColumnJump(scope, proxy: proxy) { return }
                if placeSelectedSharedVisit(scope, proxy: proxy) {
                    arrivingStackedAnchor = nil
                } else if let bookmark = arrivingStackedAnchor, bookmark.passage == passage,
                          let anchor = stackedBookmark(bookmark.target), placeSharedAnchor(anchor, scope: scope, proxy: proxy) {
                    arrivingStackedAnchor = nil
                } else if let bookmarkScope = scope.configuration?.sharedBookmarkScope,
                          let bookmark = app.compareBookmarkPosition(for: tabId, scope: bookmarkScope),
                          placeSharedAnchor(bookmark, scope: scope, proxy: proxy) {
                    return
                } else if let column = columns.first(where: { $0.id == lastScrolledColumn }),
                          let verse = app.compareColumnScrollVerses[tabId]?[columnScrollKey(column.id, passage: passage)],
                          let anchor = stackedBookmark(StackedVerseTarget(columnID: column.id, verse: verse)),
                          placeSharedAnchor(anchor, scope: scope, proxy: proxy) {
                    return
                } else if let target = stackedSelectionTarget(in: columns, state: self.state),
                          let anchor = stackedBookmark(target), placeSharedAnchor(anchor, scope: scope, proxy: proxy) {
                    return
                } else {
                    sharedScrollPosition.scrollTo(edge: .top)
                    rememberSharedVisit(.empty, scope: scope)
                }
            }) {
                independentComparison(columns, scope: scope)
            }
            .onChange(of: pendingPickedColumnJump?.id) {
                guard restoredSharedScroll == scope, isCurrentSharedViewport(scope) else { return }
                _ = placePickedColumnJump(scope, proxy: proxy)
            }
            .onChange(of: app.scriptureJumpRequest?.revision) {
                guard restoredSharedScroll == scope, isCurrentSharedViewport(scope), isCurrentCompareJump(self.state),
                      let verse = self.state.verse else { return }
                placeSharedJump(verse, scope: scope, proxy: proxy)
            }
            .onChange(of: state.showStrongs) { _, enabled in
                guard let target = topStackedVerse(in: columns), (app.compareScrollOffsets[tabId]?[scope.key] ?? 0) > 1 else { return }
                let jumpRevision = app.scriptureJumpRequest?.revision
                Task { @MainActor in
                    await Task.yield()
                    guard self.state.compareMode, app.scriptureJumpRequest?.revision == jumpRevision,
                          self.state.showStrongs == enabled,
                          isCurrentSharedViewport(scope), restoredSharedScroll == scope else { return }
                    resetSharedScrollDrivers()
                    if let anchor = stackedBookmark(target) {
                        _ = placeSharedAnchor(anchor, scope: scope, proxy: proxy, updateActive: true)
                    }
                }
            }
            .onScrollPhaseChange { old, new in
                guard old != .idle, new == .idle, isCurrentSharedViewport(scope), restoredSharedScroll == scope else { return }
                for (id, verses) in visibleStackedVerses {
                    if let verse = verses.min() {
                        app.compareColumnScrollVerses[tabId, default: [:]][columnScrollKey(id, passage: passage)] = verse
                    }
                }
            }
        }
    }

    private func stackedSelectionTarget(in columns: [CompareColumn], state: BibleState, explicitVerse: Int? = nil) -> StackedVerseTarget? {
        let preferred = columns.filter { $0.text == state.translation } + columns.filter { $0.text != state.translation }
        for column in preferred {
            if let explicitVerse {
                if column.follows(state), let mapped = mappedVerse(explicitVerse, in: column, source: state),
                   independentRows[column.id]?.contains(where: { $0.verseNum == mapped }) == true {
                    return StackedVerseTarget(columnID: column.id, verse: mapped)
                }
                continue
            }
            let selected = selectedRows(in: column, source: state)
            let focused = state.verse.flatMap { mappedVerse($0, in: column, source: state) }
            if let row = selected.first(where: { $0.verseNum == focused }) ?? selected.first {
                return StackedVerseTarget(columnID: column.id, verse: row.verseNum)
            }
        }
        return nil
    }

    private func independentComparison(_ columns: [CompareColumn], scope: SharedViewportScope) -> some View {
        let presenter = presenterSources(for: .stacked)
        return LazyVStack(alignment: .leading, spacing: 12, pinnedViews: [.sectionHeaders]) {
            ForEach(columns) { column in
                Section {
                    stackedVerses(column, scope: scope,
                                  presenterSource: presenter[column.id])
                } header: {
                    // Native pinned section headers already overlay their scrolling
                    // section. Blur only the capsule, never the full section width.
                    independentHeader(column, columns: columns)
                }
            }
        }
        .padding(16)
    }

    @ViewBuilder private func independentHeader(_ column: CompareColumn, columns: [CompareColumn], compact: Bool = false) -> some View {
        #if os(iOS)
        phoneColumnHeader(column, columns: columns)
            .padding(.horizontal, compact ? 2 : 8)
        #else
        HStack {
            macColumnPassageControls(column, columns: columns)
        }
        .padding(.horizontal, compact ? 2 : 8)
        #endif
    }

    private func samePickerColumn(_ lhs: CompareColumn, _ rhs: CompareColumn) -> Bool {
        lhs.id == rhs.id && lhs.historyKey == rhs.historyKey && lhs.bookmarkColumn?.id == rhs.bookmarkColumn?.id
    }

    private func openColumnPicker(for column: CompareColumn, on surface: ColumnPickerSurface, adding: Bool = false) {
        guard app.activeTab?.id == tabId, state.compareMode else { return }
        let current = columns
        if adding {
            guard current.count < 4, !current.contains(where: { $0.id == column.id }) else { return }
        } else {
            guard current.contains(where: { samePickerColumn($0, column) }) else { return }
        }
        columnPickerOpening = ColumnPickerOpening(surface: surface, adding: adding, column: column, target: column,
                                                  visit: app.navigationGestureGeneration,
                                                  columnOrder: current.map(\.selectionBookmarkColumn))
    }

    private func columnPickerBinding(for surface: ColumnPickerSurface) -> Binding<ColumnPickerOpening?> {
        let opening = columnPickerOpening.flatMap { $0.surface == surface ? $0 : nil }
        return Binding(get: {
            guard let opening, columnPickerOpening?.id == opening.id else { return nil }
            return columnPickerOpening
        }, set: { replacement in
            if replacement == nil, let opening { dismissColumnPicker(opening.id) }
        })
    }

    private func dismissColumnPicker(_ id: UUID) {
        guard columnPickerOpening?.id == id else { return }
        columnPickerOpening = nil
    }

    private func ownedColumnPicker(_ id: UUID) -> ColumnPickerOpening? {
        guard let opening = columnPickerOpening, opening.id == id,
              opening.visit == app.navigationGestureGeneration, app.activeTab?.id == tabId, state.compareMode else { return nil }
        let current = columns
        guard current.map(\.selectionBookmarkColumn) == opening.columnOrder else { return nil }
        let target = current.first { $0.id == opening.target.id }
        if opening.adding {
            guard target == nil, current.count < 4 else { return nil }
        } else {
            guard let target, samePickerColumn(target, opening.target) else { return nil }
        }
        return opening
    }

    private func columnPicker(_ opening: ColumnPickerOpening, compact: Bool) -> some View {
        let column = opening.column
        #if os(iOS)
        // Like the compact reader picker, preview a chapter before choosing its verse.
        // An add-passage sheet still commits directly on picking a chapter.
        let preview: ((ResolvedPassage) -> Void)? = opening.adding ? nil : { passage in
            guard var owned = ownedColumnPicker(opening.id) else { dismissColumnPicker(opening.id); return }
            let target = owned.target
            changePassage(for: target.id, text: passage.textId, book: passage.bookId, chapter: passage.chapter)
            let current = columns
            guard let previewed = current.first(where: { $0.id == target.id && $0.bookmarkColumn?.id == target.bookmarkColumn?.id }) else {
                dismissColumnPicker(opening.id)
                return
            }
            // This picker owns the chapter change it just performed synchronously.
            owned.target = previewed
            owned.visit = app.navigationGestureGeneration
            owned.columnOrder = current.map(\.selectionBookmarkColumn)
            columnPickerOpening = owned
        }
        #else
        let preview: ((ResolvedPassage) -> Void)? = nil
        #endif
        return PassagePicker(textId: column.text, currentBook: column.book, currentChapter: column.chapter, onPick: { passage in
            defer { dismissColumnPicker(opening.id) }
            guard let owned = ownedColumnPicker(opening.id) else { return }
            pickColumnReference(passage, in: owned.target, adding: owned.adding)
        }, compact: compact, onPreview: preview)
    }

    private func columnPassageButton(_ column: CompareColumn) -> some View {
        let chapter = Reference.readerChapterLabel(column.book, column.chapter, textId: column.text)
        let edition = textInfo(column.text)
        // The adjacent edition identifies the work. Keep the volume and
        // displayed section visible, including distinct Hermas section maps.
        let title = Reference.workSectionLabel(column.book, chapter: column.chapter, textId: column.text) ?? chapter
        let selected = selectedPassage?.column == column.id && selectedPassage?.destination == column.historyKey
            && !compareSelection.verses.isEmpty
        let pinned = column.isPinned || !column.follows(state)
        let identity = HStack(spacing: 3) {
            if selected { Image(systemName: "checkmark.circle.fill") }
            if pinned { Image(systemName: "pin.fill") }
            Text(edition.short).lineLimit(1).truncationMode(.middle)
        }
        .font(.caption.weight(.medium))
        #if os(iOS)
        .foregroundStyle(selected ? Color.accentColor : Color.primary.opacity(0.8))
        #else
        .foregroundStyle(selected ? Color.accentColor : Color.secondary)
        #endif
        return Button {
            #if os(macOS)
            openColumnPicker(for: column, on: .popover(column.id))
            #else
            openColumnPicker(for: column, on: .sheet)
            #endif
        } label: {
            #if os(iOS)
            VStack(spacing: 1) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .truncationMode(.middle)
                identity
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
            #else
            HStack(spacing: 7) {
                Text(title).fontWeight(.semibold)
                    .lineLimit(1).truncationMode(.middle)
                identity.layoutPriority(1)
            }
            .padding(.horizontal, 5)
            .frame(minHeight: 32)
            .contentShape(.rect)
            #endif
        }
        #if os(macOS)
        .clickableCursor()
        #endif
        .accessibilityLabel("\(chapter), \(edition.name). Choose passage or text")
        .accessibilityValue([selected ? "Selected verses" : nil, pinned ? "Pinned" : nil]
            .compactMap { $0 }.joined(separator: ", "))
        .help("Choose book, chapter or text · \(edition.name)")
    }

    #if os(iOS)
    private func phoneColumnHeader(_ column: CompareColumn, columns: [CompareColumn]) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 2) {
                columnChapterButton(column, delta: -1)
                columnPassageButton(column).frame(minWidth: 88)
                columnChapterButton(column, delta: 1)
                columnActions(column, columns: columns)
            }
            HStack(spacing: 2) {
                columnPassageButton(column)
                    .padding(.leading, 7)
                columnActions(column, columns: columns)
            }
        }
        .frame(maxWidth: 320)
        .buttonStyle(.interactivePlain)
        .padding(.horizontal, 4)
        .readerControlGlass()
    }
    #else
    private func macColumnPassageControls(_ column: CompareColumn, columns: [CompareColumn]) -> some View {
        HStack(spacing: 2) {
            columnChapterButton(column, delta: -1)
            columnPassageButton(column)
            columnChapterButton(column, delta: 1)
            columnActions(column, columns: columns)
        }
        .buttonStyle(.interactivePlain)
        .padding(.horizontal, 4)
        .readerControlGlass()
        .popover(item: columnPickerBinding(for: .popover(column.id)), arrowEdge: .bottom) { opening in
            columnPicker(opening, compact: false)
                .onDisappear { dismissColumnPicker(opening.id) }
        }
        .modifier(columnDragBehavior(column))
    }
    #endif

    private func columnChapterButton(_ column: CompareColumn, delta: Int) -> some View {
        let title = delta < 0 ? "Previous Chapter" : "Next Chapter"
        let enabled = adjacentChapter(to: column, by: delta) != nil
        return Button { stepColumn(column, by: delta) } label: {
            Label(title, systemImage: delta < 0 ? "chevron.backward" : "chevron.forward")
                #if os(iOS)
                .labelStyle(.iconOnly)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
                #else
                .labelStyle(.iconOnly)
                .font(.callout.weight(.semibold))
                .frame(width: 28, height: 32)
                .contentShape(.rect)
                #endif
        }
        #if os(macOS)
        .clickableCursor(enabled)
        #endif
        .disabled(!enabled)
        .accessibilityLabel("\(title), \(column.label)")
        .help("\(title) · \(textInfo(column.text).short)")
    }

    #if os(macOS)
    private func columnDragBehavior(_ column: CompareColumn, dimsSource: Bool = true) -> CompareColumnDragModifier {
        CompareColumnDragModifier(controller: nativeColumnDrag, payload: columnDragPayload(column),
                                  lifted: dimsSource && liftedColumn == column.id,
                                  targeted: liftedColumn != nil && liftedColumn != column.id && columnDropTarget == column.id,
                                  began: { payload in
                                      liftedColumn = columns.first(where: { columnDragPayload($0) == payload })?.id
                                  },
                                  ended: { liftedColumn = nil; columnDropTarget = nil },
                                  targeting: { targeted in
                                      if targeted, liftedColumn != nil { columnDropTarget = column.id }
                                      else if columnDropTarget == column.id { columnDropTarget = nil }
                                  },
                                  receive: { items in
                                      guard app.activeTab?.id == tabId, state.compareMode else { return false }
                                      let current = columns
                                      guard let item = items.first,
                                            let source = current.first(where: { item == columnDragPayload($0) }),
                                            let target = current.firstIndex(where: { $0.id == column.id && $0.historyKey == column.historyKey }) else { return false }
                                      let moved = moveColumn(source, to: target, in: current)
                                      liftedColumn = nil
                                      columnDropTarget = nil
                                      return moved
                                  })
    }

    private func columnDragPayload(_ column: CompareColumn) -> String {
        "\(columnDragToken)|\(column.id)|\(column.historyKey)"
    }

    private func nextColumn(after column: CompareColumn, in columns: [CompareColumn]) -> CompareColumn? {
        guard let index = columns.firstIndex(where: { $0.id == column.id }), index + 1 < columns.count else { return nil }
        return columns[index + 1]
    }

    private func columnWidth(_ column: CompareColumn, columns: [CompareColumn], space: CGFloat) -> CGFloat {
        let total = columns.reduce(CGFloat.zero) { $0 + (columnWeights[$1.id] ?? 1) }
        let extra = max(0, space - 180 * CGFloat(columns.count))
        return 180 + extra * (columnWeights[column.id] ?? 1) / max(total, 1)
    }

    private func columnDivider(_ left: CompareColumn, _ right: CompareColumn, columns: [CompareColumn], space: CGFloat) -> some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor))
            .frame(width: 1)
            .frame(width: 12)
            .frame(minHeight: controlSize)
            .contentShape(.rect)
            .pointerStyle(.columnResize)
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { gesture in
                    if resizeStart == nil { resizeStart = columnWeights }
                    resizeColumns(left, right, by: gesture.translation.width, columns: columns, space: space,
                                  baseline: resizeStart ?? [:])
                }
                .onEnded { _ in resizeStart = nil })
            .accessibilityLabel("Resize \(left.label) and \(right.label)")
            .accessibilityValue("\(Int(columnWidth(left, columns: columns, space: space))) and \(Int(columnWidth(right, columns: columns, space: space))) points")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: resizeColumns(left, right, by: 24, columns: columns, space: space, baseline: columnWeights)
                case .decrement: resizeColumns(left, right, by: -24, columns: columns, space: space, baseline: columnWeights)
                @unknown default: break
                }
            }
            .help("Drag to resize these columns")
    }

    private func resizeColumns(_ left: CompareColumn, _ right: CompareColumn, by delta: CGFloat,
                               columns: [CompareColumn], space: CGFloat, baseline: [Int: CGFloat]) {
        let extra = space - 180 * CGFloat(columns.count)
        guard extra > 0 else { return }
        let total = columns.reduce(CGFloat.zero) { $0 + (baseline[$1.id] ?? 1) }
        let leftWeight = baseline[left.id] ?? 1
        let pair = leftWeight + (baseline[right.id] ?? 1)
        let nextLeft = min(max(leftWeight + delta * total / extra, 0.02), pair - 0.02)
        columnWeights[left.id] = nextLeft
        columnWeights[right.id] = pair - nextLeft
    }
    #endif

    @discardableResult
    private func moveColumn(_ column: CompareColumn, to target: Int, in current: [CompareColumn]) -> Bool {
        guard let source = current.firstIndex(where: { $0.id == column.id && $0.historyKey == column.historyKey }),
              current.indices.contains(target), source != target else { return false }
        var reordered = current
        reordered.insert(reordered.remove(at: source), at: target)
        setColumns(reordered)
        return true
    }

    private func moveColumn(_ column: CompareColumn, by delta: Int) {
        let current = columns
        let visible = current.filter { availableColumnIDs.contains($0.id) }
        guard let source = visible.firstIndex(where: { $0.id == column.id && $0.historyKey == column.historyKey }),
              visible.indices.contains(source + delta),
              let target = current.firstIndex(where: { $0.id == visible[source + delta].id }) else { return }
        moveColumn(column, to: target, in: current)
    }

    private func selectedRows(in column: CompareColumn, source: BibleState) -> [ChapterVerseRow] {
        guard column.follows(source), let available = independentRows[column.id] else { return [] }
        let numbers = Set(selectedVerses(in: source).compactMap { mappedVerse($0, in: column, source: source) })
        return available.filter { numbers.contains($0.verseNum) }
    }

    private func mappedVerse(_ verse: Int, in column: CompareColumn, source: BibleState) -> Int? {
        column.mappedVerse(verse, from: source)
    }

    @ViewBuilder private func stackedVerses(_ column: CompareColumn, scope: SharedViewportScope,
                                            presenterSource: ComparePresenterSource?) -> some View {
        if let verses = independentRows[column.id], !verses.isEmpty {
            let selected = selectionNumbers(in: column)
            ForEach(verses, id: \.verseNum) { row in
                let isSelected = selected.contains(row.verseNum)
                independentVerseRow(row, column: column, compact: false, selected: isSelected)
                    .id(StackedVerseTarget(columnID: column.id, verse: row.verseNum))
                    .background {
                        if let id = column.bookmarkColumn?.id {
                            sharedRowMeasurement(.init(verse: row.verseNum, columnID: id), scope: scope)
                        }
                        presenterCellMeasurement(row, text: column.text, source: presenterSource)
                    }
                    .onScrollVisibilityChange(threshold: 0.2) { visible in
                        trackStackedVerse(row.verseNum, columnID: column.id, scope: scope, visible: visible)
                    }
                    .onDisappear {
                        trackStackedVerse(row.verseNum, columnID: column.id, scope: scope, visible: false)
                    }
            }
        } else {
            Text("No Text in This Passage").foregroundStyle(.secondary)
        }
    }

    private func trackStackedVerse(_ verse: Int, columnID: Int, scope: SharedViewportScope, visible: Bool) {
        guard (visibleStackedVerses[columnID]?.contains(verse) ?? false) != visible,
              isCurrentSharedViewport(scope) else { return }
        if visible {
            visibleStackedVerses[columnID, default: []].insert(verse)
        } else {
            visibleStackedVerses[columnID]?.remove(verse)
        }
        refineSharedBookmark(scope)
    }

    @ViewBuilder private func independentVerseRow(_ row: ChapterVerseRow, column: CompareColumn,
                                                   compact: Bool, selected: Bool) -> some View {
        if compact {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if showVerseNumbers { independentVerseButton(row, column: column, selected: selected, compact: true) }
                comparisonVerseBody(row, column: column, state: state, showsControls: false)
            }
            .anchorPreference(key: CompareSelectionBounds.self, value: .bounds) { anchor in
                [CompareSelectionCell(column: column.id, book: row.bookId, chapter: row.chapter, verse: row.verseNum): [anchor]]
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if showVerseNumbers { independentVerseButton(row, column: column, selected: selected) }
                comparisonVerseBody(row, column: column, state: state)
            }
            .anchorPreference(key: CompareSelectionBounds.self, value: .bounds) { anchor in
                [CompareSelectionCell(column: column.id, book: row.bookId, chapter: row.chapter, verse: row.verseNum): [anchor]]
            }
        }
    }

    private func independentVerseButton(_ row: ChapterVerseRow, column: CompareColumn, selected: Bool, compact: Bool = false) -> some View {
        Button {
            selectComparisonVerse(row, column: column)
        } label: {
            Text(row.chapter == column.chapter ? row.readerVerseLabel : "\(row.chapter):\(row.readerVerseLabel)")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(minWidth: compact ? 22 : controlSize, minHeight: compact ? 28 : controlSize)
                .contentShape(.rect)
        }
        .buttonStyle(.interactivePlain)
        .optionHover()
        .accessibilityLabel("Select verse \(row.readerVerseLabel), \(textInfo(column.text).name)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help("Select verse \(row.readerVerseLabel) · \(textInfo(column.text).short)")
    }
    @ViewBuilder private func comparisonVerseActions(_ row: ChapterVerseRow, column: CompareColumn) -> some View {
        let label = row.readerReferenceLabel(textId: column.text)
        let clipboard = app.verseClipboard(textId: column.text, hiddenAnnotations: hiddenAnnotations)
        let copyVerse = {
            Clipboard.copy(clipboard.passage(label, rows: [row]))
            AccessibilityNotification.Announcement("Verse copied").post()
        }
        Button("Copy Verse", systemImage: "doc.on.doc", action: copyVerse)
        Button("Copy Reference", systemImage: "number") {
            Clipboard.copy(clipboard.reference(label))
            AccessibilityNotification.Announcement("Reference copied").post()
        }
        if let url = DeepLink.nativeDevPassageURL(bookId: row.bookId, chapter: row.chapter,
                                                  verse: row.verseNum, textId: column.text) {
            Button("Copy Link", systemImage: "link") {
                Clipboard.copy(url.absoluteString)
                AccessibilityNotification.Announcement("Verse link copied").post()
            }
        }
        Menu("Highlight Verse", systemImage: "highlighter") {
            ForEach(highlightColors, id: \.self) { color in
                Button {
                    app.highlightVerses([row], color: color, textID: column.text, copy: copyVerse)
                } label: { HighlightColorMenuLabel(color: color) }
            }
        }
        if chapterHighlights[EditionChapter(row, text: column.text)]?[row.verseNum]?.isEmpty == false {
            Button("Remove Highlights", systemImage: "eraser", role: .destructive) {
                app.removeVerseHighlights([row], textID: column.text)
            }
        }
        Divider()
        Button("Add Note", systemImage: "square.and.pencil") {
            let title = row.readerReferenceLabel(textId: column.text)
            app.newNote(verseRef: "\(row.bookId).\(row.chapter).\(row.verseNum)", textId: column.text, title: title)
        }
        Button("Verse Notes", systemImage: "note.text") {
            studyRow(row, in: column, tool: .notes)
        }
        Button("Study Words", systemImage: "character.book.closed") {
            studyRow(row, in: column, tool: .lexicon)
        }
        Button("Tag Verse…", systemImage: "tag") {
            let verse = Double(row.verseNum)
            let range = TagRange(bookId: row.bookId, chapter: Double(row.chapter), spans: [(verse, verse)])
            tagging = VerseTagTarget(range: range, label: comparisonVerseReference(row, column: column))
        }
        Button("Cross References", systemImage: "arrow.triangle.branch") {
            studyRow(row, in: column, tool: .crossrefs)
        }
        Button("Open in Reader", systemImage: "book.pages") { openReader(row, in: column) }
        Button("Open in New Tab", systemImage: "plus.square") {
            app.openScripture(bookId: row.bookId, chapter: row.chapter, verse: row.verseNum,
                              textId: column.text, intent: .newTab)
        }
    }

    private func comparisonVerseReference(_ row: ChapterVerseRow, column: CompareColumn) -> String {
        let label = row.readerReferenceLabel(textId: column.text)
        return editionMarkedReference(label, textId: column.text)
    }

    /// The alternate reference is a reading aid for the focused verse only.
    /// Verify the destination is on screen in this comparison before labeling it.
    private func alternateReference(_ row: ChapterVerseRow, in column: CompareColumn) -> String? {
        guard compareSelection.focus == row.verseNum,
              selectionNumbers(in: column, chapter: row.chapter).contains(row.verseNum) else { return nil }
        for other in columns where other.id != column.id && other.text != column.text {
            guard let mapped = PsalmSuperscription.verseCounterpart(row.bookId, chapter: row.chapter,
                    verse: row.verseNum, from: column.text, to: other.text),
                  other.book == PassageAliases.map(row.bookId, chapter: row.chapter,
                    from: column.text, to: other.text).bookId else { continue }
            let candidates = selectionRows(in: other, chapter: mapped.chapter)
            guard let match = candidates.first(where: { $0.verseNum == mapped.verse }),
                  match.bookId != row.bookId || match.chapter != row.chapter ||
                  match.readerVerseNumbers != row.readerVerseNumbers else { continue }
            var reference = match.readerReferenceLabel(textId: other.text)
            if row.readerVerseNumbers.count > 1,
               let last = candidates.last(where: { CompareEditionPolicy.includedInPrevious(row,
                    edition: column.text, opposite: $0, from: other.text) }), last.verseNum > match.verseNum {
                reference += "–" + last.readerVerseLabel
            }
            return textInfo(other.text).short + " · " + reference
        }
        return nil
    }

    private func comparisonVerseBody(_ row: ChapterVerseRow, column: CompareColumn, state: BibleState, showsControls: Bool = true, dimsDragSource: Bool = true) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            VStack(alignment: .leading, spacing: 4) {
                VerseRowView(row: row.hidingTextAnnotations(hiddenAnnotations, textId: column.text), textId: column.text, showStrongs: state.showStrongs,
                             highlights: chapterHighlights[EditionChapter(row, text: column.text)]?[row.verseNum] ?? [],
                             fontSize: scriptureFontSize, lineSpacing: app.lineSpacing,
                             replacer: app.wordReplacerEnabled, rules: app.wordReplacerRules, family: app.scriptureFontFamily, hideSuppliedWords: hideSuppliedWords,
                             originalText: row.text)
                    #if os(iOS)
                    // A normal tap selects the verse; native long-press text selection and
                    // inline Strong's links retain their own gestures.
                    .simultaneousGesture(TapGesture().onEnded { selectComparisonVerse(row, column: column) })
                    #endif
                    .environment(\.openURL, strongsAction(for: row, column: column))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contextMenu { comparisonVerseActions(row, column: column) }
                if let reference = alternateReference(row, in: column) {
                    Label(reference, systemImage: "arrow.left.arrow.right")
                        .font(.caption).foregroundStyle(.secondary)
                        .accessibilityLabel("Corresponding passage, \(reference)")
                }
            }
            if showsControls { comparisonVerseControls(row, column: column) }
        }
        #if os(macOS)
        .modifier(columnDragBehavior(column, dimsSource: dimsDragSource))
        #endif
    }

    @ViewBuilder private func comparisonVerseControls(_ row: ChapterVerseRow, column: CompareColumn) -> some View {
        let count = chapterNoteCounts[EditionChapter(row, text: column.text)]?[row.verseNum] ?? 0
        let tags = chapterTags[TagChapter(row)]?[row.verseNum] ?? []
        let hasLinks = chapterPersonalLinks[EditionChapter(row, text: column.text)]?.contains(row.verseNum) == true
        if count > 0 || !tags.isEmpty || hasLinks {
            Button {
                studyRow(row, in: column, tool: .notes)
            } label: {
                Label("Study Details", systemImage: "circle.fill")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 5))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: controlSize, minHeight: controlSize)
                    .contentShape(.rect)
            }
            .buttonStyle(.interactivePlain)
            .accessibilityLabel("Study details for \(comparisonVerseReference(row, column: column))")
            .help("View notes, tags and related passages")
        }
        #if os(iOS)
        VerseActionsMenu(label: "Actions for \(comparisonVerseReference(row, column: column))") {
            comparisonVerseActions(row, column: column)
        }
        #endif
    }

    private func studyRow(_ row: ChapterVerseRow, in column: CompareColumn, tool: InspectorTool) {
        let source = ChapterEdition(book: row.bookId, chapter: row.chapter, text: column.text)
        presentStudy(tool, column: column, source: source, verse: row.verseNum, selected: [row.verseNum])
    }

    private func studySelection(_ tool: InspectorTool) {
        guard let column = selectionColumn, let target = selectedPassage else { return }
        let selected = comparisonSelectedRows.map(\.verseNum)
        guard let first = selected.first else { return }
        presentStudy(tool, column: column, source: target.edition,
                     verse: compareSelection.focus.flatMap { selected.contains($0) ? $0 : nil } ?? first, selected: selected)
    }

    private func presentStudy(_ tool: InspectorTool, column: CompareColumn, source: ChapterEdition,
                              verse: Int, selected: [Int], word: String? = nil) {
        guard let passage = loadedPassage, isCurrentLoadedPassage(passage),
              columns.contains(where: { $0.id == column.id && $0.historyKey == column.historyKey
                  && $0.selectionBookmarkColumn == column.selectionBookmarkColumn }),
              source.text == column.text, source.book == column.book,
              selected.contains(verse), Set(selected).isSubset(of: Set(selectionRows(in: column, chapter: source.chapter).map(\.verseNum)))
        else { return }
        guard app.activeTab?.id == tabId else { return }
        if let word { app.recordStudyStrongsLookup(word, from: source, verse: verse) }
        #if os(macOS)
        if let preview = app.studyPreviewIfNeeded(tool, in: tabId, source: source, verse: verse,
                                                   selected: selected, word: word) {
            separateStudy = preview
            return
        }
        #endif
        if let word {
            app.inspectStrongs(word, in: tabId, textId: source.text, bookId: source.book, chapter: source.chapter,
                               verse: verse, comparisonSelection: selected, column: column.selectionBookmarkColumn)
        } else {
            app.showPassageStudy(tool, in: tabId, source: source, verse: verse, selected: selected,
                                 column: column.selectionBookmarkColumn)
        }
    }

    private func openReader(_ row: ChapterVerseRow, in column: CompareColumn) {
        openReader(ResolvedPassage(textId: column.text, bookId: row.bookId,
                                   chapter: row.chapter, verse: row.verseNum))
    }

    private func openReader(_ passage: ResolvedPassage, readingVerse: Int? = nil) {
        app.update(tabId) { tab in
            var reader = BibleState(tab.state)
            reader.compareMode = false
            reader.bookId = passage.bookId
            reader.chapter = passage.chapter
            reader.translation = passage.textId
            reader.verse = passage.verse
            reader.endVerse = passage.endVerse
            tab.state = reader.merged(into: tab.state)
            tab.state.remove("compareColumns")
            tab.state.remove("endChapter")
            tab.state["nativeSelectedVerses"] = passage.savedSelection
            tab.title = Reference.readerChapterLabel(passage.bookId, passage.chapter, textId: passage.textId)
        }
        if let tab = app.findTab(tabId) {
            let chapter = ChapterEdition(BibleState(tab.state))
            if passage.verse != nil {
                app.requestScriptureJump(in: tabId, to: chapter)
            } else if let readingVerse {
                app.scriptureReadingPositions[tabId, default: [:]][chapter.key] =
                    ScriptureReadingPosition(offset: 0, verse: readingVerse)
            }
        }
        app.recordRecent(textId: passage.textId, bookId: passage.bookId, chapter: passage.chapter,
                         verse: passage.verse, endVerse: passage.endVerse, verseGroups: passage.verseGroups)
    }

    @ViewBuilder private func comparisonText(_ verse: Int, text column: CompareColumn, state: BibleState,
                                             showsControls: Bool = true, dimsDragSource: Bool = true,
                                             presenterSource: ComparePresenterSource? = nil) -> some View {
        if let row = rows[verse]?[column.id] {
            #if os(iOS)
            independentVerseRow(row, column: column, compact: true,
                                selected: selectionNumbers(in: column, chapter: row.chapter).contains(row.verseNum))
            #else
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if showVerseNumbers {
                    independentVerseButton(row, column: column, selected: selectionNumbers(in: column, chapter: row.chapter).contains(row.verseNum))
                }
                comparisonVerseBody(row, column: column, state: state, showsControls: showsControls, dimsDragSource: dimsDragSource)
            }
            .anchorPreference(key: CompareSelectionBounds.self, value: .bounds) { anchor in
                [CompareSelectionCell(column: column.id, book: row.bookId, chapter: row.chapter, verse: row.verseNum): [anchor]]
            }
            .background { presenterCellMeasurement(row, text: column.text, source: presenterSource) }
            #endif
        } else {
            comparisonGap(verse, in: column)
        }
    }

    private func comparisonGap(_ key: Int, in column: CompareColumn) -> some View {
        let edition = textInfo(column.text).short
        if let previous = rows[key - 1]?[column.id], let opposite = rows[key],
           columns.contains(where: { peer in
               guard let row = opposite[peer.id] else { return false }
               return CompareEditionPolicy.includedInPrevious(previous, edition: column.text,
                                                               opposite: row, from: peer.text)
           }) {
            return CompareGap(title: "See " + previous.readerVerseLabel,
                detail: "\(edition) combines these verses in one passage. Select verse \(previous.readerVerseLabel) above to read or copy the whole text.")
        }
        return CompareGap(title: "No match",
            detail: "There is no separate matching verse here in \(edition). The text in the other column keeps its own numbering.")
    }

    @ViewBuilder private func presenterCellMeasurement(_ row: ChapterVerseRow, text: String,
                                                        source: ComparePresenterSource?) -> some View {
        if let source, source.scope.edition == ChapterEdition(book: row.bookId, chapter: row.chapter, text: text) {
            GeometryReader { geometry in
                Color.clear.preference(key: ComparePresenterFramesKey.self,
                    value: source.measure(geometry, in: sharedCoordinateSpace, verse: row.verseNum))
            }
            .allowsHitTesting(false)
        }
    }

    private func strongsAction(for row: ChapterVerseRow, column: CompareColumn) -> OpenURLAction {
        OpenURLAction { url in
            guard url.scheme == "strongs" else { return .systemAction }
            let id = String(url.absoluteString.dropFirst("strongs:".count))
            guard !id.isEmpty else { return .discarded }
            let source = ChapterEdition(book: row.bookId, chapter: row.chapter, text: column.text)
            let selected = selectionColumn?.id == column.id && selectedPassage?.edition == source
                ? comparisonSelectedRows.map(\.verseNum) : []
            let verses = selected.contains(row.verseNum) ? selected : [row.verseNum]
            presentStudy(.lexicon, column: column, source: source, verse: row.verseNum, selected: verses, word: id)
            return .handled
        }
    }

    private var controlSize: CGFloat {
        #if os(iOS)
        44
        #else
        32
        #endif
    }

    private func columnActions(_ column: CompareColumn, columns: [CompareColumn]) -> some View {
        let pinned = column.isPinned || !column.follows(state)
        let configuredColumns = self.columns
        let passage = passageKey(state, configuredColumns)
        return Menu {
            Button {
                #if os(macOS)
                openColumnPicker(for: column, on: .popover(column.id))
                #else
                openColumnPicker(for: column, on: .sheet)
                #endif
            } label: {
                Label("Change Passage", systemImage: "book")
            }
            // Per-column chapter stepping (original CompareView column ‹ ›); only this column moves.
            Button { stepColumn(column, by: -1) } label: { Label("Previous Chapter", systemImage: "chevron.backward") }
                .disabled(adjacentChapter(to: column, by: -1) == nil)
            Button { stepColumn(column, by: 1) } label: { Label("Next Chapter", systemImage: "chevron.forward") }
                .disabled(adjacentChapter(to: column, by: 1) == nil)
            Divider()
            Button("Move Earlier", systemImage: "arrow.backward") { moveColumn(column, by: -1) }
                .disabled(columns.first?.id == column.id)
            Button("Move Later", systemImage: "arrow.forward") { moveColumn(column, by: 1) }
                .disabled(columns.last?.id == column.id)
            Divider()
            Button {
                setPinned(!pinned, for: column)
            } label: {
                Label(pinned ? "Follow Main Passage" : "Pin Passage",
                      systemImage: pinned ? "pin.slash" : "pin")
            }
            .disabled(pinned && !eligibleComparisonEditions.contains(column.text))
            Button {
                setColumns([column])
            } label: {
                Label("Open in Reader", systemImage: "book.pages")
            }
            Divider()
            Button {
                closeColumn(column, in: passage)
            } label: {
                Label(closeColumnTitle(count: configuredColumns.count), systemImage: "xmark")
            }
        } label: {
            #if os(iOS)
            let icon = "ellipsis"
            #else
            let icon = "ellipsis.circle"
            #endif
            Label("Actions for \(column.label)", systemImage: icon)
                .labelStyle(.iconOnly)
                #if os(iOS)
                .font(.body.weight(.semibold))
                #else
                .foregroundStyle(.secondary)
                #endif
                .frame(minWidth: controlSize, minHeight: controlSize)
                .contentShape(.rect)
        }
        .menuStyle(.borderlessButton).clickableCursor()
        #if os(macOS)
        .menuIndicator(.hidden)
        #else
        .tint(.primary)
        .hoverEffect(.highlight)
        #endif
        .help("Column actions")
    }

    private func closeColumnTitle(count: Int) -> String {
        count <= 2 ? "Close Column and Exit Compare" : "Close Column"
    }

    private func closeColumn(_ column: CompareColumn, in passage: String) {
        guard let tab = app.activeTab, tab.id == tabId, tab.tabType == .bible else { return }
        let source = BibleState(tab.state)
        let columns = CompareColumn.resolved(in: tab.state)
        guard source.compareMode, passageKey(source, columns) == passage,
              let closing = columns.first(where: { $0.id == column.id && $0.historyKey == column.historyKey }) else { return }
        let remaining = columns.filter { $0.id != closing.id }
        // Older workspaces can open Compare with one saved column.
        setColumns(remaining.isEmpty ? [closing] : remaining)
    }

    private var selectionColumn: CompareColumn? {
        guard let target = selectedPassage else { return nil }
        return columns.first { $0.id == target.column && $0.historyKey == target.destination }
    }

    private func selectionRows(in column: CompareColumn, chapter: Int) -> [ChapterVerseRow] {
        let candidates = (independentRows[column.id] ?? []) + rows.keys.sorted().compactMap { rows[$0]?[column.id] }
        var seen = Set<Int>()
        return candidates.filter { $0.bookId == column.book && $0.chapter == chapter && seen.insert($0.verseNum).inserted }
            .sorted { $0.verseNum < $1.verseNum }
    }

    private var comparisonSelectedRows: [ChapterVerseRow] {
        guard let target = selectedPassage, let column = selectionColumn,
              compareSelection.scope == target.scope else { return [] }
        return selectionRows(in: column, chapter: target.edition.chapter).filter { compareSelection.verses.contains($0.verseNum) }
    }

    private func selectionNumbers(in column: CompareColumn, chapter: Int? = nil) -> Set<Int> {
        guard let target = selectedPassage, column.id == target.column, column.historyKey == target.destination,
              target.edition.chapter == (chapter ?? column.chapter) else { return [] }
        return compareSelection.verses
    }

    private func selectComparisonVerse(_ row: ChapterVerseRow, column: CompareColumn) {
        let source = state
        let columns = self.columns
        guard source.compareMode, loadedPassage == passageKey(source, columns),
              columns.contains(where: { $0.id == column.id && $0.historyKey == column.historyKey }) else { return }
        let target = CompareSelectedPassage(column: column.id, destination: column.historyKey,
                                           edition: ChapterEdition(book: row.bookId, chapter: row.chapter, text: column.text))
        #if os(macOS)
        let extend = NSEvent.modifierFlags.contains(.shift)
        #else
        let extend = false
        #endif
        // A direct gesture supersedes any earlier asynchronous picker work,
        // even when it eventually produces byte-identical selection metadata.
        pickedReferenceRequestID = UUID()
        pickedColumnJump = nil
        compareSelection.toggle(row.verseNum, scope: target.scope,
                                ordered: selectionRows(in: column, chapter: row.chapter).map(\.verseNum), extend: extend)
        selectedPassage = target
        copiedSelection = false
        #if os(macOS)
        selectionHasKeyboardFocus = true
        presentationFocus = compareSelection.verses.isEmpty ? nil : PresentationFocus(
            target: target, navigationGeneration: app.navigationGestureGeneration)
        #endif
        persistComparisonSelection(in: column, target: target)
        rememberComparisonSelection(userInitiated: true)
    }

    private func persistComparisonSelection(in column: CompareColumn, target: CompareSelectedPassage) {
        guard let identity = column.selectionBookmarkColumn,
              target.edition.text == column.text, target.edition.book == column.book,
              let bookmark = CompareVerseSelectionBookmark(column: identity, pinned: column.isPinned,
                selectedChapter: target.edition.chapter, focus: compareSelection.focus, anchor: compareSelection.anchor,
                verses: compareSelection.verses),
              app.findTab(tabId)?.state[CompareVerseSelectionBookmark.field] != bookmark.value else { return }
        app.update(tabId, recordHistory: false) { $0.state[CompareVerseSelectionBookmark.field] = bookmark.value }
        acknowledgeLocalSelectionWrite()
    }

    private func acknowledgeLocalSelectionWrite() {
        let current = state
        let passage = passageKey(current, columns)
        localSelectionWrite = CompareLocalSelectionWrite(passage: passage,
            intent: CompareReaderSelectionIntent(edition: ChapterEdition(current), verse: current.verse,
                selection: selectedVerses(in: current), historyRevision: historyRevision(for: passage),
                savedSelection: app.findTab(tabId)?.state["nativeSelectedVerses"],
                manualSelection: app.findTab(tabId)?.state[CompareVerseSelectionBookmark.field]),
            jumpRevision: app.scriptureJumpRequest?.revision)
    }

    private var comparisonActionClearance: CGFloat {
        // Reserve the end of the scroll range even when the floating row disappears.
        #if os(iOS)
        return max(readerDock?.clearance ?? 0, ReaderFloatingControls.selectionHeight)
            + comparisonSafeBottom + ReaderFloatingControls.readingGap
        #else
        let fallback = ReaderFloatingControls.selectionHeight + comparisonSafeBottom + ReaderFloatingControls.readingGap
        guard let frame = selectionBarFrame, frame.minY.isFinite, compareHeight > 0 else { return fallback }
        return max(fallback, compareHeight - frame.minY + ReaderFloatingControls.readingGap)
        #endif
    }

    private var comparisonSelectionLabel: String {
        guard let target = selectedPassage else { return "" }
        let numbers = Set(comparisonSelectedRows.flatMap {
            PsalmSuperscription.readerVerseNumbers($0.verseNum, bookId: $0.bookId, chapter: $0.chapter, textId: target.edition.text)
        })
        let spans = consecutiveVerseRuns(numbers).map { $0.count == 1 ? "\($0.lowerBound)" : "\($0.lowerBound)-\($0.upperBound)" }
        return "\(Reference.readerChapterLabel(target.edition.book, target.edition.chapter, textId: target.edition.text)):\(spans.joined(separator: ", "))"
    }

    private var comparisonShare: SharedVerseSelection? {
        let rows = comparisonSelectedRows
        guard let target = selectedPassage, !rows.isEmpty else { return nil }
        return SharedVerseSelection(label: clipboardSelectionLabel(rows, textId: target.edition.text), rows: rows,
                                    clipboard: app.verseClipboard(textId: target.edition.text, hiddenAnnotations: hiddenAnnotations))
    }

    private var comparisonSelectionRange: TagRange? {
        guard let target = selectedPassage, !comparisonSelectedRows.isEmpty else { return nil }
        return TagRange(bookId: target.edition.book, chapter: Double(target.edition.chapter),
                        spans: consecutiveVerseRuns(compareSelection.verses).map { (Double($0.lowerBound), Double($0.upperBound)) })
    }

    private func copyComparisonSelection() {
        guard let share = comparisonShare else { return }
        Clipboard.copy(share.formattedText)
        copiedSelection = true
        AccessibilityNotification.Announcement("Verses copied").post()
    }

    private func openComparisonSelection() {
        guard let target = selectedPassage, !comparisonSelectedRows.isEmpty else { return }
        let groups = consecutiveVerseRuns(compareSelection.verses)
        let contiguous = groups.count == 1 ? groups.first : nil
        openReader(ResolvedPassage(textId: target.edition.text, bookId: target.edition.book, chapter: target.edition.chapter,
                                   verse: contiguous?.lowerBound ?? compareSelection.focus ?? comparisonSelectedRows.first?.verseNum,
                                   endVerse: contiguous.flatMap { $0.count > 1 ? $0.upperBound : nil },
                                   verseGroups: groups.count > 1 ? groups : []))
    }

    private func noteForComparisonSelection() {
        guard let target = selectedPassage else { return }
        let refs = consecutiveVerseRuns(compareSelection.verses).map {
            "\(target.edition.book).\(target.edition.chapter).\($0.lowerBound)" + ($0.count > 1 ? "-\($0.upperBound)" : "")
        }.joined(separator: ",")
        let links = comparisonSelectedRows.compactMap { row -> String? in
            guard let url = DeepLink.nativeDevPassageURL(bookId: row.bookId, chapter: row.chapter, verse: row.verseNum,
                                                       textId: target.edition.text) else { return nil }
            return "[\(row.readerReferenceLabel(textId: target.edition.text))](\(url.absoluteString))"
        }
        app.newNote(verseRef: refs, textId: target.edition.text, title: comparisonSelectionLabel, content: links.joined(separator: "\n\n"))
    }

    private func clearComparisonSelection() {
        pickedReferenceRequestID = UUID()
        pickedColumnJump = nil
        compareSelection = ReaderVerseSelection()
        selectedPassage = nil
        #if os(macOS)
        presentationFocus = nil
        #endif
        copiedSelection = false
        app.update(tabId, recordHistory: false) { tab in
            var reader = BibleState(tab.state)
            reader.verse = nil
            reader.endVerse = nil
            tab.state = reader.merged(into: tab.state)
            tab.state.remove("nativeSelectedVerses")
            tab.state.remove(JSString(CompareVerseSelectionBookmark.field))
            tab.state.remove("endChapter")
        }
        acknowledgeLocalSelectionWrite()
        rememberComparisonSelection(userInitiated: true)
    }

    private func isCurrentCompareJump(_ state: BibleState) -> Bool {
        guard let jump = app.scriptureJumpRequest else { return false }
        return jump.tabID == tabId && jump.chapter == ChapterEdition(state)
            && jump.revision != app.resolvedSharedCompareJumpRevision
            && loadedPassage == passageKey(state, columns)
    }

    private func historyRevision(for passage: String) -> UUID? {
        guard let restore = app.compareHistoryRestore,
              restore.tabID == tabId, restore.passage == passage else { return nil }
        return restore.revision
    }

    private func rememberComparisonSelection(userInitiated: Bool = false) {
        let source = state
        let passage = passageKey(source, columns)
        guard source.compareMode, loadedPassage == passage else { return }
        let snapshot = CompareSelectionSnapshot(passage: passage, readerVerse: source.verse,
            readerSelection: selectedVerses(in: source),
            readerSavedSelection: app.findTab(tabId)?.state["nativeSelectedVerses"],
            manualSavedSelection: app.findTab(tabId)?.state[CompareVerseSelectionBookmark.field],
            target: selectedPassage, selection: compareSelection)
        app.rememberCompareSelection(snapshot, in: tabId, userInitiated: userInitiated) { column, edition, words in
            guard column.text == edition.text, column.book == edition.book else { return false }
            if edition.chapter != column.chapter, loadedComparisonLayout != .aligned { return false }
            let available = selectionRows(in: column, chapter: edition.chapter)
            return !available.isEmpty && Set(words).isSubset(of: Set(available.map(\.verseNum)))
        }
    }

    #if os(iOS)
    private var comparisonStudyLabel: String {
        guard let target = selectedPassage else { return comparisonSelectionLabel }
        return "\(comparisonSelectionLabel) · \(textInfo(target.edition.text).short)"
    }
    #endif

    private func comparisonActionRow(compact: Bool) -> some View {
        HStack(spacing: ReaderFloatingControls.actionSpacing) {
            Button(copiedSelection ? "Copied" : "Copy Verses", systemImage: copiedSelection ? "checkmark" : "doc.on.doc",
                   action: copyComparisonSelection)
                .buttonStyle(VerseActionButtonStyle())
                .help("Copy selected verses with their edition reference")
            Menu {
                ForEach(highlightColors, id: \.self) { color in
                    Button {
                        guard let target = selectedPassage else { return }
                        app.highlightVerses(comparisonSelectedRows, color: color, textID: target.edition.text,
                                            copy: { copyComparisonSelection() })
                    } label: { HighlightColorMenuLabel(color: color) }
                }
                if let target = selectedPassage,
                   comparisonSelectedRows.contains(where: { chapterHighlights[EditionChapter($0, text: target.edition.text)]?[$0.verseNum]?.isEmpty == false }) {
                    Divider()
                    Button("Remove Highlights", systemImage: "eraser") {
                        app.removeVerseHighlights(comparisonSelectedRows, textID: target.edition.text)
                    }
                }
            } label: {
                Image(systemName: "highlighter").modifier(VerseActionControlAppearance()).accessibilityLabel("Highlight")
            }
            .modifier(VerseActionMenuChrome()).help("Highlight selected verses")
            #if os(iOS)
            readerDock?.goButton
            #endif
            #if os(macOS)
            if !compact {
            Button("Tag Verses", systemImage: "tag") { tagComparisonSelection() }
                .buttonStyle(VerseActionButtonStyle()).help("Tag selected verses")
            Divider().frame(height: 16)
            Button("Add Note", systemImage: "square.and.pencil", action: noteForComparisonSelection)
                .buttonStyle(VerseActionButtonStyle()).help("Add a note for selected verses")
            Button("Cross References", systemImage: "arrow.triangle.branch") { studySelection(.crossrefs) }
                .buttonStyle(VerseActionButtonStyle()).help("Open cross references for this edition’s selection")
            }
            #endif
            Menu {
                #if os(iOS)
                Section(comparisonStudyLabel) {
                    IOSSelectionStudyActions(open: studySelection)
                }
                #else
                Button("Verse Notes", systemImage: "note.text") { studySelection(.notes) }
                Button("Study Words", systemImage: "character.book.closed") { studySelection(.lexicon) }
                #endif
                let share = comparisonShare
                #if os(macOS)
                if compact {
                    Button("Tag Verses", systemImage: "tag") { tagComparisonSelection() }
                    Button("Add Note", systemImage: "square.and.pencil", action: noteForComparisonSelection)
                    Button("Cross References", systemImage: "arrow.triangle.branch") { studySelection(.crossrefs) }
                }
                #else
                Button("Tag Verses", systemImage: "tag") { tagComparisonSelection() }
                Button("Add Note", systemImage: "square.and.pencil", action: noteForComparisonSelection)
                #endif
                Button("Study Tools", systemImage: "books.vertical") { app.showStudyTools = true }
                Button("Open in Reader", systemImage: "book.pages") { openComparisonSelection() }
                Divider()
                if let share {
                    Button("Copy Reference", systemImage: "number") {
                        Clipboard.copy(share.reference)
                    }
                }
                if let share {
                    ShareLink(item: share, preview: SharePreview(share.reference)) { Label("Share Selected Verses", systemImage: "square.and.arrow.up") }
                }
            } label: {
                #if os(iOS)
                IOSSelectionStudyLabel(source: comparisonStudyLabel)
                #else
                Image(systemName: "ellipsis").modifier(VerseActionControlAppearance()).accessibilityLabel("More Verse Actions")
                #endif
            }
            .modifier(VerseActionMenuChrome()).help("More verse actions")
            #if os(macOS)
            Divider().frame(height: 16)
            #endif
            Button("Clear Selection", systemImage: "xmark", action: clearComparisonSelection)
                .buttonStyle(VerseActionButtonStyle())
                #if os(macOS)
                .keyboardShortcut(.cancelAction)
                #endif
                .help("Clear verse selection")
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var comparisonSelectionBar: some View {
        #if os(macOS)
        let actions = ViewThatFits(in: .horizontal) {
            comparisonActionRow(compact: false)
            comparisonActionRow(compact: true)
        }
        #else
        let actions = comparisonActionRow(compact: false)
        #endif
        return actions
        .padding(.horizontal, ReaderFloatingControls.surfaceHorizontalPadding)
        .padding(.vertical, ReaderFloatingControls.surfacePadding)
        #if os(macOS)
        .glassEffectCompat()
        #else
        .tint(.primary)
        .readerControlGlass()
        #endif
        .background {
            GeometryReader { geometry in
                Color.clear.preference(key: CompareSelectionBarFrameKey.self,
                    value: geometry.frame(in: .named(comparisonOverlayCoordinate)))
            }
            .allowsHitTesting(false)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, ReaderFloatingControls.bottomPadding)
        #if os(macOS)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Selected \(comparisonSelectionLabel), \(selectedPassage.map { textInfo($0.edition.text).name } ?? "")")
        #endif
        .task(id: copiedSelection) {
            guard copiedSelection else { return }
            do { try await Task.sleep(for: .seconds(1)); copiedSelection = false } catch { }
        }
    }

    private func tagComparisonSelection() {
        guard let range = comparisonSelectionRange else { return }
        tagging = VerseTagTarget(range: range, label: comparisonSelectionLabel)
    }

    private func selectionRectangles(_ bounds: [CompareSelectionCell: [Anchor<CGRect>]], geometry: GeometryProxy) -> [CGRect] {
        guard let target = selectedPassage, let column = selectionColumn else { return [] }
        #if os(macOS)
        if liftedColumn == target.column { return [] }
        #endif
        let ordered = selectionRows(in: column, chapter: target.edition.chapter).map(\.verseNum)
        let visible = bounds.filter { $0.key.column == target.column && $0.key.book == target.edition.book && $0.key.chapter == target.edition.chapter }
        let available = Set(visible.keys.map(\.verse))
        let obstacles = bounds.filter { $0.key.column != target.column }.values.flatMap { $0.map { geometry[$0] } }
        return readerSelectionRuns(compareSelection.verses, in: ordered, available: available).flatMap { group in
            let rectangles = group.flatMap { verse in
                visible[CompareSelectionCell(column: target.column, book: target.edition.book, chapter: target.edition.chapter, verse: verse), default: []].map { geometry[$0] }
            }
            return readerJoinedSelectionRectangles(rectangles, obstacles: obstacles).map {
                $0.insetBy(dx: -ReaderFloatingControls.outlinePadding, dy: -ReaderFloatingControls.outlinePadding)
            }
        }
    }

    private func selectionOutlines(_ bounds: [CompareSelectionCell: [Anchor<CGRect>]]) -> some View {
        GeometryReader { geometry in
            let rectangles = selectionRectangles(bounds, geometry: geometry)
            let viewport = selectedPassage.flatMap {
                selectionViewportFrames[.column($0.column)] ?? selectionViewportFrames[.shared]
            }
            let origin = geometry.frame(in: .named(comparisonOverlayCoordinate)).origin
            let clip = viewport?.offsetBy(dx: -origin.x, dy: -origin.y) ?? .zero
            TimelineView(.animation(minimumInterval: 1.0 / 15, paused: reduceMotion || rectangles.isEmpty)) { clock in
                let phase = reduceMotion ? 0 : -clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 7)
                ForEach(Array(rectangles.enumerated()), id: \.offset) { _, rect in
                    RoundedRectangle(cornerRadius: ReaderFloatingControls.outlineRadius)
                        .fill(Color.accentColor.opacity(ReaderFloatingControls.fillOpacity))
                        .overlay {
                            RoundedRectangle(cornerRadius: ReaderFloatingControls.outlineRadius)
                                .strokeBorder(Color.accentColor.opacity(ReaderFloatingControls.outlineOpacity),
                                              style: StrokeStyle(lineWidth: 1, dash: [4, 3], dashPhase: phase))
                        }
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                }
            }
            // Selection indicators belong to the scrolling reading pane, not
            // the column's floating header or neighbouring panes.
            .mask { Path(clip).fill(.white) }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func allowsSameNumberAlignment(from edition: String, to anchor: BibleState) -> Bool {
        // Brenton Joel 3 is a verified excerpt of KJV Joel 2. The remaining KJV verses belong to Brenton Joel 2.
        if anchor.bookId == "JOL", anchor.chapter == 3, ChapterMap.isLxx(anchor.translation), ChapterMap.isKjv(edition) {
            return false
        }
        // Only the mapped ending of Brenton Malachi 3 belongs to KJV Malachi 4.
        if anchor.bookId == "MAL", anchor.chapter == 4, ChapterMap.isKjv(anchor.translation), ChapterMap.isLxx(edition) {
            return false
        }
        return true
    }

    func load(_ st: BibleState, _ cols: [CompareColumn], passage: String) async {
        var out: [Int: [Int: ChapterVerseRow]] = [:]
        var independent: [Int: [ChapterVerseRow]] = [:]
        var aligned: [Int: [ChapterVerseRow]] = [:]
        for column in cols {
            guard !Task.isCancelled else { return }
            let edition = ChapterEdition(book: column.book, chapter: column.chapter, text: column.text)
            let prepared = await app.readerChapter(edition)
            independent[column.id] = prepared.rows
            aligned[column.id] = prepared.alignedRows
        }
        guard !Task.isCancelled else { return }
        // Available following columns can still form a grid if an unavailable
        // pinned column remains in the saved configuration.
        let canAlignGrid = cols.allSatisfy { canAlign($0, to: st) || independent[$0.id]?.isEmpty != false }
        for column in cols where canAlignGrid && canAlign(column, to: st) {
            let edition = column.text
            let chapters = CompareEditionPolicy.alignedChapters(st.bookId, chapter: st.chapter, from: st.translation, to: edition)

            for address in chapters {
                let chapter = address.chapter
                guard !Task.isCancelled else { return }
                let chapterRows: [ChapterVerseRow]
                if address == column.address {
                    chapterRows = aligned[column.id] ?? []
                } else {
                    // Only the mapped verses in the adjoining chapter appear
                    // here. Do not evict a visible chapter to warm this excerpt.
                    let raw = await app.bible.queryReaderChapter(address.bookId, chapter, textId: edition)
                    chapterRows = PsalmSuperscription.apply(raw, textId: edition, bookId: address.bookId, chapter: chapter)
                }
                for row in chapterRows {
                    if let mapped = PsalmSuperscription.verseCounterpart(address.bookId, chapter: chapter, verse: row.verseNum,
                                                                from: edition, to: st.translation) {
                        if mapped.chapter == ChapterEdition(st).address.chapter {
                            let key = CompareEditionPolicy.alignedKey(for: row, from: edition, to: st.translation, mapped: mapped)
                            out[key, default: [:]][column.id] = row
                        }
                    } else if chapter == column.chapter,
                              allowsSameNumberAlignment(from: edition, to: st),
                              PsalmSuperscription.verseCounterpart(st.bookId, chapter: st.chapter, verse: row.verseNum,
                                                          from: st.translation, to: edition) == nil {
                        out[row.verseNum, default: [:]][column.id] = row
                    }
                }
            }
        }
        // Read the current selection intent instead of the task's old capture.
        let arrival = state
        guard !Task.isCancelled, arrival.compareMode, passageKey(arrival, columns) == passage else { return }
        if loadedPassage != passage {
            chapterHighlights = .init()
            chapterNoteCounts = .init()
            chapterPersonalLinks = .init()
            chapterTags = .init()
        }
        rows = out
        independentRows = independent
        canLinkScrolling = canAlignGrid ? out.values.contains { $0.count > 1 } : hasLinkedVerses(cols, rows: independent)
        applyColumnViewportArrival(for: passage, source: arrival, columns: cols)
        loadedPassage = passage
        restoreComparisonSelection(arrival, columns: columns, passage: passage)
    }

    private func restoreComparisonSelection(_ arrival: BibleState, columns cols: [CompareColumn], passage: String) {
        compareSelection = ReaderVerseSelection()
        selectedPassage = nil
        var restoredSelection = false
        if readyPickedColumnJump != nil {
            restoredSelection = seedPickedColumnSelection(arrival, columns: cols)
        }
        if !restoredSelection, let saved = app.compareSelections[tabId], saved.passage == passage,
           saved.readerVerse == arrival.verse, saved.readerSelection == selectedVerses(in: arrival),
           saved.readerSavedSelection == app.findTab(tabId)?.state["nativeSelectedVerses"],
           saved.manualSavedSelection == app.findTab(tabId)?.state[CompareVerseSelectionBookmark.field],
           saved.manualSavedSelection == nil || saved.manualSavedSelection.flatMap({ savedColumnSelection($0, columns: cols) }) != nil {
            if let target = saved.target,
               let column = cols.first(where: { $0.id == target.column && $0.historyKey == target.destination
                   && $0.text == target.edition.text && $0.book == target.edition.book }) {
                let available = selectionRows(in: column, chapter: target.edition.chapter)
                selectedPassage = target
                let durableMatchesTarget = saved.manualSavedSelection.map { value in
                    guard let (bookmark, actual, _) = savedColumnSelection(value, columns: cols) else { return false }
                    return actual.id == target.column && bookmark.selectedChapter == target.edition.chapter
                        && bookmark.verses == saved.selection.verses && bookmark.focus == saved.selection.focus
                        && bookmark.anchor == saved.selection.anchor
                } ?? true
                if durableMatchesTarget, saved.selection.verses.isSubset(of: Set(available.map(\.verseNum))) {
                    compareSelection.restore(saved.selection, scope: target.scope, ordered: available.map(\.verseNum))
                    restoredSelection = true
                }
            }
        }
        if !restoredSelection { seedComparisonSelection(arrival, columns: cols) }
        rememberComparisonSelection()
    }

    private func seedComparisonSelection(_ st: BibleState, columns cols: [CompareColumn]) {
        if let manual = app.findTab(tabId)?.state[CompareVerseSelectionBookmark.field],
           seedSavedColumnSelection(manual, columns: cols) { return }
        if app.findTab(tabId)?.state["nativeSelectedVerses"]?["compareColumn"] != nil {
            _ = seedPickedColumnSelection(st, columns: cols)
            return
        }
        let source = ChapterEdition(st)
        if let column = cols.first(where: { $0.text == st.translation && $0.address == source.address }) {
            let available = selectionRows(in: column, chapter: source.address.chapter)
            let selected = selectedVerses(in: st).intersection(available.map(\.verseNum))
            if !selected.isEmpty {
                let target = CompareSelectedPassage(column: column.id, destination: column.historyKey, edition: ChapterEdition(book: column.book, chapter: column.chapter, text: column.text))
                selectedPassage = target
                compareSelection.replace(scope: target.scope, verses: selected, focus: st.verse, ordered: available.map(\.verseNum))
            }
        }
    }

    private func setPinned(_ pinned: Bool, for column: CompareColumn) {
        let anchor = state
        var record = column.record
        if pinned {
            record["nativePinnedPassage"] = .bool(true)
        } else {
            record.remove("nativePinnedPassage")
            let target = CompareColumn.address(of: anchor, in: column.text)
            if column.address != target {
                record["bookId"] = .string(JSString(target.bookId))
                record["chapter"] = .number(Double(target.chapter))
                record.remove("scrollPos")
            }
        }
        guard let updated = CompareColumn(id: column.id, record: record, anchor: anchor) else { return }
        setColumns(columns.map { $0.id == column.id ? updated : $0 })
    }

    private func adjacentChapter(to column: CompareColumn, by delta: Int) -> Int? {
        guard let numbers = chapterNumbers[ColumnBook(column)],
              let index = numbers.firstIndex(of: column.chapter),
              numbers.indices.contains(index + delta) else { return nil }
        return numbers[index + delta]
    }

    private func stepColumn(_ column: CompareColumn, by delta: Int) {
        guard app.activeTab?.id == tabId,
              let current = columns.first(where: { $0.id == column.id && ColumnBook($0) == ColumnBook(column) }),
              let destination = adjacentChapter(to: current, by: delta) else { return }
        changePassage(for: current.id, text: current.text, book: current.book, chapter: destination)
        #if os(iOS)
        readerNavigationFeedback()
        #endif
    }

    private func pickColumnReference(_ passage: ResolvedPassage, in column: CompareColumn, adding: Bool = false) {
        let requestID = UUID()
        pickedReferenceRequestID = requestID
        pickedColumnJump = nil
        guard let first = passage.verse else {
            changePassage(for: column.id, text: passage.textId, book: passage.bookId, chapter: passage.chapter)
            return
        }
        let sourcePassage = passageKey(state, columns)
        let sourceColumnID = CompareViewports.columnID(in: column.record)
        let sourceColumns = columns.map(\.selectionBookmarkColumn)
        let sourceVisit = app.navigationGestureGeneration
        let sourceJumpRevision = app.scriptureJumpRequest?.revision
        Task { @MainActor in
            let edition = ChapterEdition(book: passage.bookId, chapter: passage.chapter, text: passage.textId)
            let chapter = await app.readerChapter(edition)
            guard !Task.isCancelled, pickedReferenceRequestID == requestID, app.activeTab?.id == tabId,
                  state.compareMode, passageKey(state, columns) == sourcePassage,
                  app.scriptureJumpRequest?.revision == sourceJumpRevision,
                  app.navigationGestureGeneration == sourceVisit else { return }
            if adding {
                // The picker has already dismissed. A reserved new column has no
                // persisted identity yet; validate its unchanged source visit and
                // configuration rather than requiring it to exist in the list.
                guard columns.count < 4, !columns.contains(where: { $0.id == column.id }),
                      columns.map(\.selectionBookmarkColumn) == sourceColumns else { return }
            } else {
                guard let sourceColumnID,
                      columns.filter({ CompareViewports.columnID(in: $0.record) == sourceColumnID }).count == 1,
                      columns.contains(where: { $0.id == column.id && $0.historyKey == column.historyKey
                        && CompareViewports.columnID(in: $0.record) == sourceColumnID }) else { return }
            }
            let end = passage.endVerse ?? first
            guard (0...999).contains(first), (first...999).contains(end),
                  passage.verseGroups.allSatisfy({ $0.lowerBound >= 0 && $0.upperBound <= 999 }) else { return }
            let groups = passage.verseGroups.isEmpty ? [first...end] : passage.verseGroups
            let numbers = Set(groups.flatMap { $0 })
            let available = Set(chapter.rows.map(\.verseNum))
            guard !numbers.isEmpty, numbers.count <= 999, numbers.contains(first), numbers.isSubset(of: available) else {
                app.userMessage = "The selected reference is not available in this column’s text."
                return
            }
            let reference = ComparePickedColumnReference(columnID: column.id, passage: passage, verses: numbers)
            changePassage(for: column.id, text: passage.textId, book: passage.bookId, chapter: passage.chapter,
                          pickedReference: reference)
            guard let value = app.findTab(tabId)?.state["nativeSelectedVerses"],
                  let stableString = value["compareColumn"]?["columnID"]?.stringValue?.string,
                  let stableID = UUID(uuidString: stableString),
                  let selected = columns.first(where: { CompareViewports.columnID(in: $0.record) == stableID
                    && ChapterEdition(book: $0.book, chapter: $0.chapter, text: $0.text) == edition }) else { return }
            let target = CompareSelectedPassage(column: selected.id, destination: selected.historyKey, edition: edition)
            pickedColumnJump = ComparePickedColumnJump(selection: value, target: target, verse: first,
                                                       navigationGeneration: app.navigationGestureGeneration)
        }
    }

    private var pendingPickedColumnJump: ComparePickedColumnJump? {
        guard let jump = readyPickedColumnJump, handledPickedColumnJump != jump.id else { return nil }
        return jump
    }

    private var readyPickedColumnJump: ComparePickedColumnJump? {
        guard let jump = pickedColumnJump, app.activeTab?.id == tabId, state.compareMode,
              loadedPassage == passageKey(state, columns),
              app.findTab(tabId)?.state["nativeSelectedVerses"] == jump.selection,
              let identity = CompareVerseSelectionBookmark(value: jump.selection)?.column.id,
              columns.filter({ CompareViewports.columnID(in: $0.record) == identity }).count == 1,
              columns.contains(where: { $0.id == jump.target.column && $0.historyKey == jump.target.destination
                  && CompareViewports.columnID(in: $0.record) == identity
                  && ChapterEdition(book: $0.book, chapter: $0.chapter, text: $0.text) == jump.target.edition }) else { return nil }
        return jump
    }

    private func savedColumnSelection(_ value: JSValue, columns cols: [CompareColumn]) -> (CompareVerseSelectionBookmark, CompareColumn, [Int])? {
        guard let bookmark = CompareVerseSelectionBookmark(value: value),
              cols.filter({ CompareViewports.columnID(in: $0.record) == bookmark.column.id }).count == 1,
              let column = cols.first(where: { $0.selectionBookmarkColumn == bookmark.column
                  && $0.historyKey == bookmark.columnDestination }) else { return nil }
        let available = selectionRows(in: column, chapter: bookmark.selectedChapter).map(\.verseNum)
        guard !available.isEmpty, bookmark.verses.isSubset(of: Set(available)) else { return nil }
        return (bookmark, column, available)
    }

    @discardableResult private func seedPickedColumnSelection(_ st: BibleState, columns cols: [CompareColumn]) -> Bool {
        guard let value = app.findTab(tabId)?.state["nativeSelectedVerses"] else { return false }
        return seedSavedColumnSelection(value, columns: cols)
    }

    @discardableResult private func seedSavedColumnSelection(_ value: JSValue, columns cols: [CompareColumn]) -> Bool {
        guard let (bookmark, column, available) = savedColumnSelection(value, columns: cols) else { return false }
        let target = CompareSelectedPassage(column: column.id, destination: column.historyKey,
            edition: ChapterEdition(book: column.book, chapter: bookmark.selectedChapter, text: column.text))
        selectedPassage = target
        compareSelection.replace(scope: target.scope, verses: bookmark.verses, focus: bookmark.focus,
                                 anchor: bookmark.anchor, ordered: available)
        return true
    }

    private func placePickedColumnJump(_ scope: SharedViewportScope, proxy: ScrollViewProxy) -> Bool {
        guard let jump = pendingPickedColumnJump else { return false }
        let anchor: CompareBookmarkAnchor?
        switch scope.layout {
        case .aligned:
            let key = rows.keys.sorted().first { key in
                guard let row = rows[key]?[jump.target.column] else { return false }
                return row.bookId == jump.target.edition.book && row.chapter == jump.target.edition.chapter
                    && row.verseNum == jump.verse
            }
            anchor = key.flatMap { CompareBookmarkAnchor(verse: $0) }
        case .stacked:
            anchor = stackedBookmark(.init(columnID: jump.target.column, verse: jump.verse))
        case .independent: return false
        }
        guard let anchor else { return false }
        resetSharedScrollDrivers()
        guard placeSharedAnchor(anchor, scope: scope, proxy: proxy, updateActive: true) else { return false }
        handledPickedColumnJump = jump.id
        if let bookmarkScope = scope.configuration?.sharedBookmarkScope {
            app.recordCompareBookmark(for: tabId, scope: bookmarkScope, anchor: anchor)
        }
        return true
    }

    private func changePassage(for id: Int, text: String, book: String, chapter: Int,
                               pickedReference: ComparePickedColumnReference? = nil) {
        let anchor = state
        if !columns.contains(where: { $0.id == id }) {
            var record = JSObject()
            record["textId"] = .string(JSString(text))
            record["bookId"] = .string(JSString(book))
            record["chapter"] = .number(Double(chapter))
            record["nativePinnedPassage"] = .bool(true)
            if let column = CompareColumn(id: id, record: record, anchor: anchor) {
                setColumns(columns + [column], pickedReference: pickedReference)
            }
            return
        }
        let updated = columns.compactMap { column -> CompareColumn? in
            guard column.id == id else { return column }
            let destination = PassageAliases.resolve(book, chapter: chapter, textId: text)
            guard column.text != text || column.address != destination else { return column }
            var record = column.record
            record["textId"] = .string(JSString(text))
            record["bookId"] = .string(JSString(book))
            record["chapter"] = .number(Double(chapter))
            if book != column.book || chapter != column.chapter || text != column.text {
                record.remove("scrollPos")
                if PassageAliases.resolve(book, chapter: chapter, textId: text) != CompareColumn.address(of: anchor, in: text) {
                    record["nativePinnedPassage"] = .bool(true)
                }
            }
            return CompareColumn(id: id, record: record, anchor: anchor)
        }
        setColumns(updated, pickedReference: pickedReference)
    }

    private func readerPassage(for column: CompareColumn, source: BibleState) -> ResolvedPassage {
        var passage = ResolvedPassage(textId: column.text, bookId: column.book, chapter: column.chapter, verse: nil)
        guard loadedPassage == passageKey(source, columns), column.follows(source), let first = source.verse,
              columns.contains(where: { $0.id == column.id && $0.destinationKey == column.destinationKey }) else { return passage }

        let aligned = selectedVerses(in: source).sorted().compactMap { rows[$0]?[column.id] }
        let mapped = aligned.isEmpty ? selectedRows(in: column, source: source) : aligned
        let mappedFocus = mappedVerse(first, in: column, source: source)
        let anchor = rows[first]?[column.id] ?? mapped.first { $0.verseNum == mappedFocus } ?? mapped.first
        guard let anchor else { return passage }
        passage.bookId = anchor.bookId
        passage.chapter = anchor.chapter
        passage.verse = anchor.verseNum
        let group = consecutiveVerseRuns(Set(mapped.filter {
            $0.bookId == anchor.bookId && $0.chapter == anchor.chapter
        }.map(\.verseNum)))
        if group.count == 1, let range = group.first, range.lowerBound == anchor.verseNum {
            if range.upperBound > anchor.verseNum { passage.endVerse = range.upperBound }
        } else if !group.isEmpty {
            passage.verseGroups = group
        }
        return passage
    }

    private struct ReadingAnchor: Equatable {
        let chapter: Int
        let verse: Int
    }

    private func readingAnchor(in column: CompareColumn, source: BibleState) -> ReadingAnchor? {
        let passage = passageKey(source, columns)
        guard loadedPassage == passage else { return nil }
        let visible = columns.filter { availableColumnIDs.contains($0.id) }
        let layout = comparisonLayout(visible, source: source, width: compareWidth)
        return readingAnchor(in: column, passage: passage, layout: layout)
    }

    private func readingAnchor(in column: CompareColumn, passage: String, layout: ComparisonLayout) -> ReadingAnchor? {
        if layout == .aligned {
            guard let top = visibleAlignedVerses.min() else { return nil }
            let mapped = rows.keys.filter { rows[$0]?[column.id] != nil }
            let key = mapped.filter { $0 >= top }.min() ?? mapped.max()
            return key.flatMap { rows[$0]?[column.id] }.map { ReadingAnchor(chapter: $0.chapter, verse: $0.verseNum) }
        }
        let key = columnScrollKey(column.id, passage: passage)
        let saved = app.compareColumnScrollVerses[tabId]?[key]
            ?? column.legacyScrollVerse.flatMap { correspondingVerse($0, in: column) }
        let verse: Int?
        if layout == .independent {
            verse = independentVisibleVerses[column.id] ?? saved
        } else {
            verse = visibleStackedVerses[column.id]?.min() ?? saved ?? independentRows[column.id]?.first?.verseNum
        }
        return verse.map { ReadingAnchor(chapter: column.chapter, verse: $0) }
    }

    #if os(macOS)
    private func ownsMacToolbar(_ renderedPassage: String) -> Bool {
        guard let tab = app.activeTab, tab.id == tabId, tab.tabType == .bible else { return false }
        let current = BibleState(tab.state)
        return current.compareMode && passageKey(current, CompareColumn.resolved(in: tab.state)) == renderedPassage
    }

    // The placement can settle before the audience finishes loading. Keep the
    // picked reference as its own focus until the source viewport actually moves.
    private var pickedPresentationFocus: ComparePickedColumnJump? {
        guard let jump = readyPickedColumnJump, jump.id != releasedPickedPresentation,
              jump.navigationGeneration == app.navigationGestureGeneration else { return nil }
        return jump
    }

    private func releasePresentationFocus(in column: Int? = nil) {
        if let focus = presentationFocus, column == nil || focus.target.column == column {
            presentationFocus = nil
        }
        if let jump = pickedPresentationFocus, column == nil || jump.target.column == column {
            releasedPickedPresentation = jump.id
        }
    }

    private var presentation: AppModel.ComparePresentation? {
        guard let tab = app.activeTab, tab.id == tabId, tab.tabType == .bible else { return nil }
        let source = BibleState(tab.state)
        let columns = CompareColumn.resolved(in: tab.state)
        let passage = passageKey(source, columns)
        guard source.compareMode, loadedPassage == passage, let layout = loadedComparisonLayout else { return nil }
        let available = availableColumnIDs
        let picked = pickedPresentationFocus
        let panes: [AppModel.ComparePresentation.Pane] = columns.compactMap { column in
            guard available.contains(column.id), let identity = column.bookmarkColumn?.id,
                  columns.filter({ $0.bookmarkColumn?.id == identity }).count == 1 else { return nil }
            let anchor = readingAnchor(in: column, passage: passage, layout: layout)
            let selected = selectedPassage.flatMap { target in
                target.column == column.id && target.destination == column.historyKey && compareSelection.scope == target.scope
                    && !compareSelection.verses.isEmpty ? target : nil
            }
            let picked = picked.flatMap { jump in
                jump.target.column == column.id && jump.target.destination == column.historyKey ? jump : nil
            }
            let isDirect = selected != nil && presentationFocus?.target == selected
                && presentationFocus?.navigationGeneration == app.navigationGestureGeneration
            let edition = picked?.target.edition ?? (isDirect || anchor == nil ? selected?.edition : nil)
                ?? ChapterEdition(book: column.book, chapter: anchor?.chapter ?? column.chapter, text: column.text)
            let descriptor = AppModel.ComparePresentationColumn(id: identity, columnID: column.id,
                destination: column.historyKey, edition: edition,
                label: "\(Reference.readerChapterLabel(edition.book, edition.chapter, textId: edition.text)) · \(textInfo(edition.text).short)")
            return .init(column: descriptor, verses: selected?.edition == edition ? compareSelection.verses : [],
                         explicitFocus: picked?.verse ?? (isDirect ? compareSelection.focus : nil))
        }
        // nil means the visit is still loading or transferring column IDs.
        // An empty, validated visit means no saved chapter could be read.
        guard panes.count == available.count else { return nil }
        let visit = AppModel.ComparePresentationVisit(workspaceID: app.currentSessionId, owner: presentationOwner,
            tabID: tabId, generation: app.navigationGestureGeneration,
            configuration: ComparePresentationConfiguration(state: tab.state, columns: columns))
        return .init(visit: visit, panes: panes)
    }

    private var presenterMotionScopes: [ComparePresenterMotionScope] {
        guard app.presenterOpen, let presentation, let layout = loadedComparisonLayout else { return [] }
        let visit = presentation.visit
        let shared = sharedViewportScope(visit.configuration.passage, layout: layout)
        guard let rendering = sharedRenderingKey(shared) else { return [] }
        return presentation.panes.map { pane in
            ComparePresenterMotionScope(workspaceID: visit.workspaceID, tabID: visit.tabID, owner: visit.owner,
                navigationGeneration: visit.generation, configuration: visit.configuration, layout: layout.rawValue,
                rendering: "\(rendering)|\(displayScale)|\(prefersStackedComparison)|\(comparisonActionClearance)|\(shared.viewport.historyRevision?.uuidString ?? "live")",
                columnIdentity: pane.column.id, columnDestination: pane.column.destination, edition: pane.column.edition)
        }
    }

    private func clearPresentation() {
        if app.comparePresentation?.visit.owner == presentationOwner { app.comparePresentation = nil }
    }
    #endif

    private func presenterSources(for layout: ComparisonLayout) -> [Int: ComparePresenterSource] {
        #if os(macOS)
        let scopes = presenterMotionScopes
        guard scopes.first?.layout == layout.rawValue else { return [:] }
        let visible = columns.filter { availableColumnIDs.contains($0.id) }
        var sources: [Int: ComparePresenterSource] = [:]
        let clearance: CGFloat = switch layout {
        case .stacked: 0
        case .independent: columnHeaderClearance
        case .aligned: alignedHeaderClearance(columns)
        }
        for scope in scopes {
            guard let column = visible.first(where: { $0.bookmarkColumn?.id == scope.columnIdentity }) else { continue }
            let candidates = layout == .aligned
                ? rows.keys.sorted().compactMap { rows[$0]?[column.id] }
                : independentRows[column.id] ?? []
            func isPresented(_ row: ChapterVerseRow) -> Bool {
                ChapterEdition(book: row.bookId, chapter: row.chapter, text: column.text) == scope.edition
            }
            let verses = candidates.lazy.filter(isPresented).map(\.verseNum)
            let opensChapter = candidates.first.map(isPresented) == true
            let endsChapter = candidates.last.map(isPresented) == true
            sources[column.id] = ComparePresenterSource(scope: scope, orderedVerses: Array(verses),
                canReachOpening: opensChapter && (layout != .stacked || visible.first?.id == column.id),
                canReachEnd: endsChapter && (layout != .stacked || visible.last?.id == column.id),
                headerClearance: clearance,
                relay: layout == .independent ? { input in app.scrollComparePresenter(from: scope, input: input) } : nil
            ) { position, restoring in
                guard app.comparePresentation?.visit.owner == presentationOwner,
                      presenterMotionScopes == scopes else { return }
                app.comparePresenterMotion.activate(scopes, owner: presentationOwner)
                app.comparePresenterMotion.publish(position, in: scope, restoring: restoring)
            }
        }
        return sources
        #else
        return [:]
        #endif
    }

    private func setColumns(_ cols: [CompareColumn], pickedReference: ComparePickedColumnReference? = nil) {
        #if os(macOS)
        columnWeights = Dictionary(uniqueKeysWithValues: cols.enumerated().map { ($0.offset, columnWeights[$0.element.id] ?? 1) })
        resizeStart = nil
        #endif
        if cols.isEmpty {
            app.update(tabId) {
                $0.state.remove("compareMode")
                $0.state.remove("compareColumns")
            }
            return
        }
        if cols.count == 1, pickedReference == nil, let column = cols.first {
            if selectedPassage?.column == column.id, selectedPassage?.destination == column.historyKey,
               !comparisonSelectedRows.isEmpty {
                openComparisonSelection()
                return
            }
            let source = state
            var passage = readerPassage(for: column, source: source)
            let anchor = passage.verse == nil ? readingAnchor(in: column, source: source) : nil
            if let anchor { passage.chapter = anchor.chapter }
            openReader(passage, readingVerse: anchor?.verse)
            return
        }
        let previousColumns = columns
        let previousAvailable = availableColumnIDs
        let remappedSelection = preserveReadingPositions(for: cols)
        app.update(tabId, retainingStudyColumn: pickedReference == nil) { tab in
            let records = CompareViewports.repairColumnIDs(in: cols.map(\.record))
            tab.state["compareColumns"] = .array(records.map(JSValue.object))
            if let pickedReference,
               let index = cols.firstIndex(where: { $0.id == pickedReference.columnID }),
               let column = CompareColumn(id: index, record: records[index], anchor: BibleState(tab.state)) {
                tab.state["nativeSelectedVerses"] = pickedReference.selection(for: column)
                tab.state.remove(JSString(CompareVerseSelectionBookmark.field))
            } else {
                let current = records.enumerated().compactMap {
                    CompareColumn(id: $0.offset, record: $0.element, anchor: BibleState(tab.state))
                }
                // Pin/reorder keeps the same identity and origin. Retarget/removal
                // ends that selection; Back owns its prior saved bookmark.
                for field in [CompareVerseSelectionBookmark.field, "nativeSelectedVerses"] {
                    guard let value = tab.state[field], value["compareColumn"] != nil else { continue }
                    if let saved = CompareVerseSelectionBookmark(value: value),
                       let column = current.first(where: { $0.selectionBookmarkColumn == saved.column }),
                       let remapped = CompareVerseSelectionBookmark(column: saved.column, pinned: column.isPinned,
                           selectedChapter: saved.selectedChapter, focus: saved.focus, anchor: saved.anchor, verses: saved.verses) {
                        tab.state[field] = remapped.value
                    } else {
                        tab.state.remove(JSString(field))
                    }
                }
            }
        }
        // update records the outgoing history entry from the old selection.
        // Rebuild the cache against the post-write metadata, including a changed pin.
        if pickedReference != nil {
            app.compareSelections.removeValue(forKey: tabId)
        } else if let saved = remappedSelection {
            app.compareSelections[tabId] = CompareSelectionSnapshot(passage: saved.passage,
                readerVerse: state.verse, readerSelection: selectedVerses(in: state),
                readerSavedSelection: app.findTab(tabId)?.state["nativeSelectedVerses"],
                manualSavedSelection: app.findTab(tabId)?.state[CompareVerseSelectionBookmark.field],
                target: saved.target, selection: saved.selection)
        }
        let currentColumns = columns
        let source = state
        let passage = passageKey(source, currentColumns)
        if pickedReference == nil, let arrival = columnViewportArrival,
           arrival.viewport == viewportScope(passage),
           comparisonLayout(currentColumns, source: source, width: compareWidth) == .independent,
           let context = app.compareVisitContext(for: tabId, layout: .independent) {
            stagePinnedColumnArrival(arrival, previous: previousColumns, available: previousAvailable,
                                     current: currentColumns, context: context)
        }
        if columnViewportArrival?.passage == passage, isCurrentLoadedPassage(passage) {
            applyColumnViewportArrival(for: passage, source: source, columns: currentColumns)
            if remappedSelection != nil { restoreComparisonSelection(source, columns: currentColumns, passage: passage) }
        }
    }

    private func stagePinnedColumnArrival(_ arrival: ColumnViewportArrival, previous: [CompareColumn],
                                          available: Set<Int>, current: [CompareColumn], context: CompareActiveVisitContext) {
        // Pinning changes the saved visit context before the destination panes mount.
        // Stage only complete, same-origin transfers already validated by loaded rows.
        guard previous.count == current.count,
              previous.contains(where: { old in current.contains { $0.selectionBookmarkColumn == old.selectionBookmarkColumn
                  && $0.isPinned != old.isPinned } }),
              app.pendingCompareJump(for: tabId) == nil else { return }
        if let jump = app.scriptureJumpRequest, jump.tabID == tabId, jump.chapter == ChapterEdition(state),
           jump.revision != app.resolvedSharedCompareJumpRevision { return }
        var anchors: [CompareBookmarkColumn: CompareBookmarkAnchor] = [:]
        for column in current {
            guard let identity = column.bookmarkColumn, let origin = column.selectionBookmarkColumn,
                  let old = previous.first(where: { $0.selectionBookmarkColumn == origin }), available.contains(old.id),
                  let verse = arrival.verses[column.id],
                  independentRows[old.id]?.contains(where: { $0.bookId == column.book
                      && $0.chapter == column.chapter && $0.verseNum == verse }) == true,
                  let semantic = CompareBookmarkAnchor(verse: verse) else { return }
            anchors[identity] = arrival.independent[column.id].flatMap { $0.verse == verse ? $0 : nil } ?? semantic
        }
        app.stageIndependentCompareVisit(anchors, for: tabId, context: context)
    }

    private func preserveReadingPositions(for next: [CompareColumn]) -> CompareSelectionSnapshot? {
        let previous = columns
        let anchor = state
        let reindexed = next.enumerated().compactMap { CompareColumn(id: $0.offset, record: $0.element.record, anchor: anchor) }
        guard reindexed.count == next.count else { return nil }
        let oldPassage = passageKey(anchor, previous)
        let newPassage = passageKey(anchor, reindexed)
        let before = previous.compactMap(\.bookmarkColumn)
        let after = reindexed.compactMap(\.bookmarkColumn)
        let stableReorder = before.count == previous.count && after.count == reindexed.count
            && Set(before.map(\.id)).count == before.count && Set(after) == Set(before) && before != after
        guard oldPassage != newPassage || stableReorder else { return nil }

        var remappedSelection: CompareSelectionSnapshot?
        if let selection = selectedPassage,
           let oldColumn = previous.first(where: { $0.id == selection.column && $0.historyKey == selection.destination }),
           let index = next.firstIndex(where: { candidate in
               guard candidate.selectionBookmarkColumn == oldColumn.selectionBookmarkColumn else { return false }
               return candidate.selectionBookmarkColumn != nil || candidate.id == oldColumn.id && candidate.historyKey == oldColumn.historyKey
           }) {
            let column = reindexed[index]
            let target = CompareSelectedPassage(column: column.id, destination: column.historyKey, edition: selection.edition)
            remappedSelection = CompareSelectionSnapshot(passage: newPassage, readerVerse: anchor.verse,
                                                         readerSelection: selectedVerses(in: anchor),
                                                         readerSavedSelection: app.findTab(tabId)?.state["nativeSelectedVerses"],
                                                               manualSavedSelection: app.findTab(tabId)?.state[CompareVerseSelectionBookmark.field],
                                                         target: target, selection: compareSelection)
        } else if selectedPassage != nil {
            remappedSelection = CompareSelectionSnapshot(passage: newPassage, readerVerse: anchor.verse,
                                                         readerSelection: selectedVerses(in: anchor),
                                                         readerSavedSelection: app.findTab(tabId)?.state["nativeSelectedVerses"],
                                                               manualSavedSelection: app.findTab(tabId)?.state[CompareVerseSelectionBookmark.field],
                                                         target: nil, selection: ReaderVerseSelection())
        }

        guard isCurrentLoadedPassage(oldPassage) else { return remappedSelection }
        let available = availableColumnIDs
        let visible = previous.filter { available.contains($0.id) }
        let previousLayout = comparisonLayout(visible, source: anchor, width: compareWidth)
        let survivors = visible.compactMap { column -> (CompareColumn, CompareColumn)? in
            guard let index = next.firstIndex(where: { $0.id == column.id && $0.destinationKey == column.destinationKey }) else {
                return nil
            }
            return (column, reindexed[index])
        }
        let pureReorder = previous.count == next.count && next.allSatisfy { column in
            previous.contains { $0.id == column.id && $0.destinationKey == column.destinationKey }
        }
        let destination = ViewportScope(passage: newPassage, historyRevision: nil)
        columnViewportArrival = captureColumnViewport(from: oldPassage, to: destination, layout: previousLayout,
            survivors: survivors, preservingAlignedOffset: pureReorder)
        return remappedSelection
    }

    private func preserveSyncLayoutTransition(syncing: Bool) {
        let source = state
        let passage = passageKey(source, columns)
        guard isCurrentLoadedPassage(passage) else { return }
        let visible = columns.filter { availableColumnIDs.contains($0.id) }
        let previous = comparisonLayout(visible, source: source, width: compareWidth)
        let next = comparisonLayout(visible, source: source, width: compareWidth, syncing: syncing)
        guard previous != next else { return }
        columnViewportArrival = captureColumnViewport(from: passage, to: viewportScope(passage), layout: previous,
            survivors: visible.map { ($0, $0) }, preservingAlignedOffset: false)
        resetViewportTracking()
        applyColumnViewportArrival(for: passage, source: source, columns: visible, destinationLayout: next)
    }

    private func resetViewportTracking() {
        independentVisibleVerses = [:]
        independentScrollCommands = [:]
        visibleStackedVerses = [:]
        visibleAlignedVerses = []
        scrollingColumn = nil
        lastScrolledColumn = nil
        #if os(macOS)
        sharedPrecision.wheelDriver = nil
        sharedPrecision.sharedWheelDriver = nil
        #endif
        sharedScrollPosition = ScrollPosition()
        restoredSharedScroll = nil
        sharedUserScroll = nil
        sharedPrecision.sharedMeasuredOffset = nil
        sharedPrecisionPlacement = nil
        sharedPrecision.native = nil
        sharedPrecision.measured = nil
        sharedPrecision.userOffset = nil
        sharedPrecision.acknowledgedStamp = nil
    }

    private func captureColumnViewport(from oldPassage: String, to destination: ViewportScope, layout: ComparisonLayout,
                                       survivors: [(source: CompareColumn, target: CompareColumn)],
                                       preservingAlignedOffset: Bool) -> ColumnViewportArrival {
        var independentAnchors: [Int: Int] = [:]
        var preciseArrivals: [Int: CompareBookmarkAnchor] = [:]
        var preferredColumns: [Int] = []
        for (source, target) in survivors {
            guard let reading = readingAnchor(in: source, passage: oldPassage, layout: layout),
                  reading.chapter == target.chapter else { continue }
            independentAnchors[target.id] = reading.verse
            if layout == .independent {
                if source.bookmarkColumn == target.bookmarkColumn,
                   let key = independentVisitKey(source, passage: oldPassage),
                   let anchor = app.compareIndependentVisitPositions[tabId]?[key],
                   anchor.verse == reading.verse {
                    preciseArrivals[target.id] = anchor
                }
                if source.id == lastScrolledColumn {
                    preferredColumns.insert(target.id, at: 0)
                } else {
                    preferredColumns.append(target.id)
                }
            } else if layout == .stacked, visibleStackedVerses[source.id]?.isEmpty == false {
                preferredColumns.append(target.id)
            }
        }
        let alignedScope = sharedViewportScope(oldPassage, layout: .aligned)
        let alignedOffset = sharedPrecision.sharedMeasuredOffset.flatMap { $0.scope == alignedScope ? $0.offset : nil }
        return ColumnViewportArrival(viewport: destination, verses: independentAnchors,
            independent: preciseArrivals, preferredColumns: preferredColumns,
            alignedVerse: layout == .aligned ? visibleAlignedVerses.min() : nil,
            alignedOffset: layout == .aligned && preservingAlignedOffset ? alignedOffset : nil)
    }

    private func applyColumnViewportArrival(for passage: String, source: BibleState, columns: [CompareColumn],
                                            destinationLayout: ComparisonLayout? = nil) {
        guard let arrival = columnViewportArrival, arrival.viewport == viewportScope(passage) else { return }
        columnViewportArrival = nil
        arrivingIndependentAnchors = nil
        arrivingAlignedAnchor = nil
        arrivingAlignedOffset = nil
        arrivingStackedAnchor = nil
        if app.pendingCompareJump(for: tabId) != nil { return }
        if app.compareVisitContext(for: tabId, layout: .independent) == nil,
           let jump = app.scriptureJumpRequest, jump.tabID == tabId, jump.chapter == ChapterEdition(source),
           jump.revision != app.resolvedSharedCompareJumpRevision { return }
        let available = availableColumnIDs
        let visible = columns.filter { available.contains($0.id) }
        let verses = arrival.verses.filter { id, verse in
            independentRows[id]?.contains(where: { $0.verseNum == verse }) == true
        }
        for (id, verse) in verses {
            app.compareColumnScrollVerses[tabId, default: [:]][columnScrollKey(id, passage: passage)] = verse
        }
        switch destinationLayout ?? comparisonLayout(visible, source: source, width: compareWidth) {
        case .independent:
            let anchors = verses.compactMapValues { CompareBookmarkAnchor(verse: $0) }.merging(
                arrival.independent.filter { verses[$0.key] == $0.value.verse }
            ) { _, precise in precise }
            if !anchors.isEmpty { arrivingIndependentAnchors = (passage, anchors) }
        case .aligned:
            let key = "aligned|" + passage
            if let offset = arrival.alignedOffset {
                arrivingAlignedOffset = (passage, offset)
            }
            if let verse = arrival.alignedVerse ?? alignedViewportVerse(for: arrival.preferredColumns,
                                                                       verses: verses, columns: visible, source: source) {
                if arrival.alignedOffset == nil { app.compareScrollOffsets[tabId]?.removeValue(forKey: key) }
                arrivingAlignedAnchor = (passage, verse)
            }
        case .stacked:
            let id = arrival.preferredColumns.first { verses[$0] != nil }
                ?? visible.first(where: { verses[$0.id] != nil })?.id
            if let id, let verse = verses[id] {
                app.compareScrollOffsets[tabId]?.removeValue(forKey: "stacked|" + passage)
                arrivingStackedAnchor = (passage, StackedVerseTarget(columnID: id, verse: verse))
            }
        }
    }

    private func alignedViewportVerse(for preferredColumns: [Int], verses: [Int: Int], columns: [CompareColumn],
                                      source: BibleState) -> Int? {
        for id in preferredColumns {
            guard let column = columns.first(where: { $0.id == id }), column.follows(source),
                  let verse = verses[id] else { continue }
            let counterpart = PsalmSuperscription.verseCounterpart(column.book, chapter: column.chapter, verse: verse,
                                                                  from: column.text, to: source.translation)
            if let counterpart, counterpart.chapter != ChapterEdition(source).address.chapter { continue }
            let key = counterpart?.verse ?? verse
            // The loaded grid validates same-number alignment when there is no mapped counterpart.
            if let row = rows[key]?[id], row.bookId == column.book, row.chapter == column.chapter,
               row.verseNum == verse { return key }
        }
        return nil
    }
}

#if os(macOS)
/// Native drag lifetime controls the source placeholder, including cancelled
/// drags. The passage preview is independent of the source's opacity.
private struct CompareColumnDragModifier: ViewModifier {
    let controller: CompareColumnDragController
    let payload: String
    let lifted: Bool
    let targeted: Bool
    let began: (String) -> Void
    let ended: () -> Void
    let targeting: (Bool) -> Void
    let receive: ([String]) -> Bool

    func body(content: Content) -> some View {
        content
            .opacity(lifted ? 0.16 : 1)
            .background(targeted ? Color.accentColor.opacity(0.08) : .clear, in: .rect(cornerRadius: 9))
            .contentShape(.interaction, .rect)
            .background { CompareDragRegion(controller: controller, payload: payload) }
            .gesture(CompareColumnPan(controller: controller, began: began, ended: ended))
            .dropDestination(for: String.self) { items, _ in _ = receive(items) }
            .dropConfiguration { _ in
                DropConfiguration(operation: controller.activePayload != nil && controller.activePayload != payload ? .move : .forbidden)
            }
            .onDropSessionUpdated { session in
                switch session.phase {
                case .entering, .active: targeting(controller.activePayload != nil && controller.activePayload != payload)
                case .exiting, .ended(_), .dataTransferCompleted: targeting(false)
                @unknown default: targeting(false)
                }
            }
    }
}

/// Identify the wheel's pane before SwiftUI publishes either scroll position.
private struct CompareWheelRegion: NSViewRepresentable {
    var scope: ComparePresenterMotionScope?
    var relay: ((PresenterRelativeScroll) -> Bool)?
    let onWheel: () -> Void

    func makeNSView(context: Context) -> Region { Region() }
    func updateNSView(_ view: Region, context: Context) {
        view.scope = scope
        view.relay = relay
        view.onWheel = onWheel
    }
    static func dismantleNSView(_ view: Region, coordinator: Void) { view.stopMonitoring() }

    final class Region: NSView {
        var onWheel: (() -> Void)?
        var scope: ComparePresenterMotionScope?
        var relay: ((PresenterRelativeScroll) -> Bool)?
        private var gesture = ComparePresenterWheel()
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopMonitoring()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, event.window === window else { return event }
                if event.phase.contains(.began) { gesture = ComparePresenterWheel() }
                let point = convert(event.locationInWindow, from: nil)
                guard ComparePresenterWheel.contains(point, in: bounds, visible: visibleRect) else { return event }
                if sendToAudience(event) { return nil }
                onWheel?()
                return event
            }
        }

        private func sendToAudience(_ event: NSEvent) -> Bool {
            guard let deliver = relay,
                  event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else { return false }
            let packet: ComparePresenterWheel.Packet
            if event.phase.isEmpty && event.momentumPhase.isEmpty { packet = .wheel }
            else if event.phase.contains(.began) { packet = .began }
            else if event.phase.contains(.cancelled) || event.momentumPhase.contains(.ended) { packet = .finished }
            else { packet = .changed }
            let input = PresenterRelativeScroll(delta: -event.scrollingDeltaY,
                unit: event.hasPreciseScrollingDeltas ? .points : .lines)
            let vertical = input.delta.isFinite && abs(input.delta) > abs(event.scrollingDeltaX)
            return gesture.handle(packet, from: scope, vertical: vertical) { deliver(input) }
        }

        func stopMonitoring() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            gesture = ComparePresenterWheel()
            monitor = nil
        }
    }
}
#endif

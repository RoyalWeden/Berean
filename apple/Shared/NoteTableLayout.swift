import SwiftUI
import BereanNotes
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Reserve the earlier columns on continuation lines within the last cell.
final class NoteTextContainer: NSTextContainer {
    override func lineFragmentRect(
        forProposedRect proposedRect: CGRect, at characterIndex: Int,
        writingDirection baseWritingDirection: NSWritingDirection,
        remaining remainingRect: UnsafeMutablePointer<CGRect>?
    ) -> CGRect {
        var rect = proposedRect
        if baseWritingDirection != .rightToLeft,
           let layout = layoutManager as? NoteTableLayout,
           let inset = layout.lastCellContinuationInset(at: characterIndex, width: rect.width) {
            rect.origin.x += inset
            rect.size.width -= inset
        }
        return super.lineFragmentRect(forProposedRect: rect, at: characterIndex,
                                      writingDirection: baseWritingDirection, remaining: remainingRect)
    }
}

/// Adds a grid to complete Markdown tables while keeping the original character indices
/// for TextKit selection, undo, paste and navigation between cells.
final class NoteTableLayout: NSLayoutManager {
    private struct Row {
        let range: NSRange
        let boundaries: [Int]
        let dividers: [CGFloat]
        let header: Bool
        let hasBody: Bool
        let lastCellInset: CGFloat
        let leadingOffset: CGFloat
    }

    private var rows: [Row] = []
    private var referenceBlockRanges: [NSRange] = []
    private(set) var searchMatch: NSRange?
    private var clearMatchWork: DispatchWorkItem?

    /// Draw a temporary find cue without editing attributes, changing the undo
    /// stack or selecting text that the next keystroke would replace.
    func showSearchMatch(_ match: NSRange) -> CGFloat? {
        clearSearchMatch()
        guard let storage = textStorage, match.length > 0, NSMaxRange(match) <= storage.length else { return nil }
        ensureLayout(forCharacterRange: match)
        let glyphs = glyphRange(forCharacterRange: match, actualCharacterRange: nil)
        guard glyphs.length > 0 else { return nil }
        let line = lineFragmentRect(forGlyphAt: glyphs.location, effectiveRange: nil)
        guard !line.isEmpty else { return nil }
        searchMatch = match
        invalidateDisplay(forCharacterRange: match)
        let work = DispatchWorkItem { [weak self] in self?.clearSearchMatch() }
        clearMatchWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
        return line.midY
    }

    func clearSearchMatch() {
        clearMatchWork?.cancel()
        clearMatchWork = nil
        guard let previous = searchMatch else { return }
        searchMatch = nil
        if let storage = textStorage, NSMaxRange(previous) <= storage.length {
            invalidateDisplay(forCharacterRange: previous)
        }
    }

    #if os(macOS)
    typealias PlatformImage = NSImage
    #else
    typealias PlatformImage = UIImage
    #endif
    #if os(macOS)
    static let fallbackWidth: CGFloat = 680
    #else
    /// A typical iPhone text width; drawing still fits the real line width.
    static let fallbackWidth: CGFloat = 360
    #endif
    private struct ImageSlot { let character: Int; let image: PlatformImage; let size: CGSize; let source: NSRange }
    /// An image's on-screen frame (text-container coordinates + origin) and its Markdown range.
    struct ImageFrame { let rect: CGRect; let source: NSRange }
    /// The image whose resize handle is shown (caret inside its Markdown/caption).
    var activeImageLocation: Int?
    /// Live width while dragging the resize handle (keyed by the image's Markdown location).
    var dragImageWidth: (location: Int, width: CGFloat)?
    private var imageSlots: [ImageSlot] = []
    nonisolated(unsafe) private static let imageCache: NSCache<NSString, PlatformImage> = {
        let cache = NSCache<NSString, PlatformImage>()
        #if os(iOS)
        cache.totalCostLimit = 16 * 1024 * 1024
        #else
        cache.totalCostLimit = 32 * 1024 * 1024
        #endif
        cache.countLimit = 48
        return cache
    }()

    static func releaseCachedImages() { imageCache.removeAllObjects() }

    private static func retainImage(_ image: PlatformImage, key: NSString, inlineBytes: Int? = nil) {
        let size = pixelSize(image)
        let bytes = size.width * size.height * 4
        guard bytes.isFinite, bytes > 0, bytes < CGFloat(Int.max) else { return }
        var cost = Int(bytes)
        if let inlineBytes {
            // Budget the exact URI key at UTF-16 size as well as the original
            // bytes the image may retain. One large entry must not evict the rest.
            let remaining = imageCache.totalCostLimit - cost
            guard inlineBytes <= remaining, key.length <= (remaining - inlineBytes) / 2 else { return }
            cost += inlineBytes + key.length * 2
        }
        imageCache.setObject(image, forKey: key, cost: cost)
    }

    /// The original shows an image at its CSS pixel width (one pixel per point), regardless of
    /// the file's DPI, so size by pixels on both platforms.
    static func pixelSize(_ image: PlatformImage) -> CGSize {
        #if os(macOS)
        if let rep = image.representations.first, rep.pixelsWide > 0, rep.pixelsHigh > 0 {
            return CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)
        }
        return image.size
        #else
        return CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        #endif
    }

    /// Posted on the main thread when a remote (https) note image finishes downloading.
    static let remoteImageLoaded = Notification.Name("BereanNoteRemoteImageLoaded")
    /// Only active downloads belong here. Evicted images must be loadable again.
    nonisolated(unsafe) private static var remoteRequested = Set<String>()
    // Visible image slots already retain their images. Reuse those even after
    // eviction to avoid redownloading on every restyle of an image-heavy note.
    nonisolated(unsafe) private static let visibleRemote = NSMapTable<NSString, PlatformImage>.strongToWeakObjects()
    nonisolated(unsafe) private static var retryAfter: [String: Date] = [:]

    /// Remote images (`![alt](https://…)`, which the original renders as <img>): returned from the
    /// cache, else fetched once in the background; editors restyle on `remoteImageLoaded`.
    static func remoteImage(_ source: String) -> PlatformImage? {
        guard let url = URL(string: source), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return nil }
        let key = source as NSString
        if let cached = imageCache.object(forKey: key) { return cached }
        if let visible = visibleRemote.object(forKey: key) { return visible }
        if let retry = retryAfter[source], retry > Date() { return nil }
        guard remoteRequested.insert(source).inserted else { return nil }
        Task { @MainActor in
            defer { remoteRequested.remove(source) }
            guard let (data, response) = try? await URLSession.shared.data(from: url),
                  ((response as? HTTPURLResponse)?.statusCode ?? 200) < 400, data.count < 25_000_000,
                  let image = PlatformImage(data: data) else {
                if retryAfter.count >= 64 { retryAfter.removeAll() }
                retryAfter[source] = Date().addingTimeInterval(60)
                return
            }
            retryAfter.removeValue(forKey: source)
            visibleRemote.setObject(image, forKey: key)
            retainImage(image, key: key)
            NotificationCenter.default.post(name: remoteImageLoaded, object: nil)
        }
        return nil
    }

    static func decodedImage(_ source: String) -> PlatformImage? {
        if !source.hasPrefix("data:") { return remoteImage(source) }
        // A full NSString key lets NSCache check equality on hash collisions.
        // Equal-length images can have identical headers, middles and tails.
        let key = source as NSString
        if let cached = imageCache.object(forKey: key) { return cached }
        guard let data = NoteImages.dataURIBytes(source), let image = PlatformImage(data: data) else { return nil }
        retainImage(image, key: key, inlineBytes: data.count)
        return image
    }

    /// Inline `data:` images draw above their caption in a tall caption line (minimum line
    /// height); the Markdown source (and its character indices) is never changed. Paragraph
    /// spacing-before is not used: TextKit skips it when the paragraph starts with hidden glyphs.
    /// The width images were last sized for, so text views can restyle when it changes.
    private(set) var imageStyledWidth: CGFloat = 0
    var hasImages: Bool { !imageSlots.isEmpty }

    /// Set when a table was shrunk/clipped for the current width, so a width change restyles.
    private(set) var tablesScaledForWidth = false

    /// True when images (or width-fitted tables) exist and were sized for a different text width.
    func imagesNeedRestyle(forAvailable available: CGFloat) -> Bool {
        (hasImages || tablesScaledForWidth) && available > 40 && abs(available - imageStyledWidth) > 1
    }

    func styleImages(in storage: NSTextStorage, available: CGFloat) {
        let previousImages = imageSlots
        defer { withExtendedLifetime(previousImages) {} }
        imageSlots = []
        imageStyledWidth = available > 40 ? available : 0
        let text = storage.string as NSString
        for found in NoteImages.find(in: storage.string) {
            guard let image = Self.decodedImage(found.source) else { continue }
            // Before the first layout the container can still be zero-wide; drawing clamps to the real line width.
            let size = NoteImages.displaySize(natural: Self.pixelSize(image), savedWidth: found.width, available: available > 40 ? available : Self.fallbackWidth)
            guard size.height > 0 else { continue }
            let paragraph = text.paragraphRange(for: NSRange(location: found.range.location, length: 0))
            // A visible character on the image's line: the caption, else the paragraph's line break.
            let anchor = found.captionRange.length > 0 ? found.captionRange.location
                : (NSMaxRange(paragraph) > NSMaxRange(found.range) ? NSMaxRange(paragraph) - 1 : found.range.location)
            #if os(macOS)
            let font = (storage.attribute(.font, at: anchor, effectiveRange: nil) as? NSFont) ?? .systemFont(ofSize: 13)
            #else
            let font = (storage.attribute(.font, at: anchor, effectiveRange: nil) as? UIFont) ?? .systemFont(ofSize: 15)
            #endif
            let captionHeight = ceil(font.ascender - font.descender + font.leading)
            let current = (storage.attribute(.paragraphStyle, at: paragraph.location, effectiveRange: nil) as? NSParagraphStyle) ?? .default
            let style = current.mutableCopy() as! NSMutableParagraphStyle
            style.minimumLineHeight = size.height + 10 + captionHeight
            storage.addAttribute(.paragraphStyle, value: style, range: paragraph)
            imageSlots.append(ImageSlot(character: anchor, image: image, size: size,
                                        source: NSRange(location: found.range.location, length: max(NSMaxRange(found.range), NSMaxRange(found.captionRange)) - found.range.location)))
        }
    }

    private func imageRect(_ slot: ImageSlot, origin: CGPoint) -> CGRect? {
        let glyph = glyphIndexForCharacter(at: slot.character)
        guard glyph < numberOfGlyphs else { return nil }
        let line = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        let padding = textContainer(forGlyphAt: glyph, effectiveRange: nil)?.lineFragmentPadding ?? 5
        let available = max(0, line.width - padding * 2)
        let scale = min(1, available / slot.size.width)
        var size = CGSize(width: slot.size.width * scale, height: slot.size.height * scale)
        if let drag = dragImageWidth, drag.location == slot.source.location, size.width > 0 {
            // Live preview while dragging: same aspect, never taller than the reserved line.
            let w = min(max(48, drag.width), max(available, size.width))
            size = CGSize(width: w, height: size.height * w / size.width)
        }
        return CGRect(x: line.minX + padding + origin.x, y: line.minY + 4 + origin.y, width: size.width, height: size.height)
    }

    /// Frames of every laid-out image (for hit testing the resize handle).
    func imageFrames(origin: CGPoint) -> [ImageFrame] {
        imageSlots.compactMap { slot in imageRect(slot, origin: origin).map { ImageFrame(rect: $0, source: slot.source) } }
    }

    static func handleRect(for image: CGRect) -> CGRect {
        CGRect(x: image.maxX - 7, y: image.maxY - 7, width: 14, height: 14)
    }

    private func drawImages(in characters: NSRange, origin: CGPoint) {
        for slot in imageSlots where slot.character < NSMaxRange(characters) {
            guard let rect = imageRect(slot, origin: origin) else { continue }
            #if os(macOS)
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).addClip()
            slot.image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
            if activeImageLocation == slot.source.location || dragImageWidth?.location == slot.source.location {
                // Selected image: accent outline + bottom-right resize handle (original's drag handle).
                NSColor.controlAccentColor.setStroke()
                let outline = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
                outline.lineWidth = 2
                outline.stroke()
                let handle = NSBezierPath(ovalIn: Self.handleRect(for: rect).insetBy(dx: 2, dy: 2))
                NSColor.white.setFill(); handle.fill()
                NSColor.controlAccentColor.setStroke(); handle.lineWidth = 2; handle.stroke()
            }
            #else
            UIGraphicsGetCurrentContext()?.saveGState()
            UIBezierPath(roundedRect: rect, cornerRadius: 6).addClip()
            slot.image.draw(in: rect)
            UIGraphicsGetCurrentContext()?.restoreGState()
            #endif
        }
    }


    func styleReferenceBlocks(in storage: NSTextStorage, spans: [MarkdownLiveSpans.Span],
                               scriptureBlocks: [NoteScriptureBlock],
                               paragraph: NSParagraphStyle, headingAttributes: [NSAttributedString.Key: Any]) {
        let dictionary = NoteLexiconBlock.detect(in: storage.string, spans: spans)
        // Edits can precede SwiftUI's async canonical verification. Never style
        // yesterday's ranges over new source, even for one native text-change pass.
        let scripture = scriptureBlocks.filter { $0.isCurrent(in: storage.string) }
        let blocks = dictionary.map { ($0.range, $0.heading) }
            + scripture.map { ($0.range, $0.referenceRange) }
        referenceBlockRanges = blocks.map { $0.0 }
        for (range, heading) in blocks {
            let inset = paragraph.mutableCopy() as! NSMutableParagraphStyle
            inset.firstLineHeadIndent = 12
            inset.headIndent = 12
            inset.tailIndent = -12
            inset.paragraphSpacing = 8
            // The entry starts with a Latin Strong’s ID even for Hebrew lemmas.
            // Keep the surrounding English definition in its natural direction.
            inset.baseWritingDirection = .leftToRight
            storage.addAttribute(.paragraphStyle, value: inset, range: range)
            storage.addAttributes(headingAttributes, range: heading)
        }
    }


    func styleTables(
        in storage: NSTextStorage, spans: [MarkdownLiveSpans.Span],
        paragraph: NSParagraphStyle, hidden: inout IndexSet, available: CGFloat = 0
    ) {
        rows = []
        tablesScaledForWidth = false
        // Before first layout the container width can be 0 or effectively unbounded.
        let width = available > 40 && available < 4000 ? available : Self.fallbackWidth
        let source = storage.string as NSString
        let lines = spans.filter { $0.kind == .tableHeader || $0.kind == .tableRule || $0.kind == .tableRow }
        var index = 0
        while index + 2 < lines.count {
            let row = lines[index]
            let header = lines[index + 1]
            let rule = lines[index + 2]
            index += 1
            guard row.kind == .tableRow, header.kind == .tableHeader, header.range == row.range,
                  rule.kind == .tableRule else { continue }

            let headerCells = MarkdownLiveSpans.tableCells(in: source, range: row.range)
            var group = [(row.range, headerCells)]
            index += 2
            var previous = rule.range
            while index < lines.count, lines[index].kind == .tableRow,
                  source.lineRange(for: previous).upperBound == lines[index].range.location {
                let range = lines[index].range
                let cells = MarkdownLiveSpans.tableCells(in: source, range: range)
                guard !cells.isEmpty, cells.count <= headerCells.count,
                      index + 1 == lines.count || lines[index + 1].kind != .tableHeader else { break }
                let empty = NSRange(location: cells.last!.upperBound, length: 0)
                group.append((range, cells + Array(repeating: empty, count: headerCells.count - cells.count)))
                previous = range
                index += 1
            }

            // Source padding varies across imported notes. Collapse it visually so
            // adjacent rows share a text inset while their editing offsets stay intact.
            for (range, cells) in group {
                if let metadata = MarkdownLiveSpans.tableRow(in: source, range: range) {
                    hidden.insert(integersIn: metadata.indentation.location..<metadata.indentation.upperBound)
                    if metadata.hasTrailingPipe, let delimiter = metadata.delimiters.last {
                        hidden.insert(integersIn: (delimiter + 1)..<range.upperBound)
                    }
                }
                for cell in cells {
                    var start = cell.location
                    var end = cell.upperBound
                    while start < end, isPadding(source.character(at: start)) { start += 1 }
                    while end > start, isPadding(source.character(at: end - 1)) { end -= 1 }
                    hidden.insert(integersIn: cell.location..<start)
                    hidden.insert(integersIn: end..<cell.upperBound)
                }
            }
            func measureCells() -> [[CGFloat]] {
                group.map { _, cells in
                    cells.map { cell -> CGFloat in
                        let displayed = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: cell))
                        for markers in hidden.rangeView(of: cell.location..<cell.upperBound).reversed() {
                            displayed.deleteCharacters(in: NSRange(location: markers.lowerBound - cell.location, length: markers.count))
                        }
                        return ceil(displayed.size().width)
                    }
                }
            }
            var cellWidths = measureCells()
            let alignmentFactors: [CGFloat] = MarkdownLiveSpans.tableCells(in: source, range: rule.range).map {
                let marker = source.substring(with: $0).trimmingCharacters(in: .whitespaces)
                if marker.hasPrefix(":"), marker.hasSuffix(":") { return 0.5 }
                return marker.hasSuffix(":") ? 1 : 0
            }
            var columns = headerCells.indices.map { column in
                max(40, cellWidths.map { $0[column] }.max() ?? 0)
            }
            // Fit moderately wide tables. Keep natural-size wrapped rows when fitting the
            // whole table would make the text too small.
            let pipeEstimate = NSAttributedString(string: "|", attributes: storage.attributes(at: row.range.location, effectiveRange: nil)).size().width
            var fontScale: CGFloat = 1
            tablesScaledForWidth = true
            let total = columns.reduce(0) { $0 + $1 + 18 + pipeEstimate }
            let scale = min(1, (width - 4) / max(1, total))
            if scale >= 0.85, scale < 1 {
                fontScale = scale
                for (range, _) in group {
                    let line = source.lineRange(for: range)
                    storage.enumerateAttribute(.font, in: line) { value, run, _ in
                        #if os(macOS)
                        if let font = value as? NSFont { storage.addAttribute(.font, value: font.withSize(font.pointSize * scale), range: run) }
                        #else
                        if let font = value as? UIFont { storage.addAttribute(.font, value: font.withSize(font.pointSize * scale), range: run) }
                        #endif
                    }
                }
                cellWidths = measureCells()
                columns = headerCells.indices.map { column in max(40 * scale, cellWidths.map { $0[column] }.max() ?? 0) }
            }
            let rowStyle = paragraph.mutableCopy() as! NSMutableParagraphStyle
            rowStyle.paragraphSpacing = 0
            rowStyle.lineSpacing = 0

            #if os(macOS)
            let clear = NSColor.clear
            #else
            let clear = UIColor.clear
            #endif
            let delimiterText = NSAttributedString(string: "|", attributes: storage.attributes(at: row.range.location, effectiveRange: nil))
            let pipeSize = delimiterText.size()
            let cellInset: CGFloat = 9 * fontScale
            rowStyle.minimumLineHeight = ceil(pipeSize.height) + 12
            let pipeWidth = pipeSize.width
            var dividers: [CGFloat] = [0]
            for width in columns {
                dividers.append((dividers.last ?? 0) + width + 2 * cellInset + pipeWidth)
            }

            for (offset, entry) in group.enumerated() {
                let (range, _) = entry
                guard let metadata = MarkdownLiveSpans.tableRow(in: source, range: range),
                      let firstCell = metadata.cells.first, let lastCell = metadata.cells.last else { continue }
                let slack = columns.indices.map { columns[$0] - cellWidths[offset][$0] }
                let leading = slack.indices.map { slack[$0] * alignmentFactors[$0] }
                // A missing outer pipe is a geometric edge, never a source character to clear/kern.
                let leadingOffset = metadata.hasLeadingPipe ? 0 : pipeWidth + cellInset + leading[0]
                let style = rowStyle.mutableCopy() as! NSMutableParagraphStyle
                style.firstLineHeadIndent = leadingOffset
                style.headIndent = 0
                storage.addAttribute(.paragraphStyle, value: style, range: source.lineRange(for: range))
                for boundary in metadata.delimiters {
                    let padding: CGFloat
                    if metadata.hasLeadingPipe, boundary == metadata.delimiters.first {
                        padding = cellInset + leading[0]
                    } else if metadata.hasTrailingPipe, boundary == metadata.delimiters.last {
                        padding = 0
                    } else if let column = metadata.cells.dropLast().firstIndex(where: { $0.upperBound == boundary }) {
                        padding = 2 * cellInset + slack[column] - leading[column] + leading[column + 1]
                    } else { continue }
                    let pipe = NSRange(location: boundary, length: 1)
                    storage.addAttributes([.kern: padding, .foregroundColor: clear], range: pipe)
                    if let font = delimiterText.attribute(.font, at: 0, effectiveRange: nil) {
                        storage.addAttribute(.font, value: font, range: pipe)
                    }
                }
                var first = metadata.hasLeadingPipe ? metadata.delimiters.first! : firstCell.location
                if !metadata.hasLeadingPipe {
                    while first < firstCell.upperBound, hidden.contains(first) { first += 1 }
                }
                var last = metadata.hasTrailingPipe ? metadata.delimiters.last! : max(lastCell.location, lastCell.upperBound - 1)
                if !metadata.hasTrailingPipe {
                    while last > lastCell.location, hidden.contains(last) { last -= 1 }
                }
                let boundaries = [first] + metadata.cells.dropLast().map(\.upperBound) + [last]
                rows.append(Row(range: range, boundaries: boundaries, dividers: dividers,
                                header: offset == 0, hasBody: group.count > 1,
                                lastCellInset: dividers[metadata.cells.count - 1] + cellInset,
                                leadingOffset: leadingOffset))
            }

            let ruleStyle = NSMutableParagraphStyle()
            ruleStyle.minimumLineHeight = 1
            ruleStyle.maximumLineHeight = 1
            storage.addAttribute(.paragraphStyle, value: ruleStyle, range: source.lineRange(for: rule.range))
            hidden.insert(integersIn: rule.range.location..<rule.range.upperBound)
        }
    }

    // Rows are in source order. TextKit calls this repeatedly as a document reflows.
    private func row(at character: Int) -> Row? {
        var start = 0
        var end = rows.count
        while start < end {
            let middle = (start + end) / 2
            let row = rows[middle]
            if character < row.range.location { end = middle }
            else if character >= row.range.upperBound { start = middle + 1 }
            else { return row }
        }
        return nil
    }

    func lastCellContinuationInset(at character: Int, width: CGFloat) -> CGFloat? {
        guard let row = row(at: character),
              character > row.boundaries[row.boundaries.count - 2],
              row.lastCellInset <= width - 90 else { return nil }
        return row.lastCellInset
    }

    private func isPadding(_ character: unichar) -> Bool {
        character == 32 || character == 9
    }

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: CGPoint) {
        #if os(macOS)
        let context = NSGraphicsContext.current?.cgContext
        let label = NSColor.labelColor
        #else
        let context = UIGraphicsGetCurrentContext()
        let label = UIColor.label
        #endif
        if let context, !referenceBlockRanges.isEmpty {
            let characters = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
            context.saveGState()
            context.translateBy(x: origin.x, y: origin.y)
            for range in referenceBlockRanges where NSIntersectionRange(characters, range).length > 0 {
                let glyphs = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                guard glyphs.length > 0 else { continue }
                let first = lineFragmentRect(forGlyphAt: glyphs.location, effectiveRange: nil)
                let last = lineFragmentRect(forGlyphAt: NSMaxRange(glyphs) - 1, effectiveRange: nil)
                let padding = textContainer(forGlyphAt: glyphs.location, effectiveRange: nil)?.lineFragmentPadding ?? 5
                let box = CGRect(x: first.minX + padding, y: first.minY - 2,
                                 width: max(0, first.width - padding * 2), height: last.maxY - first.minY + 4)
                let path = CGPath(roundedRect: box, cornerWidth: 8, cornerHeight: 8, transform: nil)
                context.addPath(path)
                context.setFillColor(label.withAlphaComponent(0.045).cgColor)
                context.fillPath()
                context.addPath(path)
                context.setStrokeColor(label.withAlphaComponent(0.12).cgColor)
                context.setLineWidth(0.75)
                context.strokePath()
            }
            context.restoreGState()
        }
        if let context, !rows.isEmpty {
            let characters = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
            context.saveGState()
            context.translateBy(x: origin.x, y: origin.y)
            context.setLineWidth(1)
            context.setStrokeColor(label.withAlphaComponent(0.24).cgColor)
            context.setFillColor(label.withAlphaComponent(0.08).cgColor)
            for row in rows where NSIntersectionRange(characters, row.range).length > 0 {
                let glyphs = row.boundaries.map { glyphIndexForCharacter(at: $0) }
                guard let first = glyphs.first, let last = glyphs.last else { continue }
                var fragment = NSRange()
                let line = lineFragmentRect(forGlyphAt: first, effectiveRange: &fragment)
                let start = line.minX + location(forGlyphAt: first).x - row.leadingOffset
                // The one-point hidden separator still occupies a line fragment.
                let separatorHeight: CGFloat = row.header && row.hasBody ? 1 : 0
                let x = row.dividers.map { start + $0 }
                let earlierColumnsFit = glyphs.dropLast().allSatisfy { NSLocationInRange($0, fragment) }
                    && row.lastCellInset <= line.width - 90
                guard earlierColumnsFit || (NSLocationInRange(last, fragment) && x.last! <= line.maxX) else {
                    // Keep wrapped text together visually as one table row. Use the
                    // full line fragment so adjacent rows share their outer edges.
                    let lastLine = lineFragmentRect(forGlyphAt: last, effectiveRange: nil)
                    let inset = textContainer(forGlyphAt: first, effectiveRange: nil)?.lineFragmentPadding ?? 0
                    let box = CGRect(x: line.minX + inset, y: line.minY,
                                     width: max(0, line.width - 2 * inset), height: lastLine.maxY - line.minY + separatorHeight)
                    if row.header { context.fill(box) }
                    context.stroke(box)
                    for glyph in glyphs.dropFirst().dropLast() {
                        let fragment = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
                        let boundary = fragment.minX + location(forGlyphAt: glyph).x
                        context.move(to: CGPoint(x: boundary, y: fragment.minY))
                        context.addLine(to: CGPoint(x: boundary, y: fragment.maxY))
                    }
                    context.strokePath()
                    continue
                }
                let lastLine = lineFragmentRect(forGlyphAt: last, effectiveRange: nil)
                let edge = min(x[x.count - 1], line.maxX)
                let box = CGRect(x: start, y: line.minY, width: edge - start,
                                 height: lastLine.maxY - line.minY + separatorHeight)
                if row.header { context.fill(box) }
                context.stroke(box)
                for divider in x.dropFirst().dropLast() where divider < edge {
                    context.move(to: CGPoint(x: divider, y: box.minY))
                    context.addLine(to: CGPoint(x: divider, y: box.maxY))
                }
                context.strokePath()
            }
            context.restoreGState()
        }
        if !imageSlots.isEmpty {
            drawImages(in: characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil), origin: origin)
        }
        if let context, let hit = searchMatch, let container = textContainers.first,
           let storage = textStorage, NSMaxRange(hit) <= storage.length {
            let characters = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
            let visible = NSIntersectionRange(hit, characters)
            if visible.length > 0 {
                let glyphs = glyphRange(forCharacterRange: visible, actualCharacterRange: nil)
                context.saveGState()
                context.translateBy(x: origin.x, y: origin.y)
                #if os(macOS)
                let tint = NSColor.controlAccentColor
                #else
                let tint = UIColor.systemBlue
                #endif
                context.setFillColor(tint.withAlphaComponent(0.24).cgColor)
                enumerateEnclosingRects(forGlyphRange: glyphs,
                                        withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                                        in: container) { rect, _ in
                    guard !rect.isEmpty else { return }
                    context.addPath(CGPath(roundedRect: rect.insetBy(dx: -1, dy: 0),
                                           cornerWidth: 4, cornerHeight: 4, transform: nil))
                    context.fillPath()
                }
                context.restoreGState()
            }
        }
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
    }
}

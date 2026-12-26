#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// One measured number column per chapter. The study marker and number have
/// separate links, and both are excluded from the body by each reader's skip key.
@MainActor
struct ReaderMargin {
    #if os(macOS)
    typealias Font = NSFont
    typealias Ink = NSColor
    #else
    typealias Font = UIFont
    typealias Ink = UIColor
    #endif

    private let numberFont: Font
    private let tabFont: Font
    private let markers: [Int: NSAttributedString]
    private let showsNumbers: Bool
    let width: CGFloat
    let stops: [NSTextTab]

    init(verses: [ReaderVerse], size: CGFloat, showsNumbers: Bool, skip: NSAttributedString.Key) {
        self.showsNumbers = showsNumbers
        #if os(macOS)
        let numberSize = max(10, size * 0.62)
        let defaultWidth: CGFloat = 34
        let gap: CGFloat = 8
        #else
        let numberSize = max(13, size * 0.75)
        let defaultWidth = size * 1.8
        let gap = max(6, size * 0.42)
        #endif
        let number = Font.monospacedDigitSystemFont(ofSize: numberSize, weight: .medium)
        numberFont = number
        tabFont = Font.systemFont(ofSize: size)
        var maxNumber: CGFloat = 0
        var maxMarker: CGFloat = 0
        var available: [Int: NSAttributedString] = [:]
        // Tabular digits allow one measurement per shape, even in Psalm 119.
        var measured = Set<Int>()
        for verse in verses {
            if showsNumbers {
                let shape = verse.readerVerseLabel
                let key = shape.utf16.count * 2 + (shape.contains("–") ? 1 : 0)
                if measured.insert(key).inserted {
                    maxNumber = max(maxNumber, (shape as NSString).size(withAttributes: [.font: number]).width)
                }
            }
            guard verse.hasPersonalStudy else { continue }
            let mark = Self.marker(verse, size: size, skip: skip)
            maxMarker = max(maxMarker, mark.size().width)
            available[verse.verse] = mark
        }
        markers = available
        if showsNumbers {
            let right = max(defaultWidth - gap, ceil(maxMarker + maxNumber) + (available.isEmpty ? 1 : 3))
            width = ceil(right + gap)
            stops = [NSTextTab(textAlignment: .right, location: right),
                     NSTextTab(textAlignment: .left, location: width)]
        } else if !available.isEmpty {
            width = ceil(maxMarker) + 4
            stops = [NSTextTab(textAlignment: .left, location: width)]
        } else {
            width = 0
            stops = []
        }
    }

    private static func marker(_ verse: ReaderVerse, size: CGFloat, skip: NSAttributedString.Key) -> NSAttributedString {
        let attachment = NSTextAttachment()
        let detail = verse.studyAccessibilityLabel
        #if os(macOS)
        let color = Ink.secondaryLabelColor
        attachment.image = NSImage(systemSymbolName: verse.studySymbol, accessibilityDescription: detail)?
            .withSymbolConfiguration(.init(pointSize: max(10, size * 0.62), weight: .medium))
        #else
        let color = Ink.secondaryLabel
        attachment.image = UIImage(systemName: verse.studySymbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: max(12, size * 0.64), weight: .medium))?
            .withTintColor(color, renderingMode: .alwaysOriginal)
        attachment.accessibilityLabel = detail
        #endif
        let run = NSMutableAttributedString(attachment: attachment)
        if let count = verse.studyBadge {
            run.append(NSAttributedString(string: count, attributes: [
                .font: Font.monospacedDigitSystemFont(ofSize: max(9, size * 0.47), weight: .semibold),
                .baselineOffset: max(2, size * 0.15)
            ]))
        }
        let scheme = verse.studyOpensCrossReferences ? "berean-verse-citations" : "berean-verse-notes"
        run.addAttributes([skip: true, .foregroundColor: color,
                           .link: URL(string: "\(scheme):\(verse.verse)")!],
                          range: NSRange(location: 0, length: run.length))
        return run
    }

    /// Return just the recolorable number range, never the neutral study item.
    func append(_ verse: ReaderVerse, to output: NSMutableAttributedString, paragraph: NSParagraphStyle,
                skip: NSAttributedString.Key, color: Ink) -> NSRange? {
        if let marker = markers[verse.verse] {
            let start = output.length
            output.append(marker)
            output.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: start, length: marker.length))
        }
        guard showsNumbers else {
            if width > 0 {
                output.append(NSAttributedString(string: "\t", attributes: [
                    .font: tabFont, skip: true, .paragraphStyle: paragraph
                ]))
            }
            return nil
        }
        var attributes: [NSAttributedString.Key: Any] = [
            .font: numberFont, .foregroundColor: color, skip: true, .paragraphStyle: paragraph,
            .link: URL(string: "berean-verse:\(verse.verse)")!
        ]
        #if os(macOS)
        attributes[.toolTip] = "Verse \(verse.readerVerseLabel) — click to select, ⇧-click for a range, right-click for actions"
        #endif
        let start = output.length
        let tab = NSAttributedString(string: "\t", attributes: attributes.merging([.font: tabFont]) { $1 })
        output.append(tab)
        output.append(NSAttributedString(string: verse.readerVerseLabel, attributes: attributes))
        output.append(tab)
        return NSRange(location: start, length: output.length - start)
    }
}

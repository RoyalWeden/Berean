// Run with the actual shared reader implementation:
// xcrun swiftc apple/Shared/ReaderVerse.swift scripts/native/reader-backgrounds/main.swift -o /tmp/berean-reader-backgrounds
// /tmp/berean-reader-backgrounds
import AppKit

// Compare incremental dash-only repainting with a complete repaint at every phase.
// This catches stale dash pixels/corners without requiring a live app or library.
func outlineBitmap() -> NSBitmapImageRep {
    NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 420, pixelsHigh: 300,
                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                     isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 420 * 4, bitsPerPixel: 32)!
}
func renderOutline(_ bitmap: NSBitmapImageRep, rect: CGRect, phase: CGFloat, damage: [CGRect]? = nil) {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    if let damage {
        let clip = NSBezierPath()
        for area in damage { clip.appendRect(area) }
        clip.addClip()
    }
    NSColor.white.setFill(); NSRect(x: 0, y: 0, width: 420, height: 300).fill()
    let outline = NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9)
    NSColor.systemBlue.withAlphaComponent(0.06).setFill(); outline.fill()
    NSColor.systemBlue.withAlphaComponent(0.75).setStroke()
    outline.lineWidth = 1; outline.setLineDash([4, 3], count: 2, phase: phase); outline.stroke()
    ("A verse with readable text\nand a second wrapped line." as NSString).draw(
        at: CGPoint(x: rect.minX + 12, y: rect.minY + 14),
        withAttributes: [.font: NSFont.systemFont(ofSize: 17), .foregroundColor: NSColor.black])
    NSGraphicsContext.restoreGraphicsState()
}
let outlineViewport = CGRect(x: 0, y: 0, width: 420, height: 300)
for rect in [CGRect(x: 20, y: 70, width: 350, height: 120),
             CGRect(x: 20.25, y: 70.75, width: 350.5, height: 25.5),
             CGRect(x: 20, y: 70, width: 12, height: 10)] {
    let incremental = outlineBitmap()
    renderOutline(incremental, rect: rect, phase: 0)
    let damage = readerOutlineDamage(rect, radius: 9, visible: outlineViewport)
    precondition(!damage.isEmpty && damage.allSatisfy { outlineViewport.contains($0) })
    for step in 1...28 {
        let phase = -CGFloat(step) / 4
        renderOutline(incremental, rect: rect, phase: phase, damage: damage)
        let full = outlineBitmap()
        renderOutline(full, rect: rect, phase: phase)
        let bytes = 420 * 300 * 4
        precondition(memcmp(incremental.bitmapData!, full.bitmapData!, bytes) == 0,
                     "Partial repaint left stale outline pixels at phase \(phase), rect \(rect)")
    }
}
precondition(readerOutlineDamage(.zero, radius: 9, visible: outlineViewport).isEmpty)
precondition(readerOutlineDamage(CGRect(x: 0, y: 400, width: 300, height: 100), radius: 9, visible: outlineViewport).isEmpty)
let largeDamage = readerOutlineDamage(CGRect(x: 20, y: 70, width: 350, height: 120), radius: 9, visible: outlineViewport)
precondition(largeDamage.reduce(0) { $0 + $1.width * $1.height } < 350 * 120 / 3)
print("Reader outline damage passed: 84 exact full/partial raster comparisons, rounded/fractional/tiny geometry and offscreen clipping")

let width = 360
let height = 360
let origin = CGPoint(x: 18, y: 30)
let source = "\t8\tFor nation shall rise against G123 nation, and kingdom against kingdom: and there shall be earthquakes in divers places.\n\t9\tBut take heed to yourselves.\n Study Tag "
let storage = NSTextStorage(string: source, attributes: [.font: NSFont.systemFont(ofSize: 17)])
let layout = ReaderTextLayoutManager()
let container = NSTextContainer(containerSize: CGSize(width: 300, height: 320))
container.lineFragmentPadding = 0
storage.addLayoutManager(layout)
layout.addTextContainer(container)
let text = source as NSString
let second = text.range(of: "\t9\t")
storage.addAttribute(NSAttributedString.Key("bereanSkip"), value: true, range: NSRange(location: 0, length: 3))
storage.addAttribute(NSAttributedString.Key("bereanSkip"), value: true, range: second)
let strongs = text.range(of: "G123")
storage.addAttribute(NSAttributedString.Key("bereanSkip"), value: true, range: strongs)
let tag = text.range(of: " Study Tag ")
storage.addAttributes([NSAttributedString.Key("bereanSkip"): true,
                       .link: URL(string: "berean-tag:study")!, .backgroundColor: NSColor.systemGreen], range: tag)
let start = text.range(of: "shall rise").location
let end = text.range(of: "take heed").upperBound
let selected = NSRange(location: start, length: end - start)
storage.addAttribute(.backgroundColor, value: NSColor.systemBlue, range: selected)
layout.ensureLayout(for: container)

let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                             bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                             isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = graphics
graphics.cgContext.translateBy(x: 0, y: CGFloat(height))
graphics.cgContext.scaleBy(x: 1, y: -1)
layout.drawBackground(forGlyphRange: layout.glyphRange(for: container), at: origin)
NSGraphicsContext.restoreGraphicsState()

func alpha(_ point: CGPoint) -> CGFloat {
    bitmap.colorAt(x: Int(point.x), y: Int(point.y))?.alphaComponent ?? 0
}
var testedLines = 0
layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(forCharacterRange: selected, actualCharacterRange: nil)) { _, used, _, line, _ in
    let characters = NSIntersectionRange(selected, layout.characterRange(forGlyphRange: line, actualGlyphRange: nil))
    var body = text.rangeOfCharacter(from: .letters, range: characters)
    while body.location != NSNotFound,
          storage.attribute(NSAttributedString.Key("bereanSkip"), at: body.location, effectiveRange: nil) != nil {
        let next = body.upperBound
        body = text.rangeOfCharacter(from: .letters, range: NSRange(location: next, length: characters.upperBound - next))
    }
    guard body.location != NSNotFound else { return }
    let glyph = layout.glyphRange(forCharacterRange: body, actualCharacterRange: nil)
    let bounds = layout.boundingRect(forGlyphRange: glyph, in: container).offsetBy(dx: origin.x, dy: origin.y)
    precondition(alpha(CGPoint(x: bounds.midX, y: used.midY + origin.y)) > 0.8, "Missing background on selected line \(testedLines)")
    precondition(alpha(CGPoint(x: origin.x + 305, y: used.midY + origin.y)) < 0.05, "Selected trailing whitespace")
    testedLines += 1
}
let numberGlyphs = layout.glyphRange(forCharacterRange: NSRange(location: second.location + 1, length: 1), actualCharacterRange: nil)
let number = layout.boundingRect(forGlyphRange: numberGlyphs, in: container).offsetBy(dx: origin.x, dy: origin.y)
precondition(alpha(CGPoint(x: number.midX, y: number.midY)) < 0.05, "Selected verse number")
let strongBounds = layout.boundingRect(forGlyphRange: layout.glyphRange(forCharacterRange: strongs, actualCharacterRange: nil), in: container)
    .offsetBy(dx: origin.x, dy: origin.y)
precondition(alpha(CGPoint(x: strongBounds.midX, y: strongBounds.midY)) < 0.05, "Selected Strong's annotation")
let tagBounds = layout.boundingRect(forGlyphRange: layout.glyphRange(forCharacterRange: tag, actualCharacterRange: nil), in: container)
    .offsetBy(dx: origin.x, dy: origin.y)
precondition(alpha(CGPoint(x: tagBounds.midX, y: tagBounds.midY)) > 0.8, "Lost tag's own background")
precondition(testedLines >= 3, "Fixture did not wrap")
print("Reader background rendering passed: \(testedLines) wrapped lines, clean gutter/Strong's/trailing space, preserved tag")

final class MetadataEdits: NSObject, NSTextStorageDelegate {
    var changedCharacters = false
    func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                     range editedRange: NSRange, changeInLength delta: Int) {
        changedCharacters = changedCharacters || editedMask.contains(.editedCharacters)
    }
}
let metadata = NSTextStorage(string: "1 G123 word G123")
metadata.addAttributes([.link: URL(string: "berean-verse:1")!, .toolTip: "Verse actions"], range: NSRange(location: 0, length: 1))
for range in [NSRange(location: 2, length: 4), NSRange(location: 12, length: 4)] {
    metadata.addAttributes([.link: URL(string: "strongs:G123")!, .toolTip: "Old gloss"], range: range)
}
let edits = MetadataEdits()
metadata.delegate = edits
let original = metadata.string
updateReaderStrongsTooltips(metadata, values: ["G123": "New gloss"])
precondition(metadata.string.utf16.elementsEqual(original.utf16) && !edits.changedCharacters, "Metadata replaced reader text")
precondition(metadata.attribute(.toolTip, at: 0, effectiveRange: nil) as? String == "Verse actions", "Metadata changed verse actions")
for index in [2, 12] {
    precondition(metadata.attribute(.toolTip, at: index, effectiveRange: nil) as? String == "New gloss", "Missed a repeated Strong's link")
}
updateReaderStrongsTooltips(metadata, values: [:])
precondition(metadata.attribute(.toolTip, at: 2, effectiveRange: nil) as? String == "Strong's G123 — open in the lexicon", "Stale tooltip after clearing metadata")
print("Reader tooltip metadata passed: repeated links, fallback, no character edits or unrelated tooltip changes")

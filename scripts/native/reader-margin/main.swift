// Compile with ReaderVerse.swift and ReaderMargin.swift. Exercise TextKit's
// real line breaks, link attributes and glyph origins, without a window or DB.
import AppKit

let skip = NSAttributedString.Key("bereanSkip")
let plain = ReaderVerse(verse: 1, words: [])
let tagged = ReaderVerse(verse: 8, words: [], tags: [("Sabbath", nil, nil), ("Creation", nil, nil)])
let noted = ReaderVerse(verse: 10, words: [], noteCount: 2, tags: [("Sabbath", nil, nil)])
let linked = ReaderVerse(verse: 121, words: [], noteCount: 1, citationCount: 7, mentionCount: 3)
var joined = ReaderVerse(verse: 176, words: [], noteCount: 1)
joined.displayVerse = 174
joined.displayVerseEnd = 176
precondition(!plain.hasPersonalStudy && plain.studyBadge == nil)
precondition(tagged.studySymbol == "tag" && tagged.studyBadge == "2")
precondition(noted.studySymbol == "note.text" && noted.studyBadge == "2")
precondition(linked.studyOpensCrossReferences && linked.studyBadge == "9+")
precondition(linked.studyAccessibilityLabel.contains("7 related passages"))
precondition(joined.studyAccessibilityLabel.contains("174–176") && joined.studyBadge == nil)

var checks = 0
for rows in [[plain], [plain, tagged], [plain, noted], [plain, tagged, noted, linked, joined]] {
    for size in [12, 15, 16, 17, 21, 26, 32, 40].map({ CGFloat($0) }) {
        for visible in [true, false] {
            let margin = ReaderMargin(verses: rows, size: size, showsNumbers: visible, skip: skip)
            let p = NSMutableParagraphStyle()
            p.tabStops = margin.stops
            p.headIndent = margin.width
            let regular = NSFont.systemFont(ofSize: size)
            let body = "Blessed are the undefiled in the way, who walk in the law."
            let storage = NSTextStorage()
            let layout = NSLayoutManager()
            let container = NSTextContainer(size: CGSize(width: 375, height: CGFloat.greatestFiniteMagnitude))
            container.lineFragmentPadding = 0
            layout.addTextContainer(container)
            var starts: [Int] = []
            for verse in rows {
                let start = storage.length
                let number = margin.append(verse, to: storage, paragraph: p, skip: skip, color: .secondaryLabelColor)
                precondition(visible == (number != nil))
                if let number {
                    let link = storage.attribute(.link, at: number.location, effectiveRange: nil) as? URL
                    precondition(link?.absoluteString == "berean-verse:\(verse.verse)")
                }
                if verse.hasPersonalStudy {
                    let mark = storage.attribute(.link, at: start, effectiveRange: nil) as? URL
                    let action = verse.studyOpensCrossReferences ? "berean-verse-citations" : "berean-verse-notes"
                    precondition(mark?.absoluteString == "\(action):\(verse.verse)")
                }
                starts.append(storage.length)
                storage.append(NSAttributedString(string: body + "\n", attributes: [.font: regular, .paragraphStyle: p]))
            }
            storage.addLayoutManager(layout)
            layout.ensureLayout(for: container)
            var copied = ""
            storage.enumerateAttribute(skip, in: NSRange(location: 0, length: storage.length)) { omit, range, _ in
                if omit == nil { copied += (storage.string as NSString).substring(with: range) }
            }
            precondition(copied == String(repeating: body + "\n", count: rows.count))
            for start in starts {
                let glyph = layout.glyphIndexForCharacter(at: start)
                let line = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
                let x = line.minX + layout.location(forGlyphAt: glyph).x
                precondition(abs(x - margin.width) < 1.01, "body x \(x), expected \(margin.width), size \(size), start \(start), visible \(visible)")
                if visible {
                    let number = layout.glyphIndexForCharacter(at: start - 2)
                    let right = layout.boundingRect(forGlyphRange: NSRange(location: number, length: 1), in: container).maxX
                    precondition(right <= x - 3, "The label touches the text at \(right) vs \(x)")
                }
                checks += 1
            }
        }
    }
}
print("Verified \(checks) reader line starts, number spacing, study counts, routes and copy exclusions with TextKit")

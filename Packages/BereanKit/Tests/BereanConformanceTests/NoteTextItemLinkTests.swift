import Foundation
import Testing
import BereanNotes

@Suite("Live note text-item links")
struct NoteTextItemLinkTests {
    private let attribute = NSAttributedString.Key("NoteLink")
    private let verse = URL(string: "berean-note:John%203:17")!
    private let strongs = URL(string: "berean-native-dev://lexicon/H430")!

    @Test func rejectsCachedActionsAfterLinkRemovalOrReplacement() {
        let text = "😀 John 3:17 and H430"
        let storage = NSMutableAttributedString(string: text)
        let verseRange = (text as NSString).range(of: "John 3:17")
        let strongsRange = (text as NSString).range(of: "H430")
        storage.addAttribute(attribute, value: verse, range: verseRange)
        storage.addAttribute(attribute, value: strongs, range: strongsRange)

        #expect(verseRange.location == 3)
        #expect(NoteTextItemLink.contains(url: verse, in: storage, range: verseRange, attribute: attribute))

        let firstCharacter = NSRange(location: verseRange.location, length: 1)
        storage.removeAttribute(attribute, range: firstCharacter)
        #expect(!NoteTextItemLink.contains(url: verse, in: storage, range: verseRange, attribute: attribute))

        storage.addAttribute(attribute, value: strongs, range: firstCharacter)
        #expect(!NoteTextItemLink.contains(url: verse, in: storage, range: verseRange, attribute: attribute))
        #expect(!NoteTextItemLink.contains(url: strongs, in: storage, range: verseRange, attribute: attribute))
        #expect(NoteTextItemLink.contains(url: strongs, in: storage, range: strongsRange, attribute: attribute))
    }

    @Test func acceptsAURLAcrossDifferentlyStyledRuns() {
        let storage = NSMutableAttributedString(string: "John 3:17")
        let wholeRange = NSRange(location: 0, length: storage.length)
        storage.addAttribute(attribute, value: verse, range: wholeRange)
        storage.addAttribute(NSAttributedString.Key("TitleStyle"), value: true, range: NSRange(location: 0, length: 4))

        #expect(NoteTextItemLink.contains(url: verse, in: storage, range: wholeRange, attribute: attribute))
    }

    @Test func rejectsInvalidRangesBeforeEnumeratingAttributes() {
        let storage = NSMutableAttributedString(string: "H430")
        storage.addAttribute(attribute, value: strongs, range: NSRange(location: 0, length: storage.length))
        let invalidRanges = [
            NSRange(location: NSNotFound, length: 1),
            NSRange(location: -1, length: 1),
            NSRange(location: 0, length: -1),
            NSRange(location: 0, length: 0),
            NSRange(location: storage.length, length: 1),
            NSRange(location: storage.length + 1, length: 1),
            NSRange(location: 1, length: Int.max),
            NSRange(location: Int.max - 1, length: Int.max),
        ]

        for range in invalidRanges {
            #expect(!NoteTextItemLink.contains(url: strongs, in: storage, range: range, attribute: attribute))
        }
    }
}

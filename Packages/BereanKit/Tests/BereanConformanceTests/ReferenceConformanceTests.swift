import Foundation
import Testing
import BereanCore
import BereanReference

@Test func psalm151RequiresTheSeptuagint() {
    #expect(Reference.parse("Psalm 151") == nil)
    let reference = Reference.parse("Psalm 151:2 LXX")
    #expect(reference?.bookId == "PSA")
    #expect(reference?.chapter == 151)
    #expect(reference?.verse == 2)
    #expect(reference?.forcedTranslation == "LXX")
    #expect(Reference.parse("Psalm 152 LXX") == nil)
}

@Suite("reference golden") struct ReferenceConformanceTests {
    static func s(_ x: String?) -> JSValue { x.map { .string(JSString($0)) } ?? .null }

    static func evaluate(_ fn: String, _ a: [JSValue], hermas: HermasText) -> JSValue? {
        func str(_ i: Int) -> String { a[i].str }
        func optStr(_ i: Int) -> String? { i < a.count ? a[i].optionalString : nil }
        func dbl(_ i: Int) -> Double { a[i].numberValue! }
        func optDbl(_ i: Int) -> Double? { i < a.count ? a[i].numberValue : nil }
        switch fn {
        case "resolveBookToken": return s(Reference.resolveBookToken(str(0)))
        case "isExactBookToken": return .bool(Reference.isExactBookToken(str(0)))
        case "extractRefsFromNote":
            return .array(NoteVerseRefs.extract(content: str(0), title: str(1), hermas: hermas).map { ref in
                var object = JSObject()
                object["bookId"] = s(ref.bookId)
                object["chapter"] = .number(Double(ref.chapter))
                object["verse"] = .number(Double(ref.verse))
                if let end = ref.endVerse { object["endVerse"] = .number(Double(end)) }
                object["isChapter"] = .bool(ref.isChapter)
                if ref.lxx { object["lxx"] = .bool(true) }
                object["sourceNoteTitle"] = s(ref.sourceNoteTitle)
                object["context"] = s(ref.context)
                return .object(object)
            })
        case "parseRef": return Reference.parseJSON(str(0), hermas: hermas)
        case "toCanonical": return s(Reference.toCanonical(str(0)))
        case "toFilename": return s(Reference.toFilename(str(0)))
        case "toUIDisplay": return s(Reference.toUIDisplay(str(0)))
        case "toWikilink": return s(Reference.toWikilink(str(0)))
        case "toRelatedVerse": return s(Reference.toRelatedVerse(str(0)))
        case "parseCanonical":
            guard let p = Reference.parseCanonical(str(0)) else { return .null }
            var o = JSObject(); o["bookId"] = .string(JSString(p.bookId)); o["chapter"] = .number(p.chapter)
            if let v = p.verse { o["verse"] = .number(v) }
            return .object(o)
        case "createCanonical": return s(Reference.createCanonical(str(0), chapter: Int(dbl(1)), verse: optDbl(2).map { Int($0) }))
        case "bookName": return s(Reference.bookName(str(0)))
        case "bookOrder": return .number(Double(Reference.bookOrder(str(0))))
        case "maxChapterFor": return Reference.maxChapter(str(0)).map { .number(Double($0)) } ?? .null
        case "bookChapterVerseLabel": return s(Reference.bookChapterVerseLabel(str(0), chapter: dbl(1), verse: optDbl(2), hermas: hermas))
        case "bookChapterHoverLabel": return s(Reference.bookChapterHoverLabel(str(0), chapter: dbl(1)))
        case "bookChapterLabel": return s(Reference.bookChapterLabel(str(0), chapter: dbl(1)))
        case "getTranslationForBook": return s(Reference.translation(forBook: str(0), hermas: hermas))
        case "normalizeBookName": return s(Reference.normalizeBookName(str(0)))
        case "displayBookName": return s(Reference.displayBookName(str(0), bookId: optStr(1)))
        case "formatDottedVerseRef": return s(Reference.formatDottedVerseRef(str(0), hermas: hermas))
        case "verseRefDisplay": return s(Reference.verseRefDisplay(str(0), textId: optStr(1), hermas: hermas))
        case "isDedicatedTranslation": return .bool(Reference.isDedicatedTranslation(str(0)))
        case "isStrongsRef": return .bool(Reference.isStrongsRef(str(0)))
        case "safeFtsQuery": return s(Reference.safeFtsQuery(str(0)))
        default: return nil
        }
    }

    @Test func everyCallMatchesTypeScript() throws {
        let g = try Golden.load("reference")
        let calls = g.arr("calls")
        #expect(calls.count > 10_000)
        var failures: [String] = []
        for c in calls {
            let fn = c["fn"]!.str
            let hermas = HermasText(textId: c["hermas"]?.optionalString ?? "hermas")
            guard let got = Self.evaluate(fn, c["args"]!.array, hermas: hermas) else { failures.append("unknown fn \(fn)"); continue }
            let want = c["out"] ?? .null
            if got != want {
                failures.append("\(fn)(\(JSON.stringify(c["args"]!).string)) [\(hermas.rawValue)] → \(JSON.stringify(got).string), want \(JSON.stringify(want).string)")
            }
        }
        #expect(failures.isEmpty, Comment(rawValue: "\(failures.count) mismatches:\n" + failures.prefix(40).joined(separator: "\n")))
    }
}

@Suite("strongs golden") struct StrongsConformanceTests {
    @Test func parseAndNormalize() throws {
        let g = try Golden.load("strongs")
        var failures: [String] = []
        for c in g.arr("cases") {
            let text = c["text"]!.str
            let got: [JSValue] = StrongsId.parse(text).map { m in
                var o = JSObject()
                o["id"] = .string(JSString(m.id)); o["lang"] = .string(JSString(String(m.lang))); o["number"] = .number(Double(m.number))
                o["raw"] = .string(JSString(m.raw)); o["index"] = .number(Double(m.index))
                return .object(o)
            }
            if JSValue.array(got) != c["ids"]! { failures.append("parse \(text.debugDescription): \(JSON.stringify(.array(got)).string) want \(JSON.stringify(c["ids"]!).string)") }
            let n = StrongsId.normalize(text)
            if n != c["normalized"]!.optionalString { failures.append("normalize \(text.debugDescription): \(n ?? "nil")") }
        }
        #expect(failures.isEmpty, Comment(rawValue: "\(failures.count) mismatches:\n" + failures.prefix(30).joined(separator: "\n")))
    }
}

@Suite("findReferencesInText golden") struct FindReferencesConformanceTests {
    @Test func referencesInFreeText() throws {
        let g = try Golden.load("strongs")
        var failures: [String] = []
        for c in g.arr("references") {
            let text = c["text"]!.str
            let got: [JSValue] = Reference.findReferences(in: text).map { r in
                var o = JSObject()
                o["bookId"] = .string(JSString(r.bookId)); o["chapter"] = .number(Double(r.chapter))
                if let v = r.verse { o["verse"] = .number(Double(v)) }
                if let v = r.endVerse { o["endVerse"] = .number(Double(v)) }
                if let v = r.endChapter { o["endChapter"] = .number(Double(v)) }
                return .object(o)
            }
            if JSValue.array(got) != c["refs"]! { failures.append("\(text.debugDescription): \(JSON.stringify(.array(got)).string) want \(JSON.stringify(c["refs"]!).string)") }
        }
        #expect(failures.isEmpty, Comment(rawValue: "\(failures.count) mismatches:\n" + failures.prefix(30).joined(separator: "\n")))
    }
}

@Suite("note reference link spans") struct NoteLinkSpanTests {
    @Test func referencesAfterLongParagraphsKeepOffsetsAndContext() {
        let paragraph = String(repeating: "Morning study 🍇. Notes without numbers. ", count: 15)
        let text = paragraph + "See John 3:16 and [[Gen 1:1|creation]]. " + paragraph +
            "Read Isaiah 6:4 LXX here. " + paragraph
        let source = text as NSString
        let spans = NoteVerseRefs.linkSpans(content: text)
        #expect(spans.map { source.substring(with: $0.range) } == ["John 3:16", "Gen 1:1", "Isaiah 6:4 LXX"])
        let refs = NoteVerseRefs.extract(content: text, title: "Reading")
        #expect(refs.map(\.bookId) == ["JHN", "GEN", "ISA"])
        #expect(refs.first?.context.contains("without numbers. See John 3:16") == true)
        #expect(refs.last?.lxx == true)
        #expect(NoteVerseRefs.linkSpans(content: paragraph).isEmpty)
    }

    @Test func longProseDoesNotChangeTheExistingReferenceGrammar() {
        let lead = String(repeating: "Personal commentary. ", count: 35)
        for phrase in ["1 John 2:3", "Psalm 3:2 LXX", "[[John 3:16|see *this*]]",
                       "Genesis,\u{202F}Chapter 1", "a. [[Genesis 1:1]]", "John 3:16–18, 21",
                       "Recognitions, Book 7, Chapter 6", "Tobit 1:3 and John 3:16"] {
            let original = NoteVerseRefs.linkSpans(content: phrase)
            let extended = NoteVerseRefs.linkSpans(content: lead + phrase + " " + lead)
            #expect(extended.map(\.reference) == original.map(\.reference))
            #expect(extended.map(\.range) == original.map { NSRange(location: lead.utf16.count + $0.range.location, length: $0.range.length) })
        }
    }

    @Test func spansCoverReferenceText() {
        let text = "See John 3:16 and [[Gen 1:1]] plus Isaiah 6:4 LXX here."
        let spans = NoteVerseRefs.linkSpans(content: text)
        let ns = text as NSString
        #expect(spans.map { ns.substring(with: $0.range) } == ["John 3:16", "Gen 1:1", "Isaiah 6:4 LXX"])
        #expect(spans.map(\.reference) == ["John 3:16", "Gen 1:1", "Isaiah 6:4 LXX"])
    }
}

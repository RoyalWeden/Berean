import SwiftUI
import ImageIO
import TipKit
import BereanCore
import BereanBible
import BereanNotes
import BereanReference
import BereanText
import UniformTypeIdentifiers

struct NoteRowView: View {
    let note: StudyNoteRow
    let query: String

    let passageLabel: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    init(note: Note) { self.init(note: StudyNoteRow(note)) }
    init(note: StudyNoteRow, query: String = "", passageLabel: String? = nil) {
        self.note = note
        self.query = query
        self.passageLabel = passageLabel
    }

    private var edited: Date { Date(timeIntervalSince1970: Double(note.updatedAt) / 1000) }

    private var dateLabel: String {
        if Calendar.current.isDate(edited, equalTo: Date(), toGranularity: .year) {
            return edited.formatted(.dateTime.month(.abbreviated).day())
        }
        return edited.formatted(.dateTime.month(.abbreviated).day().year())
    }

    var body: some View {
        let title = notePreviewTitle(note.displayTitle)
        let reference = note.verseRef.map { verseLabel($0, note.textId) }
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if note.pinned {
                    Image(systemName: "pin.fill").font(.caption)
                        .foregroundStyle(.secondary).accessibilityLabel("Pinned")
                }
                if !note.color.isEmpty && note.color != "blue" {
                    Circle().fill(Color.noteColor(note.color)).frame(width: 7, height: 7)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 1 }
                }
                Text(noteMatchedText(title, query: query) ?? title)
                    .font(.body.weight(.medium))
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                if !typeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                    Text(dateLabel).font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                }
            }
            if let reference, reference != passageLabel, reference != String(title.characters) {
                Text(reference).font(.footnote.weight(.medium)).foregroundStyle(.tint)
            }
            let source = note.matchedSource ?? note.previewSource
            if !source.isEmpty {
                let text = notePreviewExcerpt(source, limit: query.isEmpty ? 200 : nil, singleLine: true)
                if !text.characters.isEmpty, !text.characters.elementsEqual(title.characters) {
                    Text(noteMatchedText(text, query: query, excerpt: true) ?? text)
                        .font(.callout).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            if typeSize.isAccessibilitySize {
                Text(dateLabel).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
    }
}

/// Sharing is a reader-facing action; source-preserving Markdown has explicit export/copy actions.
func noteReadableShareText(note: Note, title: String? = nil, body: String? = nil) -> String {
    let document = NotePresentationDocument(note: note, body: body)
    let sections = document.sections.map { noteExcerptText($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
    return ([title ?? note.displayTitle] + sections).joined(separator: "\n\n")
}

func verseLabel(_ ref: String, _ textId: String) -> String { NoteAttachmentLabel.display(ref, textId: textId) }

extension Color {
    static func noteColor(_ name: String) -> Color {
        switch name { case "red": return .red; case "green": return .green; case "yellow": return .yellow; case "purple": return .purple; case "orange": return .orange; case "pink": return .pink; default: return .blue }
    }
}

private struct NoteLinkSuggestionSurface: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 26.0, iOS 26.0, *) {
            content.glassEffect(.regular, in: .rect(cornerRadius: 14))
        } else {
            content.background(.regularMaterial, in: .rect(cornerRadius: 14))
        }
    }
}

enum NoteWikiLinkCommand { case up, down, accept, dismiss }

struct NoteFormatRequest: Equatable {
    let id = UUID()
    enum Action: Equatable {
        case inline(String, String)
        case link(String, selection: NSRange?)
        case wikiLink(NoteWikiLinkCompletion, String)
        case referenceBlock(NoteReferenceCompletion, String)
        /// Slash command: validate the trigger and apply the complete edit together.
        case slash(NoteSlashCompletion, NoteSlashCommand.Effect, image: String? = nil)
        case highlight(String?)
        case removeHighlight
        case inlineCode
        case heading(Int)
        case list(NoteListStyle)
        case callout(NoteCalloutKind)
        case insertTable
        case insertImage(String)
        case addTableRow
        case addTableColumn
        case deleteTableRow
        case deleteTableColumn
        case deleteTable
    }

    let action: Action
}

func noteLinkEdit(in text: NSString, selection: NSRange, destination: String)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    guard selection.location != NSNotFound, NSMaxRange(selection) <= text.length else { return nil }
    let selected = text.substring(with: selection)
    let canUseSelection = !selected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && selected.rangeOfCharacter(from: .newlines) == nil && !selected.contains("]")
    let range = canUseSelection ? selection : NSRange(location: NSMaxRange(selection), length: 0)
    let label = canUseSelection ? selected : destination.replacingOccurrences(of: "]", with: "%5D")
    let replacement = "[\(label)](\(destination))"
    return (range, replacement, NSRange(location: range.location + (replacement as NSString).length, length: 0))
}

/// TextKit selections and Markdown delimiter positions both use UTF-16 offsets.
func noteFormatEdit(in text: NSString, selection: NSRange, opening: String, closing: String)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    guard let edit = NoteInlineFormat.edit(in: text, selection: selection, opening: opening, closing: closing) else { return nil }
    return (edit.range, edit.replacement, edit.selection)
}

func noteInlineCodeEdit(in text: NSString, selection: NSRange)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    guard selection.location <= text.length, selection.length <= text.length - selection.location else { return nil }
    let selected = text.substring(with: selection)
    guard selected.rangeOfCharacter(from: .newlines) == nil else { return nil }
    let line = text.lineRange(for: NSRange(location: selection.location, length: 0))
    let source = text.substring(with: line)
    for span in MarkdownLiveSpans.spans(source) {
        guard case .code = span.kind else { continue }
        let body = NSRange(location: line.location + span.range.location, length: span.range.length)
        guard body == selection else {
            if NSIntersectionRange(body, selection).length > 0 || NSLocationInRange(selection.location, body) { return nil }
            continue
        }
        var start = body.location
        while start > line.location, text.character(at: start - 1) == 96 { start -= 1 }
        let delimiterLength = body.location - start
        guard delimiterLength > 0, NSMaxRange(body) + delimiterLength <= NSMaxRange(line) else { return nil }
        let delimiter = String(repeating: "`", count: delimiterLength)
        guard text.substring(with: NSRange(location: NSMaxRange(body), length: delimiterLength)) == delimiter else { return nil }
        let inner = selected.hasPrefix(" ") && selected.hasSuffix(" ") ? String(selected.dropFirst().dropLast()) : selected
        let content = inner.hasPrefix("`") || inner.hasSuffix("`") ? inner : selected
        return (NSRange(location: start, length: body.length + 2 * delimiterLength),
                content, NSRange(location: start, length: content.utf16.count))
    }
    // Adjacent backticks need padding to keep the opening and closing runs distinct.
    let ticks = try! NSRegularExpression(pattern: "`+")
    let length = ticks.matches(in: selected, range: NSRange(location: 0, length: selection.length)).map(\.range.length).max() ?? 0
    let delimiter = String(repeating: "`", count: length + 1)
    let pad = selected.hasPrefix("`") || selected.hasSuffix("`") ? " " : ""
    return (selection, delimiter + pad + selected + pad + delimiter,
            NSRange(location: selection.location + delimiter.utf16.count, length: selection.length + 2 * pad.utf16.count))
}

func noteHighlightEdit(in text: NSString, selection: NSRange, color: String?)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    let action = color.map(NoteInlineFormat.HighlightAction.color) ?? .toggle
    guard let edit = NoteInlineFormat.highlightEdit(in: text, selection: selection, action: action) else { return nil }
    return (edit.range, edit.replacement, edit.selection)
}

func noteRemoveHighlightEdit(in text: NSString, selection: NSRange)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    guard let edit = NoteInlineFormat.highlightEdit(in: text, selection: selection, action: .remove) else { return nil }
    return (edit.range, edit.replacement, edit.selection)
}

func noteHeadingEdit(in text: NSString, selection: NSRange, level: Int)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    guard (0...3).contains(level), NoteInlineFormat.allowsParagraphStyle(in: text, selection: selection) else { return nil }
    // A selection ending at the start of the next line does not include that line.
    let covered = NSRange(location: selection.location, length: max(0, selection.length - 1))
    let range = text.lineRange(for: covered)
    let prefix = level == 0 ? "" : String(repeating: "#", count: level) + " "
    let lines = text.substring(with: range).components(separatedBy: "\n")
    let replacement = lines.map { line in
        if line.isEmpty, lines.count > 1 { return line }
        let body = line.replacingOccurrences(of: #"^#{1,6}(?:[ \t]+|$)"#, with: "", options: .regularExpression)
        return prefix + body
    }.joined(separator: "\n")
    guard replacement != text.substring(with: range) else { return nil }
    if selection.length == 0 {
        let content = replacement.trimmingCharacters(in: .newlines)
        return (range, replacement, NSRange(location: range.location + content.utf16.count, length: 0))
    }
    let length = replacement.utf16.count - (replacement.hasSuffix("\n") ? 1 : 0)
    return (range, replacement, NSRange(location: range.location, length: length))
}

func noteCalloutEdit(in text: NSString, selection: NSRange, kind: NoteCalloutKind)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    guard NoteInlineFormat.allowsParagraphStyle(in: text, selection: selection) else { return nil }
    guard selection.location <= text.length,
          selection.length <= text.length - selection.location else { return nil }
    let covered = NSRange(location: selection.location, length: max(0, selection.length - 1))
    var start = 0, end = 0, contentEnd = 0
    text.getLineStart(&start, end: &end, contentsEnd: &contentEnd, for: covered)
    let range = NSRange(location: start, length: contentEnd - start)
    let lines = text.substring(with: range).replacingOccurrences(of: "\r\n", with: "\n")
        .components(separatedBy: "\n")
    let header = "> [!\(kind.rawValue.uppercased())]\n"
    let body = lines.map { "> " + $0 }.joined(separator: "\n")

    // Keep the new block separate from neighboring paragraphs and quotes.
    let leading = start > 0 ? "\n" : ""
    let trailing = end < text.length ? "\n" : ""
    let replacement = leading + header + body + trailing
    let bodyStart = start + leading.utf16.count + header.utf16.count
    let cursor = selection.length == 0
        ? NSRange(location: bodyStart + body.utf16.count, length: 0)
        : NSRange(location: bodyStart, length: body.utf16.count)
    return (range, replacement, cursor)
}

enum NoteListStyle: CaseIterable {
    case bullet, numbered, checklist

    var title: String {
        switch self {
        case .bullet: "Bullet List"
        case .numbered: "Numbered List"
        case .checklist: "Checklist"
        }
    }

    var symbol: String {
        switch self {
        case .bullet: "list.bullet"
        case .numbered: "list.number"
        case .checklist: "checklist"
        }
    }

    var markerPattern: String {
        switch self {
        case .bullet: #"^[-+*] (?!\[[ xX]\] )"#
        case .numbered: #"^\d+[.)] "#
        case .checklist: #"^[-+*] \[([ xX])\] "#
        }
    }
}

func noteListEdit(in text: NSString, selection: NSRange, style: NoteListStyle)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    guard NoteInlineFormat.allowsParagraphStyle(in: text, selection: selection) else { return nil }
    let range = text.lineRange(for: NSRange(location: selection.location, length: max(0, selection.length - 1)))
    let original = text.substring(with: range)
    let lines = original.components(separatedBy: "\n")
    let bodies = lines.map { String($0.drop(while: { $0 == " " || $0 == "\t" })) }
    let populated = bodies.filter { !$0.isEmpty }
    let remove = !populated.isEmpty && populated.allSatisfy {
        $0.range(of: style.markerPattern, options: .regularExpression) != nil
    }
    let marker = #"^(?:[-+*] \[[ xX]\] |[-+*] |\d+[.)] )"#
    var number = 0
    let replacement = zip(lines, bodies).map { line, body in
        if body.isEmpty, lines.count > 1 { return line }
        let indent = line.prefix(line.count - body.count)
        let content = body.replacingOccurrences(of: marker, with: "", options: .regularExpression)
        number += 1
        let prefix: String
        switch style {
        case .bullet: prefix = "- "
        case .numbered: prefix = "\(number). "
        case .checklist: prefix = body.range(of: #"^[-+*] \[[xX]\] "#, options: .regularExpression) == nil ? "- [ ] " : "- [x] "
        }
        return indent + (remove ? "" : prefix) + content
    }.joined(separator: "\n")
    guard replacement != original else { return nil }
    let length = replacement.utf16.count - (replacement.hasSuffix("\n") ? 1 : 0)
    let resultSelection = selection.length == 0
        ? NSRange(location: range.location + length, length: 0)
        : NSRange(location: range.location, length: length)
    return (range, replacement, resultSelection)
}

/// Insert the same two-column Markdown block used by the legacy editor.
func noteTableInsertion(in text: NSString, selection: NSRange)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    guard NoteInlineFormat.allowsParagraphStyle(in: text, selection: selection) else { return nil }
    var lineStart = 0
    var contentsEnd = 0
    text.getLineStart(&lineStart, end: nil, contentsEnd: &contentsEnd,
                      for: NSRange(location: NSMaxRange(selection), length: 0))
    let line = text.substring(with: NSRange(location: lineStart, length: contentsEnd - lineStart))
    let emptyLine = line.trimmingCharacters(in: .whitespaces).isEmpty
    let offset = emptyLine ? lineStart : contentsEnd
    let length = emptyLine ? contentsEnd - lineStart : 0
    let newline = text.range(of: "\r\n").location == NSNotFound ? "\n" : "\r\n"
    let prefix: String
    if !emptyLine {
        prefix = newline + newline
    } else if offset == 0 {
        prefix = ""
    } else {
        let previousLine = text.lineRange(for: NSRange(location: offset - 1, length: 0))
        let previous = text.substring(with: previousLine)
        prefix = previous.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : newline
    }
    let suffix = contentsEnd < text.length ? newline : newline + newline
    let table = ["|  |  |", "| --- | --- |", "|  |  |"].joined(separator: newline)
    return (NSRange(location: offset, length: length), prefix + table + suffix,
            NSRange(location: offset + prefix.utf16.count + 2, length: 0))
}

/// Compose trigger removal and formatting into one localized, undoable source edit.
func noteSlashEdit(in text: String, selection: NSRange, completion: NoteSlashCompletion,
                   effect: NoteSlashCommand.Effect, image: String?)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    guard NoteSlashCompletion.detect(in: text, selection: selection) == completion else { return nil }
    let working = NSMutableString(string: text)
    working.deleteCharacters(in: completion.range)
    let caret = NSRange(location: completion.range.location, length: 0)
    let formatting: (range: NSRange, replacement: String, selection: NSRange)?
    switch effect {
    case .text(let markdown, let offset):
        if markdown.isEmpty { return (completion.range, "", caret) }
        var lineStart = 0, lineEnd = 0
        working.getLineStart(&lineStart, end: nil, contentsEnd: &lineEnd, for: caret)
        let before = working.substring(with: NSRange(location: lineStart, length: caret.location - lineStart))
        let leading = before.trimmingCharacters(in: .whitespaces).isEmpty ? "" : "\n\n"
        let trailing = markdown.hasPrefix("> ") || markdown.hasSuffix("\n") || caret.location == lineEnd ? "" : "\n"
        guard let edit = completion.edit(in: text, selection: selection, replacement: leading + markdown + trailing,
                                         caretOffset: leading.utf16.count + offset) else { return nil }
        return (edit.range, edit.replacement, edit.selection)
    case .heading(let level):
        formatting = noteHeadingEdit(in: working, selection: caret, level: level)
            ?? emptyNoteBlock(in: working, caret: caret, marker: String(repeating: "#", count: level) + " ")
    case .list(let style):
        let listStyle: NoteListStyle = style == "numbered" ? .numbered : style == "checklist" ? .checklist : .bullet
        let marker = switch listStyle {
        case .bullet: "- "
        case .numbered: "1. "
        case .checklist: "- [ ] "
        }
        formatting = noteListEdit(in: working, selection: caret, style: listStyle)
            ?? emptyNoteBlock(in: working, caret: caret, marker: marker)
    case .callout(let kind):
        formatting = NoteCalloutKind(rawValue: kind).flatMap { noteCalloutEdit(in: working, selection: caret, kind: $0) }
    case .table:
        formatting = noteTableInsertion(in: working, selection: caret)
    case .image:
        guard let image else { return nil }
        let at = NoteImageInput.insertionPoint(in: working, at: caret.location)
        let block = NoteImageInput.block(image, in: working, at: at)
        formatting = (NSRange(location: at, length: 0), block, NSRange(location: at + block.utf16.count, length: 0))
    }
    guard let formatting else { return nil }

    let start = min(caret.location, formatting.range.location)
    let end = max(caret.location, NSMaxRange(formatting.range))
    let covered = NSRange(location: start, length: end - start)
    let sourceRange = NSRange(location: start, length: covered.length + completion.range.length)
    let range = NSRange(location: formatting.range.location - start, length: formatting.range.length)
    let replacement = (working.substring(with: covered) as NSString).replacingCharacters(in: range, with: formatting.replacement)
    return (sourceRange, replacement, formatting.selection)
}

private func emptyNoteBlock(in source: NSString, caret: NSRange, marker: String)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    // A blank paragraph before another line may be skipped by the toolbar formatters.
    let line = source.lineRange(for: caret)
    guard source.substring(with: line).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
    return (caret, marker, NSRange(location: caret.location + marker.utf16.count, length: 0))
}

func noteTableContext(in text: NSString, selection: NSRange)
    -> (block: [MarkdownLiveSpans.Span], row: Int)? {
    guard selection.location <= text.length, selection.length <= text.length - selection.location else { return nil }
    let selectedLine = text.lineRange(for: selection)
    guard selectedLine.length > 0 else { return nil }
    let spans = MarkdownLiveSpans.spans(text as String)
    let headers = Set(spans.lazy.filter { $0.kind == .tableHeader }.map(\.range.location))
    var block: [MarkdownLiveSpans.Span] = []
    var columns = 0
    for span in spans where span.kind == .tableRow || span.kind == .tableRule {
        let startsTable = headers.contains(span.range.location)
        let cellCount = MarkdownLiveSpans.tableCells(in: text, range: span.range).count
        let fitsTable = span.kind == .tableRow
            ? cellCount > 0 && cellCount <= columns
            : block.count == 1 && cellCount == columns
        if let last = block.last, startsTable || !fitsTable
            || text.lineRange(for: last.range).upperBound != span.range.location {
            if block.contains(where: { $0.range.location == selectedLine.location }) { break }
            block.removeAll(keepingCapacity: true)
        }
        if startsTable { columns = cellCount }
        if startsTable || !block.isEmpty { block.append(span) }
    }
    guard block.count >= 2, block[0].kind == .tableRow, block[1].kind == .tableRule,
          let row = block.firstIndex(where: { $0.kind == .tableRow && $0.range.location == selectedLine.location }) else {
        return nil
    }
    guard selection.upperBound <= block[row].range.upperBound else { return nil }
    return (block, row)
}

/// Keep imported rows' optional outer pipes and indentation during structural edits.
private func noteTableRebuiltRow(in text: NSString, row: MarkdownLiveSpans.TableRow,
                                 cells: [String]) -> String {
    guard let first = row.cells.first, let last = row.cells.last else { return "" }
    let prefix = text.substring(with: NSRange(location: row.range.location, length: first.location - row.range.location))
    let suffix = text.substring(with: NSRange(location: last.upperBound, length: row.range.upperBound - last.upperBound))
    // A blank first cell otherwise becomes indentation and consumes the first separator.
    let openingPipe = !row.hasLeadingPipe && cells.first?.trimmingCharacters(in: .whitespaces).isEmpty == true ? "|" : ""
    // A single-column GFM table needs an outer pipe to remain a table, rather than a setext heading.
    let closingPipe = cells.count == 1 && !row.hasLeadingPipe && !row.hasTrailingPipe && openingPipe.isEmpty ? "|" : ""
    return prefix + openingPipe + cells.joined(separator: "|") + closingPipe + suffix
}

func noteTableRowInsertion(in text: NSString, selection: NSRange)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    guard let (block, row) = noteTableContext(in: text, selection: selection),
          let style = MarkdownLiveSpans.tableRow(in: text, range: block[row].range) else { return nil }
    let columns = MarkdownLiveSpans.tableCells(in: text, range: block[0].range).count
    guard columns > 0 else { return nil }
    let anchor = block[row == 0 ? 1 : row].range
    let rule = block[1].range
    let ruleEnd = text.lineRange(for: rule).upperBound
    let separator = text.substring(with: NSRange(location: rule.upperBound, length: ruleEnd - rule.upperBound))
    let newline = separator.isEmpty ? "\n" : separator
    let insertedRow = noteTableRebuiltRow(in: text, row: style, cells: Array(repeating: "  ", count: columns))
    let rowText = insertedRow as NSString
    guard let first = MarkdownLiveSpans.tableCells(in: rowText, range: NSRange(location: 0, length: rowText.length)).first else { return nil }
    return (NSRange(location: anchor.upperBound, length: 0), newline + insertedRow,
            NSRange(location: anchor.upperBound + newline.utf16.count + noteTableCellCaret(in: rowText, cell: first), length: 0))
}

func noteTableColumnInsertion(in text: NSString, selection: NSRange)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    guard let (block, row) = noteTableContext(in: text, selection: selection),
          let first = block.first, let last = block.last else { return nil }
    let rows = block.compactMap { MarkdownLiveSpans.tableRow(in: text, range: $0.range) }
    guard rows.count == block.count else { return nil }
    let width = rows[0].cells.count
    guard rows[1].cells.count == width,
          rows.allSatisfy({ !$0.cells.isEmpty && $0.cells.count <= width }),
          let column = rows[row].cells.firstIndex(where: {
              $0.location <= selection.location && selection.upperBound <= $0.upperBound
          }) else { return nil }
    var replacement = "", caret = 0
    for index in rows.indices {
        var cells = rows[index].cells.map { text.substring(with: $0) }
        while cells.count <= column { cells.append("  ") }
        cells.insert(index == 1 ? " --- " : "  ", at: column + 1)
        let rebuilt = noteTableRebuiltRow(in: text, row: rows[index], cells: cells)
        if index == row {
            let local = rebuilt as NSString
            let inserted = MarkdownLiveSpans.tableCells(in: local, range: NSRange(location: 0, length: local.length))[column + 1]
            caret = first.range.location + replacement.utf16.count + noteTableCellCaret(in: local, cell: inserted)
        }
        replacement += rebuilt
        if index + 1 < rows.count {
            replacement += text.substring(with: NSRange(location: block[index].range.upperBound,
                length: block[index + 1].range.location - block[index].range.upperBound))
        }
    }
    return (NSRange(location: first.range.location, length: last.range.upperBound - first.range.location),
            replacement, NSRange(location: caret, length: 0))
}

func noteWholeTableDeletion(in text: NSString, selection: NSRange)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    guard let (block, _) = noteTableContext(in: text, selection: selection),
          let first = block.first, let last = block.last,
          block.dropFirst(2).allSatisfy({ $0.kind == .tableRow }) else { return nil }
    let width = MarkdownLiveSpans.tableCells(in: text, range: first.range).count
    guard width > 0, MarkdownLiveSpans.tableCells(in: text, range: block[1].range).count == width else { return nil }
    let start = first.range.location
    let end = text.lineRange(for: last.range).upperBound
    let range = NSRange(location: start, length: end - start)
    return (range, "", NSRange(location: start, length: 0))
}

func noteTableDeletion(in text: NSString, selection: NSRange, columnOnly: Bool)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    guard let (block, row) = noteTableContext(in: text, selection: selection),
          let first = block.first, let last = block.last else { return nil }
    let rows = block.map { MarkdownLiveSpans.tableCells(in: text, range: $0.range) }
    guard let column = rows[row].firstIndex(where: {
        $0.location <= selection.location && selection.upperBound <= $0.upperBound
    }) else { return nil }

    if !columnOnly {
        guard row > 1 else { return nil }
        let range = text.lineRange(for: block[row].range)
        let previous = rows[row == 2 ? 0 : row - 1]
        guard !previous.isEmpty else { return nil }
        let cell = previous[min(column, previous.count - 1)]
        return (range, "", NSRange(location: noteTableCellCaret(in: text, cell: cell), length: 0))
    }

    let width = rows[0].count
    guard width > 1, rows[1].count == width,
          rows.allSatisfy({ !$0.isEmpty && $0.count <= width }) else { return nil }
    var replacement = "", caret = 0
    for index in rows.indices {
        guard let sourceRow = MarkdownLiveSpans.tableRow(in: text, range: block[index].range) else { return nil }
        var cells = rows[index].map { text.substring(with: $0) }
        if cells.indices.contains(column) {
            if cells.count == 1 { cells[0] = "  " }
            else { cells.remove(at: column) }
        }
        let rebuilt = noteTableRebuiltRow(in: text, row: sourceRow, cells: cells)
        if index == row {
            let local = rebuilt as NSString
            let targets = MarkdownLiveSpans.tableCells(in: local, range: NSRange(location: 0, length: local.length))
            guard !targets.isEmpty else { return nil }
            caret = first.range.location + replacement.utf16.count
                + noteTableCellCaret(in: local, cell: targets[min(column, targets.count - 1)])
        }
        replacement += rebuilt
        if index + 1 < rows.count {
            replacement += text.substring(with: NSRange(location: block[index].range.upperBound,
                length: block[index + 1].range.location - block[index].range.upperBound))
        }
    }
    return (NSRange(location: first.range.location, length: last.range.upperBound - first.range.location),
            replacement, NSRange(location: caret, length: 0))
}

/// Navigate the cells of the pipe tables written by the Electron and native editors.
func noteTableCellDestination(in text: NSString, selection: NSRange, backwards: Bool) -> NSRange? {
    guard let (block, row) = noteTableContext(in: text, selection: selection) else { return nil }
    let current = MarkdownLiveSpans.tableCells(in: text, range: block[row].range)
    guard let column = current.firstIndex(where: {
        $0.location <= selection.location && selection.upperBound <= $0.upperBound
    }) else { return nil }

    let nextColumn = column + (backwards ? -1 : 1)
    let target: NSRange
    if current.indices.contains(nextColumn) {
        target = current[nextColumn]
    } else {
        let nextRow = backwards ? (row == 2 ? 0 : row - 1) : (row == 0 ? 2 : row + 1)
        guard block.indices.contains(nextRow), block[nextRow].kind == .tableRow else { return nil }
        let nextCells = MarkdownLiveSpans.tableCells(in: text, range: block[nextRow].range)
        guard let cell = backwards ? nextCells.last : nextCells.first else { return nil }
        target = cell
    }
    return NSRange(location: noteTableCellCaret(in: text, cell: target), length: 0)
}

private func noteTableCellCaret(in text: NSString, cell: NSRange) -> Int {
    var caret = cell.location
    while caret < cell.upperBound {
        let character = text.character(at: caret)
        guard character == 9 || character == 32 else { break }
        caret += 1
    }
    if caret == cell.upperBound, caret > cell.location { caret -= 1 }
    return caret
}

/// A link on the visible checkbox routes activation through the native text editor.
enum NoteTaskLink {
    static let scheme = "berean-note-task"

    static func url(for marker: NSRange) -> URL {
        URL(string: "\(scheme):\(marker.location)")!
    }

    static func edit(for url: URL, in text: NSString) -> (range: NSRange, replacement: String)? {
        guard url.scheme == scheme, let location = Int(url.absoluteString.dropFirst(scheme.count + 1)),
              location >= 0, text.length >= 3, location <= text.length - 3 else { return nil }
        let marker = text.substring(with: NSRange(location: location, length: 3))
        switch marker {
        case "[ ]": return (NSRange(location: location + 1, length: 1), "x")
        case "[x]", "[X]": return (NSRange(location: location + 1, length: 1), " ")
        default: return nil
        }
    }
}

/// Return continues a Markdown list item or quote, and removes one level on an empty line.
func noteBlockReturnEdit(in text: NSString, selection: NSRange)
    -> (range: NSRange, replacement: String, selection: NSRange)? {
    guard selection.length == 0, selection.location <= text.length else { return nil }
    var start = 0, end = 0, contentEnd = 0
    text.getLineStart(&start, end: &end, contentsEnd: &contentEnd, for: selection)
    guard selection.location == contentEnd else { return nil }
    let line = text.substring(with: NSRange(location: start, length: contentEnd - start))
    let quoteRange = line.range(of: #"^(?:[ \t]*> ?)+"#, options: .regularExpression)
    let quote = quoteRange.map { String(line[$0]) } ?? ""
    let afterQuote = line.dropFirst(quote.count)
    let indent = String(afterQuote.prefix { $0 == " " || $0 == "\t" })
    let body = String(afterQuote.dropFirst(indent.count))
    let pattern = #"^(?:[-+*] \[[ xX]\] |[-+*] |[0-9]+[.)] )"#
    guard let markerRange = body.range(of: pattern, options: .regularExpression) else {
        guard let lastMarker = quote.lastIndex(of: ">") else { return nil }
        if body.allSatisfy(\.isWhitespace) {
            let outer = String(quote[..<lastMarker])
            // An empty line separates the following paragraph from a top-level quote.
            let replacement = outer.contains(">") ? outer : "\n"
            return (NSRange(location: start, length: contentEnd - start), replacement,
                    NSRange(location: start + replacement.utf16.count, length: 0))
        }
        let replacement = "\n" + quote
        return (selection, replacement, NSRange(location: contentEnd + replacement.utf16.count, length: 0))
    }
    let marker = String(body[markerRange])
    let remainder = body[markerRange.upperBound...]
    if remainder.allSatisfy(\.isWhitespace) {
        return (NSRange(location: start, length: contentEnd - start), quote,
                NSRange(location: start + quote.utf16.count, length: 0))
    }
    let next: String
    if marker.contains("[") {
        next = String(marker.prefix(2)) + "[ ] "
    } else if let number = Int(String(marker.dropLast(2))), number < Int.max {
        next = String(number + 1) + marker.suffix(2)
    } else {
        next = marker
    }
    let replacement = "\n" + quote + indent + next
    return (selection, replacement, NSRange(location: contentEnd + replacement.utf16.count, length: 0))
}

/// Presents the system print preview for the same Markdown structure used by Notes previews.
@MainActor func printNote(title: String, body: String, scriptureBlocks: [NoteScriptureBlock] = [], preface: String? = nil) {
    let markup = NotePrintMarkup.document(title: title, body: body, scriptureBlocks: scriptureBlocks, preface: preface)
    printMarkup(title: title, markup: markup, fallback: ([preface, body].compactMap { $0 }).joined(separator: "\n\n"))
}

/// Prints a prepared HTML document (notes, idiom reference book) through the platform print panel.
@MainActor func printMarkup(title: String, markup rawMarkup: String, fallback body: String = "") {
    // Print & Export settings (original keys): font, title and colour in the HTML, page on the print info.
    let prefs = PrintPreferences.current
    let markup = prefs.apply(to: rawMarkup, title: title)
    let margins = prefs.marginPoints
    #if os(macOS)
    let originWindow = NSApp.keyWindow
    #endif
    // Let the originating menu dismiss before the system presents its print panel.
    DispatchQueue.main.async {
        #if os(macOS)
        guard NSApp.keyWindow === originWindow, originWindow?.attachedSheet == nil else { return }
        let printInfo = NSPrintInfo.shared.copy() as? NSPrintInfo ?? NSPrintInfo.shared
        printInfo.isVerticallyCentered = false
        printInfo.paperSize = prefs.paperPoints
        printInfo.topMargin = margins.top; printInfo.rightMargin = margins.right
        printInfo.bottomMargin = margins.bottom; printInfo.leftMargin = margins.left
        let width = max(1, printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin)
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 1))
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.lineFragmentPadding = 0
        let formatted = try? NSAttributedString(data: Data(markup.utf8), options: [
            .documentType: NSAttributedString.DocumentType.html,
            .characterEncoding: String.Encoding.utf8.rawValue
        ], documentAttributes: nil)
        if let formatted { view.textStorage?.setAttributedString(formatted) }
        else { view.string = ([title, body].filter { !$0.isEmpty }).joined(separator: "\n\n") }
        if let container = view.textContainer, let layout = view.layoutManager {
            container.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
            layout.ensureLayout(for: container)
            let height = ceil(layout.usedRect(for: container).maxY + 2 * view.textContainerInset.height)
            view.setFrameSize(NSSize(width: width, height: max(1, height)))
        }
        let op = NSPrintOperation(view: view, printInfo: printInfo)
        op.jobTitle = title.isEmpty ? "Note" : title
        guard NSApp.keyWindow === originWindow, originWindow?.attachedSheet == nil else { return }
        if let window = originWindow {
            op.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            op.run()
        }
        #else
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.jobName = title.isEmpty ? "Note" : title
        info.outputType = .general
        controller.printInfo = info
        let formatter = UIMarkupTextPrintFormatter(markupText: markup)
        formatter.perPageContentInsets = UIEdgeInsets(top: margins.top, left: margins.left, bottom: margins.bottom, right: margins.right)
        controller.printFormatter = formatter
        controller.present(animated: true)
        #endif
    }
}

#if os(macOS)
struct FocusedNotePrintCommand: Equatable {
    let editorToken: UUID
    let noteID: String
    let title: String
    let body: String
    let scriptureBlocks: [NoteScriptureBlock]
    let preface: String?
    let run: @MainActor () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.editorToken == rhs.editorToken && lhs.noteID == rhs.noteID
            && lhs.title == rhs.title && lhs.body == rhs.body && lhs.scriptureBlocks == rhs.scriptureBlocks && lhs.preface == rhs.preface
    }
}

private struct PrintFocusedNoteKey: FocusedValueKey { typealias Value = FocusedNotePrintCommand }

extension FocusedValues {
    var printFocusedNote: FocusedNotePrintCommand? {
        get { self[PrintFocusedNoteKey.self] }
        set { self[PrintFocusedNoteKey.self] = newValue }
    }
}
#endif

/// Keep alert binding inference outside the large rich-editor view expression.
private struct NoteSaveFailureAlert: ViewModifier {
    @Binding var message: String?
    private var presented: Binding<Bool> {
        Binding(get: { message != nil }, set: { if !$0 { message = nil } })
    }
    func body(content: Content) -> some View {
        content.alert("Couldn’t Save Note", isPresented: presented) {
            Button("OK", role: .cancel) { message = nil }
        } message: {
            Text(message ?? "Your edits are still in this editor. Try again before leaving.")
        }
    }
}

private struct NoteLinkIssue: Identifiable {
    let id = UUID()
    let message: String
}

/// Feedback stays with a verse sheet. A modal alert would interrupt typing
/// and a scene-level notice would wait for this sheet to be dismissed.
private struct NoteLinkNotice: ViewModifier {
    @Binding var issue: NoteLinkIssue?

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let current = issue {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.circle").accessibilityHidden(true)
                    Text(current.message).font(.callout).lineLimit(4)
                    Button { issue = nil } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary).frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss")
                }
                .padding(.leading, 14).padding(.vertical, 4)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
                .padding(.horizontal, 12).padding(.top, 4)
                .task(id: current.id) {
                    AccessibilityNotification.Announcement(current.message).post()
                    try? await Task.sleep(for: .seconds(6))
                    guard !Task.isCancelled, issue?.id == current.id else { return }
                    issue = nil
                }
            }
        }
    }
}

/// One note with a native rich editor and version history.
struct NoteDetailView: View {
    @Environment(\.isSecondaryStudyPane) private var readingPane
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let noteId: String
    let sourceTabID: String
    var stickyOnTop: Binding<Bool>? = nil
    var performDestination: ((@escaping () -> Void) -> Void)?
    /// The Scripture-owned sheet supplies its return route. Keep the save gate
    /// inside the editor, where the current native draft and baseline live.
    var returnFromSheet: (() -> Void)? = nil
    var sheetReturnTitle: String = "Verse Notes"
    #if os(iOS)
    var verseNoteOrigin: VerseNoteVisit?
    #endif
    @State private var note: Note?
    @State private var title = ""
    @State private var formatRequest: NoteFormatRequest?
    @State private var editingTable = false
    @State private var content = ""
    @State private var idiomFields: NoteIdiomFields?
    @State private var noteSaveError: String?
    @State private var saveTask: Task<Void, Never>?
    @State private var sheetSaveError: String?
    @State private var sheetLinkIssue: NoteLinkIssue?
    @State private var snapshotTask: Task<Void, Never>?
    /// Content of the last version snapshot (or as opened) — a snapshot is only taken after edits.
    @State private var lastSnapshot: String?
    @State private var loadedId: String?
    @State private var editorToken = UUID()
    @State private var draftID = UUID()
    @State private var mountedNoteId: String?
    @State private var editorPosition: NoteEditorPositions.Anchor?
    @State private var showingHistory = false
    #if os(macOS)
    @State private var shareRequest: NativeShareRequest?
    @State private var writing = MacWritingWorkspace()
    #endif
    @State private var confirmingTrash = false
    @State private var trashNoteId: String?
    @State private var choosingNoteIcon = false
    @State private var iconNoteId: String?
    @State private var noteIconInput = ""
    @State private var insertingReference = false
    @State private var insertingLink = false
    @State private var linkInput = ""
    @State private var linkSelection: NSRange?
    @State private var wikiLinkQuery: NoteWikiLinkCompletion?
    @State private var dismissedWikiLinkQuery: NoteWikiLinkCompletion?
    @State private var wikiLinkTargets: [NoteWikiLinkTarget] = []
    @State private var wikiLinkSelection = 0
    @State private var wikiLinkAnchor = CGRect.zero
    @State private var wikiLinkPreview: Note?
    @State private var referenceCompletion: NoteReferenceCompletion?
    @State private var slashCompletion: NoteSlashCompletion?
    @State private var dismissedSlashCompletion: NoteSlashCompletion?
    @State private var slashSelection = 0
    @State private var dismissedReferenceCompletion: NoteReferenceCompletion?
    private struct PreparedReference {
        let completion: NoteReferenceCompletion
        let label: String
        let replacement: String
    }
    @State private var preparedReference: PreparedReference?
    @State private var scriptureBlocks: [NoteScriptureBlock] = []
    @State private var verifiedScriptureInput: ScriptureBlockInput?
    @State private var scriptureRatios: [ScriptureRatioKey: Double] = [:]
    private struct ScriptureRatioKey: Hashable {
        let block: String
        let text: String
        let hermas: String
        let replacer: String
    }
    private struct ScriptureBlockInput: Equatable, Sendable {
        let noteID: String
        let content: String
        let textID: String
        let defaultText: String
        let hermas: HermasText
        let replacer: Bool
        let replacerKey: String
        let enabled: Bool
        let threshold: Double
        let catalogCount: Int

        func matchesContext(_ other: Self) -> Bool {
            noteID == other.noteID && textID == other.textID && defaultText == other.defaultText
                && hermas == other.hermas && replacer == other.replacer && replacerKey == other.replacerKey && enabled == other.enabled
                && threshold == other.threshold && catalogCount == other.catalogCount
        }
    }
    private var scriptureBlockInput: ScriptureBlockInput {
        .init(noteID: noteId, content: content, textID: note?.textId ?? app.defaultText,
              defaultText: app.defaultText,
              hermas: HermasText(rawValue: note?.textId ?? "") ?? app.hermasEdition,
              replacer: app.wordReplacerEnabled, replacerKey: app.wordReplacerKey,
              enabled: app.noteScriptureBlock, threshold: app.noteScriptureBlockThreshold,
              catalogCount: app.bookCatalog.count)
    }
    private var visibleScriptureBlocks: [NoteScriptureBlock] {
        guard app.noteScriptureBlock,
              verifiedScriptureInput?.matchesContext(scriptureBlockInput) == true else { return [] }
        return scriptureBlocks
    }
    @FocusState private var focus: Field?
    enum Field { case title, body }

    private var editableTitle: some View {
        let display = noteTitleDisplay(title, editing: focus == .title)
        let font: Font = stickyOnTop == nil ? .largeTitle.bold() : .title2.bold()
        // Keep one native field mounted. The label is inert, so a single
        // click or tap still enters the original title, with undo and keyboard
        // focus intact. Never put a display string into the draft.
        return ZStack(alignment: .topLeading) {
            TextField("Untitled", text: Binding(get: { title }, set: { value in
                // Wrap visually, while keeping the existing single-line title format.
                title = value.split(whereSeparator: \.isNewline).joined(separator: " ")
            }), axis: .vertical)
                .font(font).textFieldStyle(.plain)
                .lineLimit(1...5)
                .focused($focus, equals: .title)
                .submitLabel(.next)
                .onSubmit { focus = .body }
                .onKeyPress(.return) { focus = .body; return .handled }
                .onChange(of: Data(title.utf8)) { scheduleSave() }
                .foregroundStyle(display == nil ? Color.primary : Color.clear)
                .accessibilityValue(Text(display ?? AttributedString()), isEnabled: display != nil)
            if let display {
                Text(display)
                    .font(font)
                    .lineLimit(5)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    private func dailyHeader(_ note: Note) -> String? {
        guard note.type == "daily" || note.type == "journal", let key = NotesService.dailyDateKey(note.title) else { return nil }
        return NotesService.dailyDisplayTitle(key)
    }

    var body: some View {
        Group {
            if let note, note.deletedAt == nil {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        if let icon = note.icon { Text(icon).font(.largeTitle).accessibilityHidden(true) }
                        if let daily = dailyHeader(note) {
                            // A daily note's stored title ("Daily — 2026-11-14") is its calendar key; show the date
                            // instead and keep it read-only so renaming can't detach the note from its day.
                            Text(daily).font(stickyOnTop == nil ? .largeTitle.bold() : .title2.bold()).textSelection(.enabled)
                                .accessibilityAddTraits(.isHeader)
                        } else if readingPane {
                            Text(notePreviewTitle(title))
                                .font(.largeTitle.bold())
                                .lineLimit(5)
                                .accessibilityAddTraits(.isHeader)
                        } else {
                            editableTitle
                        }
                    }
                    if let noteSaveError {
                        NoteDraftSaveNotice(message: noteSaveError, onRetry: { saveNow() })
                    }
                    if note.type == "idiom" {
                        IdiomHeader(noteID: note.id, fields: idiomBinding(for: note),
                                    saveError: noteSaveError, onRetry: { saveNow() })
                            .id(draftID)
                    }
                    if let ref = note.verseRef {
                        let attachments = ref.split(separator: ",").compactMap { part -> ResolvedPassage? in
                            guard let link = Reference.parseNoteAttachment(String(part)) else { return nil }
                            return ResolvedPassage(textId: note.textId, bookId: link.bookId, chapter: link.chapter,
                                                   verse: link.verse, endVerse: link.endVerse)
                        }
                        if let passage = attachments.first, attachments.count == 1 {
                            Button { followAttachment(passage) } label: {
                                Label(verseLabel(ref, note.textId), systemImage: "book")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Color.accentColor)
                                    .padding(.vertical, 6)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.interactivePlain)
                            .accessibilityLabel("Open \(verseLabel(ref, note.textId)) in Scripture")
                            .help("Open in Scripture")
                        } else if !attachments.isEmpty {
                            Menu {
                                ForEach(attachments.indices, id: \.self) { index in
                                    let passage = attachments[index]
                                    Button(passage.label, systemImage: "book") { followAttachment(passage) }
                                }
                            } label: {
                                Label("Scripture Attachments", systemImage: "book")
                            }
                        }
                    }
                    noteEditor
                        .id(note.id)
                        .overlay(alignment: .topLeading) { wikiLinkSuggestions }
                        .overlay(alignment: .topLeading) { referenceSuggestion }
                        .overlay(alignment: .topLeading) { slashSuggestions }
                        .task(id: referenceCompletion) { await prepareReference() }
                        .task(id: scriptureBlockInput) { await prepareScriptureBlocks(scriptureBlockInput) }
                }
                .onChange(of: Data(content.utf8)) { scheduleSave(); scheduleSnapshot() }
                .frame(maxWidth: 720, alignment: .leading)
                .padding(.horizontal, stickyOnTop == nil ? 20 : 16)
                .padding(.top, stickyOnTop == nil ? 20 : 44)
                .frame(maxWidth: .infinity)
                #if os(macOS)
                .overlay(alignment: .topTrailing) {
                    if let stickyOnTop {
                        stickyControls(note, stickyOnTop)
                            .padding(.trailing, 9).padding(.top, 5)
                    }
                }
                .ignoresSafeArea(.container, edges: stickyOnTop == nil ? [] : .top)
                #endif
            } else if let note, note.deletedAt != nil {
                ContentUnavailableView {
                    Label("Note in Trash", systemImage: "trash")
                } description: {
                    Text("Restore this note to edit it again.")
                } actions: {
                    Button("Restore Note") { restoreFromTrash(note) }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("note-editor-restore-trash")
                }
            } else {
                ContentUnavailableView("Note not found", systemImage: "note.text")
            }
        }
        #if os(macOS)
        .focusedSceneValue(\.printFocusedNote, focusedNotePrintCommand)
        .modifier(MacWritingLayout(writing: writing, available: canUseWritingPane, preferredText: note?.textId) { value, block in
            guard canUseWritingPane, writing.flow.visible,
                  writing.insert(value, block: block, in: content, noteID: noteId) else { return false }
            focus = .body
            return true
        })
        #endif
        .navigationTitle(note.flatMap(dailyHeader) ?? noteNavigationTitle(title))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(returnFromSheet != nil)
        #endif
        .toolbar { if stickyOnTop == nil && ownsEditorCommands { noteToolbar } }
        .alert("Custom Note Icon", isPresented: $choosingNoteIcon) {
            TextField("Emoji", text: $noteIconInput)
            Button("Set Icon") {
                if let customNoteIcon, let iconNoteId { setNoteIcon(customNoteIcon, for: iconNoteId) }
            }
            .disabled(customNoteIcon == nil)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter one emoji.")
        }
        .alert("Move Note to Trash?", isPresented: $confirmingTrash) {
            Button("Move to Trash", role: .destructive) {
                if let trashNoteId { moveToTrash(trashNoteId) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can restore this note from Trash.")
        }
        .alert("Insert Link", isPresented: $insertingLink) {
            TextField("https://example.com", text: $linkInput)
                #if os(iOS)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                #endif
            Button("Insert") {
                if let destination = noteLinkDestination {
                    formatRequest = NoteFormatRequest(action: .link(destination, selection: linkSelection))
                }
            }
            .disabled(noteLinkDestination == nil)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter a web address.")
        }
        .sheet(isPresented: $insertingReference) {
            NavigationStack {
                PassagePicker(textId: app.defaultText, currentBook: "", currentChapter: 0, onPick: { passage in
                    // The reference is plain text: the editor's reference detection links it, as in the original.
                    let text = passage.label + (passage.textId == "lxx" ? " LXX" : "")
                    formatRequest = NoteFormatRequest(action: .inline(text, ""))
                    insertingReference = false
                }, compact: true)
                .navigationTitle("Insert Reference")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { insertingReference = false } } }
            }
            #if os(macOS)
            .frame(minWidth: 800, minHeight: 540)
            #endif
        }
        .sheet(isPresented: $showingHistory) {
            NoteVersionHistoryView(noteId: noteId, currentTitle: title, currentContent: content) { restored in
                content = restored; lastSnapshot = restored; reload()
            }
        }
        .onAppear { mountEditor() }
        .task(id: noteId) { await prepareNote() }
        .onChange(of: app.noteStrongsBlockSuggest) { invalidateDisabledReferenceSuggestion() }
        .onChange(of: app.noteVerseBlockSuggest) { invalidateDisabledReferenceSuggestion() }
        // Reflect changes made elsewhere (import, version restore, another window) unless this view has unsaved edits.
        .onChange(of: app.notesRevision) { refreshAfterExternalChange() }
        .onChange(of: scenePhase) { _, phase in
            // A suspended scene may never get to finish the editor's debounce task.
            if phase == .background { saveNow() }
        }
        .modifier(NoteSaveFailureAlert(message: $sheetSaveError))
        .modifier(NoteLinkNotice(issue: $sheetLinkIssue))
        .onDisappear { leaveEditor() }
    }

    @ToolbarContentBuilder private var noteToolbar: some ToolbarContent {
            #if os(iOS)
            if let returnFromSheet {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        guard saveDraftBeforeNavigation() else { return }
                        returnFromSheet()
                    } label: {
                        Label(sheetReturnTitle, systemImage: "chevron.backward")
                    }
                    .accessibilityLabel("Back to \(sheetReturnTitle)")
                }
            }
            #endif
            ToolbarItemGroup {
                if let performDestination {
                    Button("Open in Notes", systemImage: "arrow.up.right.square") {
                        guard saveDraftBeforeNavigation() else { return }
                        performDestination { app.openNote(noteId) }
                    }
                    .disabled(!ownsLoadedNote)
                } else {
                    Button {
                        guard saveDraftBeforeNavigation() else { return }
                        app.returnToNotesList()
                    } label: { Label(app.notesListReturnTitle, systemImage: "chevron.backward") }
                    .help("Back to \(app.notesListReturnTitle)")
                }
            }
            #if os(macOS)
            if canUseWritingPane {
                ToolbarItem {
                    Button {
                        if writing.flow.visible { writing.flow.close() } else { writing.flow.show() }
                    } label: {
                        Label(writing.flow.visible ? "Close Sources" : "Write with Sources",
                              systemImage: writing.flow.enabled ? "book.pages.fill" : "book.pages")
                    }
                    .help(writing.flow.visible ? "Close Sources" : "Read passages and Strong’s entries beside this note")
                    .contextMenu {
                        if writing.flow.enabled {
                            Button("Stop Following Note Links") { writing.flow.close() }
                        }
                    }
                }
            }
            if #available(macOS 26.0, *) { ToolbarSpacer(.fixed) }
            #endif
            if let note, note.deletedAt == nil {
                ToolbarItemGroup {
                    Menu {
                        Section("Paragraph") {
                            Button("Body") { formatRequest = NoteFormatRequest(action: .heading(0)) }
                                .keyboardShortcut("0", modifiers: [.command, .option])
                                .disabled(editingTable)
                            ForEach(1...3, id: \.self) { level in
                                Button("Heading \(level)") { formatRequest = NoteFormatRequest(action: .heading(level)) }
                                    .keyboardShortcut(KeyEquivalent(Character(String(level))), modifiers: [.command, .option])
                                    .disabled(editingTable)
                            }
                        }
                        Section("Lists") {
                            ForEach(NoteListStyle.allCases, id: \.self) { style in
                                Button(style.title, systemImage: style.symbol) {
                                    formatRequest = NoteFormatRequest(action: .list(style))
                                }
                                .disabled(editingTable)
                            }
                        }
                        tableMenu
                        formatButton("Bold", symbol: "bold", prefix: "**", suffix: "**")
                            .keyboardShortcut("b", modifiers: .command)
                        formatButton("Italic", symbol: "italic", prefix: "*", suffix: "*")
                            .keyboardShortcut("i", modifiers: .command)
                        formatButton("Underline", symbol: "underline", prefix: "<u>", suffix: "</u>")
                            .keyboardShortcut("u", modifiers: .command)
                        formatButton("Strikethrough", symbol: "strikethrough", prefix: "~~", suffix: "~~")
                            .keyboardShortcut("x", modifiers: [.command, .shift])
                        Button("Inline Code", systemImage: "chevron.left.forwardslash.chevron.right") {
                            formatRequest = NoteFormatRequest(action: .inlineCode)
                        }
                        Menu("Highlight", systemImage: "highlighter") {
                            Button("Default", systemImage: "highlighter") {
                                formatRequest = NoteFormatRequest(action: .highlight(nil))
                            }
                            .keyboardShortcut("h", modifiers: [.command, .shift])
                            ForEach(highlightColors + ["orange"], id: \.self) { color in
                                Button {
                                    formatRequest = NoteFormatRequest(action: .highlight(color))
                                } label: {
                                    Label {
                                        Text(color.capitalized)
                                    } icon: {
                                        Image(systemName: "circle.fill").foregroundStyle(Color.highlight(color))
                                    }
                                }
                            }
                            Divider()
                            Button("Remove Highlight", systemImage: "eraser") {
                                formatRequest = NoteFormatRequest(action: .removeHighlight)
                            }
                        }
                    } label: {
                        Label("Format", systemImage: "textformat")
                    }
                    .menuIndicator(.hidden)
                    .help("Format selected note text")
                    .popoverTip(NoteFormatTip())
                    .simultaneousGesture(TapGesture().onEnded { NoteFormatTip().invalidate(reason: .actionPerformed) })
                    #if os(macOS)
                    Button("Checklist", systemImage: "checklist") {
                        formatRequest = NoteFormatRequest(action: .list(.checklist))
                    }
                    .labelStyle(.iconOnly).help("Make a checklist")
                    .disabled(editingTable)
                    tableMenu
                        .labelStyle(.iconOnly)
                        .help(editingTable ? "Edit table rows and columns" : "Insert a table")
                    #endif
                    Menu {
                        Button("Scripture Reference…", systemImage: "book") { insertingReference = true }
                        Button("Link…", systemImage: "link") {
                            showLinkPrompt()
                        }
                        Section {
                            Menu("Heading", systemImage: "textformat.size") {
                                ForEach(1...3, id: \.self) { level in
                                    Button("Heading \(level)") { formatRequest = NoteFormatRequest(action: .heading(level)) }
                                }
                            }
                            .disabled(editingTable)
                            Button(NoteListStyle.bullet.title, systemImage: NoteListStyle.bullet.symbol) {
                                formatRequest = NoteFormatRequest(action: .list(.bullet))
                            }
                            .disabled(editingTable)
                            if editingTable {
                                tableMenu
                            } else {
                                Button("Table", systemImage: "tablecells") {
                                    formatRequest = NoteFormatRequest(action: .insertTable)
                                }
                            }
                        }
                        Button("Quote", systemImage: "text.quote") { formatRequest = NoteFormatRequest(action: .inline("\n> ", "")) }
                            .disabled(editingTable)
                        Menu("Callout", systemImage: "exclamationmark.bubble") {
                            ForEach(NoteCalloutKind.allCases, id: \.self) { kind in
                                Button(kind.label, systemImage: kind.symbol) {
                                    formatRequest = NoteFormatRequest(action: .callout(kind))
                                }
                            }
                        }
                        .disabled(editingTable)
                        #if os(iOS)
                        Menu("Image", systemImage: "photo") {
                            Button("Photo Library…", systemImage: "photo.on.rectangle") {
                                NoteImageInput.choosePhoto { markdown in
                                    if let markdown { formatRequest = NoteFormatRequest(action: .insertImage(markdown)) }
                                }
                            }
                            Button("Choose File…", systemImage: "folder") {
                                NoteImageInput.chooseImage { markdown in
                                    if let markdown { formatRequest = NoteFormatRequest(action: .insertImage(markdown)) }
                                }
                            }
                        }
                        .disabled(editingTable)
                        #else
                        Button("Image…", systemImage: "photo") {
                            NoteImageInput.chooseImage { markdown in
                                if let markdown { formatRequest = NoteFormatRequest(action: .insertImage(markdown)) }
                            }
                        }
                        .disabled(editingTable)
                        #endif
                        Button("Checklist", systemImage: "checklist") { formatRequest = NoteFormatRequest(action: .list(.checklist)) }
                            .disabled(editingTable)
                        Button("Divider", systemImage: "minus") { formatRequest = NoteFormatRequest(action: .inline("\n\n---\n\n", "")) }
                            .disabled(editingTable)
                    } label: {
                        Label("Insert", systemImage: "plus")
                    }
                    .menuIndicator(.hidden)
                    .help("Insert a Scripture reference, link, or note structure")
                }
                #if os(macOS)
                if #available(macOS 26.0, *) { ToolbarSpacer(.fixed) }
                #endif
                ToolbarItemGroup {
                    // Note details (original editor chrome): status, folder and statistics in one menu.
                    Menu {
                        Picker("Status", selection: Binding(get: { note.status ?? "" }, set: { value in
                            changeMetadata(for: note.id, failure: "Couldn’t change the status") {
                                _ = try $0.update(note.id, .init(status: .some(value)))
                            }
                        })) {
                            Text("None").tag("")
                            ForEach(NotesHomeView.statuses, id: \.id) { Text($0.label).tag($0.id) }
                        }
                        Menu("Icon", systemImage: "face.smiling") {
                            ForEach(Self.noteIcons, id: \.emoji) { icon in
                                Button(icon.emoji + " " + icon.name) { setNoteIcon(icon.emoji, for: note.id) }
                            }
                            Divider()
                            Button("Custom Emoji…") {
                                noteIconInput = note.icon ?? ""
                                iconNoteId = note.id
                                choosingNoteIcon = true
                            }
                            if note.icon != nil {
                                Button("Remove Icon") { setNoteIcon(nil, for: note.id) }
                            }
                        }
                        Menu("Folder", systemImage: "folder") {
                            Button("No Folder") {
                                changeMetadata(for: note.id, failure: "Couldn’t move the note") {
                                    try $0.setFolder(note.id, nil)
                                }
                            }
                            ForEach((try? app.notes?.folders()) ?? [], id: \.id) { folder in
                                Button(folder.name) {
                                    changeMetadata(for: note.id, failure: "Couldn’t move the note") {
                                        try $0.setFolder(note.id, folder.id)
                                    }
                                }
                            }
                        }
                        Divider()
                        let words = content.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
                        Text("\(words) word\(words == 1 ? "" : "s") · \(content.count) characters")
                        Text("Edited \(NotesHomeView.dateLabel(note.updatedAt))")
                    } label: { Label("Note Details", systemImage: "info.circle") }
                    .menuIndicator(.hidden)
                    .help("Status, folder and statistics")
                    Button(action: openVersionHistory) { Label("Version History", systemImage: "clock.arrow.circlepath") }
                    Menu {
                        Button("Export as Markdown File…") { saveNow(); app.exportNote(noteId) }
                        Button("Copy as Markdown") { copyMarkdown() }
                        Button("Print…", action: printCurrentNote)
                        #if os(macOS)
                        Button("Share…") {
                            saveNow()
                            shareRequest = NativeShareRequest(text: noteReadableShareText(note: note, title: dailyHeader(note) ?? (title.isEmpty ? "Untitled" : title), body: content))
                        }
                        #else
                        ShareLink(item: noteReadableShareText(note: note, title: dailyHeader(note) ?? (title.isEmpty ? "Untitled" : title), body: content)) { Text("Share…") }
                        #endif
                    } label: { Label("Share", systemImage: "square.and.arrow.up") }
                    #if os(macOS)
                    .background { NativeShareAnchor(request: shareRequest) }
                    #endif
                    .menuIndicator(.hidden)
                    .accessibilityLabel("Share note")
                    .help("Share note text, print, or export Markdown")
                    Button {
                        changeMetadata(for: note.id, failure: "Couldn’t change the pin") {
                            try $0.setPinned(note.id, !note.pinned)
                        }
                    } label: { Label(note.pinned ? "Unpin" : "Pin to Sticky Notes", systemImage: note.pinned ? "pin.slash" : "pin") }
                    Button(role: .destructive) {
                        if app.confirmNoteDelete && !JSText.trim(content).isEmpty {
                            trashNoteId = note.id
                            confirmingTrash = true
                        } else {
                            moveToTrash(note.id)
                        }
                    } label: { Label("Move to Trash", systemImage: "trash") }
                }
            }
    }

    #if os(macOS)
    private func stickyControls(_ note: Note, _ onTop: Binding<Bool>) -> some View {
        HStack(spacing: 1) {
            Button { onTop.wrappedValue.toggle() } label: {
                Image(systemName: onTop.wrappedValue ? "pin.fill" : "pin")
                    .foregroundStyle(onTop.wrappedValue ? Color.accentColor : Color.primary)
                    .frame(width: 30, height: 30)
            }
            .accessibilityLabel(onTop.wrappedValue ? "Stop Keeping on Top" : "Keep on Top")
            .help(onTop.wrappedValue ? "Stop Keeping on Top" : "Keep on Top")
            Button(action: openVersionHistory) { Image(systemName: "clock.arrow.circlepath").foregroundStyle(Color.primary).frame(width: 30, height: 30) }
            .accessibilityLabel("Version History").help("Version History")
            Button {
                trashNoteId = note.id
                confirmingTrash = true
            } label: { Image(systemName: "trash").foregroundStyle(Color.primary).frame(width: 30, height: 30) }
            .accessibilityLabel("Move to Trash").help("Move to Trash")
        }
        .buttonStyle(.interactivePlain)
        .font(.system(size: 14, weight: .medium))
        .padding(.horizontal, 3).padding(.vertical, 1)
        .background(.thinMaterial, in: Capsule())
        .overlay { Capsule().stroke(.primary.opacity(0.09), lineWidth: 0.5).allowsHitTesting(false) }
    }
    #endif

    private func mountEditor() {
        guard mountedNoteId != noteId else { return }
        leaveEditor()
        mountedNoteId = noteId
        draftID = UUID()
        app.activeNoteDraftIDs.insert(draftID)
        app.mountNoteEditor(noteId, editor: editorToken)
        app.noteSaveHandlers[editorToken] = preserveDraftBeforeTermination
        if stickyOnTop == nil {
            // Bind at mount, not departure. The destination workspace can already
            // be active when SwiftUI tears down the outgoing native editor.
            editorPosition = app.noteEditorPositions.anchor(workspaceID: app.currentSessionId,
                                                            tabID: sourceTabID, noteID: noteId)
            app.paneDeparture[editorToken] = { !ownsEditorCommands || saveDraftBeforeNavigation() }
        }
    }

    private func leaveEditor() {
        guard let id = mountedNoteId else { return }
        saveTask?.cancel()
        snapshotTask?.cancel()
        let saved = loadedId == id ? saveNow() : nil
        if saved != nil, loadedId == id, note?.id == id, !JSText.trim(content).isEmpty { snapshot() }
        app.activeNoteDraftIDs.remove(draftID)
        app.paneDeparture.removeValue(forKey: editorToken)
        app.noteSaveHandlers.removeValue(forKey: editorToken)
        mountedNoteId = nil
        app.leaveNoteEditor(id, editor: editorToken, saved: saved)
    }

    private func prepareNote() async {
        guard !Task.isCancelled else { return }
        mountEditor()
        // Invalidate any queued native edit before this view is reused for another note.
        formatRequest = nil
        wikiLinkQuery = nil; dismissedWikiLinkQuery = nil; wikiLinkTargets = []
        referenceCompletion = nil; dismissedReferenceCompletion = nil; preparedReference = nil
        scriptureBlocks = []
        // CC-05: a newly shown note starts at the top for the Presenter until it is scrolled.
        if stickyOnTop == nil, ownsEditorCommands, app.presenterOpen, loadedId != noteId {
            app.presenterNoteViewport = PresenterNoteViewport(noteId: noteId, fraction: 0)
        }
        reload()
        loadedId = noteId; lastSnapshot = content
        if performDestination != nil, let note, note.deletedAt == nil {
            app.recordHistory(type: "note", title: note.displayTitle, noteId: note.id)
        }
        if note?.deletedAt == nil, note?.content.isEmpty == true {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, ownsEditorCommands, loadedId == noteId, mountedNoteId == noteId,
                  note?.deletedAt == nil, content.isEmpty else { return }
            focus = (note?.title.isEmpty ?? true) ? .title : .body
        }
    }

    /// Keep the toolbar and Format menu in sync with the editor's actual selection.
    private var tableMenu: some View {
        Menu {
            if editingTable {
                Button("Add Row Below", systemImage: "rectangle.split.1x2") {
                    formatRequest = NoteFormatRequest(action: .addTableRow)
                }
                Button("Add Column After", systemImage: "rectangle.split.2x1") {
                    formatRequest = NoteFormatRequest(action: .addTableColumn)
                }
                Divider()
                Button("Delete Row", systemImage: "minus.rectangle") {
                    formatRequest = NoteFormatRequest(action: .deleteTableRow)
                }
                Button("Delete Column", systemImage: "minus.rectangle.portrait") {
                    formatRequest = NoteFormatRequest(action: .deleteTableColumn)
                }
                Button("Delete Table", systemImage: "trash", role: .destructive) {
                    formatRequest = NoteFormatRequest(action: .deleteTable)
                }
            } else {
                Button("Insert Table", systemImage: "tablecells") {
                    formatRequest = NoteFormatRequest(action: .insertTable)
                }
            }
        } label: { Label("Table", systemImage: "tablecells") }
        .menuIndicator(.hidden)
    }

    @ViewBuilder private var noteEditor: some View {
        #if os(macOS)
        RichNoteEditor(text: $content, fontFamily: app.notesFontFamily, detectVerseReferences: app.noteVerseRefsEnabled,
                       detectStrongsReferences: app.noteLexiconRefsEnabled,
                       scriptureBlocks: visibleScriptureBlocks, hermasEdition: scriptureBlockInput.hermas,
                       spellCheck: app.noteSpellCheck, formatRequest: formatRequest,
                       onWikiLinkQuery: receiveWikiLinkQuery, onWikiLinkAnchor: { wikiLinkAnchor = $0 },
                       onReferenceCompletion: receiveReferenceCompletion,
                       onSlashCompletion: receiveSlashCompletion,
                       onTableContext: { editingTable = $0 },
                       onWikiLinkCommand: handleCompletionCommand, onLink: openLink,
                       reportsScrollFraction: stickyOnTop == nil && ownsEditorCommands && app.presenterOpen,
                       onScrollFraction: { fraction in
                           // Only while a Presenter is open; keyed by note so switches never reuse an old offset.
                           guard stickyOnTop == nil, ownsEditorCommands, app.presenterOpen else { return }
                           let next = PresenterNoteViewport(noteId: noteId, fraction: (fraction * 1000).rounded() / 1000)
                           if app.presenterNoteViewport != next { app.presenterNoteViewport = next }
                       },
                       referenceContext: noteId, onReferencePreview: referencePreview, positionAnchor: editorPosition,
                       writing: stickyOnTop == nil && performDestination == nil ? writing : nil)
            .focused($focus, equals: .body)
        #else
        RichNoteEditorIOS(text: $content, fontFamily: app.notesFontFamily, detectVerseReferences: app.noteVerseRefsEnabled,
                       detectStrongsReferences: app.noteLexiconRefsEnabled,
                       scriptureBlocks: visibleScriptureBlocks, hermasEdition: scriptureBlockInput.hermas,
                          spellCheck: app.noteSpellCheck, formatRequest: formatRequest,
                          onWikiLinkQuery: receiveWikiLinkQuery, onWikiLinkAnchor: { wikiLinkAnchor = $0 },
                          onReferenceCompletion: receiveReferenceCompletion,
                          onSlashCompletion: receiveSlashCompletion,
                       onTableContext: { editingTable = $0 },
                          onWikiLinkCommand: handleCompletionCommand,
                          onInsertLink: { showLinkPrompt(selection: $0) }, onLink: openLink, positionAnchor: editorPosition)
            .focused($focus, equals: .body)
        #endif
    }

    #if os(macOS)
    private var canUseWritingPane: Bool {
        stickyOnTop == nil && performDestination == nil && ownsLoadedNote
    }

    private func followInWritingPane(_ source: MacWritingSource) -> Bool {
        canUseWritingPane && writing.follow(source)
    }

    private func referencePreview(_ url: URL) async -> NoteReferencePreview? {
        guard case .lexicon(let number) = DeepLink.parse(url.absoluteString, hermas: app.hermasEdition),
              let entry = await app.lexicon.entry(number) else { return nil }
        let detail = entry.gloss + (entry.definition.isEmpty ? "" : "\n\n" + entry.definition)
        return NoteReferencePreview(title: "\(entry.strongsNum)  \(entry.lemma)",
                                    subtitle: entry.transliteration,
                                    detail: app.wordReplacerEnabled ? WordReplacer.apply(detail, rules: app.wordReplacerRules) : detail)
    }
    #endif

    private func prepareScriptureBlocks(_ input: ScriptureBlockInput) async {
        guard input.enabled else { scriptureBlocks = []; return }
        let scan = Task.detached(priority: .utility) {
            NoteScriptureBlock.candidates(in: input.content, hermas: input.hermas)
        }
        let candidates = await withTaskCancellationHandler {
            await scan.value
        } onCancel: {
            scan.cancel()
        }
        guard !Task.isCancelled, input == scriptureBlockInput, loadedId == input.noteID else { return }
        let rules = app.wordReplacerRules
        // Resolve before the first suspension, using the captured edition context.
        let resolved = candidates.compactMap { block -> (NoteScriptureBlock, ParsedRef, ResolvedPassage, ScriptureRatioKey)? in
            guard let passage = app.resolvePassage(block.reference, preferring: input.textID),
                  let parsed = Reference.parse(block.reference,
                    hermas: HermasText(rawValue: passage.textId) ?? input.hermas) else { return nil }
            let key = ScriptureRatioKey(block: block.verificationKey, text: passage.textId,
                                       hermas: input.hermas.rawValue, replacer: input.replacerKey)
            return (block, parsed, passage, key)
        }
        var verifiedRatios = scriptureRatios
        let cached = resolved.compactMap { block, _, _, key in
            scriptureRatios[key].map { $0 >= input.threshold } == true ? block : nil
        }
        scriptureBlocks = cached
        verifiedScriptureInput = input
        // An edit outside an already verified passage uses the cache immediately.
        // Actual database work waits until typing has settled.
        do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
        var chapters: [String: [ChapterVerseRow]] = [:]
        for (block, parsed, passage, key) in resolved where verifiedRatios[key] == nil {
            guard !Task.isCancelled, input == scriptureBlockInput else { return }
            let end = parsed.endChapter ?? parsed.chapter
            guard parsed.chapter >= 0, end >= parsed.chapter, end <= 999 else { continue }
            var passageChapters: [Int: [ChapterVerseRow]] = [:]
            for chapter in parsed.chapter...end {
                // Preserve parsed order for range endpoints, but fetch and
                // cache each chapter under the edition's actual row identity.
                let address = PassageAliases.resolve(parsed.bookId, chapter: chapter, textId: passage.textId)
                let chapterKey = "\(passage.textId)|\(address.bookId)|\(address.chapter)"
                if let cached = chapters[chapterKey] { passageChapters[chapter] = cached }
                else {
                    let rows = await app.bible.queryChapter(address.bookId, address.chapter, textId: passage.textId)
                    guard !Task.isCancelled, input == scriptureBlockInput else { return }
                    chapters[chapterKey] = rows; passageChapters[chapter] = rows
                }
            }
            guard let rows = NoteScriptureSelection.rows(for: parsed, chapters: passageChapters,
                                                        textId: passage.textId) else { continue }
            let actual = rows.map { row in
                let body = VerseDisplay.text(row.text, tagged: row.textTagged, textId: passage.textId,
                    replacerEnabled: input.replacer, rules: rules)
                let title = passage.textId == "lxx" ? row.title.map { $0 + " " } ?? "" : ""
                return title + body
            }.joined(separator: " ")
            guard !actual.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            let ratio = NoteScriptureBlock.matchRatio(candidate: block.body, actual: actual)
            // Keep memory bounded during long editing sessions. Cache misses can
            // always be verified again; no missing-data result is cached as valid.
            if scriptureRatios.count >= 500 { scriptureRatios.removeAll(keepingCapacity: true) }
            scriptureRatios[key] = ratio
            verifiedRatios[key] = ratio
        }
        guard !Task.isCancelled, input == scriptureBlockInput, loadedId == input.noteID else { return }
        // Apply a shared lookup to every occurrence, including duplicate quoted
        // passages at different positions in the same note.
        scriptureBlocks = resolved.compactMap { block, _, _, key in
            verifiedRatios[key].map { $0 >= input.threshold } == true ? block : nil
        }.sorted { $0.range.location < $1.range.location }
        verifiedScriptureInput = input
    }

    private func referenceSuggestionEnabled(_ completion: NoteReferenceCompletion) -> Bool {
        switch completion.target {
        case .strongs: return app.noteStrongsBlockSuggest
        case .scripture: return app.noteVerseBlockSuggest
        }
    }

    private func invalidateDisabledReferenceSuggestion() {
        if let completion = referenceCompletion, !referenceSuggestionEnabled(completion) {
            referenceCompletion = nil; preparedReference = nil
        }
        if case .referenceBlock(let completion, _) = formatRequest?.action,
           !referenceSuggestionEnabled(completion) { formatRequest = nil }
    }

    private func receiveSlashCompletion(_ completion: NoteSlashCompletion?) {
        guard let completion else { slashCompletion = nil; dismissedSlashCompletion = nil; return }
        guard completion != dismissedSlashCompletion else { return }
        if completion.query != slashCompletion?.query { slashSelection = 0 }
        slashCompletion = completion
    }

    private func runSlashCommand(_ command: NoteSlashCommand) {
        guard let slash = slashCompletion else { return }
        dismissedSlashCompletion = slash
        slashCompletion = nil
        if command.effect == .image {
            let source = content
            let target = noteId
            NoteImageInput.chooseImage { markdown in
                guard let markdown, loadedId == target, content.utf8.elementsEqual(source.utf8) else { return }
                formatRequest = NoteFormatRequest(action: .slash(slash, .image, image: markdown))
            }
        } else {
            formatRequest = NoteFormatRequest(action: .slash(slash, command.effect))
        }
    }

    @ViewBuilder private var slashSuggestions: some View {
        if let slash = slashCompletion, wikiLinkQuery == nil {
            let commands = NoteSlashCommand.matching(slash.query)
            if !commands.isEmpty {
                GeometryReader { geometry in
                    let width = min(280.0, geometry.size.width)
                    let height = min(CGFloat(commands.count) * 40 + 30, min(330, max(74, geometry.size.height - 12)))
                    let below = wikiLinkAnchor.maxY + 6
                    let y = below + height <= geometry.size.height ? below : max(0, wikiLinkAnchor.minY - height - 6)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Insert Block").font(.caption).foregroundStyle(.secondary).padding(.horizontal, 12).frame(height: 30)
                        ScrollViewReader { proxy in
                            ScrollView {
                                VStack(spacing: 0) {
                                    ForEach(Array(commands.enumerated()), id: \.element.id) { index, command in
                                        Button { runSlashCommand(command) } label: {
                                            Label(command.label, systemImage: command.symbol)
                                                .lineLimit(1).frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                                                .padding(.horizontal, 12).contentShape(.rect)
                                                .background(index == min(slashSelection, commands.count - 1) ? Color.primary.opacity(0.08) : .clear,
                                                            in: .rect(cornerRadius: 8))
                                        }
                                        .buttonStyle(.interactivePlain)
                                        .onHover { if $0 { slashSelection = index } }
                                        .id(command.id)
                                    }
                                }
                            }
                            .onChange(of: slashSelection) { _, i in
                                if commands.indices.contains(i) { proxy.scrollTo(commands[i].id) }
                            }
                        }
                    }
                    .frame(width: width, height: height)
                    .background(.regularMaterial, in: .rect(cornerRadius: 12))
                    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.separator) }
                    .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
                    .offset(x: min(max(0, wikiLinkAnchor.minX), max(0, geometry.size.width - width)), y: y)
                }
            }
        }
    }

    private func receiveReferenceCompletion(_ completion: NoteReferenceCompletion?) {
        guard let completion else {
            referenceCompletion = nil; dismissedReferenceCompletion = nil; preparedReference = nil
            return
        }
        guard completion != dismissedReferenceCompletion else { return }
        guard referenceSuggestionEnabled(completion) else { return }
        referenceCompletion = completion
    }

    private func prepareReference() async {
        preparedReference = nil
        guard let completion = referenceCompletion, referenceSuggestionEnabled(completion) else { return }
        let sourceNoteID = noteId
        let replacement: String
        let label: String
        switch completion.target {
        case .strongs(let number):
            guard let entry = await app.lexicon.entry(number) else { return }
            replacement = entry.dictionaryCopyText
            label = "Insert Strong’s Block"
        case .scripture(let source):
            guard let passage = app.resolvePassage(source, preferring: note?.textId),
                  let parsed = Reference.parse(source, hermas: app.hermasEdition),
                  let first = parsed.verse, parsed.endChapter == nil || parsed.endChapter == parsed.chapter else { return }
            let groups = parsed.verseGroups?.map { ($0.verse, $0.endVerse ?? $0.verse) }
                ?? [(first, parsed.endVerse ?? first)]
            var numbers = Set<Int>()
            for (start, end) in groups {
                guard start > 0, end >= start, end <= 999 else { return }
                numbers.formUnion(start...end)
            }
            let chapter = await app.bible.queryReaderChapter(passage.bookId, passage.chapter, textId: passage.textId)
            guard let rows = PsalmSuperscription.readerSelection(numbers, rows: chapter,
                textId: passage.textId, bookId: passage.bookId, chapter: passage.chapter) else { return }
            let lines = rows.map { row in
                let body = VerseDisplay.text(row.text, tagged: row.textTagged, textId: passage.textId,
                                             replacerEnabled: app.wordReplacerEnabled, rules: app.wordReplacerRules)
                let title = passage.textId == "lxx" ? row.title.map { $0.replacingOccurrences(of: "\n", with: " ") + " " } ?? "" : ""
                let text = title + body
                return rows.count == 1 ? text : "\(row.readerVerseLabel) \(text)"
            }
            let reference = source + (passage.textId == "lxx" && parsed.forcedTranslation != "LXX" ? " LXX" : "")
            replacement = rows.count == 1 ? reference + " " + lines[0] : reference + "\n" + lines.joined(separator: "\n")
            label = "Insert Scripture Block"
        }
        guard !Task.isCancelled, noteId == sourceNoteID, loadedId == sourceNoteID,
              referenceCompletion == completion, referenceSuggestionEnabled(completion) else { return }
        preparedReference = PreparedReference(completion: completion, label: label, replacement: replacement)
    }

    private func insertReferenceBlock(_ prepared: PreparedReference) {
        guard referenceCompletion == prepared.completion, referenceSuggestionEnabled(prepared.completion) else { return }
        formatRequest = NoteFormatRequest(action: .referenceBlock(prepared.completion, prepared.replacement))
        dismissedReferenceCompletion = prepared.completion
        referenceCompletion = nil; preparedReference = nil
    }

    private func handleCompletionCommand(_ command: NoteWikiLinkCommand) -> Bool {
        if wikiLinkQuery != nil { return handleWikiLinkCommand(command) }
        if let slash = slashCompletion {
            let commands = NoteSlashCommand.matching(slash.query)
            switch command {
            case .dismiss: dismissedSlashCompletion = slash; slashCompletion = nil; return true
            case .up: slashSelection = max(0, slashSelection - 1); return !commands.isEmpty
            case .down: slashSelection = min(max(0, commands.count - 1), slashSelection + 1); return !commands.isEmpty
            case .accept:
                guard !commands.isEmpty else { return false }
                runSlashCommand(commands[min(slashSelection, commands.count - 1)]); return true
            }
        }
        guard let completion = referenceCompletion else { return false }
        switch command {
        case .dismiss:
            dismissedReferenceCompletion = completion
            referenceCompletion = nil; preparedReference = nil
            return true
        case .accept:
            guard let prepared = preparedReference, prepared.completion == completion else { return false }
            insertReferenceBlock(prepared)
            return true
        case .up, .down: return false
        }
    }

    @ViewBuilder private var referenceSuggestion: some View {
        if wikiLinkQuery == nil, let prepared = preparedReference, referenceCompletion == prepared.completion,
           referenceSuggestionEnabled(prepared.completion) {
            GeometryReader { geometry in
                let width = min(360.0, geometry.size.width)
                let height = min(108.0, geometry.size.height)
                let below = wikiLinkAnchor.maxY + 6
                let y = below + height <= geometry.size.height ? below : max(0, wikiLinkAnchor.minY - height - 6)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Button { insertReferenceBlock(prepared) } label: {
                            Label(prepared.label, systemImage: "text.badge.plus")
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.interactivePlain)
                        .optionHover()
                        Button("Dismiss Suggestion", systemImage: "xmark") {
                            _ = handleCompletionCommand(.dismiss)
                        }
                        .labelStyle(.iconOnly).buttonStyle(.interactivePlain)
                        .frame(minWidth: 44, minHeight: 44)
                    }
                    Text(notePreviewExcerpt(prepared.replacement, limit: 240))
                        .font(.callout).foregroundStyle(.secondary).lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 12).padding(.bottom, 10)
                .frame(width: width, height: height, alignment: .topLeading)
                .modifier(NoteLinkSuggestionSurface())
                .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.08)) }
                .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                .offset(x: min(max(0, wikiLinkAnchor.minX), max(0, geometry.size.width - width)), y: y)
            }
        }
    }

    private var matchingWikiLinkTargets: [NoteWikiLinkTarget] {
        guard let query = wikiLinkQuery?.query else { return [] }
        var seen = Set<String>()
        return Array(wikiLinkTargets.filter { target in
            target.id != noteId && !target.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && target.title.rangeOfCharacter(from: CharacterSet(charactersIn: "[]|").union(.newlines)) == nil
                && (query.isEmpty || target.title.localizedStandardContains(query))
                && seen.insert(target.title).inserted
        }.prefix(5))
    }

    private func receiveWikiLinkQuery(_ query: NoteWikiLinkCompletion?) {
        if query == nil { dismissedWikiLinkQuery = nil }
        guard query != dismissedWikiLinkQuery || query == nil else { return }
        if wikiLinkQuery == nil, query != nil {
            wikiLinkTargets = (try? app.notes?.wikiLinkTargets()) ?? []
        }
        if wikiLinkQuery != query { wikiLinkSelection = 0 }
        wikiLinkQuery = query
    }

    private func insertWikiLink(_ target: NoteWikiLinkTarget) {
        guard let query = wikiLinkQuery else { return }
        formatRequest = NoteFormatRequest(action: .wikiLink(query, target.title))
        dismissedWikiLinkQuery = query; wikiLinkQuery = nil
    }

    private func handleWikiLinkCommand(_ command: NoteWikiLinkCommand) -> Bool {
        guard let query = wikiLinkQuery else { return false }
        if case .dismiss = command {
            dismissedWikiLinkQuery = query; wikiLinkQuery = nil
            return true
        }
        let targets = matchingWikiLinkTargets
        guard !targets.isEmpty else { return false }
        switch command {
        case .up: wikiLinkSelection = max(0, wikiLinkSelection - 1)
        case .down: wikiLinkSelection = min(targets.count - 1, wikiLinkSelection + 1)
        case .accept: insertWikiLink(targets[min(wikiLinkSelection, targets.count - 1)])
        case .dismiss: break
        }
        return true
    }

    @ViewBuilder private var wikiLinkSuggestions: some View {
        let targets = matchingWikiLinkTargets
        if wikiLinkQuery != nil, !targets.isEmpty {
            let selected = targets[min(wikiLinkSelection, targets.count - 1)]
            GeometryReader { geometry in
                let width = min(340.0, geometry.size.width)
                let previewHeight: CGFloat = geometry.size.height >= 320 ? 96 : 0
                let height = min(CGFloat(targets.count) * 44 + 30 + previewHeight, max(74, geometry.size.height - 12))
                let below = wikiLinkAnchor.maxY + 6
                let y = below + height <= geometry.size.height ? below : max(0, wikiLinkAnchor.minY - height - 6)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Link to Note").font(.caption).foregroundStyle(.secondary).padding(.horizontal, 12).frame(height: 30)
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(Array(targets.enumerated()), id: \.element.id) { index, target in
                                Button { insertWikiLink(target) } label: {
                                    Label(target.title, systemImage: "note.text")
                                        .lineLimit(1).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                        .padding(.horizontal, 12).contentShape(.rect)
                                        .background(index == wikiLinkSelection ? Color.primary.opacity(0.08) : .clear, in: .rect(cornerRadius: 8))
                                }
                                .buttonStyle(.interactivePlain)
                                .onHover { if $0 { wikiLinkSelection = index } }
                                .accessibilityLabel("Link to \(target.title)")
                            }
                        }
                    }
                    if previewHeight > 0 {
                        Divider()
                        VStack(alignment: .leading, spacing: 4) {
                            if let preview = wikiLinkPreview, preview.id == selected.id {
                                if let reference = preview.verseRef, !reference.isEmpty {
                                    Text(Reference.formatDottedVerseRef(reference, hermas: app.hermasEdition))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                let excerpt = notePreviewExcerpt(preview.content, limit: 400)
                                Text(excerpt.characters.isEmpty ? AttributedString("No content") : excerpt)
                                    .font(.callout).foregroundStyle(.secondary).lineLimit(3)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .frame(height: previewHeight, alignment: .topLeading)
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(width: width, height: height)
                .modifier(NoteLinkSuggestionSurface())
                .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.08)) }
                .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                .offset(x: min(max(0, wikiLinkAnchor.minX), max(0, geometry.size.width - width)), y: y)
                .task(id: selected.id) {
                    let preview = try? app.notes?.one(selected.id)
                    wikiLinkPreview = preview?.deletedAt == nil ? preview : nil
                }
            }
        }
    }

    private static let noteIcons: [(emoji: String, name: String)] = [
        ("📖", "Book"), ("📚", "Books"), ("📜", "Scroll"), ("🙏", "Prayer"),
        ("👑", "Crown"), ("🕊️", "Dove"), ("🌿", "Herb"), ("✨", "Sparkles"),
    ]

    private var customNoteIcon: String? {
        let value = JSText.trim(noteIconInput)
        guard value.count == 1,
              value.unicodeScalars.contains(where: { ($0.properties.isEmoji && $0.value > 127) || $0.value == 0x20E3 })
        else { return nil }
        return value
    }

    private func changeMetadata(for id: String, failure: String, _ change: (NotesService) throws -> Void) {
        guard ownsEditorCommands, noteId == id, loadedId == id, mountedNoteId == id else { return }
        guard let service = app.notes else {
            app.userMessage = "\(failure). The library is not open."
            return
        }
        guard saveNow()?.id == id else { return }
        app.attempt(failure) {
            try change(service)
            guard let refreshed = try service.one(id), refreshed.deletedAt == nil else {
                app.userMessage = "\(failure). The note is no longer available."
                return
            }
            note = refreshed
            title = refreshed.title
            content = refreshed.content
            idiomFields = refreshed.type == "idiom" ? NoteIdiomFields(note: refreshed) : nil
            app.refreshNoteTabTitles(refreshed)
        }
    }

    private func setNoteIcon(_ icon: String?, for id: String) {
        changeMetadata(for: id, failure: "Couldn’t change the note icon") {
            _ = try $0.update(id, .init(icon: .some(icon)))
        }
    }

    private func moveToTrash(_ id: String) {
        guard ownsEditorCommands, noteId == id, loadedId == id, mountedNoteId == id else { return }
        guard let service = app.notes else {
            app.userMessage = "Couldn’t move the note to Trash. The library is not open."
            return
        }
        guard let saved = saveNow(), saved.id == id else { return }
        app.attempt("Couldn’t move the note to Trash") {
            guard try service.one(id) == saved else {
                app.userMessage = "The note changed elsewhere before it could be moved to Trash."
                return
            }
            try service.delete(id)
            if stickyOnTop != nil || performDestination != nil { dismiss() } else { app.openNote(nil) }
        }
    }

    /// Wikilinks open the note with that title; verse references and web links open where they belong.
    private func followAttachment(_ passage: ResolvedPassage) {
        #if os(macOS)
        if followInWritingPane(.passage(passage)) { return }
        #endif
        guard saveDraftBeforeNavigation() else { return }
        let id = noteId, name = title
        routeFromEditor { app.visitScripture(passage, fromNote: id, title: name) }
    }

    private func routeFromEditor(_ action: @escaping () -> Void) {
        guard let performDestination else { action(); return }
        #if os(iOS)
        // Only a followed link owns a return to the editor. Explicitly moving
        // the same note into Notes (or closing it) must not reopen the sheet.
        if let origin = verseNoteOrigin, origin.noteID == noteId {
            let model = app, tab = sourceTabID
            performDestination { model.followVerseNoteLink(from: origin, in: tab, perform: action) }
            return
        }
        #endif
        performDestination(action)
    }

    private func reportLinkIssue(_ message: String) {
        if performDestination != nil { sheetLinkIssue = NoteLinkIssue(message: message) }
        else { app.userMessage = message }
    }

    func openLink(_ url: URL) {
        guard ownsEditorCommands, mountedNoteId == noteId else { return }
        sheetLinkIssue = nil
        if url.scheme == "berean-note" {
            let title = String(url.absoluteString.dropFirst("berean-note:".count)).removingPercentEncoding ?? ""
            if let passage = app.resolvePassage(title, preferring: note?.textId) {
                followAttachment(passage)
                return
            }
            guard saveDraftBeforeNavigation() else { return }
            guard let notes = app.notes else {
                reportLinkIssue("The notes library is unavailable.")
                return
            }
            do {
                guard let target = try notes.wikiLinkTargetID(for: title) else {
                    reportLinkIssue("No note matches “\(title)”. Check the title or look in Trash.")
                    return
                }
                routeFromEditor { app.openNote(target) }
            } catch {
                reportLinkIssue("Couldn’t look up this note. Try opening the link again.")
            }
            return
        }
        // Timestamp / video links open in Berean's YouTube tab at that moment (original M03).
        if let video = YouTubeLink.parse(url.absoluteString) {
            guard saveDraftBeforeNavigation() else { return }
            routeFromEditor { app.openYouTubeVideo(video.videoId, startMs: video.startMs) }
            return
        }
        let route = DeepLink.parse(url.absoluteString, hermas: app.hermasEdition)
        #if os(macOS)
        if writing.flow.enabled, canUseWritingPane {
            if case .lexicon(let number) = route, followInWritingPane(.word(number)) { return }
        }
        #endif
        if let passage = app.noteAttachment(route, in: note?.textId) {
            followAttachment(passage)
            return
        }
        if route != nil || AppModel.isBereanLink(url) {
            switch app.prepareBereanLink(route) {
            case .unavailable(let message):
                reportLinkIssue(message)
            case .ready(let visit):
                guard saveDraftBeforeNavigation() else { return }
                routeFromEditor { visit() }
            }
            return
        }
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #else
        UIApplication.shared.open(url)
        #endif
    }

    private func showLinkPrompt(selection: NSRange? = nil) {
        linkInput = ""
        linkSelection = selection
        insertingLink = true
    }

    private var noteLinkDestination: String? {
        let address = linkInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: address), let scheme = url.scheme?.lowercased(),
              ["https", "http"].contains(scheme), let host = url.host, !host.isEmpty else { return nil }
        return url.absoluteString.replacingOccurrences(of: ")", with: "%29")
    }

    private func formatButton(_ title: String, symbol: String, prefix: String, suffix: String) -> some View {
        Button(title, systemImage: symbol) {
            formatRequest = NoteFormatRequest(action: .inline(prefix, suffix))
        }
    }

    func copyMarkdown() {
        saveNow()
        guard let note = try? app.notes?.one(noteId) else { return }
        let text = NoteMarkdownFile.markdown(for: note)
        #if os(macOS)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }

    /// Navigation and toolbar actions belong to the visible document. Saving on
    /// departure is intentionally independent, even after focus changes.
    private var ownsEditorCommands: Bool {
        if stickyOnTop != nil { return true }
        guard let tab = app.activeTab, tab.id == sourceTabID else { return false }
        if performDestination != nil { return tab.tabType == .bible }
        return tab.tabType == .note && tab.state["noteId"]?.stringValue?.string == noteId
    }

    private var ownsLoadedNote: Bool {
        ownsEditorCommands && mountedNoteId == noteId && loadedId == noteId && note?.id == noteId && note?.deletedAt == nil
    }

    private var printableScriptureBlocks: [NoteScriptureBlock] {
        verifiedScriptureInput == scriptureBlockInput ? visibleScriptureBlocks : []
    }

    #if os(macOS)
    private var focusedNotePrintCommand: FocusedNotePrintCommand? {
        guard ownsLoadedNote else { return nil }
        return FocusedNotePrintCommand(editorToken: editorToken, noteID: noteId,
                                       title: note.flatMap(dailyHeader) ?? title, body: content,
                                       scriptureBlocks: printableScriptureBlocks,
                                       preface: note.flatMap { NotePresentationDocument(note: $0, body: content).preface }, run: printCurrentNote)
    }
    #endif

    private func printCurrentNote() {
        guard ownsLoadedNote, let saved = saveNow() else { return }
        saveTask?.cancel()
        let document = NotePresentationDocument(note: saved)
        printNote(title: dailyHeader(saved) ?? saved.displayTitle, body: document.body,
                  scriptureBlocks: printableScriptureBlocks, preface: document.preface)
    }

    /// Editing paused for two minutes → snapshot a version (SNAPSHOT_IDLE_MS in the desktop editor).
    func scheduleSnapshot() {
        snapshotTask?.cancel()
        snapshotTask = Task { try? await Task.sleep(for: .seconds(120)); if !Task.isCancelled, saveNow() != nil { snapshot() } }
    }

    private func openVersionHistory() {
        // A restore must never replace a draft that failed to reach its note.
        guard saveNow() != nil else { return }
        saveTask?.cancel()
        showingHistory = true
    }

    func snapshot(kind: String = "auto") {
        snapshotTask?.cancel()
        guard let note, lastSnapshot != content, let service = app.notes else { return }
        // Keep this content eligible for a later retry if the version write fails.
        guard (try? service.createVersion(noteId: note.id, title: title, content: content, kind: kind)) != nil else { return }
        lastSnapshot = content
    }

    private func refreshAfterExternalChange() {
        guard loadedId == noteId, mountedNoteId == noteId, let service = app.notes else { return }
        let fresh: Note?
        do { fresh = try service.one(noteId) }
        catch { return } // A transient read failure does not mean the note was removed.
        // The service can replace a canonical spelling twice in one
        // timestamp tick. Match the save gate's byte-level comparison.
        if fresh == note {
            guard let fresh, let note,
                  !fresh.content.utf8.elementsEqual(note.content.utf8) ||
                    !fresh.title.utf8.elementsEqual(note.title.utf8) else { return }
        }
        if hasDirtyDraft {
            // Never replace an unsaved editor's baseline. If its other window
            // just removed the note, protect edits even before the debounce.
            if fresh == nil || fresh?.deletedAt != nil, let draft = stageRecoveryDraft() {
                if app.durableNoteDraftRevisions[draftID] != draft.revision {
                    app.checkpointNoteDraft(draft)
                }
            }
            return
        }
        if fresh == nil || fresh?.deletedAt != nil {
            focus = nil
            formatRequest = nil
            showingHistory = false
            insertingReference = false
            insertingLink = false
            saveTask?.cancel()
            snapshotTask?.cancel()
            if stickyOnTop != nil { dismiss(); return }
        }
        loadDocument(fresh)
        lastSnapshot = content
    }

    private func restoreFromTrash(_ deleted: Note) {
        guard ownsEditorCommands, deleted.id == noteId, loadedId == noteId, mountedNoteId == noteId,
              !hasDirtyDraft, deleted.deletedAt != nil, let service = app.notes else { return }
        app.attempt("Couldn’t restore the note") {
            // A stale button must not restore a later deletion of the same ID.
            if let row = try service.one(deleted.id), row.deletedAt == deleted.deletedAt {
                _ = try service.restore(deleted.id)
            }
            refreshAfterExternalChange()
        }
    }

    func reload() {
        loadDocument(try? app.notes?.one(noteId))
    }

    private func loadDocument(_ note: Note?) {
        self.note = note
        title = note?.title ?? ""
        content = note?.content ?? ""
        idiomFields = note.flatMap { $0.type == "idiom" ? NoteIdiomFields(note: $0) : nil }
        noteSaveError = nil
        if let note, note.deletedAt == nil { app.refreshNoteTabTitles(note) }
    }

    func scheduleSave() {
        stageRecoveryDraft()
        saveTask?.cancel()
        saveTask = Task { try? await Task.sleep(for: .milliseconds(600)); if !Task.isCancelled { saveNow() } }
    }

    private func saveDraftBeforeNavigation() -> Bool {
        guard ownsEditorCommands, mountedNoteId == noteId else { return false }
        guard let note, note.id == noteId, loadedId == noteId, mountedNoteId == noteId,
              hasDirtyDraft else { return true }
        guard app.notes != nil, note.deletedAt == nil else {
            reportSaveFailure("Could not save the note because it is no longer available.")
            return false
        }
        return saveNow() != nil
    }

    private func idiomBinding(for source: Note) -> Binding<NoteIdiomFields> {
        let visit = draftID
        return Binding(get: {
            guard draftID == visit, mountedNoteId == source.id, loadedId == source.id else { return NoteIdiomFields(note: source) }
            return idiomFields ?? NoteIdiomFields(note: source)
        }, set: { fields in
            // A dismissed native meaning editor cannot write into a later A→B→A visit.
            guard draftID == visit, mountedNoteId == source.id, loadedId == source.id else { return }
            idiomFields = fields
            scheduleSave()
        })
    }

    private var desiredIdiomFields: NoteIdiomFields? {
        guard let note, note.type == "idiom", var fields = idiomFields else { return nil }
        // The large note title is the term; avoid a second competing Term field.
        // Preserve an imported term verbatim unless the user actually renames it.
        if !title.utf8.elementsEqual(note.title.utf8) {
            fields.term = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        return fields
    }

    private var hasDirtyDraft: Bool {
        guard let note, note.id == loadedId, note.id == mountedNoteId else { return false }
        return !title.utf8.elementsEqual(note.title.utf8) || !content.utf8.elementsEqual(note.content.utf8)
            || desiredIdiomFields != (note.type == "idiom" ? NoteIdiomFields(note: note) : nil)
    }

    /// Edits are retained in memory immediately and checkpointed with the normal
    /// 600ms save debounce, before any database attempt, and on scene departure.
    @discardableResult
    private func stageRecoveryDraft() -> NoteDraftRecord? {
        guard hasDirtyDraft, let note else {
            if let previous = app.noteDraftRecords[draftID] { app.revertNoteDraft(previous) }
            return nil
        }
        let baseline = NoteDraftBaseline(note: note)
        if let previous = app.noteDraftRecords[draftID], previous.baseline.updatedAt == baseline.updatedAt,
           previous.baseline.title.utf8.elementsEqual(baseline.title.utf8),
           previous.baseline.content.utf8.elementsEqual(baseline.content.utf8),
           previous.title.utf8.elementsEqual(title.utf8), previous.content.utf8.elementsEqual(content.utf8),
           previous.baseline.idiomFields == baseline.idiomFields, previous.idiomFields == desiredIdiomFields {
            return previous
        }
        let record = NoteDraftRecord(id: draftID, baseline: baseline, title: title, content: content, idiomFields: desiredIdiomFields,
                                    updatedAt: Int64(Date().timeIntervalSince1970 * 1000))
        app.noteDraftRecords[draftID] = record
        return record
    }

    private func preserveDraftBeforeTermination() -> Bool {
        if saveNow() != nil || !hasDirtyDraft { return true }
        guard let record = app.noteDraftRecords[draftID] else { return false }
        return app.durableNoteDraftRevisions[draftID] == record.revision
    }

    private func reportSaveFailure(_ message: String) {
        noteSaveError = message
        // The scene-level notice waits for child sheets to close. A failed
        // sheet departure must explain why Back stayed here, immediately.
        if returnFromSheet != nil { sheetSaveError = message }
        else { app.userMessage = message }
    }

    @discardableResult
    func saveNow() -> Note? {
        guard let note, note.id == loadedId, note.id == mountedNoteId, note.deletedAt == nil else { return nil }
        guard hasDirtyDraft else {
            if let old = app.noteDraftRecords[draftID] { app.revertNoteDraft(old) }
            noteSaveError = nil
            sheetSaveError = nil
            return note
        }
        let recovery = stageRecoveryDraft()
        if let recovery { app.checkpointNoteDraft(recovery) }
        guard let service = app.notes, let recovery else {
            reportSaveFailure("The library is not open. Your draft is retained; try again.")
            return nil
        }
        if desiredIdiomFields != nil, title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            reportSaveFailure("Give this idiom a term before saving. Your edits are retained.")
            return nil
        }
        do {
            guard try service.update(note.id, recovery.update, ifUnchangedDraft: recovery.baseline),
                  let saved = try service.one(note.id), saved.deletedAt == nil,
                  recovery.matchesSaved(saved) else {
                reportSaveFailure("The note changed elsewhere before these edits could be saved.")
                return nil
            }
            app.clearNoteDraft(recovery)
            self.note = saved
            idiomFields = saved.type == "idiom" ? NoteIdiomFields(note: saved) : nil
            noteSaveError = nil
            sheetSaveError = nil
            app.refreshNoteTabTitles(saved)
            return saved
        } catch {
            reportSaveFailure("Could not save the note: \(error)")
            return nil
        }
    }
}

/// Block-level Markdown for reading notes (headings, quotes, lists, rules, code) with inline Markdown.
/// Content density is independent of whether links may be opened. A read-only
/// document preview should keep headings and multiline tables, just like the note.
enum NotePreviewPresentation { case compact, document }

enum NoteTypography {
    static func headingScale(_ level: Int) -> CGFloat { [1.65, 1.35, 1.18, 1.1, 1.05, 1][min(max(level, 1), 6) - 1] }
    static func lineSpacing(_ size: CGFloat) -> CGFloat { max(2, size * 0.18) }
    static func paragraphSpacing(_ size: CGFloat) -> CGFloat { max(6, size * 0.45) }
    static func headingSpacing(_ size: CGFloat, level: Int) -> CGFloat { size * (level <= 2 ? 0.8 : 0.5) }
}

/// Measure wrapped cells at the same bounded width used to place them. A Grid
/// inside a horizontal scroller otherwise asks for a single-line ideal height.
private struct NoteTableCellLayout: Layout {
    let maxColumnWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let cell = subviews.first else { return .zero }
        let ideal = cell.sizeThatFits(.unspecified)
        // Return the natural width for measurement. During placement, let the
        // cell fill its Grid column so the header tint reaches both dividers.
        let offered = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? ideal.width
        let width = max(88, min(maxColumnWidth, offered))
        let measured = cell.sizeThatFits(ProposedViewSize(width: width, height: nil))
        let rowHeight = proposal.height.flatMap { $0.isFinite ? $0 : nil } ?? 0
        return CGSize(width: width, height: max(measured.height, rowHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading,
                             proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

/// Frozen rendering inputs for audience snapshots. Ordinary previews capture
/// current preferences on each request, while Presenter retains its accepted copy.
struct RichNotePreviewConfiguration: Equatable {
    let defaultText: String
    let hermas: HermasText
    let scripture: Bool
    let threshold: Double
    let replacer: Bool
    let rules: [WordReplacerRule]
    let fontFamily: String
    let catalogCount: Int

    @MainActor init(app: AppModel) {
        defaultText = app.defaultText
        hermas = app.hermasEdition
        scripture = app.noteScriptureBlock
        threshold = app.noteScriptureBlockThreshold
        replacer = app.wordReplacerEnabled
        rules = app.wordReplacerRules
        fontFamily = app.notesFontFamily
        catalogCount = app.bookCatalog.count
    }
}

struct NotePreviewTypography: Equatable {
    let family: String
    let bodySize: CGFloat

    var captionFont: Font { ScriptureFont.font(family, size: max(12, bodySize * 0.76)) }
    var tableColumnWidth: CGFloat { min(448, max(240, bodySize * 13)) }

    func headingFont(_ level: Int) -> Font {
        ScriptureFont.font(family, size: bodySize * NoteTypography.headingScale(level)).weight(.semibold)
    }
}

/// Expanded read-only note surfaces opt into verified reference cards. Tiny
/// list/tab thumbnails keep their existing inexpensive Markdown rendering.
struct RichNotePreview: View {
    @Environment(AppModel.self) private var app
    let source: String
    var textId: String? = nil
    var identity = ""
    var maxBlocks: Int? = nil
    var interactive = true
    var configuration: RichNotePreviewConfiguration? = nil
    var bodySize: CGFloat? = nil
    var preparedSegments: [BereanNotes.NoteReferencePreview.Segment]? = nil

    init(source: String, textId: String? = nil, identity: String = "", maxBlocks: Int? = nil,
         interactive: Bool = true, configuration: RichNotePreviewConfiguration? = nil, bodySize: CGFloat? = nil,
         preparedSegments: [BereanNotes.NoteReferencePreview.Segment]? = nil) {
        self.source = source
        self.textId = textId
        self.identity = identity
        self.maxBlocks = maxBlocks
        self.interactive = interactive
        self.configuration = configuration
        self.bodySize = bodySize
        self.preparedSegments = preparedSegments
    }

    private struct Request: Equatable {
        let source: String
        let identity: String
        let textId: String
        let defaultText: String
        let hermas: HermasText
        let scripture: Bool
        let threshold: Double
        let replacer: Bool
        let rules: [WordReplacerRule]
        let catalogCount: Int
    }
    private struct Snapshot {
        let request: Request
        let segments: [BereanNotes.NoteReferencePreview.Segment]
    }
    @State private var snapshot: Snapshot?
    #if os(macOS)
    @ScaledMetric(relativeTo: .body) private var previewBodySize = 14.0
    #else
    @ScaledMetric(relativeTo: .body) private var previewBodySize = 17.0
    #endif
    private var renderingConfiguration: RichNotePreviewConfiguration {
        configuration ?? RichNotePreviewConfiguration(app: app)
    }

    private var request: Request {
        let config = renderingConfiguration
        return Request(source: source, identity: identity, textId: textId ?? config.defaultText, defaultText: config.defaultText,
                       hermas: HermasText(rawValue: textId ?? "") ?? config.hermas,
                       scripture: config.scripture, threshold: config.threshold,
                       replacer: config.replacer, rules: config.rules, catalogCount: config.catalogCount)
    }

    var body: some View {
        let input = request
        let family = renderingConfiguration.fontFamily
        let typography = bodySize.map { NotePreviewTypography(family: family, bodySize: $0) }
        let segments = preparedSegments ?? (snapshot?.request == input ? snapshot?.segments : nil)
        MarkdownText(source, maxBlocks: maxBlocks, interactive: interactive, presentation: .document,
                     referenceSegments: segments, typography: typography)
            .font(ScriptureFont.font(family, size: bodySize ?? previewBodySize))
            .task(id: input) { if preparedSegments == nil { await prepare(input) } }
    }

    /// Audience views prepare the complete projection before accepting a snapshot,
    /// so a pending reference verification cannot reflow a paused document.
    @MainActor static func prepareSegments(source: String, textId: String?, identity: String,
                                          configuration: RichNotePreviewConfiguration, app: AppModel) async
        -> [BereanNotes.NoteReferencePreview.Segment]? {
        let input = Request(source: source, identity: identity, textId: textId ?? configuration.defaultText,
                            defaultText: configuration.defaultText,
                            hermas: HermasText(rawValue: textId ?? "") ?? configuration.hermas,
                            scripture: configuration.scripture, threshold: configuration.threshold,
                            replacer: configuration.replacer, rules: configuration.rules, catalogCount: configuration.catalogCount)
        return await verifiedSegments(input, app: app)
    }

    private func prepare(_ input: Request) async {
        guard let segments = await Self.verifiedSegments(input, app: app), !Task.isCancelled, input == request else { return }
        snapshot = Snapshot(request: input, segments: segments)
    }

    @MainActor private static func verifiedSegments(_ input: Request, app: AppModel) async
        -> [BereanNotes.NoteReferencePreview.Segment]? {
        let scan = Task.detached(priority: .userInitiated) {
            input.scripture ? Array(NoteScriptureBlock.candidates(in: input.source, hermas: input.hermas).prefix(16)) : []
        }
        let blocks = await withTaskCancellationHandler { await scan.value } onCancel: { scan.cancel() }
        guard !Task.isCancelled else { return nil }
        let candidates = blocks.compactMap { block -> NoteScriptureBlockVerification.Candidate? in
            // Preserve the captured Hermas choice even if the live preference
            // changes while a frozen audience preview is being prepared.
            let reference = Reference.parse(block.reference, hermas: input.hermas)
            let preferred = reference.map { Reference.isHermasBook($0.bookId) } == true ? input.hermas.rawValue : input.textId
            guard let passage = app.resolvePassage(block.reference, preferring: preferred),
                  let parsed = Reference.parse(block.reference, hermas: HermasText(rawValue: passage.textId) ?? input.hermas) else { return nil }
            return .init(block: block, reference: parsed, textId: passage.textId)
        }
        let verified = await NoteScriptureBlockVerification.verified(candidates, in: input.source, bible: app.bible,
            replacer: input.replacer, rules: input.rules, threshold: input.threshold)
        guard !Task.isCancelled else { return nil }
        let projection = Task.detached(priority: .userInitiated) {
            BereanNotes.NoteReferencePreview.renderedSegments(in: input.source, verifiedScripture: verified)
        }
        let segments = await withTaskCancellationHandler { await projection.value } onCancel: { projection.cancel() }
        guard !Task.isCancelled else { return nil }
        return segments
    }
}

/// Browsing several dates or messages should not contact every host linked
/// from those documents. Keep links active, and load just the chosen image.
private struct RemoteNoteImagePreview: View {
    let url: URL
    let caption: String
    let width: Int?
    @State private var requested: URL?
    @State private var attempt = 0

    var body: some View {
        if requested == url {
            AsyncImage(url: url) { phase in
                if let picture = phase.image {
                    picture.resizable().scaledToFit()
                        .frame(maxWidth: width.map { CGFloat($0) } ?? .infinity, alignment: .leading)
                        .clipShape(.rect(cornerRadius: 6))
                        .accessibilityLabel(caption.isEmpty ? "Image" : caption)
                } else if phase.error != nil {
                    Button("Image unavailable. Try Again", systemImage: "arrow.clockwise") {
                        attempt += 1
                    }
                    .buttonStyle(.interactivePlain)
                } else {
                    ProgressView().accessibilityLabel("Loading image")
                }
            }
            .id(attempt)
        } else if let host = url.host, !host.isEmpty, url.user == nil, url.password == nil {
            Button { requested = url } label: {
                Label("Load image from \(host)", systemImage: "photo")
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .frame(minHeight: 36, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.interactivePlain)
        } else {
            Label("Image unavailable", systemImage: "photo").foregroundStyle(.secondary)
        }
    }
}

struct MarkdownText: View {
    let source: String
    let expands: Bool
    let maxBlocks: Int?
    let interactive: Bool
    let presentation: NotePreviewPresentation
    let referenceSegments: [BereanNotes.NoteReferencePreview.Segment]?
    let typography: NotePreviewTypography?
    private var compact: Bool { presentation == .compact }
    init(_ s: String, expands: Bool = true, maxBlocks: Int? = nil, interactive: Bool = true,
         presentation: NotePreviewPresentation? = nil, referenceSegments: [BereanNotes.NoteReferencePreview.Segment]? = nil,
         typography: NotePreviewTypography? = nil) {
        source = s
        self.expands = expands
        self.maxBlocks = maxBlocks
        self.interactive = interactive
        self.presentation = presentation ?? (interactive ? .document : .compact)
        self.referenceSegments = referenceSegments
        self.typography = typography
    }

    private enum RenderedBlock {
        case content(NotePreviewBlock)
        case reference(BereanNotes.NoteReferencePreview.Card)
    }
    private var renderedBlocks: [RenderedBlock] {
        var result: [RenderedBlock] = []
        for segment in referenceSegments ?? [.markdown(source)] {
            let remaining = maxBlocks.map { max(0, $0 - result.count) }
            if remaining == 0 { break }
            switch segment {
            case .markdown(let text):
                // Cards supply their own paragraph spacing; boundary newlines
                // must not turn into several extra blank preview rows.
                let markdown = referenceSegments == nil ? text : text.trimmingCharacters(in: .newlines)
                if !markdown.isEmpty { result += NotePreviewBlock.parse(markdown, limit: remaining).map(RenderedBlock.content) }
            case .reference(let card): result.append(.reference(card))
            }
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 10) {
            ForEach(Array(renderedBlocks.enumerated()), id: \.offset) { _, rendered in
                switch rendered {
                case .content(let content): previewBlock(content)
                case .reference(let card): referenceCard(card)
                }
            }
        }
        .lineSpacing(compact ? 0 : 2)
        .frame(maxWidth: expands ? .infinity : nil, alignment: .leading)
    }
    @ViewBuilder private func previewBlock(_ content: NotePreviewBlock) -> some View {
        switch content {
        case .line(let line): block(line)
        case .code(let lines):
            Text(verbatim: lines.joined(separator: "\n"))
                .fontDesign(.monospaced)
                .padding(compact ? 8 : 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.secondary.opacity(0.07), in: .rect(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary) }
        case .table(let table): tableView(table)
        case .callout(let kind, let title, let body): calloutView(kind, title: title, body: body)
        }
    }

    private func referenceCard(_ card: BereanNotes.NoteReferencePreview.Card) -> some View {
        let scripture = card.kind == .scripture
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: scripture ? "book" : "character.book.closed")
                    .font(typography?.captionFont ?? .caption).foregroundStyle(.secondary).accessibilityHidden(true)
                referenceHeading(card)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            MarkdownText(card.body, maxBlocks: maxBlocks, interactive: interactive, presentation: presentation, typography: typography)
        }
        .padding(compact ? 8 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.06), in: .rect(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(.quaternary) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(scripture ? "Scripture quotation" : "Lexicon entry")
    }

    private func referenceHeadingText(_ card: BereanNotes.NoteReferencePreview.Card) -> AttributedString {
        var heading = styledNotePreviewInline(card.heading, interactive: interactive)
        if interactive {
            switch card.kind {
            case .scripture:
                heading.link = card.heading.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
                    .flatMap { URL(string: "berean-note:" + $0) }
            case .lexicon(let number): heading.link = URL(string: "berean-native-dev://lexicon/" + number)
            }
        }
        return heading
    }

    @ViewBuilder private func referenceHeading(_ card: BereanNotes.NoteReferencePreview.Card) -> some View {
        let heading = referenceHeadingText(card)
        #if os(macOS)
        if heading.link != nil { ReferenceLinkText(text: heading, semibold: true) }
        else { Text(heading).fontWeight(.semibold) }
        #else
        Text(heading).fontWeight(.semibold)
        #endif
    }

    private func calloutView(_ kind: NoteCalloutKind, title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: kind.symbol)
                    .foregroundStyle(kind.color)
                    .accessibilityHidden(true)
                Text(kind.label).fontWeight(.semibold)
                if !title.isEmpty { inline(title, semibold: true) }
            }
            .accessibilityAddTraits(interactive ? .isHeader : [])
            if !body.isEmpty { MarkdownText(body, maxBlocks: maxBlocks, interactive: interactive, presentation: presentation, typography: typography) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(kind.color.opacity(0.09), in: .rect(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(kind.color.opacity(0.25)) }
    }

    @ViewBuilder private func tableView(_ table: NotePreviewTable) -> some View {
        if !compact {
            ScrollView(.horizontal) {
                tableGrid(table).fixedSize(horizontal: true, vertical: true)
            }
            .fixedSize(horizontal: false, vertical: true)
            .scrollIndicators(.hidden)
        } else {
            tableGrid(table)
        }
    }

    private func tableGrid(_ table: NotePreviewTable) -> some View {
        Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            ForEach(table.rows.indices, id: \.self) { row in
                GridRow {
                    ForEach(table.alignments.indices, id: \.self) { column in
                        tableCell(table.rows[row][column], header: row == 0, alignment: table.alignments[column])
                            .gridColumnAlignment(table.alignments[column].frame.horizontal)
                            .accessibilityAddTraits(row == 0 ? .isHeader : [])
                        if column < table.alignments.count - 1 {
                            Rectangle().fill(.quaternary)
                                .frame(width: 1)
                                .gridCellUnsizedAxes(.vertical)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .background(row == 0 ? Color.secondary.opacity(0.07) : .clear)
                if row != table.rows.indices.last {
                    Divider().gridCellUnsizedAxes(.horizontal)
                }
            }
        }
        .background(.background)
        .clipShape(.rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Table")
    }

    @ViewBuilder private func tableCell(_ source: String, header: Bool, alignment: NotePreviewTable.Alignment) -> some View {
        if compact {
            inline(source, semibold: header)
                .multilineTextAlignment(alignment.text).lineLimit(1)
                .padding(.horizontal, 6).padding(.vertical, 4)
                .frame(maxWidth: 240, alignment: alignment.frame)
        } else {
            NoteTableCellLayout(maxColumnWidth: typography?.tableColumnWidth ?? 240) {
                inline(source, semibold: header)
                    .multilineTextAlignment(alignment.text).lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: alignment.frame)
            }
        }
    }

    @ViewBuilder private func inline(_ s: String, semibold: Bool = false, secondary: Bool = false) -> some View {
        let text = styledNotePreviewInline(s, interactive: interactive)
        #if os(macOS)
        if text.runs.contains(where: { $0.link != nil }) {
            ReferenceLinkText(text: text, color: secondary ? .secondaryLabelColor : .labelColor, semibold: semibold)
        } else {
            if secondary {
                Text(text).fontWeight(semibold ? .semibold : nil).foregroundStyle(.secondary)
            } else {
                Text(text).fontWeight(semibold ? .semibold : nil)
            }
        }
        #else
        if secondary {
            Text(text).fontWeight(semibold ? .semibold : nil).foregroundStyle(.secondary)
        } else {
            Text(text).fontWeight(semibold ? .semibold : nil)
        }
        #endif
    }

    private func standaloneScriptureLink(_ line: String) -> (label: String, url: URL)? {
        guard let parsed = try? AttributedString(markdown: line, options: .init(interpretedSyntax: .inlineOnly)),
              let url = parsed.runs.first?.link,
              parsed.runs.allSatisfy({ $0.link == url }),
              case .verse? = DeepLink.parse(url.absoluteString) else { return nil }
        return (String(parsed.characters), url)
    }

    @ViewBuilder func block(_ line: String) -> some View {
        let t = line.trimmingCharacters(in: .whitespaces)
        let leading = NoteImages.leadingImage(in: t)
        let prefix = leading?.image.source.prefix(11).lowercased() ?? ""
        if interactive, let image = leading?.image,
           prefix.hasPrefix("https://") || prefix.hasPrefix("http://"),
           let url = URL(string: image.source) {
            VStack(alignment: .leading, spacing: 4) {
                RemoteNoteImagePreview(url: url, caption: image.alt, width: image.width)
                if !image.alt.isEmpty { Text(image.alt).font(typography?.captionFont ?? .caption).foregroundStyle(.secondary) }
                if let remainder = leading?.remainder, !remainder.trimmingCharacters(in: .whitespaces).isEmpty {
                    if NoteImages.leadingImage(in: remainder.trimmingCharacters(in: .whitespaces)) != nil {
                        MarkdownText(remainder, expands: expands, maxBlocks: maxBlocks, interactive: interactive, presentation: presentation, typography: typography)
                    } else {
                        inline(remainder)
                    }
                }
            }
        } else if let image = leading?.image, prefix == "data:image/" {
            VStack(alignment: .leading, spacing: 4) {
                PreviewImage(source: image.source, caption: image.alt, width: image.width, compact: compact)
                if !image.alt.isEmpty { Text(image.alt).font(typography?.captionFont ?? .caption).foregroundStyle(.secondary) }
                if let remainder = leading?.remainder, !remainder.trimmingCharacters(in: .whitespaces).isEmpty {
                    if NoteImages.leadingImage(in: remainder.trimmingCharacters(in: .whitespaces)) != nil {
                        MarkdownText(remainder, expands: expands, maxBlocks: maxBlocks, interactive: interactive, presentation: presentation, typography: typography)
                    } else {
                        inline(remainder)
                    }
                }
            }
        } else if interactive, let passage = standaloneScriptureLink(t) {
            #if os(macOS)
            ReferenceLinkText(text: styledNotePreviewInline(t), scriptureLabel: passage.label)
                .padding(.vertical, 4)
            #else
            Link(destination: passage.url) {
                Label(passage.label, systemImage: "book")
                    .foregroundStyle(Color.accentColor)
                    .padding(.vertical, 4)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Open \(passage.label) in Scripture")
            #endif
        } else if let heading = notePreviewHeading(t) {
            let font: Font = typography?.headingFont(heading.level) ?? (compact ? .subheadline
                : (heading.level == 1 ? .title2 : heading.level == 2 ? .title3 : .headline))
            inline(heading.text).font(font.weight(.semibold))
                .padding(.top, compact ? 0 : (heading.level <= 2 ? 6 : 2))
                .accessibilityAddTraits(.isHeader)
        }
        else if t.hasPrefix(">") {
            inline(String(t.drop { $0 == ">" || $0.isWhitespace }), secondary: true)
                .padding(.leading, 11)
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1).fill(.secondary).frame(width: 3)
                }
        }
        else if let item = NotePreviewListItem(line) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let checked = item.checked {
                    Image(systemName: checked ? "checkmark.square" : "square")
                        .foregroundStyle(checked ? Color.accentColor : Color.secondary)
                        .accessibilityLabel(checked ? "Completed" : "Unchecked")
                } else {
                    Text(item.marker).monospacedDigit()
                }
                inline(item.content)
            }
            .padding(.leading, CGFloat(item.indent) * 12)
        }
        else if notePreviewRule(t) { Divider() }
        else if t.isEmpty { Spacer().frame(height: compact ? 2 : 4) }
        else { inline(line) }
    }
}

/// Recognizes the list markers kept by both native editors and by imported Markdown notes.
private struct NotePreviewListItem {
    let marker: String
    let content: String
    let checked: Bool?
    let indent: Int

    init?(_ line: String) {
        let whitespace = line.prefix { $0 == " " || $0 == "\t" }
        let body = line.dropFirst(whitespace.count)
        guard let split = body.firstIndex(where: { $0 == " " || $0 == "\t" }) else { return nil }
        let prefix = body[..<split]
        let unordered = prefix == "-" || prefix == "*" || prefix == "+"
        let digits = prefix.dropLast()
        let ordered = !digits.isEmpty && digits.allSatisfy { $0.isASCII && $0.isNumber }
            && (prefix.last == "." || prefix.last == ")")
        guard unordered || ordered else { return nil }

        let text = body[split...].drop { $0 == " " || $0 == "\t" }
        let taskMarker = text.prefix(3).lowercased()
        let remainder = text.dropFirst(3)
        if unordered, (taskMarker == "[ ]" || taskMarker == "[x]"),
           remainder.isEmpty || remainder.first == " " || remainder.first == "\t" {
            checked = taskMarker == "[x]"
            content = String(remainder.drop { $0 == " " || $0 == "\t" })
        } else {
            checked = nil
            content = String(text)
        }
        marker = unordered ? "•" : String(prefix)
        indent = min(5, whitespace.reduce(0) { $0 + ($1 == "\t" ? 2 : 1) } / 2)
    }

    var printMarker: String {
        if let checked { return checked ? "☑" : "☐" }
        return marker
    }
}

private struct NotePreviewTable {
    enum Alignment {
        case leading, center, trailing

        var frame: SwiftUI.Alignment {
            switch self {
            case .leading: .leading
            case .center: .center
            case .trailing: .trailing
            }
        }

        var text: TextAlignment {
            switch self {
            case .leading: .leading
            case .center: .center
            case .trailing: .trailing
            }
        }
    }

    var rows: [[String]]
    let alignments: [Alignment]

    /// Share delimiter handling with the editor, including escaped pipes.
    static func cells(_ line: String) -> [String]? {
        let text = line as NSString
        let cells = MarkdownLiveSpans.tableCells(in: text, range: NSRange(location: 0, length: text.length))
        guard !cells.isEmpty else { return nil }
        return cells.map { text.substring(with: $0).trimmingCharacters(in: .whitespaces) }
    }

    static func alignment(_ separator: String) -> Alignment? {
        guard separator.range(of: #"^:?-{3,}:?$"#, options: .regularExpression) != nil else { return nil }
        if separator.hasSuffix(":") { return separator.hasPrefix(":") ? .center : .trailing }
        return .leading
    }
}

enum NoteCalloutKind: String, CaseIterable {
    case note, tip, warning, important, caution

    var label: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .note: "info.circle"
        case .tip: "lightbulb"
        case .warning: "exclamationmark.triangle"
        case .important: "exclamationmark.circle"
        case .caution: "xmark.octagon"
        }
    }

    var color: Color {
        switch self {
        case .note: .blue
        case .tip: .green
        case .warning: .orange
        case .important: .purple
        case .caution: .red
        }
    }
}

private enum NotePreviewBlock {
    case line(String)
    case code([String])
    case table(NotePreviewTable)
    case callout(NoteCalloutKind, title: String, body: String)

    private static func quotedContent(_ line: String) -> Substring? {
        let trimmed = line.drop { $0 == " " || $0 == "\t" }
        guard trimmed.first == ">" else { return nil }
        let body = trimmed.dropFirst()
        return body.first == " " ? body.dropFirst() : body
    }

    static func parse(_ source: String, limit: Int? = nil) -> [Self] {
        let normalized = MarkdownLiveSpans.resolvingReferenceLinksForPreview(source).replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalized.components(separatedBy: "\n")
        var recoveredRules = Set<Int>(), tableHeaders = Set<Int>(), tableRows = Set<Int>()
        if normalized.contains("|") {
            let sourceText = normalized as NSString
            let spans = MarkdownLiveSpans.spans(normalized)
            let headerOffsets = Set(spans.filter { $0.kind == .tableHeader }.map(\.range.location))
            let rowOffsets = Set(spans.filter { $0.kind == .tableRow }.map(\.range.location))
            let ruleOffsets = Set(spans.compactMap { span in
                span.kind == .tableRule && sourceText.substring(with: span.range).contains("—")
                    ? span.range.location : nil
            })
            var offset = 0
            for (lineIndex, line) in lines.enumerated() {
                if headerOffsets.contains(offset) { tableHeaders.insert(lineIndex) }
                if rowOffsets.contains(offset) { tableRows.insert(lineIndex) }
                if ruleOffsets.contains(offset) { recoveredRules.insert(lineIndex) }
                offset += line.utf16.count + 1
            }
        }
        var blocks: [Self] = []
        var index = 0
        while index < lines.count, limit.map({ blocks.count < $0 }) ?? true {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if limit != nil, blocks.isEmpty, trimmed.isEmpty {
                index += 1
                continue
            }
            if trimmed.hasSuffix("-->"), trimmed.hasPrefix("<!--") {
                let comment = trimmed.dropFirst(4).dropLast(3).trimmingCharacters(in: .whitespaces)
                if comment.hasPrefix("berean:") || comment.hasPrefix("/berean:") {
                    index += 1
                    continue
                }
            }
            if let fence = NoteCodeFence(opening: line) {
                index += 1
                var code: [String] = []
                while index < lines.count {
                    if fence.closes(lines[index]) {
                        index += 1
                        break
                    }
                    if limit.map({ code.count < $0 }) ?? true { code.append(lines[index]) }
                    index += 1
                }
                blocks.append(.code(code))
                continue
            }
            if let quote = quotedContent(line), quote.hasPrefix("[!"),
               let end = quote.firstIndex(of: "]"),
               let kind = NoteCalloutKind(rawValue: quote.dropFirst(2).prefix { $0 != "]" }.lowercased()) {
                let title = quote[quote.index(after: end)...].trimmingCharacters(in: .whitespaces)
                var body: [Substring] = []
                index += 1
                while index < lines.count, let next = quotedContent(lines[index]) {
                    if next.hasPrefix("[!") { break }
                    body.append(next)
                    index += 1
                }
                blocks.append(.callout(kind, title: title, body: body.joined(separator: "\n")))
                continue
            }
            if tableHeaders.contains(index), index + 1 < lines.count,
               let header = NotePreviewTable.cells(line),
               let separator = NotePreviewTable.cells(lines[index + 1]),
               header.count == separator.count {
                let alignments = recoveredRules.contains(index + 1)
                    ? Array(repeating: NotePreviewTable.Alignment.leading, count: separator.count)
                    : separator.compactMap(NotePreviewTable.alignment)
                if alignments.count == header.count {
                    var table = NotePreviewTable(rows: [header], alignments: alignments)
                    index += 2
                    while index < lines.count, tableRows.contains(index), let row = NotePreviewTable.cells(lines[index]), !row.isEmpty, row.count <= header.count {
                        if index + 1 < lines.count, let rule = NotePreviewTable.cells(lines[index + 1]),
                           rule.count == row.count,
                           recoveredRules.contains(index + 1) || rule.allSatisfy({ NotePreviewTable.alignment($0) != nil }) {
                            break
                        }
                        if limit.map({ table.rows.count < $0 }) ?? true {
                            table.rows.append(row + Array(repeating: "", count: header.count - row.count))
                        }
                        index += 1
                    }
                    blocks.append(.table(table))
                    continue
                }
            }
            blocks.append(.line(line))
            index += 1
        }
        return blocks
    }
}

private func notePreviewHeading(_ line: String) -> (level: Int, text: String)? {
    let marks = line.prefix { $0 == "#" }
    guard (1...6).contains(marks.count),
          line.dropFirst(marks.count).first?.isWhitespace == true else { return nil }
    let text = line.dropFirst(marks.count).trimmingCharacters(in: .whitespaces)
    return (marks.count, text.replacingOccurrences(of: #"\s+#+$"#, with: "", options: .regularExpression))
}

private func notePreviewRule(_ line: String) -> Bool {
    let marks = line.filter { !$0.isWhitespace }
    guard marks.count >= 3, let mark = marks.first, "-*_".contains(mark) else { return false }
    return marks.allSatisfy { $0 == mark }
}

/// A title may be a copied heading, inline Markdown or a plain book name.
/// Keep literal hashtags and numbered titles. A link here is part of the
/// enclosing row's label, never a second navigation target.
func notePreviewTitle(_ source: String) -> AttributedString {
    let line = source.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !line.isEmpty else { return AttributedString("Untitled") }
    let title = line.hasPrefix("#") ? notePreviewHeading(line)?.text ?? line : line
    guard title.contains(where: { "*_`[<~=\\&".contains($0) }) else { return AttributedString(title) }
    let result = styledNotePreviewInline(title, interactive: false)
    return result.characters.allSatisfy(\.isWhitespace) ? AttributedString("Untitled") : result
}

/// Plain titles, the empty placeholder and the active insertion point
/// belong to the field. Only a title with markup needs a display copy.
func noteTitleDisplay(_ source: String, editing: Bool) -> AttributedString? {
    guard !editing, !source.isEmpty,
          source.contains(where: { "#*_`[<~=\\&".contains($0) }) else { return nil }
    let display = notePreviewTitle(source)
    return display.characters.elementsEqual(source) ? nil : display
}

/// AppKit window names and accessibility labels take plain strings. Keep
/// the original markup for editable drafts and rich row labels.
func noteNavigationTitle(_ source: String) -> String {
    guard !source.isEmpty else { return "Untitled" }
    if let title = noteTitleDisplay(source, editing: false) { return String(title.characters) }
    return source
}

/// Preserve rich runs when bringing a search hit into the first two lines.
/// Never hand raw Markdown or an attachment destination to a preview.
func noteMatchedText(_ source: AttributedString, query: String, mode: NotesWordMode = .all,
                     excerpt: Bool = false, before: Int = 26, after: Int = 100) -> AttributedString? {
    guard !query.isEmpty, !source.characters.isEmpty else { return nil }
    let terms = NotePreviewWindow.terms(query, phrase: mode == .phrase)
    let plain = String(source.characters)
    let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
    let matches = terms.compactMap { plain.range(of: $0, options: options) }
    guard let first = matches.min(by: { $0.lowerBound < $1.lowerBound }) else { return nil }
    var text = source
    for match in matches {
        guard let lower = AttributedString.Index(match.lowerBound, within: text),
              let upper = AttributedString.Index(match.upperBound, within: text) else { continue }
        text[lower..<upper].backgroundColor = Color.accentColor.opacity(0.2)
        text[lower..<upper].foregroundColor = .primary
    }
    guard excerpt else { return text }
    let start = plain.index(first.lowerBound, offsetBy: -before, limitedBy: plain.startIndex) ?? plain.startIndex
    let end = plain.index(first.upperBound, offsetBy: after, limitedBy: plain.endIndex) ?? plain.endIndex
    guard let lower = AttributedString.Index(start, within: text),
          let upper = AttributedString.Index(end, within: text) else { return text }
    return AttributedString(start == plain.startIndex ? "" : "…")
        + AttributedString(text[lower..<upper])
        + AttributedString(end == plain.endIndex ? "" : "…")
}

/// Compact previews keep inline formatting while fitting inside a line-limited label.
func notePreviewExcerpt(
    _ source: String,
    limit: Int? = nil,
    singleLine: Bool = false,
    skippingFirstLineMatching title: String? = nil
) -> AttributedString {
    var result = AttributedString()
    func append(_ text: AttributedString) {
        guard text.characters.contains(where: { !$0.isWhitespace }) else { return }
        if result.characters.isEmpty, let title,
           String(text.characters).trimmingCharacters(in: .whitespacesAndNewlines) == title { return }
        if !result.characters.isEmpty { result += AttributedString(singleLine ? " " : "\n") }
        result += text
    }

    for block in NotePreviewBlock.parse(source) {
        switch block {
        case .line(let line):
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let heading = notePreviewHeading(trimmed) {
                var text = styledNotePreviewInline(heading.text, interactive: false)
                for run in text.runs.map({ ($0.range, $0.inlinePresentationIntent ?? []) }) {
                    text[run.0].inlinePresentationIntent = run.1.union(.stronglyEmphasized)
                }
                append(text)
            } else if notePreviewRule(trimmed) {
                continue
            } else if let item = NotePreviewListItem(line) {
                append(AttributedString(item.printMarker + " ") + styledNotePreviewInline(item.content, interactive: false))
            } else {
                let content = trimmed.hasPrefix(">") ? String(trimmed.drop { $0 == ">" || $0.isWhitespace }) : trimmed
                append(styledNotePreviewInline(content, interactive: false))
            }
        case .code(let lines):
            for line in lines {
                var code = AttributedString(line)
                code.inlinePresentationIntent = .code
                append(code)
                if let limit, result.characters.count >= limit { break }
            }
        case .table(let table):
            for row in table.rows {
                var text = AttributedString()
                for cell in row where !cell.isEmpty {
                    if !text.characters.isEmpty { text += AttributedString(" · ") }
                    text += styledNotePreviewInline(cell, interactive: false)
                }
                append(text)
                if let limit, result.characters.count >= limit { break }
            }
        case .callout(let kind, let title, let body):
            var label = AttributedString(kind.label)
            label.inlinePresentationIntent = .stronglyEmphasized
            if !title.isEmpty { label += AttributedString(" — ") + styledNotePreviewInline(title, interactive: false) }
            append(label)
            append(notePreviewExcerpt(body, limit: limit, singleLine: singleLine))
        }
        if let limit, result.characters.count >= limit { break }
    }
    if let limit, result.characters.count > limit {
        let end = result.characters.index(result.startIndex, offsetBy: limit)
        return AttributedString(result[..<end]) + AttributedString("…")
    }
    return result
}

/// Compact note rows read across the cells of a table, leaving its Markdown intact.
func noteExcerptText(_ source: String) -> String {
    guard source.contains("|") else { return MarkdownLiveSpans.plainText(source) }
    let blocks = NotePreviewBlock.parse(source)
    guard blocks.contains(where: { if case .table = $0 { true } else { false } }) else {
        return MarkdownLiveSpans.plainText(source)
    }
    return blocks.map { block in
        switch block {
        case .line(let line):
            return MarkdownLiveSpans.plainText(line)
        case .code(let lines):
            return lines.joined(separator: "\n")
        case .callout(let kind, let title, let body):
            return kind.label + ": " + MarkdownLiveSpans.plainText(title + "\n" + body)
        case .table(let table):
            return table.rows.map { row in
                row.map { cell in
                    notePreviewInline(cell).map { String($0.text.characters) }.joined()
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                }.filter { !$0.isEmpty }.joined(separator: " · ")
            }.joined(separator: "\n")
        }
    }.joined(separator: "\n")
}

private enum NotePreviewMark {
    case highlight(String)
    case underline
    case wikiLink
    case image
}

private struct NotePreviewRun {
    let text: AttributedString
    let marks: [NotePreviewMark]
}

private func styledNotePreviewInline(_ source: String, interactive: Bool = true) -> AttributedString {
    var result = AttributedString()
    for run in notePreviewInline(source) {
        var text = run.text
        if !interactive, text.runs.contains(where: { $0.link != nil }) {
            for link in text.runs.filter({ $0.link != nil }).map(\.range) {
                text[link].link = nil
                text[link].foregroundColor = .accentColor
            }
        }
        for mark in run.marks {
            switch mark {
            case .highlight(let color):
                text.backgroundColor = Color.highlight(color).opacity(0.35)
                text.foregroundColor = .primary
            case .underline:
                text.underlineStyle = .single
            case .wikiLink:
                text.foregroundColor = .accentColor
            case .image:
                break
            }
        }
        result += text
    }
    return result
}

/// Replace the editor's custom delimiters during Markdown parsing so standard
/// emphasis can still span the boundaries of a note-specific mark.
private func notePreviewInline(_ source: String) -> [NotePreviewRun] {
    func parse(_ text: String) -> AttributedString {
        guard var parsed = try? AttributedString(markdown: text, options: .init(
            interpretedSyntax: .inlineOnlyPreservingWhitespace, appliesSourcePositionAttributes: true)) else {
            return AttributedString(text)
        }
        // Foundation merges a link label into one run, dropping its internal emphasis.
        // Reparse just that label, retaining outer intent and the original destination.
        // Replace only byte-identical visible characters in this disposable preview.
        let labelRanges = parsed.runs.contains(where: { $0.link != nil }) ? MarkdownLiveSpans.spans(text).compactMap { span -> NSRange? in
            if case .link = span.kind { return span.range }; return nil
        } : []
        let links = parsed.runs.compactMap { run -> (offset: Int, length: Int, label: AttributedString)? in
            guard let destination = run.link, let position = run.markdownSourcePosition,
                  let sourceRange = Range(position, in: text),
                  let labelRange = labelRanges.first(where: { NSIntersectionRange($0, NSRange(sourceRange, in: text)) == NSRange(sourceRange, in: text) }),
                  var label = try? AttributedString(markdown: (text as NSString).substring(with: labelRange),
                      options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)),
                  String(label.characters).utf8.elementsEqual(String(parsed[run.range].characters).utf8) else { return nil }
            let inherited = run.inlinePresentationIntent ?? []
            let styles = label.runs.map { ($0.range, $0.inlinePresentationIntent ?? []) }
            for (range, intent) in styles { label[range].inlinePresentationIntent = intent.union(inherited) }
            label.link = destination
            return (parsed.characters.distance(from: parsed.startIndex, to: run.range.lowerBound),
                    parsed.characters.distance(from: run.range.lowerBound, to: run.range.upperBound), label)
        }
        for link in links.reversed() {
            let start = parsed.characters.index(parsed.startIndex, offsetBy: link.offset)
            let end = parsed.characters.index(start, offsetBy: link.length)
            parsed.replaceSubrange(start..<end, with: link.label)
        }
        return parsed
    }

    guard source.contains("==") || source.contains("<mark class=\"hl-") ||
            source.contains("<u>") || source.contains("[[") || source.contains("![") else {
        return [NotePreviewRun(text: parse(source), marks: [])]
    }
    let spans = MarkdownLiveSpans.spans(source)
    let hidden = spans.filter { $0.kind == .hidden }
    let hiddenByEnd = Dictionary(grouping: hidden, by: { $0.range.upperBound })
    let hiddenByStart = Dictionary(grouping: hidden, by: { $0.range.location })
    var marks: [NotePreviewMark] = []
    var edits: [(range: NSRange, token: String)] = []
    var usedDelimiters = Set<NSRange>()
    var prefix = "\u{E000}"
    while source.contains(prefix) { prefix += "\u{E001}" }
    let suffix = "\u{E002}"
    let sourceText = source as NSString
    for span in spans {
        let mark: NotePreviewMark
        let opening: String
        let closing: String
        switch span.kind {
        case .highlight(let color):
            mark = .highlight(color ?? "yellow")
            opening = color.map { "<mark class=\"hl-\($0)\">" } ?? "=="
            closing = color == nil ? "==" : "</mark>"
        case .underline: (mark, opening, closing) = (.underline, "<u>", "</u>")
        case .wikilink: (mark, opening, closing) = (.wikiLink, "[[", "]]")
        case .image: (mark, opening, closing) = (.image, "![", ")")
        default: continue
        }
        guard let before = hiddenByEnd[span.range.location]?.first(where: {
            sourceText.substring(with: $0.range).hasPrefix(opening)
        }), let after = hiddenByStart[span.range.upperBound]?.first(where: {
            sourceText.substring(with: $0.range).hasSuffix(closing)
        }), !usedDelimiters.contains(before.range), !usedDelimiters.contains(after.range) else { continue }
        marks.append(mark)
        edits.append((before.range, prefix + String(marks.count) + suffix))
        edits.append((after.range, prefix + String(-marks.count) + suffix))
        usedDelimiters.insert(before.range)
        usedDelimiters.insert(after.range)
    }
    guard !edits.isEmpty else { return [NotePreviewRun(text: parse(source), marks: [])] }

    let marked = NSMutableString(string: source)
    for edit in edits.sorted(by: { $0.range.location > $1.range.location }) {
        marked.replaceCharacters(in: edit.range, with: edit.token)
    }
    let parsed = parse(marked as String)
    let plain = String(parsed.characters)
    func segment(_ range: Range<String.Index>) -> AttributedString? {
        guard let start = AttributedString.Index(range.lowerBound, within: parsed),
              let end = AttributedString.Index(range.upperBound, within: parsed) else { return nil }
        return AttributedString(parsed[start..<end])
    }

    var runs: [NotePreviewRun] = []
    var activeMarks: [Int] = []
    var cursor = plain.startIndex
    while let start = plain.range(of: prefix, range: cursor..<plain.endIndex),
          let end = plain.range(of: suffix, range: start.upperBound..<plain.endIndex),
          let index = Int(plain[start.upperBound..<end.lowerBound]) {
        if let text = segment(cursor..<start.lowerBound), !text.characters.isEmpty {
            runs.append(NotePreviewRun(text: text, marks: activeMarks.map { marks[$0 - 1] }))
        }
        if index > 0 { activeMarks.append(index) }
        else { activeMarks.removeAll { $0 == -index } }
        cursor = end.upperBound
    }
    if let text = segment(cursor..<plain.endIndex), !text.characters.isEmpty {
        runs.append(NotePreviewRun(text: text, marks: activeMarks.map { marks[$0 - 1] }))
    }
    return runs
}

/// Print markup is built only from parsed text. Raw HTML and resource URLs in notes are never loaded.
private enum NotePrintMarkup {
    private static let backgrounds = [
        "yellow": "#fff0a3", "orange": "#ffd5ae", "pink": "#fbcfe8",
        "red": "#ffc7c7", "green": "#c7ebc0", "blue": "#c7e2ff", "purple": "#e4d1fb",
        "amber": "#fce9ad", "rose": "#ffd5df", "violet": "#e4d8fd", "indigo": "#d4d7fd",
        "sky": "#c5edfc", "cyan": "#bdf1f6", "teal": "#c1f1e9", "lime": "#e0f6b7"
    ]

    static func document(title: String, body: String, scriptureBlocks: [NoteScriptureBlock], preface: String? = nil) -> String {
        let heading = title.isEmpty ? "" : "<h1>\(escape(title))</h1>"
        // Render the saved meaning independently; prepending it to the editor source
        // would invalidate verified Scripture block offsets and code-fence boundaries.
        let renderedPreface = preface.map { contents($0, scriptureBlocks: []) } ?? ""
        let renderedBody = renderedPreface + contents(body, scriptureBlocks: scriptureBlocks)
        return """
            <!doctype html><html><head><meta charset="utf-8"><style>
            body { font: 12pt -apple-system, Helvetica, sans-serif; color: #111; }
            p { margin: 0 0 6pt; } h1, h2, h3 { margin: 10pt 0 6pt; }
            blockquote { border-left: 2pt solid #999; margin: 4pt 0; padding-left: 9pt; }
            .callout { padding: 7pt 9pt; margin: 8pt 0; border-left: 2pt solid #999; background: #f4f4f4; }
            .reference-block { padding: 6pt 9pt; margin: 8pt 0; border-left: 2pt solid #788197; background: #f3f5f8; page-break-inside: avoid; }
            pre, code { font-family: monospace; } pre { white-space: pre-wrap; }
            table { border-collapse: collapse; margin: 8pt 0; width: 100%; table-layout: fixed; }
            td, th { border: 1px solid #bbb; padding: 4pt 6pt; overflow-wrap: break-word; text-align: left; }
            th { background: #f4f4f4; }
            .center { text-align: center; } .trailing { text-align: right; }
            </style></head><body>\(heading)\(renderedBody)</body></html>
            """
    }

    private static func contents(_ body: String, scriptureBlocks: [NoteScriptureBlock]) -> String {
        let source = body as NSString
        let literal = MarkdownLiveSpans.spans(body).filter { $0.kind == .codeBlock || $0.kind == .code }.map(\.range)
        let ranges = (NoteLexiconBlock.detect(in: body).map(\.range)
            + scriptureBlocks.filter { $0.isCurrent(in: body) }.map(\.range))
            .filter { range in !literal.contains { NSIntersectionRange(range, $0).length > 0 } }
            .sorted { $0.location < $1.location }
        guard !ranges.isEmpty else { return NotePreviewBlock.parse(body).map(block).joined(separator: "\n") }
        let references = MarkdownLiveSpans.ReferencePreview(body)
        func display(_ range: NSRange) -> String { references.source(in: range) ?? source.substring(with: range) }

        var parts: [String] = []
        var cursor = 0
        for range in ranges where range.location >= cursor {
            if range.location > cursor {
                let preceding = display(NSRange(location: cursor, length: range.location - cursor))
                // The paragraph break separates the two rendered blocks. Keep any additional blank lines.
                let markdown = preceding.last?.isNewline == true ? String(preceding.dropLast()) : preceding
                parts += NotePreviewBlock.parse(markdown).map(block)
            }
            let lines = display(range).split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            let rendered = lines.enumerated().map { index, line in
                let html = inline(String(line))
                return index == 0 && lines.count > 1 ? "<strong>\(html)</strong>" : html
            }.joined(separator: "<br>")
            parts.append("<p class=\"reference-block\">\(rendered)</p>")
            source.getLineStart(nil, end: &cursor, contentsEnd: nil,
                                for: NSRange(location: NSMaxRange(range) - 1, length: 1))
        }
        if cursor < source.length {
            parts += NotePreviewBlock.parse(display(NSRange(location: cursor, length: source.length - cursor))).map(block)
        }
        return parts.joined(separator: "\n")
    }

    private static func block(_ block: NotePreviewBlock) -> String {
        switch block {
        case .code(let lines):
            return "<pre>\(escape(lines.joined(separator: "\n")))</pre>"
        case .table(let table):
            let columnWidth = 100.0 / Double(table.alignments.count)
            func row(_ cells: [String], header: Bool) -> String {
                let tag = header ? "th" : "td"
                let scope = header ? " scope=\"col\"" : ""
                let rendered = zip(cells, table.alignments).map { cell, alignment in
                    "<\(tag) class=\"\(alignment)\" style=\"width: \(columnWidth)%\"\(scope)>\(inline(cell))</\(tag)>"
                }
                return "<tr>\(rendered.joined())</tr>"
            }
            let header = row(table.rows[0], header: true)
            let body = table.rows.dropFirst().map { row($0, header: false) }.joined()
            return "<table><thead>\(header)</thead><tbody>\(body)</tbody></table>"
        case .callout(let kind, let title, let body):
            let heading = title.isEmpty ? kind.label : kind.label + " — " + inline(title)
            let contents = body.isEmpty ? "" : NotePreviewBlock.parse(body).map(Self.block).joined()
            return "<div class=\"callout\"><p><strong>\(heading)</strong></p>\(contents)</div>"
        case .line(let line):
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { return "<br>" }
            if trimmed == "---" || trimmed == "***" { return "<hr>" }
            // An inline image line prints as the image (saved width, caption) — data: images only,
            // so printing never fetches from the network.
            if let image = NoteImages.find(in: trimmed).first, image.range.location == 0,
               let bytes = NoteImages.dataURIBytes(image.source), let mime = NoteImages.mimeType(of: bytes) {
                let width = image.width.map { "width: \(min($0, 640))px; " } ?? ""
                let caption = image.alt.isEmpty ? "" : "<p style=\"font-size: 9pt; color: #666; margin-top: 2pt\">\(escape(image.alt))</p>"
                return "<p><img src=\"data:\(mime);base64,\(bytes.base64EncodedString())\" style=\"\(width)max-width: 100%;\" alt=\"\(attributeEscape(image.alt))\"></p>\(caption)"
            }
            let headingLevel = trimmed.prefix { $0 == "#" }.count
            if (1...3).contains(headingLevel), trimmed.dropFirst(headingLevel).first == " " {
                return "<h\(headingLevel)>\(inline(String(trimmed.dropFirst(headingLevel + 1))))</h\(headingLevel)>"
            }
            if trimmed.hasPrefix(">") {
                return "<blockquote>\(inline(String(trimmed.dropFirst().trimmingCharacters(in: .whitespaces))))</blockquote>"
            }
            if let item = NotePreviewListItem(line) {
                let margin = 18 + item.indent * 12
                return "<p style=\"margin-left: \(margin)pt; text-indent: -18pt\">\(item.printMarker) \(inline(item.content))</p>"
            }
            return "<p>\(inline(line))</p>"
        }
    }

    private static func inline(_ source: String) -> String {
        notePreviewInline(source).map { piece in
            let text = piece.text
            let rendered = text.runs.map { run in
                var value = escape(String(text[run.range].characters))
                if let intent = run.inlinePresentationIntent {
                    if intent.contains(.code) { value = "<code>\(value)</code>" }
                    if intent.contains(.stronglyEmphasized) { value = "<strong>\(value)</strong>" }
                    if intent.contains(.emphasized) { value = "<em>\(value)</em>" }
                    if intent.contains(.strikethrough) { value = "<s>\(value)</s>" }
                }
                if run.link != nil { value = "<u>\(value)</u>" }
                return value
            }.joined()
            return piece.marks.reduce(rendered) { value, mark in
                switch mark {
                case .highlight(let color):
                    return "<mark style=\"background-color: \(backgrounds[color] ?? "#fff0a3")\">\(value)</mark>"
                case .underline, .wikiLink: return "<u>\(value)</u>"
                case .image: return value
                }
            }
        }.joined()
    }

    private static func attributeEscape(_ source: String) -> String {
        escape(source).replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    private static func escape(_ source: String) -> String {
        source.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}

// MARK: - Study notes

/// The live search field stays outside this subtree. Changing scope or
/// search terms replaces the entire result set, including its paging cursor.
private struct StudyNoteMatches: View {
    struct Request: Hashable {
        let passage: StudyNotePassage?
        let query: String
        let sort: StudyNoteSort
        let revision: Int
    }

    @Environment(AppModel.self) private var app
    let request: Request
    let opening: String?
    let open: (String) -> Void
    let scroll: ScrollViewProxy
    let passageLabel: String?
    let emptyAction: (label: String, run: () -> Void)?

    private enum Direction { case initial, earlier, later }
    private static let pageSize = 32
    @State private var first = 0
    @State private var direction = Direction.initial
    @State private var reveal: String?
    @State private var rows: [StudyNoteRow] = []
    @State private var total: Int?
    @State private var requestID = 0
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        // The paging controls must participate in layout even when SwiftUI
        // is still estimating the last note's height after a history jump.
        VStack(alignment: .leading, spacing: 6) {
            if first > 0 && !loading && !failed {
                Button("Show Earlier Notes", systemImage: "chevron.up") { requestPage(.earlier) }
                    .buttonStyle(OptionButtonStyle())
            }
            LazyVStack(alignment: .leading, spacing: 6) {
                ForEach(rows) { row in
                    Button { open(row.id) } label: {
                        NoteRowView(note: row, query: request.query, passageLabel: passageLabel)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(OptionButtonStyle(active: row.id == opening))
                    .accessibilityAddTraits(row.id == opening ? .isSelected : [])
                    .id(row.id)
                }
            }
            if failed {
                Text(rows.isEmpty ? "Couldn’t load notes." : "Couldn’t load more notes.")
                    .font(.callout).foregroundStyle(.secondary)
                Button("Try Again", systemImage: "arrow.clockwise") { requestPage(direction) }
                    .buttonStyle(OptionButtonStyle())
            } else if loading {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity)
                    .accessibilityLabel("Loading notes")
            } else if rows.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text(emptyMessage).font(.callout).foregroundStyle(.secondary)
                    if let emptyAction {
                        Button(action: emptyAction.run) {
                            Label(emptyAction.label, systemImage: request.query.isEmpty ? "list.bullet" : "magnifyingglass")
                        }
                        .buttonStyle(OptionButtonStyle())
                        .foregroundStyle(.tint)
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 6)
            } else if let total, first + rows.count < total {
                let count = first == 0 ? "\(rows.count) of \(total)" : "\(first + 1)–\(first + rows.count) of \(total)"
                Button { requestPage(.later) } label: {
                    HStack {
                        Text("Show More")
                        Spacer(minLength: 6)
                        Text(count).font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(OptionButtonStyle())
                .accessibilityLabel("Show More Notes, \(count)")
            }
        }
        .onChange(of: reveal) { _, noteID in
            guard let noteID else { return }
            scroll.scrollTo(noteID, anchor: direction == .earlier ? .bottom : .center)
            reveal = nil
        }
        .task(id: requestID) {
            guard loading, !failed else { return }
            do {
                if rows.isEmpty, opening == nil, !request.query.isEmpty {
                    try await Task.sleep(for: .milliseconds(160))
                }
                try Task.checkCancellation()
                guard let reader = app.studyNoteReader else {
                    failed = true
                    return
                }
                let offset = direction == .earlier ? max(0, first - Self.pageSize) : first + rows.count
                let target = direction == .initial ? opening : nil
                let page = try await reader.page(passage: request.passage, query: request.query, sort: request.sort,
                                                 limit: Self.pageSize, offset: offset, returningTo: target)
                try Task.checkCancellation()
                guard request.revision == app.notesRevision else { return }
                switch direction {
                case .initial:
                    rows = page.rows
                    first = page.offset
                    if let target, rows.contains(where: { $0.id == target }) { reveal = target }
                case .earlier:
                    reveal = rows.first?.id
                    first = page.offset
                    rows.insert(contentsOf: page.rows, at: 0)
                case .later:
                    rows.append(contentsOf: page.rows)
                }
                total = page.totalCount
                loading = false
            } catch is CancellationError {
                return
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }

    private var emptyMessage: String {
        if !request.query.isEmpty { return "No matching notes." }
        return request.passage == nil ? "No notes yet." : "No notes for this passage."
    }

    private func requestPage(_ direction: Direction) {
        self.direction = direction
        loading = true
        failed = false
        requestID += 1
    }
}

/// Resolving a chapter's citations is independent of filtering note titles.
/// A citation failure must not hide notes that loaded successfully.
private struct StudyNoteConnections: View {
    @Environment(AppModel.self) private var app
    let source: StudyNotePassage
    let revision: Int
    let open: () -> Void

    private struct Request: Hashable {
        let source: StudyNotePassage
        let revision: Int
        let attempt: Int
    }
    @State private var attempt = 0
    @State private var available: Request?
    @State private var failed: Request?

    var body: some View {
        let request = Request(source: source, revision: revision, attempt: attempt)
        VStack(alignment: .leading, spacing: 0) {
            if failed == request {
                ReaderAnnotationWarning(unavailable: ["related passages"]) { attempt += 1 }
            } else if available == request {
                StudyPanelSection("Connections") {
                    Button(action: open) {
                        Label("Related Passages", systemImage: "arrow.triangle.branch")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(OptionButtonStyle())
                    .accessibilityHint("Show verse connections and mentions from your notes")
                }
            }
        }
        .task(id: request) {
            do {
                guard let reader = app.studyNoteReader else { failed = request; return }
                let found = try await reader.hasConnections(in: source)
                try Task.checkCancellation()
                failed = nil
                available = found ? request : nil
            } catch {
                if !Task.isCancelled { failed = request }
            }
        }
    }
}

private extension StudyNoteSort {
    var label: String {
        switch self {
        case .verse: "By Verse"
        case .modified: "Date Edited"
        case .created: "Date Created"
        }
    }
}

/// Notes attached to a verse (study inspector "Notes" panel).
struct VerseNotesView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let bookId: String, chapter: Int, verse: Int?, textId: String
    var selectedVerses: Set<Int> = []
    var allowsChapterScope = false
    var embeddedInInspector = false
    var studyState: StudyPaneState?
    var editInSheet: ((String, String) -> Void)?
    var showNoteCrossReferences: ((Int?, Set<Int>) -> Void)?
    @State private var transient = StudyPaneState()
    @AppStorage("studyNotesSort") private var preferredSort = StudyNoteSort.verse
    #if os(iOS)
    private var dockMetrics = IOSBrowserSearchDockMetrics()
    #endif

    // Keep private layout metrics out of the view's initializer on Xcode 26.
    init(bookId: String, chapter: Int, verse: Int?, textId: String,
         selectedVerses: Set<Int> = [], allowsChapterScope: Bool = false,
         embeddedInInspector: Bool = false, studyState: StudyPaneState? = nil,
         editInSheet: ((String, String) -> Void)? = nil,
         showNoteCrossReferences: ((Int?, Set<Int>) -> Void)? = nil) {
        self.bookId = bookId
        self.chapter = chapter
        self.verse = verse
        self.textId = textId
        self.selectedVerses = selectedVerses
        self.allowsChapterScope = allowsChapterScope
        self.embeddedInInspector = embeddedInInspector
        self.studyState = studyState
        self.editInSheet = editInSheet
        self.showNoteCrossReferences = showNoteCrossReferences
    }

    private var pane: StudyPaneState { studyState ?? transient }
    private var allNotesScope: Bool { pane.visit.allNotes }
    private var studyQuery: String {
        get { pane.visit.query }
        nonmutating set {
            guard newValue != pane.visit.query else { return }
            pane.visit.query = newValue
            pane.visit.openedNote = nil
        }
    }
    private var studySort: StudyNoteSort { pane.visit.sort ?? preferredSort }
    private var order: Binding<StudyNoteSort> {
        Binding(get: { studySort }, set: { value in
            guard value != studySort else { return }
            pane.visit.sort = value
            pane.visit.openedNote = nil
            preferredSort = value
        })
    }

    private enum Scope { case passage, chapter, all }

    private var hasSelection: Bool { verse != nil || !selectedVerses.isEmpty }

    private var scope: Binding<Scope> {
        Binding(get: { allNotesScope ? .all : (showingChapter ? .chapter : .passage) }, set: { value in
            pane.visit.allNotes = value == .all
            pane.visit.chapterScope = value == .chapter ? scopeKey : nil
            pane.visit.openedNote = nil
        })
    }

    private var hasParentTitle: Bool {
        #if os(macOS)
        embeddedInInspector
        #else
        false
        #endif
    }

    private var passageLabel: String {
        let label = ResolvedPassage(textId: textId, bookId: bookId, chapter: chapter,
                                    verse: scopedSelection.min() ?? scopedVerse,
                                    verseGroups: consecutiveVerseRuns(scopedSelection)).label
        return textId == "lxx" ? label + " LXX" : label
    }

    private var selectionAttachment: String {
        let prefix = "\(bookId).\(chapter)"
        if selectedVerses.isEmpty { return prefix + (verse.map { ".\($0)" } ?? "") }
        return consecutiveVerseRuns(selectedVerses).map { range in
            let start = "\(prefix).\(range.lowerBound)"
            return range.lowerBound == range.upperBound ? start : "\(start)-\(range.upperBound)"
        }.joined(separator: ",")
    }

    private var scopeKey: String { "\(textId)|\(selectionAttachment)" }
    private var showingChapter: Bool { allowsChapterScope && pane.visit.chapterScope == scopeKey }
    private var scopedVerse: Int? { showingChapter ? nil : verse }
    private var scopedSelection: Set<Int> { showingChapter ? [] : selectedVerses }
    private var attachment: String { showingChapter ? "\(bookId).\(chapter)" : selectionAttachment }
    private var passage: StudyNotePassage {
        let selected = scopedSelection.isEmpty ? Set(scopedVerse.map { [$0] } ?? []) : scopedSelection
        return StudyNotePassage(book: bookId, chapter: chapter, text: textId, selected: selected)
    }

    private var request: StudyNoteMatches.Request {
        .init(passage: allNotesScope ? nil : passage,
              query: studyQuery.trimmingCharacters(in: .whitespacesAndNewlines),
              sort: allowsChapterScope ? studySort : .verse, revision: app.notesRevision)
    }

    private var sectionTitle: String {
        if allNotesScope { return "All Notes" }
        if !hasParentTitle { return passageLabel }
        if showingChapter || !hasSelection { return "Chapter Notes" }
        return selectedVerses.count > 1 ? "Selected Verses" : "Selected Verse"
    }

    private var filterName: String {
        if allNotesScope { return "All" }
        if showingChapter || !hasSelection { return "Chapter" }
        return selectedVerses.count > 1 ? "Verses" : "Verse"
    }

    /// Widen in place. Keep the query, sort, original selection and reader tab.
    private func recovery(for request: StudyNoteMatches.Request) -> (label: String, run: () -> Void)? {
        guard allowsChapterScope else { return nil }
        if !allNotesScope, hasSelection, !showingChapter {
            let title = request.query.isEmpty ? "Show Chapter Notes" : "Search This Chapter"
            return (title, { scope.wrappedValue = .chapter })
        }
        guard !request.query.isEmpty else { return nil }
        if !allNotesScope { return ("Search All Notes", { scope.wrappedValue = .all }) }
        return ("Clear Search", { studyQuery = "" })
    }

    private var queryBinding: Binding<String> {
        Binding(get: { studyQuery }, set: { studyQuery = $0 })
    }

    var body: some View {
        let query = request
        VStack(spacing: 0) {
            #if os(macOS)
            if allowsChapterScope && !hasParentTitle && !allNotesScope {
                Text(passageLabel).font(.headline).lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14).padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)
            }
            #endif
            noteControls
            // Only jump for a specific result. Binding the scrolling position
            // through nested lazy stacks can pull a manual scroll back to row 1.
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        StudyNoteMatches(request: query, opening: pane.visit.openedNote, open: openNote, scroll: scroll,
                                         passageLabel: allNotesScope ? nil : passageLabel, emptyAction: recovery(for: query))
                        if query.query.isEmpty, !allNotesScope {
                            if allowsChapterScope {
                                StudyPassageTags(bookId: bookId, chapter: chapter, textId: textId,
                                                 verse: scopedVerse, selectedVerses: scopedSelection)
                            }
                            if let showNoteCrossReferences {
                                StudyNoteConnections(source: passage, revision: app.notesRevision) {
                                    showNoteCrossReferences(scopedVerse, scopedSelection)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.top, 4)
                    .padding(.bottom, 12)
                }
                #if os(iOS)
                .contentMargins(.bottom, allowsChapterScope ? dockMetrics.clearance : 0, for: .scrollContent)
                .scrollDismissesKeyboard(.interactively)
                #endif
                .id(query)
            }
        }
        #if os(iOS)
        // The result list can run underneath the field, including in a medium sheet.
        // Keep field focus and the keyboard independent of the result's identity.
        .overlay(alignment: .bottom) {
            if allowsChapterScope {
                IOSModalSearchDock(prompt: allNotesScope ? "Search All Notes" : "Search Notes",
                                   query: queryBinding, metrics: dockMetrics)
            }
        }
        #endif
        .onChange(of: scopeKey) { _, key in
            if pane.visit.chapterScope != key { pane.visit.chapterScope = nil }
        }
    }

    private func openNote(_ id: String) {
        pane.visit.openedNote = id
        if allowsChapterScope { pane.visit.sort = studySort }
        if let editInSheet { editInSheet(id, request.query); return }
        let source = app.activeTab?.id
        app.openNote(id, fromList: source, matching: request.query)
        #if os(iOS)
        dismiss()
        #endif
    }

    private func createPassageNote() {
        guard let id = app.newNote(verseRef: attachment, textId: textId, title: passageLabel, openEditor: false) else { return }
        openNote(id)
    }

    private var noteControls: some View {
        HStack(spacing: 6) {
            if allowsChapterScope {
                #if os(macOS)
                studyNotesSearch
                #else
                studyNotesMenu
                Spacer(minLength: 0)
                #endif
            } else {
                Text(passageLabel).font(.headline).lineLimit(2).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            Button(action: createPassageNote) {
                Label("New Note for \(passageLabel)", systemImage: "square.and.pencil")
                    .labelStyle(.iconOnly)
                    #if os(macOS)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 30, height: 30)
                    .optionHover()
                    #else
                    .font(.body.weight(.medium))
                    .frame(width: 44, height: 44)
                    #endif
                    .contentShape(.rect)
            }
            .buttonStyle(.interactivePlain)
            .clickableCursor()
            .help("New note for \(passageLabel)")
        }
        .padding(.horizontal, 12)
        #if os(macOS)
        .padding(.vertical, 6)
        #endif
    }

    #if os(macOS)
    private var studyNotesSearch: some View {
        HStack(spacing: 4) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("Search Notes", text: queryBinding)
                .textFieldStyle(.plain)
                .onExitCommand { studyQuery = "" }
            if !studyQuery.isEmpty {
                Button("Clear Search", systemImage: "xmark.circle.fill") { studyQuery = "" }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
                    .buttonStyle(.interactivePlain)
                    .frame(width: 24, height: 26)
                    .optionHover()
            }
            studyNotesMenu
        }
        .padding(.leading, 10).padding(.trailing, 4)
        .frame(minHeight: 34)
        .background(.quaternary, in: .rect(cornerRadius: 10))
    }
    #endif

    private var studyNotesMenu: some View {
        Menu {
            Picker("Show Notes", selection: scope) {
                if hasSelection {
                    Text(selectedVerses.count > 1 ? "Selected Verses" : "Selected Verse").tag(Scope.passage)
                    Text("This Chapter").tag(Scope.chapter)
                } else {
                    Text("This Chapter").tag(Scope.passage)
                }
                Text("All Notes").tag(Scope.all)
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Divider()
            Picker("Sort Notes", selection: order) {
                ForEach(StudyNoteSort.allCases, id: \.self) { option in Text(option.label).tag(option) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "line.3.horizontal.decrease")
                    .accessibilityHidden(true)
                #if os(macOS)
                Text(filterName).font(.callout.weight(.medium))
                #else
                Text(sectionTitle).font(.subheadline.weight(.semibold))
                    .lineLimit(2).truncationMode(.middle)
                #endif
            }
            #if os(macOS)
            .padding(.horizontal, 6)
            .frame(height: 26)
            #else
            .padding(.horizontal, 7)
            .frame(minHeight: 44)
            #endif
            .contentShape(.rect)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        #if os(macOS)
        .fixedSize()
        .optionHover(active: allNotesScope || showingChapter || studySort != .verse)
        #endif
        .clickableCursor()
        .help("Notes scope and sort")
        .accessibilityLabel("Notes Options")
        .accessibilityValue(sectionTitle + ", " + studySort.label)
    }
}

/// Saved versions are read-only. Both Restore and Undo require an explicit
/// confirmation for the exact version and the note reviewed in this sheet.
struct NoteVersionHistoryView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    let noteId: String
    let currentTitle: String
    let currentContent: String
    let onRestore: (String) -> Void

    private struct Decision {
        let review: NoteRevisionReview
        let target: NoteVersion
        let undo: Bool
    }

    @State private var review: NoteRevisionReview?
    @State private var versions: [NoteVersion] = []
    @State private var selection: String?
    @State private var showingVersions = false
    @State private var pending: Decision?
    @State private var status: String?
    @State private var problem: String?
    @State private var recoveryID: String?
    @State private var mode = RevisionMode.saved
    @State private var generation = 0

    private var selected: NoteVersion? { versions.first { $0.id == selection } }
    private var pendingDraft: Bool {
        app.noteDraftRecords.values.contains { $0.baseline.noteID == noteId && !$0.isReverted }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let problem {
                    notice(problem, symbol: "exclamationmark.triangle") {
                        Button("Reload") { load(preferred: selection) }
                    }
                } else if let status {
                    notice(status, symbol: "checkmark.circle") {
                        if let review, let copy = versions.first(where: { $0.id == recoveryID }) {
                            Button("Undo Restore…") { pending = Decision(review: review, target: copy, undo: true) }
                        }
                    }
                }
                if let review {
                    if versions.isEmpty {
                        ContentUnavailableView {
                            Label("No Saved Versions", systemImage: "clock.arrow.circlepath")
                        } description: {
                            Text("Save a copy now to return to this text later.")
                        } actions: { saveVersionButton }
                    } else {
                        history(review)
                    }
                } else if problem == nil {
                    ProgressView("Loading history…").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Spacer()
                }
            }
            .navigationTitle("Version History")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                if let review, let selected {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Restore…") { pending = Decision(review: review, target: selected, undo: false) }
                            .disabled(selected.content == review.body)
                            .accessibilityIdentifier("revision-restore")
                    }
                }
            }
            .alert(pending?.undo == true ? "Undo this restore?" : "Restore this version?",
                   isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                   presenting: pending) { decision in
                Button("Cancel", role: .cancel) {}
                Button(decision.undo ? "Undo Restore" : "Restore Text", role: .destructive) {
                    restore(decision)
                }
            } message: { decision in
                Text("Replace the body with \(versionLabel(decision.target)) from \(date(decision.target))? The title and note details stay the same. Find the current text under Before restore.")
            }
        }
        #if os(macOS)
        .frame(minWidth: 470, idealWidth: 850, minHeight: 460, idealHeight: 580)
        #endif
        .task(id: noteId) {
            status = nil
            recoveryID = nil
            mode = .saved
            load()
        }
    }

    private func notice(_ message: String, symbol: String, @ViewBuilder actions: () -> some View) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                Label(message, systemImage: symbol).fixedSize()
                Spacer()
                actions().fixedSize()
            }
            VStack(alignment: .leading, spacing: 6) {
                Label(message, systemImage: symbol).fixedSize(horizontal: false, vertical: true)
                actions()
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.quaternary.opacity(0.55))
    }

    private func history(_ review: NoteRevisionReview) -> some View {
        GeometryReader { size in
            if size.size.width < 675 || typeSize.isAccessibilitySize {
                VStack(spacing: 0) {
                    compactSelector
                    preview(review)
                    saveVersionButton.padding(.vertical, 7).padding(.horizontal, 16)
                }
                .navigationDestination(isPresented: $showingVersions) {
                    versionList(review, compact: true)
                        .navigationTitle("Saved Versions")
                }
            } else {
                HStack(spacing: 0) {
                    versionList(review, compact: false)
                        .frame(width: min(278, size.size.width * 0.34))
                        .safeAreaInset(edge: .bottom) { saveVersionButton.padding(12) }
                    Divider()
                    preview(review)
                }
            }
        }
    }

    private var compactSelector: some View {
        HStack(spacing: 6) {
            step(-1, label: "Newer version", symbol: "chevron.backward")
            Button { showingVersions = true } label: {
                Label("\(selected.map(versionLabel) ?? "Choose") of \(versions.count)", systemImage: "list.bullet")
                    .font(.callout.weight(.medium))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.interactivePlain)
            .accessibilityIdentifier("revision-list")
            .accessibilityHint("Browse all saved versions")
            step(1, label: "Older version", symbol: "chevron.forward")
        }
        .padding(.horizontal, 10)
    }

    private func step(_ offset: Int, label: String, symbol: String) -> some View {
        let index = (versions.firstIndex { $0.id == selection } ?? 0) + offset
        return Button {
            if versions.indices.contains(index) { selection = versions[index].id }
        } label: {
            Image(systemName: symbol).frame(width: 44, height: 44).contentShape(.circle)
        }
        .buttonStyle(.interactivePlain)
        .accessibilityLabel(label)
        .disabled(!versions.indices.contains(index))
    }

    @ViewBuilder private func versionList(_ review: NoteRevisionReview, compact: Bool) -> some View {
        if compact {
            List(versions) { version in
                Button {
                    selection = version.id
                    showingVersions = false
                } label: {
                    row(version, review: review)
                }
                .buttonStyle(.interactivePlain)
                .accessibilityAddTraits(version.id == selection ? .isSelected : [])
            }
        } else {
            List(selection: $selection) {
                ForEach(versions) { version in
                    row(version, review: review).tag(version.id)
                }
            }
            .listStyle(.sidebar)
        }
    }

    private func row(_ version: NoteVersion, review: NoteRevisionReview) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(date(version)).font(.callout.weight(.semibold))
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: version.kind == "manual" ? "bookmark.fill" : version.kind == "pre-restore" ? "arrow.uturn.backward" : "clock")
                    .accessibilityHidden(true)
                Text("\(Self.kindLabel(version.kind)) · \(versionLabel(version))")
                if version.content == review.body {
                    Image(systemName: "checkmark.circle").accessibilityLabel("Matches current text")
                }
            }
            .font(.caption).foregroundStyle(.secondary)
            Group {
                if version.content.isEmpty { Text("Empty body") }
                else if let source = NoteRevisionDisplay.excerptSource(version.content), !source.isEmpty {
                    Text(notePreviewExcerpt(source, limit: 100, singleLine: true))
                } else { Text("Long note or attachment") }
            }
            .lineLimit(2).font(.callout).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .clickableCursor()
    }

    @ViewBuilder private func preview(_ review: NoteRevisionReview) -> some View {
        if let selected {
            VStack(spacing: 0) {
                if typeSize.isAccessibilitySize {
                    modePicker.pickerStyle(.menu)
                } else {
                    modePicker.pickerStyle(.segmented)
                }
                RevisionBodyPreview(review: review, version: selected, date: date(selected), mode: mode)
                    .id("\(generation)-\(selected.id)")
            }
        } else {
            ContentUnavailableView("Select a version", systemImage: "clock.arrow.circlepath")
        }
    }

    private var modePicker: some View {
        Picker("Preview", selection: $mode) {
            ForEach(RevisionMode.allCases, id: \.self) { mode in
                Text(mode.rawValue).tag(mode)
            }
        }
        .labelsHidden().frame(maxWidth: 380)
        .padding(.horizontal, 16).padding(.vertical, 9)
    }

    private var saveVersionButton: some View {
        Button(action: saveVersion) {
            Label("Save Version", systemImage: "plus.circle")
                .frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("revision-save")
    }

    private func saveVersion() {
        guard let review, review.id == noteId, let notes = app.notes else { problem = "The notes library is unavailable."; return }
        do {
            let result = try review.save(in: notes, editorTitle: currentTitle, editorBody: currentContent, pendingDraft: pendingDraft)
            recoveryID = nil
            mode = .saved
            switch result {
            case .created(let id):
                status = "Version saved"
                load(preferred: id)
            case .skipped:
                status = "Already saved"
                load(preferred: versions.first { $0.content == review.body }?.id)
            }
        } catch { problem = error.localizedDescription }
    }

    private func restore(_ decision: Decision) {
        guard decision.review == review, decision.review.id == noteId,
              decision.target.id == (decision.undo ? recoveryID : selection), let notes = app.notes
        else { problem = "The selected version changed. Review it again."; return }
        let prior = Set(versions.map(\.id))
        do {
            let restored = try decision.review.restore(decision.target, in: notes, editorTitle: currentTitle,
                                                       editorBody: currentContent, pendingDraft: pendingDraft)
            onRestore(restored)
            load(preferred: decision.target.id)
            // The restore's safety copy can displace the oldest saved version
            // under the existing retention cap. Always show the restored body.
            mode = selection == decision.target.id ? .saved : .current
            recoveryID = decision.undo ? nil : decision.review.recovery(in: versions, excluding: prior)?.id
            status = decision.undo ? "Restore undone" : "Version restored"
        } catch { problem = error.localizedDescription }
    }

    private func load(preferred: String? = nil) {
        pending = nil
        guard let notes = app.notes else { problem = "The notes library is unavailable."; return }
        do {
            let latest = try NoteRevisionReview(notes.one(noteId))
            let history = try notes.versions(of: noteId)
            versions = NoteRevisionReview.ordered(history)
            selection = preferred.flatMap { id in versions.contains { $0.id == id } ? id : nil } ?? versions.first?.id
            review = latest
            generation += 1
            problem = nil
        } catch {
            review = nil
            versions = []
            selection = nil
            problem = error.localizedDescription
        }
    }

    private func versionLabel(_ version: NoteVersion) -> String {
        let index = versions.firstIndex { $0.id == version.id } ?? 0
        return "Version \(versions.count - index)"
    }

    private func date(_ version: NoteVersion) -> String {
        Date(timeIntervalSince1970: Double(version.createdAt) / 1000).formatted(date: .abbreviated, time: .shortened)
    }

    static func kindLabel(_ kind: String) -> String {
        switch kind { case "manual": "Saved manually"; case "pre-restore": "Before restore"; default: "Autosaved" }
    }
}

private enum RevisionMode: String, CaseIterable { case saved = "Saved", changes = "Changes", current = "Current" }

private struct RevisionBodyPreview: View {
    let review: NoteRevisionReview
    let version: NoteVersion
    let date: String
    let mode: RevisionMode
    @State private var display: NoteRevisionDisplay?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 15) {
                heading
                if let display {
                    if display.omittedImages {
                        Label("Large images appear as captions. Restoring keeps the originals.", systemImage: "photo")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    switch mode {
                    case .saved: rich(display.saved, id: "saved")
                    case .current: rich(display.current, id: "current")
                    case .changes: differences(display)
                    }
                } else {
                    ProgressView("Preparing preview…").frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .id(mode)
        .task {
            guard display == nil else { return }
            let body = review.body, saved = version.content
            let task = Task.detached(priority: .userInitiated) { NoteRevisionDisplay(current: body, saved: saved) }
            let result = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
            if !Task.isCancelled { display = result }
        }
    }

    private var heading: some View {
        let title = mode == .saved ? version.title : review.title
        return VStack(alignment: .leading, spacing: 5) {
            Text(notePreviewExcerpt(title.isEmpty ? "Untitled" : title, limit: 160, singleLine: true))
                .font(.title2.weight(.semibold)).foregroundStyle(.primary).accessibilityAddTraits(.isHeader)
            if mode != .current {
                Text(date + " · " + NoteVersionHistoryView.kindLabel(version.kind)).font(.callout)
                if version.title != review.title {
                    Text("Only the body changes. The current title stays in place.").font(.callout)
                }
                if version.content == review.body && mode != .changes {
                    Label("Matches current text", systemImage: "checkmark.circle").font(.callout)
                }
            }
        }
        .foregroundStyle(.secondary)
    }

    @ViewBuilder private func differences(_ display: NoteRevisionDisplay) -> some View {
        switch display.difference {
        case .identical:
            Label("Matches current text", systemImage: "checkmark.circle").foregroundStyle(.secondary)
        case .presentationOnly:
            Label("Spacing, formatting or image data differs. Compare Saved and Current for the full text.", systemImage: "textformat")
                .foregroundStyle(.secondary)
        case .large:
            Label("This note is too large for a detailed comparison. Expand either version to review it.", systemImage: "doc.on.doc")
                .foregroundStyle(.secondary)
            DisclosureGroup("Current text") { rich(display.current, id: "current") }
            DisclosureGroup("After restore") { rich(display.saved, id: "saved") }
        case .changes(let changes):
            Text(changes.count == 1 ? "1 change" : "\(changes.count) changes")
                .font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(changes.indices, id: \.self) { index in
                let change = changes[index]
                if change.isLong {
                    DisclosureGroup("Change \(index + 1) · Show details") { comparison(change, index: index) }
                } else {
                    comparison(change, index: index)
                }
                if index + 1 < changes.count { Divider() }
            }
        }
    }

    private func comparison(_ change: NoteRevisionDisplay.Change, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !change.current.isEmpty {
                changePanel(change.current, label: change.saved.isEmpty ? "Removed by restore" : "Current",
                            symbol: "minus.circle", after: false, index: index)
            }
            if !change.saved.isEmpty {
                changePanel(change.saved, label: change.current.isEmpty ? "Added by restore" : "After restore",
                            symbol: "plus.circle", after: true, index: index)
            }
        }
    }

    private func changePanel(_ source: String, label: String, symbol: String, after: Bool, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(label, systemImage: symbol).font(.callout.weight(.medium))
                .foregroundStyle(after ? Color.accentColor : Color.secondary)
                .accessibilityAddTraits(.isHeader)
            rich(source, id: "\(index)-\(after)")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((after ? Color.accentColor : Color.secondary).opacity(0.07), in: .rect(cornerRadius: 11))
    }

    @ViewBuilder private func rich(_ source: String, id: String) -> some View {
        if source.isEmpty {
            Text("This version has no body text.").foregroundStyle(.secondary)
        } else {
            RichNotePreview(source: source, textId: review.textID, identity: version.id + "-" + id, interactive: false)
                .textSelection(.enabled)
        }
    }
}

/// Read-only inline images keep their original Markdown for editing, printing
/// and export. Cap the on-screen bitmap and release it when the preview leaves.
private struct PreviewImage: View {
    let source: String
    let caption: String
    let width: Int?
    let compact: Bool

    private struct Request: Equatable {
        let source: String
        let compact: Bool
    }
    @State private var result: (request: Request, pixels: CGImage?)?

    var body: some View {
        let request = Request(source: source, compact: compact)
        VStack(alignment: .leading, spacing: 0) {
            if let result, result.request == request {
                if let pixels = result.pixels {
                    Image(pixels, scale: 1, label: Text(caption.isEmpty ? "Image" : caption))
                        .resizable().scaledToFit()
                        .frame(maxWidth: width.map { CGFloat($0) } ?? .infinity, alignment: .leading)
                        .clipShape(.rect(cornerRadius: 6))
                } else {
                    Label("Image unavailable in preview", systemImage: "photo").foregroundStyle(.secondary)
                }
            } else {
                // Reserve the layout before the async thumbnail arrives. Never
                // turn the entire base64 payload into bytes on the UI thread.
                let aspect = NotePreviewImageDecoder.headerAspect(of: source)
                Color.clear.aspectRatio(aspect, contentMode: .fit)
                    .frame(maxWidth: width.map { CGFloat($0) } ?? .infinity)
                    .frame(height: aspect == nil ? 44 : nil)
                    .overlay { ProgressView().controlSize(.small).accessibilityLabel("Loading image") }
            }
        }
        .task(id: request) {
            guard result?.request != request else { return }
            result = nil
            let pixels = await NotePreviewImageDecoder.shared.decode(source, compact: compact)
            guard !Task.isCancelled else { return }
            result = (request, pixels)
        }
        .onDisappear { result = nil }
    }
}

/// Serialize decompression away from the main actor. Opening an image-heavy
/// document must not start a full-size decode for every visible image at once.
private actor NotePreviewImageDecoder {
    static let shared = NotePreviewImageDecoder()
    private static let maxURIBytes = 32 * 1024 * 1024

    /// Most images put their size in the first few KiB. Large metadata
    /// segments fall back to a short placeholder until decoding finishes.
    nonisolated static func headerAspect(of uri: String) -> CGFloat? {
        guard uri.utf8.count <= maxURIBytes else { return nil }
        let prefix = uri.utf8.prefix(64)
        guard let comma = prefix.firstIndex(of: 44) else { return nil }
        let headerLength = prefix.distance(from: prefix.startIndex, to: comma) + 1
        let head = String(decoding: uri.utf8.prefix(headerLength + 16_384), as: UTF8.self)
        guard let bytes = NoteImages.dataURIBytes(head), NoteImages.mimeType(of: bytes) != nil else { return nil }
        let source = CGImageSourceCreateIncremental(nil)
        CGImageSourceUpdateData(source, bytes as CFData, head.utf8.count == uri.utf8.count)
        guard let size = dimensions(source) else { return nil }
        return CGFloat(size.width) / CGFloat(size.height)
    }

    nonisolated private static func dimensions(_ source: CGImageSource) -> (width: Int, height: Int)? {
        guard CGImageSourceGetCount(source) > 0,
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= 100_000_000 / height else { return nil }
        let orientation = info[kCGImagePropertyOrientation] as? Int ?? 1
        return (5...8).contains(orientation) ? (height, width) : (width, height)
    }

    func decode(_ uri: String, compact: Bool) -> CGImage? {
        // A 32 MiB URI carries at most 24 MiB of base64-decoded content.
        // Reject oversized headers before asking ImageIO to create a thumbnail.
        guard !Task.isCancelled, uri.utf8.count <= Self.maxURIBytes,
              let data = NoteImages.dataURIBytes(uri), NoteImages.mimeType(of: data) != nil, !Task.isCancelled,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let size = Self.dimensions(source), !Task.isCancelled else { return nil }
        #if os(macOS)
        let edge = compact ? 768 : 2048
        #else
        let edge = compact ? 768 : 1536
        #endif
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: min(edge, max(size.width, size.height))
        ] as CFDictionary)
    }
}

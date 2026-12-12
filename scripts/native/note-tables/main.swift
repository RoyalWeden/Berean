import Foundation

func require(_ value: @autoclosure () -> Bool, _ message: String) {
    precondition(value(), message)
}
func applying(_ edit: (range: NSRange, replacement: String, selection: NSRange), to source: String) -> String {
    let result = (source as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
    require(edit.selection.location <= (result as NSString).length, "Caret outside edited source")
    return result
}
let variants = [
    "Word | Meaning\n:--- | ---:\nlove | charity",
    "| Word | Meaning\n| :--- | ---:\n| love | charity",
    "Word | Meaning |\n:--- | ---: |\nlove | charity |",
    "  | Word | Meaning |  \r\n  | :--- | ---: |  \r\n  | love | charity |  ",
    " Word | Meaning |\n| :--- | ---:\nlove | charity",
    "Word | Meaning\n--- | ---\n😀 love | `literal\\|pipe`"
]
for table in variants {
    let source = "😀 Before\n\n" + table + "\n\nAfter"
    let preview = nativeTablePreviewRows(source)
    require(preview.count == 1 && preview[0].count == 2 && preview[0][0].count == 2,
            "Read-only preview disagrees with the table editor")
    let ns = source as NSString
    let selected = NSRange(location: ns.range(of: table.contains("😀 love") ? "😀 love" : "love").location, length: 0)
    let context = noteTableContext(in: ns, selection: selected)!
    require(context.row == 2 && context.block.count == 3, "Table not recognized: \(table)")
    let cells = MarkdownLiveSpans.tableCells(in: ns, range: context.block[2].range)
    require(cells.count == 2, "Expected two source cells")
    let next = noteTableCellDestination(in: ns, selection: selected, backwards: false)!
    require(NSLocationInRange(next.location, cells[1]), "Next cell did not preserve source coordinates")
    require(noteTableCellDestination(in: ns, selection: next, backwards: true)?.location == selected.location,
            "Backward cell did not return to its visible start")
    let insertion = noteTableColumnInsertion(in: ns, selection: selected)!
    let inserted = applying(insertion, to: source)
    let insertedNS = inserted as NSString
    let insertedContext = noteTableContext(in: insertedNS, selection: insertion.selection)!
    for (index, row) in insertedContext.block.enumerated() {
        let changed = MarkdownLiveSpans.tableCells(in: insertedNS, range: row.range)
        let original = MarkdownLiveSpans.tableCells(in: ns, range: context.block[index].range)
        require(changed.count == 3, "Column insertion did not update every row")
        require(insertedNS.substring(with: changed[0]) == ns.substring(with: original[0]), "First source cell changed")
        require(insertedNS.substring(with: changed[2]) == ns.substring(with: original[1]), "Last source cell changed")
    }
    for cell in cells {
        let caret = NSRange(location: cell.location, length: 0)
        let deletion = noteTableDeletion(in: ns, selection: caret, columnOnly: true)!
        let deleted = applying(deletion, to: source)
        let deletedNS = deleted as NSString
        let remaining = noteTableContext(in: deletedNS, selection: deletion.selection)!
        require(MarkdownLiveSpans.tableCells(in: deletedNS, range: remaining.block[0].range).count == 1,
                "Deleting a boundary column destroyed the table")
        let expected = ns.substring(with: cells[cell == cells[0] ? 1 : 0])
        let actual = MarkdownLiveSpans.tableCells(in: deletedNS, range: remaining.block[2].range)[0]
        require(deletedNS.substring(with: actual).trimmingCharacters(in: .whitespaces) == expected.trimmingCharacters(in: .whitespaces), "Column deletion changed surviving text")
        require(deletedNS.substring(with: remaining.block[2].range).contains(expected), "Surviving raw cell text was rewritten")
        require(deleted.hasPrefix("😀 Before\n\n") && deleted.hasSuffix("\n\nAfter"), "Neighboring prose changed")
    }
    let row = noteTableRowInsertion(in: ns, selection: selected)!
    let withRow = applying(row, to: source)
    require(noteTableContext(in: withRow as NSString, selection: row.selection)?.block.count == 4,
            "Inserted row is not editable")
    let deletedRow = noteTableDeletion(in: ns, selection: selected, columnOnly: false)!
    require(!applying(deletedRow, to: source).contains("charity"), "Body row not removed")
    let whole = noteWholeTableDeletion(in: ns, selection: selected)!
    require(applying(whole, to: source) == "😀 Before\n\n\nAfter", "Whole-table deletion consumed neighboring prose")
}
let bare = "Word | Meaning\n:--- | ---:\nlove | charity" as NSString
let left = noteTableDeletion(in: bare, selection: NSRange(location: bare.range(of: "love").location, length: 0), columnOnly: true)!
require(applying(left, to: bare as String) == " Meaning|\n ---:|\n charity|", "Left-column deletion did not retain exact remaining source")
let right = noteTableDeletion(in: bare, selection: NSRange(location: bare.range(of: "charity").location, length: 0), columnOnly: true)!
require(applying(right, to: bare as String) == "Word |\n:--- |\nlove |", "Right-column deletion did not retain exact remaining source")
let prose = "Before\nA | B\nAfter" as NSString
require(noteTableContext(in: prose, selection: NSRange(location: prose.range(of: "A").location, length: 0)) == nil,
        "Ordinary pipe prose became an editable table")
print("PASS: optional-edge table editing, Unicode/CRLF, boundary columns, row/table deletion and neighboring prose")

for literal in ["A | B\nordinary prose\nC | D", "# A | B\n--- | ---\nC | D", "    A | B\n    --- | ---\n    C | D", "```\nA | B\n--- | ---\nC | D\n```"] {
    require(nativeTablePreviewRows(literal).isEmpty, "Preview boxed literal/structured source")
}
let short = "A | B | C\n--- | --- | ---\nx | y"
require(nativeTablePreviewRows(short).first?.last == ["x", "y", ""], "Short preview row was not padded")
print("PASS: real read-only preview shares table recognition and preserves literal/code contexts")

#!/usr/bin/env python3
"""Exercise the real native table edit helpers without launching or modifying a library."""
import pathlib, subprocess, tempfile
root = pathlib.Path(__file__).resolve().parents[3]
source = (root / 'apple/Shared/NotesViews.swift').read_text()
start = source.index('func noteTableContext(')
end = source.index('/// A link on the visible checkbox', start)
with tempfile.TemporaryDirectory(prefix='berean-note-tables-') as directory:
    temporary = pathlib.Path(directory)
    helpers = temporary / 'NativeTableHelpers.swift'
    helpers.write_text('import Foundation\n' + source[start:end])
    preview = temporary / 'NativeTablePreview.swift'
    preview_start = source.index('private struct NotePreviewTable')
    preview_end = source.index('private func notePreviewHeading', preview_start)
    preview.write_text('import Foundation\nimport SwiftUI\n' + source[preview_start:preview_end] + """
func nativeTablePreviewRows(_ source: String) -> [[[String]]] {
    NotePreviewBlock.parse(source).compactMap { block in
        if case .table(let table) = block { return table.rows }; return nil
    }
}
""")
    output = temporary / 'checks'
    subprocess.run(['xcrun', 'swiftc',
        str(root / 'Packages/BereanKit/Sources/BereanNotes/NoteCodeFence.swift'),
        str(root / 'Packages/BereanKit/Sources/BereanNotes/MarkdownLiveSpans.swift'),
        str(root / 'Packages/BereanKit/Sources/BereanNotes/NoteReferenceStyleLinks.swift'),
        str(helpers), str(preview), str(root / 'scripts/native/note-tables/main.swift'), '-o', str(output)], check=True)
    subprocess.run([str(output)], check=True)

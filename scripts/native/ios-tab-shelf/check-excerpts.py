#!/usr/bin/env python3
"""Check shelf excerpts and reference matching against built BereanKit products."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('products', type=Path, help='SwiftPM products directory containing BereanNotes')
products = parser.parse_args().products
modules = products / 'Modules' if (products / 'Modules').is_dir() else products
root = Path(__file__).resolve().parents[3]
shelf = (root / 'apple/BereanIOS/IOSTabExcerpt.swift').read_text()
shared = root / 'apple/Shared'
display = (shared / 'WorkspaceDisplay.swift').read_text()
model = (shared / 'AppModel.swift').read_text()
notes = (shared / 'NotesViews.swift').read_text()
passages = (shared / 'PassageResolver.swift').read_text()
picker = (shared / 'PassagePicker.swift').read_text()
reader = (shared / 'ScriptureView.swift').read_text()
study = (shared / 'WorkspaceStudy.swift').read_text()


def section(source, start, end):
    index = source.index(start)
    return source[index:source.index(end, index)]


# Compile the shelf's formatters and matcher without instantiating the app or a library.
source = '\n'.join([
    'import SwiftUI\nimport BereanBible\nimport BereanCore\nimport BereanNotes\nimport BereanReference\nimport BereanWorkspace',
    section(display, 'extension TabType {', 'extension BereanWorkspace.Tab {\n    /// Type colours'),
    section(display, 'extension BereanWorkspace.Tab {\n    var navigationLabel', 'struct TabSearchField'),
    section(model, 'struct TextInfo:', '/// Prevents two copies'),
    section(model, 'struct BibleState:', '/// Scripture and Notes font choices'),
    section(passages, 'struct ResolvedPassage:', '    /// Human-entered references'), '}',
    section(picker, 'extension Reference {\n    static func readerChapterLabel', '    #if os(iOS)\n    /// Keep the volume'), '}',
    section(reader, 'struct ChapterEdition:', 'struct ChapterEditionAvailability'),
    section(reader, 'func consecutiveVerseRuns(', '// A missing actual row'),
    section(study, 'extension BereanWorkspace.Tab {', 'enum WorkspaceStudy'),
    section(shelf, '@MainActor\nstruct IOSTabExcerpt', '    struct Request:'),
    section(shelf, '    static func noteExcerpt(', '    private static func search('), '}',
    section(notes, 'private struct NotePreviewListItem', '/// Compact note rows read across'),
    section(notes, 'private enum NotePreviewMark', '/// Print markup is built'),
    section(reader, 'extension Color {\n    static func highlight', '\n}\n'), '}',
    Path(__file__).with_name('excerpts.swift').read_text(),
])
objects = []
for target in ['BereanNotes', 'BereanCore', 'BereanBible', 'BereanText', 'BereanReference', 'BereanSQLite',
               'BereanWorkspace', 'BereanStore', 'BereanSync']:
    aggregate = products / (target + '.o')
    objects.extend([aggregate] if aggregate.exists() else (products / (target + '.build')).glob('*.swift.o'))
if not objects:
    parser.error('Build BereanNotes first and pass its SwiftPM products directory.')
with tempfile.TemporaryDirectory(prefix='berean-tab-excerpts-') as scratch:
    main = Path(scratch) / 'main.swift'
    binary = Path(scratch) / 'tests'
    main.write_text(source)
    subprocess.run(['xcrun', 'swiftc', '-swift-version', '6', '-module-cache-path',
                    str(Path(scratch) / 'modules'), '-I', str(modules), str(main), *map(str, objects),
                    '-lsqlite3', '-Xlinker', '-dead_strip', '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True)

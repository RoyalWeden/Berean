#!/usr/bin/env python3
"""Run against the current built BereanKit products, without opening a user library."""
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
notes = (root / 'apple/Shared/NotesViews.swift').read_text()
reader = (root / 'apple/Shared/ScriptureView.swift').read_text()


def section(source, start, end):
    index = source.index(start)
    return source[index:source.index(end, index)]


# Compile the functions used by the shelf, including the actual rich-text renderer.
source = '\n'.join([
    'import SwiftUI\nimport BereanNotes',
    section(shelf, '@MainActor\nstruct IOSTabExcerpt', '    struct Request:'),
    section(shelf, '    static func noteExcerpt(', '    private static func search('), '}',
    section(notes, 'private struct NotePreviewListItem', '/// Compact note rows read across'),
    section(notes, 'private enum NotePreviewMark', '/// Print markup is built'),
    section(reader, 'extension Color {\n    static func highlight', '\n}\n'), '}',
    Path(__file__).with_name('excerpts.swift').read_text(),
])
objects = []
for target in ['BereanNotes', 'BereanCore', 'BereanBible', 'BereanText', 'BereanReference', 'BereanSQLite']:
    aggregate = products / (target + '.o')
    objects.extend([aggregate] if aggregate.exists() else (products / (target + '.build')).glob('*.swift.o'))
if not objects:
    parser.error('Build BereanNotes first and pass its SwiftPM products directory.')
with tempfile.TemporaryDirectory(prefix='berean-tab-excerpts-') as scratch:
    main = Path(scratch) / 'main.swift'
    binary = Path(scratch) / 'tests'
    main.write_text(source)
    subprocess.run(['xcrun', 'swiftc', '-swift-version', '6', '-O', '-module-cache-path',
                    str(Path(scratch) / 'modules'), '-I', str(modules), str(main), *map(str, objects),
                    '-lsqlite3', '-Xlinker', '-dead_strip', '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True)

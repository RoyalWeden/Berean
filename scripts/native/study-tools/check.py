#!/usr/bin/env python3
"""Check the study catalog, source links, local drafts and trails using only disposable data."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('products', type=Path, help='SwiftPM products directory containing BereanStore and BereanNotes')
products = parser.parse_args().products.resolve()
root = next(p for p in Path(__file__).resolve().parents if (p / 'apple/Shared/StudyTools.swift').is_file())
modules = products / 'Modules' if (products / 'Modules').is_dir() else products
objects = []
for target in ('BereanCore', 'BereanBible', 'BereanReference', 'BereanText', 'BereanSQLite', 'BereanStore', 'BereanNotes'):
    aggregate = products / (target + '.o')
    target_objects = [aggregate] if aggregate.exists() else list((products / (target + '.build')).glob('*.swift.o'))
    if not target_objects:
        parser.error('Missing ' + target + ' in ' + str(products) + '. Pass a completed SwiftPM test build.')
    objects.extend(target_objects)

# Use the real reader's labels and grouping rules, without linking SwiftUI or the app.
app = (root / 'apple/Shared/AppModel.swift').read_text()
editions = app[app.index('struct TextInfo: Identifiable'):app.index('/// Display info for any text id')]
resolver = (root / 'apple/Shared/PassageResolver.swift').read_text()
reader = (root / 'apple/Shared/ScriptureView.swift').read_text()
picker = (root / 'apple/Shared/PassagePicker.swift').read_text()
chapter = picker.index('    static func readerChapterLabel(')
chapter_label = 'extension Reference {\n' + picker[chapter:picker.index('\n    }', chapter) + 6] + '\n}\n'
fields = resolver[resolver.index('struct ResolvedPassage:'):resolver.index('    var savedSelection:')]
label = resolver[resolver.index('    var label: String {'):resolver.index('    /// Human-entered references')]
runs = reader.index('func consecutiveVerseRuns(')
with tempfile.TemporaryDirectory(prefix='berean-study-tools-') as scratch:
    source = Path(scratch) / 'Reader.swift'
    source.write_text('import Foundation\nimport BereanBible\nimport BereanReference\n' + editions + chapter_label + fields + label + '}\n'
                      + reader[runs:reader.index('\n}', runs) + 2])
    tests = Path(scratch) / 'tests'
    subprocess.run(['xcrun', 'swiftc', '-swift-version', '6', '-parse-as-library',
                    '-module-cache-path', str(Path(scratch) / 'modules'), '-I', str(modules),
                    'apple/Shared/StudyTools.swift', str(source), str(Path(__file__).resolve().with_name('main.swift')),
                    *map(str, objects), '-lsqlite3', '-Xlinker', '-dead_strip', '-o', str(tests)],
                   cwd=root, check=True)
    subprocess.run([str(tests)], cwd=root, check=True)

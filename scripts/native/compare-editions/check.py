#!/usr/bin/env python3
"""Exercise Compare against the built BereanKit products and read-only bundled text corpora."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('products', type=Path, help='SwiftPM products directory containing BereanBible')
products = parser.parse_args().products.resolve()
modules = products / 'Modules' if (products / 'Modules').is_dir() else products
root = Path(__file__).resolve().parents[3]
objects = []
for target in ['BereanCore', 'BereanBible', 'BereanText', 'BereanReference', 'BereanSQLite']:
    aggregate = products / (target + '.o')
    objects.extend([aggregate] if aggregate.exists() else (products / (target + '.build')).glob('*.swift.o'))
if not objects:
    parser.error('Build BereanBible first and pass its SwiftPM products directory.')
with tempfile.TemporaryDirectory(prefix='berean-compare-editions-') as scratch:
    binary = Path(scratch) / 'tests'
    helper = Path(scratch) / 'Columns.swift'
    compare = (root / 'apple/Shared/CompareView.swift').read_text()
    model = (root / 'apple/Shared/AppModel.swift').read_text()
    reader = (root / 'apple/Shared/ScriptureView.swift').read_text()

    def reader_type(name):
        index = reader.index('\nstruct ' + name) + 1
        return reader[index:reader.index('\n}', index) + 2] + '\n'

    start = model.index('struct BibleState: Equatable')
    columns = compare.index('struct CompareColumn: Identifiable')
    # Include the real bookmark and displayed alias identities. Only the
    # final UI label needs the application text catalogue.
    helper.write_text('import Foundation\nimport BereanCore\nimport BereanBible\nimport BereanReference\nimport BereanText\n' +
                      model[start:model.index('\n}', start) + 2] + '\n' +
                      reader_type('ChapterEdition') + reader_type('ChapterEditionAvailability') +
                      reader_type('PreparedReaderChapter') +
                      compare[columns:compare.index('    var label:', columns)] + '}\n')
    subprocess.run(['xcrun', 'swiftc', '-swift-version', '6', '-parse-as-library', '-module-cache-path',
                    str(Path(scratch) / 'modules'), '-I', str(modules), 'apple/Shared/CompareEditionPolicy.swift',
                    'Packages/BereanKit/Sources/BereanWorkspace/CompareViewport.swift',
                    str(helper), 'scripts/native/compare-editions/main.swift', *map(str, objects),
                    '-lsqlite3', '-Xlinker', '-dead_strip', '-o', str(binary)], cwd=root, check=True)
    subprocess.run([str(binary)], cwd=root, check=True)

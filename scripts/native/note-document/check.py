#!/usr/bin/env python3
"""Check the actual Notes share/print renderer against independent document parts."""
import pathlib, subprocess, tempfile
root = pathlib.Path(__file__).resolve().parents[3]
source = (root / 'apple/Shared/NotesViews.swift').read_text()
def between(start, end):
    return source[source.index(start):source.index(end, source.index(start))]
helpers = '\n'.join([
    between('func noteReadableShareText(', '\nfunc verseLabel('),
    between('private struct NotePreviewListItem', 'private func notePreviewInline'),
    between('private func notePreviewInline(', '// MARK: - Study notes'),
])
reader = (root / 'apple/Shared/ScriptureView.swift').read_text()
color = reader.index('    static func highlight(')
helpers += '\n' + reader[reader.rfind('extension Color {', 0, color):reader.index('\nprivate func displayedHighlightRanges', color)]
home = (root / 'apple/Shared/NotesHome.swift').read_text()
helpers += '\n' + home[home.index('func noteSearchPreview('):home.index('/// Notes home')]
helpers += '\n' + home[home.index('private struct SharedListNotes'):home.index('/// A distant match can be')]
package = str(root / 'Packages/BereanKit')
# CI's native:test does not populate the default debug .build directory. Build
# this target explicitly in a dedicated release directory, using SwiftPM's native
# backend for consistent module/object paths on both hosted and local toolchains.
# Standalone use cannot accidentally link stale objects from an earlier revision.
build = ['swift', 'build', '--build-system', 'native', '-c', 'release', '--package-path', package,
         '--scratch-path', str(root / 'build/apple/note-document-check')]
subprocess.run([*build, '--target', 'BereanNotes'], check=True)
subprocess.run([*build, '--target', 'BereanStore'], check=True)
binary = pathlib.Path(subprocess.check_output([*build, '--show-bin-path'], text=True).strip())
modules = binary / 'Modules' if (binary / 'Modules').is_dir() else binary
# Ordinary SwiftPM and Xcode's SwiftPM driver expose different aggregate-object layouts.
objects = []
for module in ['BereanCore', 'BereanNotes', 'BereanReference', 'BereanBible', 'BereanText', 'BereanSQLite', 'BereanStore']:
    aggregate = binary / (module + '.o')
    objects.extend([aggregate] if aggregate.exists() else (binary / (module + '.build')).glob('*.swift.o'))
assert objects, 'Run the BereanKit build/tests before the Notes renderer check'
with tempfile.TemporaryDirectory(prefix='berean-note-document-') as folder:
    temporary = pathlib.Path(folder)
    main = temporary / 'main.swift'
    main.write_text('import Foundation\nimport AppKit\nimport SwiftUI\nimport UniformTypeIdentifiers\nimport BereanStore\nimport BereanSQLite\nimport BereanCore\nimport BereanNotes\nimport BereanReference\n' + helpers + '\n' + (root / 'scripts/native/note-document/main.swift').read_text())
    output = temporary / 'checks'
    subprocess.run(['xcrun', 'swiftc', '-target', 'arm64-apple-macos15.0' if subprocess.check_output(['uname','-m'],text=True).strip() == 'arm64' else 'x86_64-apple-macos15.0',
                    '-I', str(modules), str(main), *map(str, objects), '-lsqlite3', '-o', str(output)], check=True)
    subprocess.run([str(output)], check=True, timeout=75)

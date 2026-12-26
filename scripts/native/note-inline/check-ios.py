#!/usr/bin/env python3
"""Run the real rich-preview inline parser on the specified isolated Simulator.

Run native:test:ios first. Uses only its compiled package objects; no app install,
UI automation, production library, model download, or saved note is involved.
"""
import argparse
import os
import pathlib
import subprocess
import tempfile

root = pathlib.Path(__file__).resolve().parents[3]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--device', required=True, help='Isolated Simulator UUID (booted if necessary)')
parser.add_argument('--products', type=pathlib.Path,
                    default=root / 'build/apple/DerivedData-ios-tests/Build/Products/Release-iphonesimulator')
args = parser.parse_args()
source = (root / 'apple/Shared/NotesViews.swift').read_text()
helpers = source[source.index('private enum NotePreviewMark'):source.index('private func styledNotePreviewInline')]
helpers += '\n' + source[source.index('private func notePreviewInline('):source.index('/// Print markup is built only')]
objects = [args.products / (name + '.o') for name in
           ['BereanCore', 'BereanNotes', 'BereanReference', 'BereanBible', 'BereanText', 'BereanSQLite']]
assert all(p.is_file() for p in objects), 'Run native:test:ios with Release configuration first'
architectures = subprocess.check_output(['lipo', '-archs', str(objects[0])], text=True).split()
assert len(architectures) == 1 and architectures[0] in ['arm64', 'x86_64'], 'Expected one Simulator test architecture'
target = architectures[0] + '-apple-ios18.0-simulator'
sdk = subprocess.check_output(['xcrun', '--sdk', 'iphonesimulator', '--show-sdk-path'], text=True).strip()
with tempfile.TemporaryDirectory(prefix='berean-note-inline-ios-') as folder:
    temporary = pathlib.Path(folder)
    main = temporary / 'main.swift'
    main.write_text('import Foundation\nimport BereanNotes\n' + helpers + '\n' +
                    (root / 'scripts/native/note-inline/main.swift').read_text())
    output = temporary / 'checks'
    environment = dict(os.environ, SDKROOT=sdk, SIMCTL_CHILD_LLVM_PROFILE_FILE=str(temporary / 'coverage.profraw'))
    subprocess.run(['xcrun', 'swiftc', '-target', target, '-sdk', sdk, '-profile-generate',
                    '-I', str(args.products), str(main), *map(str, objects), '-lsqlite3', '-o', str(output)], check=True, env=environment)
    subprocess.run(['codesign', '--force', '--sign', '-', str(output)], check=True)
    # xcodebuild may test on a clone and leave the requested device shut down.
    # Wait for the specific destination rather than spawning on an arbitrary booted phone.
    subprocess.run(['xcrun', 'simctl', 'bootstatus', args.device, '-b'], check=True, timeout=240)
    subprocess.run(['xcrun', 'simctl', 'spawn', args.device, str(output)], check=True, env=environment)

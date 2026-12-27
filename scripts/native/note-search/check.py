#!/usr/bin/env python3
"""Check the actual native Notes lookup snapshot against database failures and retry."""
import argparse, pathlib, statistics, subprocess, tempfile
arguments = argparse.ArgumentParser(description=__doc__)
arguments.add_argument('--measure-browser', action='store_true',
                       help='Compare full and list snapshots using 2,000 generated notes in a temporary directory.')
options = arguments.parse_args()
root = pathlib.Path(__file__).resolve().parents[3]
source = (root / 'apple/Shared/NoteLookupResult.swift').read_text()
helpers = source[:source.index('struct NoteLookupRetryNotice:')]
package = str(root / 'Packages/BereanKit')
# CI's native:test does not populate the default debug .build directory. Build
# this target explicitly in a dedicated release directory, using SwiftPM's native
# backend for consistent module/object paths on both hosted and local toolchains.
# Standalone use cannot accidentally link stale objects from an earlier revision.
build = ['swift', 'build', '--build-system', 'native', '-c', 'release', '--package-path', package,
         '--scratch-path', str(root / 'build/apple/note-search-check')]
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
with tempfile.TemporaryDirectory(prefix='berean-note-search-') as folder:
    temporary = pathlib.Path(folder)
    main = temporary / 'main.swift'
    main.write_text('import Foundation\nimport AppKit\nimport SwiftUI\nimport BereanCore\nimport BereanNotes\nimport BereanReference\nimport BereanStore\nimport BereanSQLite\n' + helpers + '\n' + (root / 'scripts/native/note-search/main.swift').read_text())
    output = temporary / 'checks'
    subprocess.run(['xcrun', 'swiftc', '-target', 'arm64-apple-macos15.0' if subprocess.check_output(['uname','-m'],text=True).strip() == 'arm64' else 'x86_64-apple-macos15.0',
                    '-I', str(modules), str(main), *map(str, objects), '-lsqlite3', '-o', str(output)], check=True)
    subprocess.run([str(output)], check=True)
    if options.measure_browser:
        benchmark = temporary / 'measure'
        arch = subprocess.check_output(['uname', '-m'], text=True).strip()
        subprocess.run(['xcrun', 'swiftc', '-O', '-target', arch + '-apple-macos15.0', '-I', str(modules),
                        str(root / 'scripts/native/note-search/MeasureBrowser.swift'), *map(str, objects),
                        '-lsqlite3', '-o', str(benchmark)], check=True)
        subprocess.run([str(benchmark), 'seed'], check=True)
        samples = {'full': [], 'list': []}
        for mode in ('full', 'list', 'list', 'full') * 2:
            values = subprocess.check_output([str(benchmark), mode], text=True)
            ms, kib, retained = map(int, values.split())
            print(f'{mode} {ms} ms, footprint change {kib} KiB, source {retained} bytes')
            samples[mode].append((ms, kib))
        for mode, results in samples.items():
            ms, kib = map(statistics.median, zip(*results))
            print(f'{mode} median {ms} ms, footprint change {kib} KiB')

#!/bin/bash
# Run from the repository root with the path to a built BereanKit release directory.
set -eu
modules="$1"
out="${2:-build/apple/note-writing}"
mkdir -p "$out"

# Compile the real labels and destination fields without bringing in the
# SwiftUI hosts or initializing the application library.
{
    echo 'import Foundation'
    echo 'import BereanReference'
    echo 'import BereanBible'
    sed -n '/^struct ResolvedPassage: Equatable {/,/var verseGroups:/p' apple/Shared/PassageResolver.swift
    sed -n '/^    var label: String {/,/^    }/p' apple/Shared/PassageResolver.swift | sed -n '1,/^    }/p'
    echo '}'
    sed -n '/^func consecutiveVerseRuns(/,/^}/p' apple/Shared/ScriptureView.swift
    echo 'extension Reference {'
    sed -n '/^    static func readerChapterLabel(/,/^    }/p' apple/Shared/PassagePicker.swift
    echo '}'
} > "$out/Target.swift"
xcrun swiftc -swift-version 6 -module-cache-path "$out/modules" -I "$modules/Modules" \
    "$modules"/Berean{Notes,Workspace,Core,Sync,Store,Text,Reference,SQLite,Bible}.build/*.swift.o \
    -lsqlite3 -Xlinker -dead_strip "$out/Target.swift" apple/Shared/NoteEditorPositions.swift \
    apple/BereanMac/MacWritingSource.swift scripts/native/note-writing/main.swift -o "$out/check"
"$out/check"

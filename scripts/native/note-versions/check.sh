#!/bin/bash
# Run from the repository root with a built BereanKit release directory.
# The fixture uses only a temporary in-memory SQLite connection.
set -eu
modules="$1"
out="${2:-build/apple/note-versions}"
mkdir -p "$out"
xcrun swiftc -swift-version 6 -module-cache-path "$out/modules" -I "$modules/Modules" \
    "$modules"/Berean{Workspace,Core,Sync,Store,Text,Reference,SQLite,Bible,Notes}.build/*.swift.o \
    -lsqlite3 -Xlinker -dead_strip apple/Shared/NoteRevisionReview.swift \
    scripts/native/note-versions/main.swift -o "$out/check"
"$out/check"

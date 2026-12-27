#!/bin/bash
# Run at the repository root with the BereanKit release build directory.
# Locale and time-zone overrides apply to the in-memory test process only.
set -eu
modules="$1"
out="${2:-build/apple/daily-notes}"
mkdir -p "$out"
{
    echo "import Foundation"
    echo "import BereanNotes"
    sed -n '/^enum DailyNotePreferences {/,/^    static func location(/p' apple/Shared/DailyNoteCalendar.swift | sed '$d'
    echo "}"
    echo "extension AppModel {"
    sed -n '/^    func openDailyNote(/,/^    }/p' apple/Shared/AppModel+Workspaces.swift
    echo "}"
} > "$out/Routing.swift"
xcrun swiftc -swift-version 6 -module-cache-path "$out/modules" -I "$modules/Modules" \
    "$modules"/Berean{Workspace,Core,Sync,Store,Text,Reference,SQLite,Bible,Notes}.build/*.swift.o \
    -lsqlite3 -Xlinker -dead_strip apple/Shared/TabOpeningIntent.swift apple/Shared/CommandSearch.swift \
    "$out/Routing.swift" scripts/native/daily-notes/main.swift -o "$out/check"
TZ=Pacific/Honolulu "$out/check" -AppleLocale 'en_US'
TZ=Europe/London "$out/check" -AppleLocale 'en_GB'
TZ=Pacific/Kiritimati "$out/check" -AppleLocale 'en_US@calendar=hebrew'
TZ=Asia/Bangkok "$out/check" -AppleLocale 'th_TH@calendar=buddhist'

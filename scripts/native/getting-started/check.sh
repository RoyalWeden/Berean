#!/bin/bash
# From repository root, supply a compiled BereanKit release directory and
# the read-only Corpora folder from a development build.
set -eu
modules="$1"
corpora="$2"
out="${3:-build/apple/getting-started}"
mkdir -p "$out"
{
    echo 'import Foundation'
    echo 'import BereanCore'
    echo 'import BereanReference'
    echo 'import BereanBible'
    sed -n '/^struct TextInfo:/,/^func textInfo(/p' apple/Shared/AppModel.swift | sed '$d'
    sed -n '/^func textInfo(/,/^}/p' apple/Shared/AppModel.swift
    sed -n '/^struct BibleState: Equatable {/,/^}/p' apple/Shared/AppModel.swift
    sed -n '/^struct ResolvedPassage: Equatable {/,/var verseGroups:/p' apple/Shared/PassageResolver.swift
    sed -n '/^    var label: String {/,/^    }/p' apple/Shared/PassageResolver.swift | sed -n '1,/^    }/p'
    echo '}'
    sed -n '/^func consecutiveVerseRuns(/,/^}/p' apple/Shared/ScriptureView.swift
    echo 'extension Reference {'
    sed -n '/^    static func readerChapterLabel(/,/^    }/p' apple/Shared/PassagePicker.swift
    echo '}'
} > "$out/Metadata.swift"
sed -n '1,/^struct GettingStartedChecklist: View/p' apple/Shared/GettingStartedChecklist.swift \
    | sed -e '$d' -e 's/^import SwiftUI/import Foundation/' > "$out/Checklist.swift"
xcrun swiftc -swift-version 6 -module-cache-path "$out/modules" -I "$modules/Modules" \
    "$modules"/Berean{Workspace,Core,Sync,Store,Text,Reference,SQLite,Bible}.build/*.swift.o \
    -lsqlite3 -Xlinker -dead_strip "$out"/{Metadata,Checklist}.swift \
    apple/Shared/{GettingStartedPlan,Corpora}.swift scripts/native/getting-started/{GuideModel,main}.swift \
    -o "$out/check"
"$out/check" "$corpora"

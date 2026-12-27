#!/bin/bash
# Run from the repository root with the path to a built BereanKit release directory.
set -eu
modules="$1"
out="${2:-build/apple/workspace-study}"
mkdir -p "$out"

# Exercise the actual tab/workspace labels without launching a window,
# opening the user's library, or starting an application model.
{
    sed -n '1,/^extension AppModel {/p' apple/Shared/AppModel+Workspaces.swift | sed '$d'
    sed -n '/^private extension Tab {/,/^}/p' apple/Shared/AppModel+Workspaces.swift
} > "$out/WorkspaceItem.swift"
{
    echo 'import Foundation'
    echo 'import BereanReference'
    echo 'import BereanBible'
    echo 'import BereanCore'
    echo 'import BereanWorkspace'
    sed -n '/^struct BibleState: Equatable {/,/^}/p' apple/Shared/AppModel.swift
    sed -n '/^struct TextInfo:/,/^func textInfo(/p' apple/Shared/AppModel.swift | sed '$d'
    sed -n '/^func textInfo(/,/^}/p' apple/Shared/AppModel.swift
    sed -n '/^struct ResolvedPassage: Equatable {/,/\/\/\/ Ordinary Go reuse/p' apple/Shared/PassageResolver.swift | sed '$d'
    echo '}'
    sed -n '/^struct ChapterEdition: Hashable {/,/^}/p' apple/Shared/ScriptureView.swift
    sed -n '/^func consecutiveVerseRuns(/,/^}/p' apple/Shared/ScriptureView.swift
    echo 'extension Reference {'
    sed -n '/^    static func readerChapterLabel(/,/^    }/p' apple/Shared/PassagePicker.swift
    echo '}'
} > "$out/Support.swift"
sed -n '1,/^struct TabSearchField:/p' apple/Shared/WorkspaceDisplay.swift | sed '$d' > "$out/TabMetadata.swift"
xcrun swiftc -swift-version 6 -module-cache-path "$out/modules" -I "$modules/Modules" \
    "$modules"/Berean{Notes,Workspace,Core,Sync,Store,Text,Reference,SQLite,Bible}.build/*.swift.o \
    -lsqlite3 -Xlinker -dead_strip "$out"/{WorkspaceItem,Support,TabMetadata}.swift \
    apple/Shared/WorkspaceStudy.swift scripts/native/workspace-study/main.swift -o "$out/check"
"$out/check"

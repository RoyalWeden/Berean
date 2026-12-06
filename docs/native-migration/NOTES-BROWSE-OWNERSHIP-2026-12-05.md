# Notes browse hydration and viewport ownership — December 5

## Implemented source bb536b07

NotesHomeView now receives AppModel at construction and seeds per-tab browse options before its first body, instead of initially showing default controls and applying saved options in onAppear. External Notes search/history seeds have a synchronous model fallback before the onChange callback. Scoped bindings immediately save edits into per-tab options and reject obsolete folder/seed writes. Opening a folder from search records the existing query in history before clearing the new folder query.

Search, folder and home restores carry the current persisted context plus external search seed and local browse visit revision. Deferred tasks validate before and after yielding. Geometry/idle callbacks can save offsets or clear occurrence-return rows only for the current restored visit. Search restoration waits for its exact FTS request to settle. Existing bookmark keys, editor saving/Undo, schema and sync remain unchanged.

## Verification in progress

Swift syntax parse and diff whitespace check pass. Owner checkout fast-forwarded clean784930a0→bb536b07; all3 owner builds are running in sequential runner37745, logs /private/tmp/berean-notes-visit-owner-{mac,device,simulator}-20261205.log. No native runtime acceptance yet. Prior source53 builds remain previous evidence, not proof for bb536b07.

## Next checks / boundaries

Actual Mac and dedicated E666 phone: query/filter tab round trips, external query replacement, Back/Forward, folder-search Back query, list/gallery transitions and note-open return. Large-library deep scroll, real VoiceOver and overlapping external seeds need additional acceptance. Search bookmarks retain existing shared list/gallery keys. Broad Notes read caches remain deliberately deferred to ClaudeCC28 until committed mutation/import/sync/rollback invalidation is proven; notesRevision alone has a deferred publication window. Do not cache failed/partial reads or live editor drafts.

Continue updating this report and top HANDOFF/CURRENT together before any handover. Owner Dev library, physical phone and production stores are outside test scope.

## Build correction

First bb536b07 Mac build failed65: searchField gained local scoped binding constants but needed an explicit return for its opaque View. Syntax parsing did not catch type inference. fd4e5541 adds that return. New all3 build85930 uses separate fixed-owner logs; preserve failed log/receipt for diagnosis. Runtime acceptance still pending.

## Build and Mac acceptance

fd4e5541 all3 owner builds and deep strict signatures PASS; runner85930 terminal0, existing Dev identities/no-cloud entitlements and signing SHA unchanged. Mac copied app /private/tmp/Berean-Notes-Visit-Mac-QA-20261205.app launched with verified QA argv/process50567 before UI binding. Actual: Alias query→H7225→Notes retains query and matching Alias note; Scripture type filter gives no matching notes and remains through Lexicon return; Reset options restores Alias result. Open Alias→BacktoNotes preserves query. CmdL replacement Formatting→SearchNotes changes same tab, keeps10tabs; Back restores Alias, Forward restores Formatting. Final Back→Alias note, copied app quit. No text edited. Native result settlement required a fresh observation after Reset; no zero-frame claim.

## Final phone and folder acceptance

Dedicated E666 copiedfd: new owned Notes browser tab (temporary10th) searchedAlias with Alias result; SearchH7225→Notes retains query/result. Scripture type filter showsNoMatching; another Search round trip retains query/empty filter result. Close only owned Notes browser returns9originaltabs; SearchH7225/KJVA/Genesis3results restored, Home/portrait/CaptureKeyboardOFF. Original2phone fullrows and3Mac title/content hashes PASS; all3ownerbinary hashes/signatures reverified after UI.

Mac actual empty owned folder d6844c22-6641-4d9b-a3a2-a5665540f3bb / QA Navigation Folder 20261205: searchNavigationFolder→open gives empty query/SearchThisFolder; Back returnsNavigationFolder search/result. Cleared query and reopenedAlias, quitQA copy. Empty test folder intentionally retained in isolatedQA for future tests,0notes; no note/editor writes. Deep nonzero Notes scroll, layout offset matrix, iPhone external-seed/history and realVoiceOver remain unverified.

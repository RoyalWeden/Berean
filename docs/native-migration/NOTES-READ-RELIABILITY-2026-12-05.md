# Notes complete reads and recovery — December5

## In progress

Next native Notes reliability improvement: one strict NotesBrowseSnapshot reads active notes (existing100000cap), folders and Trash in a nested-safe SQLite savepoint. Publish one immutable snapshot only after every read/release succeeds; no shared read cache. Initial failure offers Retry instead of false-empty folders. Refresh failure retains the last successful list and shows a compact Retry row. Keep the persisted folder title while initial read is pending/failed. Search/editor/Undo/viewport ownership remains unchanged.

Two internal bounded workers own service+fixtures and NotesHome UI respectively; parent integrates/reviews/builds. No source commit/build/runtime acceptance yet. Existing786 owner ready products remain previous verified evidence. Current ae221 CI47609510198 is still in progress.

## Isolated failure fixture

Created a separate SQLite backup of the synthetic codex-navigation library at container ApplicationSupport/BereanNativeQA-codex-notes-readfailure-20261205/berean.db. Owner production and originalQA DB are untouched. In this disposable clone only, tab83258c5d-514f-4c26-926a-48651212a43a changed to Notes home, and note_folders renamed qa_disabled_note_folders; quick_checkOK. Restore with ALTER TABLE qa_disabled_note_folders RENAME TO note_folders. No physical phone installation, schemas in source or corpus writes. Launch only copiedQA app with --qa-library --qa-profile codex-notes-readfailure-20261205, verify argv before UI bind. Test failure→Retry(stillfails)→restoretable→Retry(recover), then refreshfailure with prior visible data if feasible. Leave final clone schema restored and document owned pin/fixture changes separately.

## Original parity audit / next independent task

Original src/lib/notesCache.ts:40–71 shares token-keyed active notes fetches, but catches failure as[]/persists lastKnown and lacks a late-promise token guard. MobileNotesHomePage:95–110 separately catches folder/trash failures as[]; desktopNotesPanel:571–579 retains previous folder data on refresh failures. Local CRUD/autosave, imports, cross-window/vault and applied sync bump original token (App.tsx:249–267,415–422,687–692; syncInvalidation.ts:27–40). Preserve intended responsive reuse without inheriting failed-empty/stale-disk behavior. Native cache invalidation remains separateCC28.

Claude-readyCC29: missing-folder recovery. Original mobile107–110 exits a folder only after refreshed folders prove it missing. Native delete handlers currently navigate away even if delete throws; descendant deletions/restored Back destinations can remain stale. Preserve location and show actionable error on failed mutation. Normalize missing folders only after successful fresh snapshot; use recordHistory:false and avoid trusting a potentially stale revision before deferred local publication. Cover delete-keep-notes, deep ancestor delete, external deletion, Back to missing folder, rollback/failure, create-and-open immediate. Separate task, not implemented by this read-error patch.

## Implemented source02801247 / checks running

Strict snapshot in nested-safe savepoint returns active notes/folders/Trash together; existing tx helper generalized to return a value while preserving rollback/release behavior. Four new in-memory cases cover ordering/cap/partition, missing folder table+successful retry, outer transaction remains open, failed read does not roll back caller writes. Initial readonly-module-cache failure and subsequent default SwiftBuild SQLite attach/disk I/O/no-matching-tests are NOT passes; separate native SwiftPM scratch build is underway.30GiBfree confirms not a full disk; no cache reset. App all3ownerbuilds75606 running; no028nativeUI acceptance yet.

## Accepted Mac failure/recovery and source checks

Source02801247 all3ownerbuilds/signatures PASS,75606terminal0; signing/Dev identities/no-cloud groups unchanged. Focused4tests/1suite PASS and full native release507tests/123suites PASS (74.441s), package tree aae4e5854a53d7be3b54b3d2108a220cef50c638. Logs berean-notes-browse-snapshot-ae221de6-{native,full}.log filenames reflect starting head; tested package source is028, notae221. Default SwiftBuild environment failure/no-tests preserved separately, nativebuild scratch swiftpm-notes-snapshot used for actual passing tests.

Actual copied028Mac15110 uses verified --qa-library --qa-profile codex-notes-readfailure-20261205. OpenNotes with renamedfoldertable showsCouldn’tLoadNotes+Retry, neverNoNotes; Retrywhilebroken retainsfailure. Restoretable→Retry displaysAllNotes3, originalrichnote rows, existingfolder. OpenAllNotes, renamefoldertableagain, PinAlias in disposableclone: refresherrorbanner+Retry appears whileall3previousnotesremain visible. Screenshot reviewed; no falseempty/partialpublication. Restoretable→Retry removeserror andshowsPinned1 withupdateddata; Unpin restoresfixture, quitQA. Clone table schema restored and originalQA/ownerlibrary untouched. Initial launch selectedJohn3 because freshisolatedpreferences chooseBible despiteNoteshometabstored; explicitNotes sidebar click executed actualfailurecheck.

## New iPhone action-host regression discovered

Exact028E666: Notes opens completeAllNotes3 successfully. Pin owned rich fixture6282971d→DBpinned1/Pinned1section updates, but the row's accessibility swipe action and actual longpress menu remainPin; repeatedPin keeps1. TabSearch→Notes remount showsUnpin; Unpin clearsPinnedsection and DBfalse, but its in-place action still saysUnpin. This is a reproducible stale native action-host problem, not failed persistence. Original2phone rows untouched. Temporary ownedNotes browser remains open (10tabs until finalcleanup); ownedrichnote restoredunpinned. Codex UI worker is fixing row action-host identity while preserving outer stable scroll anchors. No acceptance claimed yet.

## iPhone action correction sourcee291b9a2 in progress

iOS rows rebuild the native action host using per-note id/pin/status/folder/updatedAt. The existing caller-owned scroll target IDs stay stable. Pin/folder writers do not update timestamps, so explicit fields are required; no global revision reset. Mac behavior unchanged. All3ownerbuilds77510running; repeated in-place Pin↔Unpin/context/status actions pending. Package source unchanged from507testPASS.

## Final e291 acceptance

All3ownerbuilds/signatures PASS77510terminal0 and post-UIhashes match. Exacte291E666 reuses temporaryAllNotesbrowser: Pin immediately exposesUnpin, Unpin immediately exposesPin withPinnedsection removed; repeatPin→longpress offersUnpin, actualUnpinmenuactionclearsPin. One transient menuAXindex invalidation required freshsnapshot (21→20); subsequentclicksucceeded, not appfailure. Ownedrichpinfalse, temporaryNotesbrowserclosed, original9tabs/SearchH7225/3results/Home restored. Original2phone fullrows and3primaryMac title/content hashes unchanged; disposableclone schema/quick_check/pin restored. Proof notes-recovery-final-data-signatures.json. Phone read-failure injection, actualVO, metadata status/folder matrix and deep offsets remain open.

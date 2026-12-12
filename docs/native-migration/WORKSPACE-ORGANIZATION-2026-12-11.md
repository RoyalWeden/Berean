# Workspace recognition and safe duplicate cleanup — December 11

## Delivered at `4ac46438`

Workspace previews now lead with the active tab in the current or remembered Space. A workspace used for Notes no longer gets its lead label from Scripture merely because Scripture comes first in the internal order. Saved snapshots use their saved preferred Space. The shared helper deduplicates IDs and preserves the stored names, order, tab identities and sync representation.

The iPhone Workspaces toolbar has a direct pencil button for Rename Current Workspace. Legacy numbered workspaces start with a useful display-name suggestion. Cancel leaves the stored name unchanged; an explicit Rename saves it. Empty or whitespace-only names cannot be submitted. Creating a workspace still opens it immediately without forcing the user to name it.

Exact duplicate suggestions now exclude both potential keepers and candidates with Back **or** Forward history. Current saved destinations alone cannot establish that a tab is disposable: closing clears its process-local trail and restoring its serialized tab does not recover that trail. Manual inactive-tab review remains available; this change does not automatically archive or merge anything.

## Verification

All three owner builds completed with exit zero: signed iPhone, Simulator and Mac. Strict deep signatures, development bundle IDs, no cloud/app-group entitlements and unchanged signing configuration passed. Source-specific receipts: `build/apple/qa-evidence/20261207/builds-4ac46438.json` and `owner-ready-4ac46438.json`. Three focused Session tests cover preferred Notes order, stale/missing selections, duplicate IDs and unchanged Session data. Full package regression completed successfully: 521 conformance tests in 126 suites plus four JSObject tests in one suite, 525 total. Log: `workspace-package-tests.log`.

Actual iPhone Simulator D50 on this build: explicit New Workspace created one seeded Genesis tab. Explicit New Tab → Notes added one Notes tab. Tabs and Workspaces then led with Notes, while still showing Genesis as context. Direct Rename prefilled Notes; Cancel retained Workspace 2. Reopening and typing QA Workspace Notes 20261211 saved that name. Only the owned workspace was deleted through its confirmation. This is scoped portrait acceptance; saved-snapshot runtime and accessibility remain open.

Actual copied Mac QA: explicit New Tab → Tags gave 11 tabs. Command-L → H7225 replaced that same tab; Back returned to Tags with Forward enabled. Explicit Duplicate Tab made 12 tabs. Archive Inactive Tabs, with Keep Recently Used Tabs OFF and Exact Duplicates Only ON, reported no exact duplicates: the Forward-history tab remained protected. Duplicating the clean clone gave 13 tabs; the same review now showed exactly one Tags candidate. Canceling review, selecting the original owned Tags tab and Forward returned to H7225. All three owned tabs were then closed, leaving the original ten tabs and John 3 active. No original tab was archived.

## Data and input safety

Read-only before/after checks found all six original note rows, 41 original tab rows and the original session unchanged on Mac. Phone retained all six note rows, 37 tab rows and the original session unchanged. Three Mac fixture tabs and two phone fixture tabs have deleted_at timestamps; the owned phone workspace is also soft-deleted. Both SQLite quick checks returned ok. Evidence: `workspace-{mac,phone}-{before,final-data}.json` in the ignored December11 evidence directory.

The copied Mac QA app is quit. Phone is on Home in portrait; Device Hub Capture Keyboard is verified OFF. Capture was enabled only while typing the synthetic workspace name, then released immediately. No OS Accessibility/Input Monitoring permissions changed, and the owner's normal development app was not quit. No physical install.

## iPhone search request recheck

A separate source audit checked Go, Scripture Search result taps, Notes and message links, and Lexicon Search results. No ordinary new-tab or existing-match switching bypass was found. Explicit Restore in New Tab remains labeled as such. Scripture Strong's taps retain the existing in-place inspector. Find above the keyboard and one-tab search/back behavior already have scoped runtime acceptance at 0f6e41e0; see [iPhone Search](IOS-SEARCH-2026-12-11.md). A fresh 4ac Simulator pass also created one explicit H7225 host (nine → ten tabs), opened Search Scripture in that host, checked KJVA/Books/Apocrypha scope and Reset → All Texts, tapped Genesis 1:1 at ten tabs, used the left-edge Back gesture to return to Search, then the native Back control to return to H7225. The host was closed at resumption on December12, restoring nine tabs and QA Alias Blocks. This is a scoped route check, not the complete matrix or a modal Search implementation. Preserve full-height filters/results with native Back until a temporary search surface can own its state without hiding the destination or losing history.

## Next work / Claude packet CC43

Use HANDOFF as the entry point and keep its top checkpoint and CURRENT-STATE synchronized. Continue workspace recognition with saved-snapshot preferred-Space checks, remembered inactive-workspace previews after cold launch, very long names, Dynamic Type, VoiceOver, and mixed tab types. Repeat duplicate review for a Back-only trail, both directions, active/pinned/recent guards and actual archive/Undo of an owned clean clone. Verify identity-qualified Rename while switching workspaces or changing its backing snapshot. Do not rename numbered workspaces automatically, collapse distinct trails, add history to sync/schema or change production data. Durable archive-history preservation needs an explicit design; it is not delivered here. Keep CC41 Notes recovery, CC42 Presenter continuity and CC37/38 edition/picker tests ready. PDF work remains deferred. Coordinate file ownership before edits, record failures as well as passes, and leave signed install-ready artifacts and restored input at every handover.

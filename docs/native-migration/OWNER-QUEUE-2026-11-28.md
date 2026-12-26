# November 28 owner queue — current steering

Latest direct instructions supersede older tab-reuse/cross-tab Back preferences. Keep recording progress in HANDOFF and CURRENT-STATE together. A report is not verification.

1. Back/Forward must remain within the current tab; opening another tab must not add a jump to its source tab. Preserve in-place type changes and viewport history. Closing active tabs returns to the last used live tab in this workspace; closing inactive tabs preserves focus.
2. Scripture destinations from Advanced Search, Notes and other document references open a new reader even if that passage is open. Explicit Go/Switch Tab and CmdL retain their distinct intents.
3. Lexicon panel: wrap overflow, larger Strong’s label, hovered selected-verse numbers, internal entry Back/Verses controls.
4. Presenter: audit original features and follow/scroll sync; invisible top drag region; reconsider launch placement across tab types.
5. Advanced Search: combined text/book/chapter scope picker inspired by passage picker.
6. Compare: column picker should match main picker; avoid redundant confusing primary picker.
7. All passage pickers: audit LXX corpus coverage, remove empty sections, two book columns. Do not silently invent missing corpus data.
8. Messages: compact Unfiled control and composer; align Send; keep selected conversation icon visible.
9. Note-return pill: clear hover/clickable appearance.
10. Notes: original Scripture/Strong’s block parity and polished formatting.
11. Notes CmdP: open print preview; verify rich tables/highlights/reference blocks.

Pending verification: all new work. Bounded helpers own lexicon and Messages UI and Presenter-specific files; root owns tab model/navigation and integration. Do not edit another worker’s files concurrently. Preserve production stores, sync/identities, owner app runtime, and review/merge guards. Continuous notes and install-ready owner builds before handover remain required.

## Progress

Navigation model and four package regressions are implemented/PASS; app integration/UI pending. See [tab evidence](TAB-NAVIGATION-2026-11-28.md). Lexicon and Messages UI patches are ready for integrated builds. Presenter and picker fixes are underway. LXX inventory proves53 populated books matching legacy; duplicate UI section IDs are the concrete picker bug, not missing bundled books. Notes focused printing/block parity audit underway.

Final source204dcb2e: all3 builds/signatures/development identities PASS;443 package tests PASS. Native interactions blocked by cgWindowNotFound; isolated QA had0notes/1workspace/1tab and was stopped, regular owner app untouched. No Simulator or physical install/launch this round. CC13/CC14 ready/not dispatched; see AI-WORK-QUEUE. All latest owner items remain tracked; combined Advanced Search scope, rich editor block audit, broad UI validation and legacy parity are not marked complete.

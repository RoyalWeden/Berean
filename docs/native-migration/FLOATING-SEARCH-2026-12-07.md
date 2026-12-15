# iPhone floating search — December 7, 2026

The owner supplied Apple Mail's bottom glass search capsule as inspiration and clarified that the purpose is more content space: search must actually overlay content, with surrounding controls reorganized. Do not implement this as another reserved footer or stack it above the global Tabs/Go/More dock.

## Delivered slices

- **Advanced Search scope picker, 90556d93:** Find overlays the bottom of the Texts/Books/Chapter list, outside the query-dependent list identity. The redundant phone summary/divider footer is removed. Chapter removal remains available through a named chip. Content-only bottom margin scales with the field, permitting final rows above the capsule. Mac retains top Find and summary.
- **Passage picker, 10546f0b:** iPhone compact sheets remove the old top query row and retain the edition chooser above book navigation. One bottom glass query keeps reference/verse-word/Strong's search, submit, clear and keyboard dismissal. List, book, chapter and verse branches have scaled scroll-content clearance. The phone-only guard preserves the desktop three-column layout, including shared Compare/Notes callers. Nested text-switcher native search remains unchanged.
- Both retain individual glass bounds, with no full-width opaque/blur band. Field identity stays outside content switching, avoiding focus loss while moving between empty and matching states.

## Actual acceptance

Source905 on separate synthetic D50 iPhone Simulator: list content is visible through the field; upward drag reaches final text2 Baruch fully above it. FindElijah appears above the software keyboard and returns Apocalypse of Elijah; explicit keyboard dismissal keeps the query. Clear/Done restores the underlying49-result H7225 Search without applying a text selection. Source75 direct testament/alias/reset and Mac alignment checks are in [scope evidence](ADVANCED-SEARCH-SCOPE-2026-12-05.md).

Passage105 all three owner builds/signatures PASS. Actual D50: OT/Apocrypha/NT strip ordered correctly; Malachi scrolls fully above the field, Psalm150 is reachable above it, its verse grid opens, word beginning switches to results while field/keyboard remain stable, dismissal preserves query, Clear restores Psalm150 grid, nested Texts → Apocalypse of Elijah opens its five chapters directly. Done retains the previewed owned Psalm150 tab. Both extra test tabs closed via UI, nine original tabs and all three note rows unchanged. Physical hardware, large accessibility text, VoiceOver and landscape remain open.

## Follow-on work and ownership

CC30 is prepared, not externally dispatched. Notes and Lexicon browsers are next candidates, followed by Tabs. They share IOSRootView's existing bottom dock and need one active-tab-owned region that integrates local Find with Tabs/More and distinctly accessible global Go. Do not retain closures from a prior tab, auto-focus on passive returns, lose Notes browse/FTS/error ownership, replace editor/reader modes, or stack a second permanent row. Notes multiselect should reuse its bulk-action region; Trash stays search-free. Lexicon retains language selection and entry-return anchors. Read HANDOFF/CURRENT and coordinate before touching these shared files.

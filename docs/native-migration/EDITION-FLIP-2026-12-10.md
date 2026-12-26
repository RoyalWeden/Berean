# Edition selection, alignment and reachable iPhone creation — December10

## Contract and implementation

Owner requests equivalent KJV/LXX reading alignment and verse selection, with exact original selection on an untouched return; iPhone New Tab must not require scrolling the tab list. App source727c7c44 includes toolbar/Notes309baf0d, edition mapping3036c62e and callback guards727c7c44.

The iPhone Tabs toolbar has a fixed44pt plus between Layout and Done; batch selection hides it, and scrolling footer duplication is removed. It invokes the existing explicit NewTab callback; ordinary Go/search/result actions retain the current tab.

Edition switching captures a raw-ID selection and semantic viewport separately. Prepared installed rows bound projection; verified Psalm/chapter/Letter maps and combined LXX115:4 reverse coverage preserve identities. An ephemeral tab/workspace/source/target selection lease restores the exact original set/focus on an untouched return, independently of scrolling. Explicit local selection writes, navigation/history/replacement/close/jumps invalidate the lease, including edit→undo. No selection lease is persisted or synced. Split selections project onto the displayed destination chapter only; the app reports unmatched portions. Full multi-chapter selection presentation and a quieter inline partial-match notice remain follow-up work. Do not replace verified mappings with permissive raw-number guesses.

The native Mac reader resolves mapped verse first-line Y minus captured viewport-relative Y, even without width reflow. Clamping at chapter edges is expected. Each flip captures the outgoing position synchronously and advances both position epochs before committing; queued saves, reveals and restores validate their original visit. Same-passage ABA changes count as new visits. Default epoch closures preserve other ChapterTextView hosts.

## Verification

All3ownerbuilds/signatures/DevIDs/no-cloud-groups/unchanged signing SHA PASS at309baf0d,3036c62e and final727c7c44; final24494 terminal0. Post-UI signatures and binary hashes reverified against source receipt. Focused corpus21tests/5suites PASS (including4new edition selection cases); CC29snapshot6tests/1suite PASS. Epoch follow-up4projection tests also pass (subset, not additional coverage); native delayed-callback injection remains unverified.

Copied Mac3036c62e QA: KJV Psalm116:14 → LXX115stored4 (display4–5) → KJV exact14. Repeat, Esc clear, select combined LXXrecord4 afresh → KJV13–14. This distinguishes a deliberate selection edit from lossy roundtrip recovery.

Final copied Mac727c7c44 QA: cold resume keeps the owned reader; CmdL→samePsalm119:100 explicitly jumps (scrollbar0.64468). Flip→LXX118:100 keeps selection and reading region (0.64918). Change actual native scrollbar to0.72, flip back→KJV119:100,0.72013. Read-only durable captures show BOTH editions at visibleverse111,offset3678.2 and verseOffset50.8,width1187; selection100 remains. Exact receipt `qa-evidence/20261210/edition-scroll-roundtrip-727c7c44.json`. Disjoint CmdL Psalm3:1,3 → LXX → KJV retains exact1,3. Short chapter boundaries clamp naturally; no claim of pixel equality where destination cannot scroll. Earlier303warmCmdL/flip reached opening; final727visit-aware jump/restore corrected the observed long-Psalm path.

Dedicated D50 phone, final727: Tabs toolbar plus visible at top. At list end (ArchiveInactive/Recent rows), plus still opens NewTab. Cancel keeps10tabs; choosingLexicon adds exactly1 (11). Scoped pinned routing, app13: filtered uniquely owned card317a1dfd was verified pin1; Search→GoexistingH7225→occurrence→Back retains sameID,pin1,count10. Final727cleanup closed the explicit emptyLexicon and owned pinnedhost through their native actions, restoring9originalIDs and Alias/Home/portrait/CaptureKeyboardOFF. Accessibility proxy omits toolbar buttons, so visible plus was tested with screenshot coordinates; bring DeviceHub forward and use actual2200×1600pixel coordinates (plus1460,316), not downscaled preview coordinates. True VoiceOver and large-type toolbar remain unverified.

## Data, launch and continuation

Mac ownedreader8fcc75e7 closed; QAcopyquit. Prior CC29owned Notes tabe61aece9/folderb7147731 removed; temporary abort trigger removed. Original10Mac tabfullrows/all4notefullrows unchanged. Phoneoriginal9IDs/content/local state/pins/all3notefullrows restored; two old updated_at changes from Dec9pin/unpin remain documented, not claimed byte-identical. Both quick_checkOK. Data proof `qa-evidence/20261210/final-original-data.json`. Regular Mac owner process observed33040 untouched. No physical install. D50currentcontainerF400AFA1-06C4-4623-A6E9-10564C8FDEF2. Normal text slider still0% vs original50% restoration remains open.

Continue exact-selection tests after edit→undo, range/disjoint and viewport motion across Psalm split/title, Jonah/Joel/Malachi/Letter, near-end clamps, rapid ABA and multiple workspaces. Retain per-visit guards. Validate native iPhone edition behavior (built, broader gesture parity accepted earlier, this edition path not live-accepted on phone). Multi-chapter counterpart selection and nonmodal partial-match presentation need a coherent reader design, not fabricated verse IDs. Preserve production/data/review guards and continuous HANDOFF/CURRENT updates.

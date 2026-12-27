# iPhone reader arrival ownership — December 5

## Owner report and confirmed causes

Opening Scripture tabs or moving chapters through multiple routes sometimes retains the prior location. Normal tab views already have tab-ID identity and tab/edition bookmark keys; this does not prove queued UIKit work belongs to the new arrival.

Confirmed source races: outgoing chapter viewport save is deferred past destination replacement; A→B→A can accept old callbacks because passage strings match again; checkpoints/capture can sample before destination placement; chapter-only picker opens do not stage opening placement; normal history with no saved snapshot does not stage an explicit fallback.

## Implementation in progress

Use process-local per-tab/per-edition save epochs invalidated before explicit opening/jump/history. Save closures capture the epoch before native replacement. Preserve genuine departing bookmarks without allowing stale samples to overwrite reset arrivals. UIKit arrival generations invalidate queued restore/jump/reveal/resize, cancel old viewport work, stop inertia and block snapshots until current placement completes. Resolve target ranges against current rendering. External capture checks live active edition/epoch so an old native surface cannot be saved under a newly rendered chapter.

Explicit chapter-only navigation starts at top; passive existing-tab resume preserves its bookmark. History restores its exact snapshot, otherwise explicit verse/top fallback. Arrows start at top; reverse pull retains intentional end arrival. Compare selection/bookmarks are separately owned and must not be reset by normal-reader fixes.

## Required acceptance matrix

Run isolated E666 synthetic phone and Mac codex-navigation-20261128 only. Actual checks: saved tab A↔B; chapter arrows through long and short chapters; chapter-only picker to existing same/different chapter; explicit verse/range and repeated identical Go; Search/Notes link opens; LXX flip with anchor retention; Back/Forward saved and absent snapshots; rapid A→B→A; background/resume during and after arrival; rotation/Strong's reflow; compare unchanged. Check first visible verse and persistent tab/bookmark identity, not only title. Real physical momentum may remain unverified if UI proxy cannot generate it.

Last verified owner artifacts before this change are source1e37cf72, all3 builds/deep strict signatures PASS (runner26048 terminal0). Current scroll source still dirty/unbuilt at this entry. Search caching source/guard details in WARM-SEARCH-2026-12-05.md. Continuous HANDOFF/CURRENT updates required before stopping. No physical installation or production-library edits.

## Reproduction and guarded settlement checkpoint

Actual existing3bee synthetic phone: Genesis10 was scrolled using the reader's exposed Scroll Down accessibility action, reaching verse14 at the window top. Opening the picker, entering `Genesis 10` and tapping the exact Go row dismissed the picker but retained the same verse14 viewport. This confirms the same-chapter explicit navigation bug, not only a source hypothesis. Early attempts while Device Hub was backgrounded made no change; raising its window restored actual AX actions. Prefer fresh AX indices and exposed Scroll Down/Up actions over guessed screen gestures.

Source a6c6ec70 all3 owner builds/deep strict signatures PASS (runner20458 terminal0). Review found missing verse targets, cleared pending targets and zero-bounds Find sharing a single queued viewport slot could leave placement unfinished. Source eefda88f settles absent targets to valid saved/top fallback, schedules placement while not ready even when target clears, resolves target ranges at application, and retains queued layout actions in order rather than overwriting arrival with Find. Final all3 build20396 is running; no new-source UI acceptance yet. Reader tap/adjacency/reflow/Compare scope/outline/retention harness PASS. That harness does not cover UIKit layout or new arrival state. The first harness invocation was denied default external module-cache writes; reran with a dedicated temporary module-cache path, no reset.

## Actual eefda88f synthetic-phone matrix

Copied QA app installed only on E666 after baseline hash verification. Same-chapter Genesis10 explicit picker now opens at verse1 (previous3bee reproduced verse14 retention). Genesis10:25 shows selected25 within the clamped chapter ending; Next opens Genesis11 at verse1 and Previous opens Genesis10 at verse1, overriding its older deep bookmark. Scroll Down then passive Letter1:5LXX tab switch and return preserves Genesis10's viewport (verse9 clipped at top, verse10 under controls); Back to Genesis11 and Forward restores that same scrolled Genesis10 visit.

Picker Psalms119:80 shows selected80; repeated same verse after Scroll Down executes successfully, then chapter-only Psalm119 visibly opens at verse1. Psalm117 from long chapter displays both verses at opening; three Next/Previous round trips between117/118 finish correctly. Active Find `mercy` survives chapter navigation into Psalm118 with1of5 matches, then closes correctly through a rotation cycle. Final landscape screenshot shows chapter opening, and full rotation returns portrait. Search H7225's Genesis10:10 result creates one owned new tab at selected10 (not prior Psalm118 offset); closing ONLY that test tab returns to H7225 Search and nine originals. AX records and actual screenshots are in the current conversation; title-only observations are not claimed as pixel-placement proof.

These actions are settled route tests, not sub-frame/momentum race proof. Physical inertia, background mid-transition, true VoiceOver, missing-target settlement and absent-history-snapshot UI remain open. Notes original2 FULL rows match original tuple-serialized SHA f60e87...1969. An initial diagnostic mistakenly serialized rows as dictionaries and failed comparison; corrected to the baseline's exact tuple serialization and matched before installation. No notes changed.

## Final routing and discovered edition regression

Source6bdc274c additionally makes Cmd+L explicit replacement a new visit even when the chapter matches. Actual final6bd Mac: scrolled John3:16 at scrollbar0.6154661016949152 → Cmd+L (existing John3:16 prefilled/selected) → John3/Return keeps same tab and opens at0. Back restores original John3:16 selection and exact0.6154661016949152. One transient AX failure occurred immediately after Back; next observation confirmed the action had succeeded, no app restart.

Actual6bd synthetic phone: H7225Search↔Psalm118 two round trips retain H7225/KJVA/Genesis3results without progress at observation. PickerGenesis10:10 still selects10 correctly with9tabs. **Edition flip FAILED**: KJV selected10 → LXX showed chapter opening instead of verse anchor. Review found repeated same-generation pending restore callbacks could consume the one-shot edition handoff then fall back to top. Source5068ee3f deduplicates ordinary/history pending placement per generation. All3 rebuild57291 is running; repeat edition switch and return before accepting that correction. Selection clearing on normal edition flip is existing policy, separate from anchor retention.

## Edition correction accepted, final lease build

Actual5068ee3f phone: KJVGenesis10:10 → LXX retains reading around verse9/10 (rather than top1), and switching backKJV restores the prior8/9/10viewport. Normal flip intentionally clears selected verses, which is existing policy. Home backgrounds the app and tapping its icon restores the identical viewport. SearchH7225/KJVA/Genesis3results and9tabs restored, portrait/Home/CaptureKeyboardOFF.

Review additionally required clearing the pending-placement marker on every matching-generation exit so rejected callbacks can retry; ec30d2af makes that bounded cleanup. ec30 all3ownerbuilds/deep strict signatures PASS (runner58713terminal0), signing config/Dev identities/no-cloud entitlements unchanged. Final exact-source phone smoke pending at this paragraph.

Focused package ReaderViewportTests + TabNavigationTests:7tests/2suites PASS (runner14417terminal0); these prove persistent/local storage and history ownership contracts, not UIKit arrival ordering. Native tap/adjacency/reflow/Compare geometry/retention harness PASS. Existing package494tests/120suites remains earlier full-suite evidence, not a newly rerun full suite.

## Exact-source final acceptance and data receipt

Actual ec30d2af synthetic phone repeats Genesis10:10→LXX anchored around9/10→KJV→explicit Genesis10 at verse1. Final H7225Search/KJVA/Genesis3results/9tabs verified after returning from Home, then Home/CaptureKeyboardOFF restored. An immediate post-sheet AX snapshot was transient and did not expose expected controls; next settled observation confirmed the final state. Do not claim zero-frame switching from settled snapshots.

All3 owner ec30 app binary hashes/deep strict signatures and signing SHA reverified after UI. Mac original3 titles/content and phone original2 tuple-serialized FULL rows PASS;10/9active tabs; original phone Compare sync/local JSON unchanged. Durable `build/apple/qa-evidence/20261205/scroll-final-data-signatures.json` records source scopes. Only copied app bundles used for QA; owner Dev process/library and physical phone untouched. Next physical/race/VO acceptance is explicitly queued as ClaudeCC26.

## Additional exact53 phone regression pass

Dedicated E666 copied53 app: Genesis10 initially1, ScrollDown visibly reaches9/10 at top. NextGenesis11 visibly begins1; Previous returnsGenesis10. Explicit pickerGenesis10:25 selects25 and reveals it near the upper-middle; chapter-onlyGenesis10 then visibly begins1 and clears selection. Nine tabs remain. SearchH7225 restored and Home/keyboardCaptureOFF left. These are settled native UI/screenshot checks, not physical momentum or zero-frame proof.

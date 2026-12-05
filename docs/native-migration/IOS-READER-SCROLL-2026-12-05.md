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

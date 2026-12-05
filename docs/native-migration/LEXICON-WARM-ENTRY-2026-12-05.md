# Warm full and compact Lexicon entries — December5

## Work in progress

Source inspection confirms every entry remount clears definition, adjacent/derived entries, occurrences and snippets, then reruns each lookup. The existing Lexicon Search browse cache cannot satisfy this path. Implement a bounded immutable core pool keyed by service-normalized Strong’s ID and exact occurrence scope (full or compact60). Retain only latest snippets per core with exact wordReplacerKey. Bound12entries/40kaggregate rows. Initializer hydrates completed warm data and per-tab options/offset before first body; full tab and compact inspector identities include entry and owning slot/chapter. Scroll/history/options remain per-tab and never enter shared corpus cache.

Strict service snapshot completion distinguishes absent entry from unavailable/canceled/failed data; do not cache partial arrays as complete. Legacy public lookup APIs retain their existing behavior. Failed snapshot displays retry, rather than claiming no occurrences. Rule changes invalidate rendering filters by full revision key, not just enabled flag; notes publish only for matching entry and notes revision. Deferred scroll/options work must still own current active tab and selected entry/inspector slot.

## Verification pending

Shared Swift syntax/diff checks PASS. Service fixture tests being verified; first invocation denied external default Swift cache, approved rerun reached21tests and one fixture mixed Hebrew/Greek neighbor tables incorrectly. Fixture split to mirror actual corpora, repeat pending. No app build or actual new-cache UI acceptance yet. Last all3ready owner source remains ec30d2af; original stores/signing/corpora unchanged. Preserve dirty work and coordinate service-file worker vs Shared parent ownership.

Actual additional ec30 phone checks: ScrollDown in Genesis10 (verse9/10at top), pickerGenesis11, Back restores sameviewport. MissingGenesis10:200 opens top, ScrollDown then passive Letter1:5 tab switch and return retains9/10, proving checkpointing isn't left disabled. Reset invalid destination via explicitGenesis10 and restore H7225Search/9tabs/Home/CaptureKeyboardOFF. These are settled interaction checks, not physical momentum or absent-history-snapshot coverage.

## Integration checkpoint

Service fixtures and existing Lexicon golden checks:21tests/6suites PASS, including5new fixtures. Full native package run completed499tests/121suites PASS (log /private/tmp/berean-lexicon-full-package-20261205.log). Base integration b3dfa19b Mac/device/Simulator builds and strict signatures PASS; owner-ready receipt records b3. Session handles82772/40534 were subsequently missing; authoritative build receipts and terminal499-test log establish completion, not live work. No tests/builds restarted merely because handles were gone.

Follow-up fixes canonicalize entry comparisons, stamp viewport offsets with exact rendering key, prime already-prepared current-revision notes before first render, synchronize options before placement and restore once per entry mount after both notes and snippets are ready. A mounted replacement update retains previous complete rows until the new previews swap atomically, preserving page size rather than collapsing the occurrence list. After-yield placement also rechecks notes readiness and ownership. Final follow-up all3 rebuild and actual cache UI acceptance pending. Helper hit usage availability after its read-only review; no reset/replacement/bypass, parent continued authorized integration.

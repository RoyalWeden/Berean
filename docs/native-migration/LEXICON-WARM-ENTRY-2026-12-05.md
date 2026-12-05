# Warm full and compact Lexicon entries — December5

## Work in progress

Source inspection confirms every entry remount clears definition, adjacent/derived entries, occurrences and snippets, then reruns each lookup. The existing Lexicon Search browse cache cannot satisfy this path. Implement a bounded immutable core pool keyed by service-normalized Strong’s ID and exact occurrence scope (full or compact60). Retain only latest snippets per core with exact wordReplacerKey. Bound12entries/40kaggregate rows. Initializer hydrates completed warm data and per-tab options/offset before first body; full tab and compact inspector identities include entry and owning slot/chapter. Scroll/history/options remain per-tab and never enter shared corpus cache.

Strict service snapshot completion distinguishes absent entry from unavailable/canceled/failed data; do not cache partial arrays as complete. Legacy public lookup APIs retain their existing behavior. Failed snapshot displays retry, rather than claiming no occurrences. Rule changes invalidate rendering filters by full revision key, not just enabled flag; notes publish only for matching entry and notes revision. Deferred scroll/options work must still own current active tab and selected entry/inspector slot.

## Verification pending

Shared Swift syntax/diff checks PASS. Service fixture tests being verified; first invocation denied external default Swift cache, approved rerun reached21tests and one fixture mixed Hebrew/Greek neighbor tables incorrectly. Fixture split to mirror actual corpora, repeat pending. No app build or actual new-cache UI acceptance yet. Last all3ready owner source remains ec30d2af; original stores/signing/corpora unchanged. Preserve dirty work and coordinate service-file worker vs Shared parent ownership.

Actual additional ec30 phone checks: ScrollDown in Genesis10 (verse9/10at top), pickerGenesis11, Back restores sameviewport. MissingGenesis10:200 opens top, ScrollDown then passive Letter1:5 tab switch and return retains9/10, proving checkpointing isn't left disabled. Reset invalid destination via explicitGenesis10 and restore H7225Search/9tabs/Home/CaptureKeyboardOFF. These are settled interaction checks, not physical momentum or absent-history-snapshot coverage.

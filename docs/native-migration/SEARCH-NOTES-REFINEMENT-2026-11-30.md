# Search filters and Notes safety — November 30, 2026

Owner request: simplify text filtering on both native platforms, remove Advanced Search result ellipses and continue improving visual quality.

## Delivered source

- `546f7e2d`: Search scope now has one heading, a quiet search field, All Texts/Bible/Other Writings presets and grouped individual choices. Mac uses two text columns; phone uses one readable text list. Book grids retain the established phone three/Mac two layout. Selected rows have a restrained tint/check, whole-row hit targets and hover feedback. All Texts changes text scope only; Reset explicitly clears the complete scope. Individual choices support combinations and retain at least one text.
- Standard result-row ellipses removed; right-click/long-press contextual verse actions retained.
- Malformed saved chapter filters remain distinct from absent filters. Invalid/unavailable/conflicting scope blocks results until explicit recovery rather than silently widening a query. Actual installed chapters are validated asynchronously, including prologues and Baruch/Letter aliases; stale async results cannot replace the current search. Tag-only searches intersect chosen/focused editions. Raw saved state/history stays unchanged until user recovery.
- `c58c85c4`: Notes History opens only after a successful draft save; a failed version write no longer marks its content snapshotted, allowing retry. iPhone destructive table actions recompute availability when their menu opens and recheck on invocation.

## Design research

Consulted primary Apple guidance on [search fields](https://developer.apple.com/design/human-interface-guidelines/search-fields), [searching](https://developer.apple.com/design/human-interface-guidelines/searching), [menus](https://developer.apple.com/design/human-interface-guidelines/menus) and [toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars). Clear scope choices, restrained hierarchy and contextual actions informed the implementation; the precise card layout is our design judgment, not an Apple requirement.

## Verification and limitations

Full shared suite: **485 tests / 119 suites PASS**, fresh scratch `build/apple/swiftpm-search-scope-20261130`; log `/private/tmp/berean-search-recovery-final-tests-20261130.log`. The old scratch runner stalled in toolchain CAS reads of dataless compressed cache files; only its diagnosed process was stopped. Cache files were preserved. First fresh attempt caught an incorrectly typed new test fixture, corrected before the final pass. No quota/cache resets or limit bypasses.

Actual Mac QA source546f: scope opens as a two-column popover with both Bible and Other writings visible, long names wrapping, selected LXX clear. Bible, All Texts and single-LXX actions update selected states/footer and tag results; final LXX restored. Normal six-result query has no row ellipses; right-click John3:16 exposes Open, New Tab, Copy Verse/Reference, Share, Note and Highlight. Restored Alias tab and quit owned QA copy. Original notes were not edited.

Owner Mac, signed-device and Simulator builds PASS at546f; all3 strict/deep signatures, Dev identities and no-cloud groups PASS. Signing configuration unchanged. Exact receipt `build/apple/qa-evidence/20261130/owner-ready-artifacts.json`, runner `/private/tmp/berean-search-notes-owner-builds-20261130.py`, result matching.json. Invalid-scope recovery UI, Notes failed-save/version retry injection and table deletion Undo remain unverified. Do not infer those from package tests or compilation.

Earlier actual phone fixture formatting: rich heading/bold/highlight/table/Hebrew/Greek/code displays after native input, table wraps; Hebrew cell selection verified. AX value injection bypasses normal input styling and is not evidence of a normal-paste defect. DeviceHub omits accessory table/Undo buttons from AX and rejects coordinate/scroll operations; no toolbar interaction acceptance claimed. Fixture `6282971d-70a9-4e21-8ddd-624d011a60cf`, QA Mobile Formatting20261130; ledger `/private/tmp/berean-mobile-notes-fixture-20261130.json`. Original two note hashes unchanged. Fixture retained solely in synthetic E666 device; Home/keyboard captureOFF before lifecycle termination. Clean only this owned fixture via recoverable Trash when no longer needed.

## Continuation and guards

Partial saved-scope work was preserved when the assigned helper hit a usage limit; parent reviewed/completed it without reset/replacement bypass. CC13 still needs real invalid/history/cold-launch UI; CC15 still needs menu/RTL/Undo and failed-write retry. Keep prepared Claude packets in AI-WORK-QUEUE updated; they are not externally dispatched. Every AI must continuously update HANDOFF's current checkpoint and CURRENT-STATE together, not just append historical logs.

No production library, sync/schema/corpus, signing/provisioning or physical phone installation. Preserve owner Signing.xcconfig, Dev IDs and no cloud groups. Push github only; PR24 stays draft and guarded merge stack remains owner-only.

## Actual iPhone acceptance at546f

Dedicated E666 installed from a temporary copy. Scope opens with one heading, Done/Reset, native Texts/Books/Chapter switch, readable single-column text rows and a quiet selected tint/check. All Bible/Other entries present. Other Writings selects16, All Texts preserves Genesis book restriction, individual KJVA restores1text. Done returns to H7225/KJVA/Genesis with the same3results. Result ellipses absent; actual long press Genesis1:1 exposes Open, New Tab, Copy Verse/Reference, Share, Note and Highlight. Dismiss restores result list. Finished portrait/Home/CaptureKeyboardOFF; no physical device selected. Wider large-type/VoiceOver and Chapter-grid acceptance remains open.

## Publication and final integrity checkpoint

Published1a6634f0 to github/native/reader-notes; PR24 verified OPEN/draft/base native/m6-navigation. Exact hosted46507923200 running, watcher5310/log `/private/tmp/berean-search-notes-hosted-watch-20261130.log`; do not substitute older green runs. Documentation successors are source-identical to ready546f but have their own hosted checks. Owner checkout fast-forwarded and receipt copied; strict/deep signatures and executable hashes reverified after UI. Original3Mac content hashes and original2phone full-row hashes PASS; the initial dictionary serialization comparison was inconclusive, corrected to the original tuple-row serialization, which matches. Final read-only proof `/private/tmp/berean-search-notes-final-data-20261130.json`. Owned phone fixture retained for CC15. No failed-write/table/Undo acceptance claimed.

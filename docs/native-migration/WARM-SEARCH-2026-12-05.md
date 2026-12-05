# Warm Search tab returns — December 5

## Current work

Source abfc230d caches exact completed Scripture Search requests (8 keys / 40,000 total rows) and Lexicon browse requests (32 keys), including empty results. Keys include applicable query, scope, match mode, books/chapter, replacer/rules and tag readiness/revision; Lexicon includes language. Caches are process-local and bounded. Viewport/history remains owned per tab; no schema or sync data added. Scripture field derives initial text from persisted state instead of mounting empty first. Lexicon seeds initial response/viewport before first body and bypasses the typing delay for exact warm results.

All3 owner builds and strict signatures PASS for abfc230d. Evidence: /private/tmp/berean-warm-search-owner-builds-20261204.json and durable owner-ready receipt under build/apple/qa-evidence/20261204. Not yet UI accepted. Full Lexicon entry reload and Notes Home remount remain separate open performance gaps, not fixed by browse-result caching.

## Guard review

Follow-up dirty source removes unscoped Scripture Search loading state: only exact current completion/readiness may determine pending/results/scroll identity. Lexicon delayed work checks both local context and live model query/language before persisting/publishing, and stale result activation uses the same lease. This addresses a history update arriving before SwiftUI field hydration. Local typing still installs its new live request normally. Review same-query history restoration and latest request hydration before acceptance.

## Verification and safety

Frontend Swift parse and git diff check PASS. Final guarded all3 build and actual Mac/iPhone nonempty-search warm-return matrix pending. Use existing isolated Mac codex-navigation-20261128 and E6665EB1-F041-41F6-9339-15E91A8E310B synthetic phone only. Restore existing tabs/query/language/scroll and verify original notes against durable baseline. No owner production library or physical phone installation.

Prior published8074523c exact47424574223 completed SUCCESS for legacy and native jobs; hosted Mac app build skipped existing Xcode gate. Approval review on December4 failed due usage availability and did not execute; December5 elapsed retry succeeded without reset or bypass. Do not restart terminal CI.

## Final guard build

Source1e37cf72 all3 owner Mac/device/Simulator builds and deep strict signatures PASS, runner26048 terminal0. Queued local Lexicon starts also reject an explicit same-tab request whose nonce has not hydrated yet; asynchronous acceptance remains query/language based so same-query history still completes. Actual warm-return matrix remains pending while the newly reported iPhone scroll bug takes priority. No broad instant-tab acceptance claimed.

## Actual final6bd Mac acceptance

Nonempty Scripture Search `only begotten Son` retained6results/query across Notes, full Lexicon and Reader round trips with no progress indicator at observation points. This does not establish zero-frame timing. Lexicon browse `love`/All scrolled0.55 returns from Notes at0.5501485884101041 (pixel quantization); Greek scope opens at its own0 and switching backAll restores0.5501485884101041. Empty query result `zzzzqax` survives warm Notes return as No Results, and restoring `love` immediately restores its saved scope position. Back restores original H7225 entry; Alias active and isolated Mac app quit. Actual phone H7225Search/KJVA/Genesis3results survives two reader round trips at6bd. Rapid external-query/IME/history-before-hydration remains open; functional accepted paths do not prove all races or full app instant transitions.

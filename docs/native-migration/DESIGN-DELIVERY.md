# Approved design implementation

December 26 · CC73. The owner explicitly approved all four groups in the [review](DESIGN-REVIEW-2026-12-26.md). The review is the rationale. Use this log for implementation status, and the [coverage inventory](DESIGN-SURFACES.md) to separate code from observed behavior. Always read the current [handoff](HANDOFF.md) first. The product remains voice-only for AI and PDF expansion is deferred. No production library or sync changes. Keep every draft safe. Never merge or force push.

## Acceptance goals

1. **Reading and return.** Same-tab visits by default. Preserve meaningful source title, edition, result position, range, inspector, draft and caret. Explicitly creating, pairing, switching and holding documents remain separate actions. Do not silently prune tabs.
2. **Mac study.** Expose reading, following study tools, comparison and writing beside a source. Keep advanced layouts and keyboard commands. Give Presenter an independent, predictable audience viewport with operator controls.
3. **Phone study.** A reachable contextual row with Go in the middle, source-aware study sheet, meaningful dense tabs, legible reading edges, anchored gestures and keyboard-safe controls.
4. **Research tools.** Precise match emphasis, visible query mode, simpler scope, source-aware word study and Compare, easier continuation in Notes, linked local tools and useful settings.

## Starting state

56bb3798 clean. Draft PR 24 still based on native/m6-navigation. Signed source eaf1a17a. QA only on the dedicated 904F2193 simulator or a named Mac QA profile. The owner's own development process is separate and must remain untouched. Record fresh test evidence and limitations per group. Do not infer acceptance from an earlier check.

## Delivery and device discovery

The owner requested installing the native Mac app alongside the original and more reliable iPhone discovery before further design work. ea1d267d added a signed staging and swap installer for the exact native identity. Installed eaf1a17a in Applications and verified separate production and development identifiers, signature and a repeated no-op. Original app unchanged. f4f73211 replaces a fragile table match with structured device checks, bounded retry and explicit target revalidation. Live Xcode listed a physical paired phone as available on the network while the CoreDevice tunnel was disconnected. The new --check found it twice, including in ~/Berean-native. Ten offline cases passed. No device installation, provisioning or launch. Future builds must refresh Applications too.

## CC73a First integrated checkpoint

- eadce6fa. The main Presenter controls expose Hold, Blank, independent page steps, mirror selection, pinning and text size. A note is private until its saved copy is explicitly shown. Shared notes belong to the workspace, tab, visit and note. Standalone checks passed on snapshot privacy, viewport isolation, clamping, invalid geometry and 1,204 final-scroll samples. Physical displays still need verification.
- 891ca904 and 7d445f9d. Search separates prefix and whole-word matching, honors smart quotes and offers per-edition counts, grouped Jump and testament shortcuts. The bundled-data harness checked 16,937 rows in 19 queries across KJVA and LXX, including all available testaments. Reproduce with python3 scripts/native/scripture-match-display/check.py.
- 32b50f11. Continue Writing, recent and pinned notes no longer repeat rows. New Sticky, Today and folder exits are available from the browser. The isolated index checked 100,000 notes, 500 folders and 1,000 pins. One fresh run built the index in 17 ms on this Mac. This measures the index alone.
- 4b1582bb. Nine tests in TabNavigationTests passed including jumping up to 64 levels and atomic rejection of impossible distances.
- All three products built and passed signature checks at 32b50f11. The running Applications copy stopped the updater safely. Changes pushed to draft PR 24 through 4b1582bb.

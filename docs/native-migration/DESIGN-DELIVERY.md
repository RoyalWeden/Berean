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

## CC73b Reading, writing and comparison

- 882c820b, 56769cdc and 87c2ba66. Editor anchors retain a bounded digest and selection, no note bodies. Added shortcut search and realistic theme previews. Large iPhone tab collections start in list view with active-document excerpts. Mac Settings UI tested including ⌘T, Word Replacer and canceling a theme preview.
- 74ccaccd. Both native apps follow ordinary links in the current tab. Explicit new, switch and split actions remain distinct. The first run of scripts/native/study-navigation/RouteCheck.swift found stale lexicon query state on Back and Forward. After fixing it, 132 ordered routes with 832 assertions passed on each platform. On Mac, exercised ⌘L from Compare, G3056, Search Scripture, Matthew 5:32, Back and a ten-visit history jump to faith followed by Forward to a quoted search. The count stayed at two tabs. Confirmed the phone note return control clears John 1:1. Test-only launch hooks were removed.
- 50ec320b. The Mac updater checks the destination and running process again after staging. Six tests passed with temporary copies, including late launch and rollback.
- 9a2d5af9 and 0ee0b8e5. Read, Study, Compare and More Layouts retain all presets. An inspector can hold its source or open it beside the reader. The Mac writing pane follows note links and uses native editor insertion. Independent runners in scripts/native/study-inspector and scripts/native/note-writing checked 1,292 layout round trips, stale selection guards, source hold/resume, Unicode insertion and draft safeguards. Live focus, undo and compact layout need verification.
- e37bdbac. Comparison offers available companions only, preserves saved pairings and uses exact mappings. Ran scripts/native/compare-editions/check.py against 4,964 installed verse placements. In the simulator, tapped Psalm 3:7 LXX text and the 8 number. One selection with the new contextual row stayed in place, Go stayed centered and Study showed both verses. Cross Refs showed counts 32 and 29 with both lists closed. Next fix the empty initial sheet. Both integrated local builds passed. No physical device install.

## CC73c · Matched words, study recovery and measured navigation

- 7d75f143. Destination loss in Xcode now rechecks the same iPhone once. The signed bundle identifier and entitlements must match before installation. Apple's entitlement output needs XML explicitly. Verified on real products, an isolated upgrade from eaf1a17a to e37bdbac and a repeated no-op. Six temporary Mac tests and 33 iPhone discovery and CLI cases passed. No physical install.
- Live Mac, three synthetic tabs. ⌘L opened Creation and the Word in place. Write with Sources followed Genesis 1:1, held it while selecting G3056, then resumed on λόγος. Insert Reference kept the selected word Compare. ⌘Z restored the exact text and selection. Insert Word Block and undo also worked. The table and links rendered in dark mode.
- 0d16ad45 and 1ffacae4. iOS simulator selected LXX Psalm 3:7 by tapping the body, then 8 by number. The first two cross references opened as Psalms 10:12 and 12:5. See All 32 exposed the list and a section tap collapsed it. Lexicon and Back retained that choice. KJV and LXX kept both selected verses. G4982 opened σώζω. 12,654 reflow and 5,632 disclosure checks passed. The earlier geometry check missed the first cold toggle in a real simulator. See [reading stress](READER-STRESS-2026-12-26.md).
- The keyed runner inspected 39,065 rows. H7225 has 51 instances across 49 verses and nine forms. The untranslated H853 particle and four ambiguous G3588 rows received no guessed highlights. Rechecked 1,292 layout combinations, stale links, writing safeguards and 4,964 edition placements.
- 74b0cf1d and 39484033. Generic workspace names now have recognisable content, with reversible duplicate review and a final state check. Memory cleanup protects the focused and resumable note positions. Both apps completed 87 consecutive navigations and a new branch with the same tab ID and count. [Measurements and limits](READER-STRESS-2026-12-26.md).
- GitHub run 51945380996 completed successfully for e37bdbac, including the simulator conformance step. Later changes require their own run.

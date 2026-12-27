# Reading UX — December 3, 2026

## Current work

Owner resumed after earlier pause windows. The December 1 deadline is historical, superseded by resumed instructions. Broad migration stays ACTIVE. No resets or replacement workers to bypass usage limits; earlier partial agent work was preserved and integrated directly.

Source cbf70c8f implements:
- iPhone floating controls remain reachable during scrolling. Removed scroll-direction chrome mutations that repeatedly changed dock clearance. New selection clearance preserves the existing offset before the targeted reveal, rather than first snapping an end-aligned page.
- Strong’s toolbar button requires actual tagged tokens in a displayed chapter. Compare checks all displayed editions; immutable prepared-chapter metadata is shared with the reader cache. The user’s Strong’s preference survives untagged chapters.
- Mac Presenter applies a scroll command only when its effective target changes; repeated geometry preferences no longer reissue identical commands.
- Inspector transaction suppression includes visibility as well as tab identity, covering deferred state changes on tab switches.
- Lexicon content receives a finite viewport width so long definitions wrap inside narrow panels.
- Advanced Search starts with Bible texts visible and other writings behind one whole-row disclosure. Searching reveals matching writings directly; existing selected writings start expanded.

## Verification and boundaries

Owner checkout fast-forwarded cleanly from ee9341c5 to cbf70c8f. Sequential Mac / signed-device / Simulator build runner started: /private/tmp/berean-reading-ux-owner-builds-20261203.py; receipt and individual logs use the same prefix. Build results pending. No physical device installation or production library access.

No runtime acceptance yet for this batch. Specifically test phone selection near chapter end, long chapter titles, compact tap targets, tagged/untagged and mixed Compare chapters, narrow definition wrapping, inspector tab transitions and Presenter manual/source scrolling.

Previous Compare source ee9341c5 compiled on all three owner targets. The clip-to-pane change and aac7945d row-layout crop fingerprint still need actual cold-launch acceptance; do not infer success from compilation. Actual picked-range and Back/Forward checks passed on Mac and iPhone at 573d7570, within the detailed Search/Notes evidence scope.

Published a2872749 hosted run 46508287752 FAILED: 2 of 5802 legacy tests failed in iosTextInput.test.tsx; native job cancelled. The same file passes 9/9 locally, which does not establish that hosted failure is resolved. No newer source has hosted acceptance yet.

## Ordered remaining work

1. Finish builds, test isolated native UI, record results and prepare owner-ready receipts in both checkouts.
2. Short-chapter overscroll: reproduce both edges on Mac and iPhone; current intent model supports both edges but native event/elastic behavior remains unverified.
3. Presenter: source viewport outline and expanded minimal controls/chapter label; compare original implementation before choosing geometry and control grouping.
4. Reproduce odd passage-picker chapter labels before altering reference/corpus numbering.
5. Complete Compare cold crop, clipped selection and chapter-only picker history acceptance.
6. Continue rich Notes/table/RTL/Undo and exact-head hosted failure investigation from queue.

Successors must update HANDOFF’s top current checkpoint and CURRENT-STATE together after substantial changes, plus focused evidence here. Append-only history does not replace current notes. Preserve signing, corpora, production data, sync identities and review guards. Build both platforms in /Users/roywe/Berean-native before handover; end with simple owner launch/install commands.

## Later implementation and actual checks

App source a5343764 (cbf70 base + 0978e533/68201cb8/935cb941/a5343764) adds a single floating chapter capsule and compact Mac audience controls: temporary blank output, selection mirroring and full screen alongside existing scale/Pause. Blank output keeps the underlying viewport mounted, so paused scroll survives hide/show. Options glass is applied to the Menu itself for a full 36pt target.

Actual Mac QA at cbf70: John3 Strong’s button present, untagged Letter1/Baruch6 Compare absent; G2316 derivation/link wraps within the narrow inspector; text catalog collapses16other writings and direct search finds Apocalypse of Elijah without expanding. Presenter manual scroll progresses0.40046→0.51404→0.62762 without an identical-follow snap. This proves retention, not physical trackpad frame-rate quality.

Actual Mac Presenter controls at68201cb8: Pause→Hide→Show retains scroll0.3917109458; one John3 floating label; selection mirror toggles highlight and is restored. Menu was visually missing the neighboring glass shape, corrected at a5343764; final visual confirmation of this last cosmetic change remains open. Full-screen menu exposed but transition not exercised.

Actual phone cbf70: cold launch retains late Compare range71–73 instead of reverting to chapter opening; toggling73off/on reveals endpoint and clips the selected range at the actual pane/header boundary. Exact intra-verse crop equality across a controlled second cold launch remains unverified. Normal Genesis10 exposes Strong’s/passage/previous/next/Compare/flip controls; selection clears correctly. DeviceHub proxy omits the UITextView and coordinate actions did not reliably reach it, so normal-reader bottom selection jump and physical scroll smoothness are NOT accepted. SearchH7225/KJVA/Genesis3results restored; Home, portrait, CaptureKeyboardOFF.

Original phone2note full rows match their baseline with the baseline serializer (ensure_ascii=False, compact separators, orderedid). Initial hash mismatch was serialization only; original Mac3note content hashes match too. Proof /private/tmp/berean-reading-ux-data-20261203.json. Existing owned phone rich note retained; no original note edits.

ChapterPullIntent harness passes existing fresh-edge, coincident-short-edge, jitter, threshold/retraction/cancellation/single-commit cases. No gesture logic change or physical short-page acceptance claimed.

All3 a534 builds exited0, but initial final Simulator signature failed because Metadata.appintents/{extract.actionsdata,nlu/nlu.lzfse} changed. Preserved invalid generated bundle at /private/tmp/BereanIOS-invalid-seal-20261203.app and recreated it through Xcode; final runner /private/tmp/berean-reading-ux-sealed-owner-builds-20261203.py, session35491, pending final signature outcome. Prior cbf70/682/935all3builds/signaturesPASS. Do not erase this failed verification or call it product/data damage.

Final a534 actual Mac visual check confirms the options button now has the same circular glass backing as eye/Pause; one chapter label and selection highlight are visible. QA restored Alias and quit. Fullscreen remains menu-presence-only acceptance.

Incremental build diagnosis: existing Simulator/device products alternately failed seals after their AppIntents extraction/training reran without a corresponding CodeSign command. Recreating only one product left the other stale. Both original generated products preserved together under /private/tmp/BereanIOS-{device,sim}-before-fresh-pair-20261203.app; fresh-pair runner69573 rebuilds both before strict checks. No manual resigning, signing/provisioning edits, data cleanup or cache reset.

## Final owner-ready verification

Fresh-pair runner69573 terminal0: all three builds and strict/deep signatures PASS at a5343764. Final receipt /private/tmp/berean-reading-ux-fresh-pair-owner-builds-20261203.json, source/binary hashes/Dev IDs/no cloud groups in build/apple/qa-evidence/20261203/owner-ready-artifacts.json. Signing.xcconfig SHA remains a3d547c3821b3d164f2685c45a4e0902189a74f9cff0ff11d92b209d3e40225b. Owner apps ready under /Users/roywe/Berean-native/build/apple/DerivedData/Build/Products. Physical phone not installed. Simulator installed cbf70c8f; later iPhone code difference only removes unused constant and compact all-text catalog initial state. Remaining phone checks remain explicit, not inferred from ready builds.

Next tasks: accurate measured Presenter audience outline and original laser/sidebar/output parity; actual short-page/momentum and phone normal-reader selection; passage-picker odd-label reproduction; controlled Compare crop cold equality and picker chapter-only history; broad Notes/Undo/RTL/VoiceOver queue. Keep this list and the two current checkpoints updated continuously.

Final Mac-only764b74cd prevents the loading spinner from appearing while output is hidden. Owner Mac rebuild77364 exited0, /private/tmp/berean-presenter-blank-final-mac-20261203.log; phone inputs unchanged from verifieda534. Strict signatures/hash receipt rechecked separately after this change.

Device helper now validates strict signatures before installing, preserves an invalid generated product and asks Xcode to rebuild it once, then revalidates identity/signature/cloud guards. No signing settings changed. zsh syntax and five isolated stub integration cases PASS (valid, stale→rebuild→valid, repeatedly invalid, wrong identity, cloud entitlements); proof /private/tmp/berean-device-helper-results-20261203.json and harness /private/tmp/berean-device-helper-check-20261203.py. Physical install was NOT run.

Published03c9c0a5 exact run47231417283: legacy Typecheck/lint/full tests/desktop build/launch/iPhone web build SUCCESS; Native Swift still running at this checkpoint. Earliera287failure remains historical, not silently erased. Any later source/documentation push needs its own hosted result.

Final764 Mac strict signature/binary hash and retaineda534 phone signatures/binary hashes all PASS, unchanged signing config. Both ignored ready receipts record per-platform source (Mac764, phonesa534) and helperd025. QA764 full-screen command was exercised in/out and returned to normal main window; the capture proxy did not clearly demonstrate full window geometry, so presentation geometry remains a manual acceptance item rather than a guaranteed full-screen layout claim. Alias restored/QA quit.

Final publication includes the Mac-only blank-loading guard, tested install-helper recovery and reconciled docs.03c9 hosted legacy job SUCCESS, native job remains in conformance after nine minutes (not failed/hung by evidence; live logs unavailable404). Final publication may supersede that run. Do not reset/restart jobs on elapsed time. Check newest exact head and record terminal result next turn; owner-ready ignored receipt contains the live run URL. All local build/signature evidence above remains platform/source scoped.

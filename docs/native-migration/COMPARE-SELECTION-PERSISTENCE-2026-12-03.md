# Compare selection persistence — December 3

## Verified implementation at74b069c5

Approval review recovered after its stated availability; the original blocked CI-log action was accepted, without reset or bypass. Core1ecc groundwork is now integrated by2c2a57f5/a7bde7a8/74b069c5. The first Mac build caught String versus JSString removal keys (exit65); corrected before the successful final builds, not dismissed as environmental.

Manual Compare selection uses separate **nativeCompareSelection**, only in TabFields.local. It leaves primary reader verse/range and legacy picker data unchanged. Version2 retains mapped chapter, Shift anchor and an explicit valid empty selection; verse0 remains real. Validation requires unique stable UUID, effective column origin/pin destination, selected chapter and an available nonempty chapter containing every saved verse. Explicit picker/source intent overrides manual intent, including byte-identical repeated picker choices. Primary selection changes invalidate manual intent even without history, normalizing absent/null. Explicit source jumps remove Compare-tagged legacy payloads while retaining plain reader disjoint ranges.

The complete local-write acknowledgment (passage, metadata, history and jump revisions) retains Shift/Presenter focus without issuing a scroll. Pin/reorder remaps both manual and legacy metadata by identity/effective origin. Retarget/removal retires old intent; Back owns prior state. Pending picker load/reveal validates stable identity and source jump revision. Warm selection must match the durable column and full verse set rather than silently intersecting away unavailable rows. No sync/schema/signing/data changes.

### Verification

- **494 package tests/120 suites PASS**, 155.006 seconds, terminal session65890. `/private/tmp/berean-compare-selection-full-tests-20261203.log`. Includes nine bookmark tests for v1 compatibility, mapped chapter, disjoint/anchor, verse0, empty intent, invalid data and local-only storage. Native reader taps/Shift/adjacency/reflow plus background/tooltip/chapter-pull/Presenter-coverage harnesses PASS; sessions52241/41527 terminal0.
- **All3 owner apps/builds/strict deep signatures PASS** at74b069c5, runner53097 terminal0, `/private/tmp/berean-compare-retention-owner-builds-20261203.json`. Mac/device/Simulator Dev identities, signing SHA and no-cloud groups unchanged. Root receipt `build/apple/qa-evidence/20261203/owner-ready-artifacts.json`; sync owner receipt before handoff. Physical phone not installed.
- **Actual Mac QA:** older picker KJVA Baruch6:10–11 → manual add12 → another tab → return → full quit/relaunch retains10–12. Deselect10/11/12 → full quit/relaunch retains empty with no action bar. Read-only DB confirms explicit empty v2, unchanged primary LXXLetter1 with no primary verse, retained old picker10–11 and manual field absent from sync. Selection10 → Pin → quit/relaunch retains10 → FollowMain retains10 → add11. Repeated original picker Baruch6:10–11 overrides manual10–12 even though old picker bytes match; read-only DB confirms manual field removed, v1 picker10–11 and primary unchanged. No new tabs.
- **Actual synthetic iPhone E666:** tap verse73 BODY deselects from71–73; Search tab round trip and cold relaunch retain71–72. Both numbers and body are in the grouped dashed/faint-fill region. Deselect72 and71 → cold relaunch remains empty/no Copy bar. Restore71–73, H7225Search/KJVA/Genesis3results, portrait/Home/CaptureKeyboardOFF. No physical phone install or normal TextKit momentum acceptance implied.
- Original Mac3 note contents/titles and original phone2 FULL rows unchanged. Phone hash `f60e87a64f9b63586d6eb4a9079e93d7d6d9facf71d76edef0d6dfcaf29a1969`; read-only evidence `/private/tmp/berean-compare-retention-data-20261203.json`. Counts include owned/recoverably trashed fixtures; never purge them.
- Published74b to existing draft PR24, base native/m6-navigation unchanged. Exact hosted **47281090428 running**; watcher59286, log `/private/tmp/berean-compare-retention-hosted-watch-20261203.log`. Prior7df both jobs SUCCESS is a baseline, not this source's CI.

### Remaining and newly observed boundaries

Pinning changes aligned to independent layout; after cold launch both panes were at top1 though selected10 persisted. Do not claim viewport parity from selection retention. Investigation queued separately. Small warm/cold scroll-fraction differences also remain; exact pixel/intra-verse restoration not accepted. Actual Shift across cold launch, mapped Jonah/Malachi selections, duplicate-column reorder under a pending picker, retarget/remove/Back and damaged/unavailable rows still need full runtime matrix despite source guards/pure tests. Physical iPhone momentum/short-chapter pulls/VoiceOver/composed input and wider Presenter resize/external-display acceptance remain open. No claim all original features are complete.

## Pin-layout follow-up e20ab7bc / e1d9ccad

The reproduced cold pane-top reset is fixed by staging a complete independent active visit immediately after the pin mutation clears the old context. Stable column keys and actual independent destination rows authorize the transferred anchors; incomplete/moved origins or pending source jumps retain normal fallback. This does not turn every restore into a user bookmark or add history. AppModel.stageIndependentCompareVisit uses the existing bounded local viewport cache and save path. Explicit precision is retained when the prior independent visit is compatible; aligned-to-independent transfer remains semantic verse precision.

Actual Mac e20: aligned top verse10 → Pin KJVA → quit/relaunch without manually scrolling either new pane. Screenshot shows **verse10 at the top of BOTH panes**, KJVA10–11 grouped selection retained; independent scrollbar fractions both0.1515643105446118. Prior74b same transition reopened at0/top1. FollowMain and Alias active restored. Final e1 narrows row validation to actual independentRows and permits already-resolved jump requests; final all3 builds/signatures PASS, runner49165 terminal0 (`/private/tmp/berean-compare-final-owner-builds-20261203.json`). Actual final e1 pin→cold launch repeated PASS: both panes visually top verse10, scroll fractions0.151845832365916, KJVA10–11 selected. FollowMain and Alias active restored. No final-e1 phone UI claim; phone selection matrix is exact74b source. Root owner-ready receipt now names e1. Physical installation remains owner-run.

## Historical preparatory findings

Current apps verified793f5644 remain unchanged. Root preparatory core commit1ecc2bdf adds CompareVerseSelectionBookmark and five Swift Testing methods, but it is NOT wired into CompareView and does NOT fix the runtime persistence gap yet. Treat this as tested format groundwork, not shipped behavior.

- CompareView.selectComparisonVerse toggles ReaderVerseSelection then calls rememberComparisonSelection. That writes only AppModel.compareSelections, an in-memory cache. The previous picker record in nativeSelectedVerses remains unchanged.
- Cold restore has no memory cache and seedComparisonSelection restores that older picker record. Last-item manual deselection has the same stale-record issue; explicit Clear removes nativeSelectedVerses and primary verse/endVerse/endChapter.
- Normal ScriptureView.persistLocalSelection already writes device-local selection data and guards its own local write. Compare's incoming CompareReaderSelectionIntent observer currently treats any metadata change as a new arrival and clears Presenter focus; a manual-save implementation needs an exact local-intent acknowledgment.
- Legacy selectedVersesByTab is in memory and is absent from persist.partialize. Native normal-reader persistence and existing Compare history/cache decisions are already deliberate improvements. Restart retention was explicitly open in DECISIONS; do not claim it was already supported.
- Aligned Compare can include real rows from a chapter different from the column's start (Jonah/Malachi mapping branches in load). Store both locations; never reuse the primary reader's verse or force a mapped selection onto the column's origin chapter.
- TabFields lists nativeSelectedVerses as local. Do not add schema/sync fields or mutate corpora/column identities to implement this.

## Core format implemented at1ecc2bdf

CompareVerseSelectionBookmark keeps stable UUID/column origin/pin state separate from selectedChapter/focus/strict unique verse set. It emits the existing version1 shape when chapters match; version2 adds selectionChapter only for mapped chapters. Decoding rejects unknown/fractional versions, damaged IDs/location keys, inconsistent passage, fractional/duplicate/oversized/negative/nonfinite verse data, and focus outside the selected set. Actual installed-row availability and unique current column identity still MUST be checked by the app before restoration. Empty selection must remove the saved record, not invent a range.

No version2 data has been written by this work: app code is not connected to this type. Old clients need no schema migration and continue to read existing state.

## Verification and failures

Standard swift test with existing explicit scratch failed before tests: initial protected user module-cache path, then after configuring workspace-local cache/config/security paths, nested SwiftPM manifest sandbox_apply was denied. Both sessions51116/37842 are terminal1. No disable-sandbox flag, reset or protected-path workaround was used. Full SwiftPM/package/app acceptance remains NOT RUN.

A permitted standalone compiler check built the ACTUAL BereanCore sources and ACTUAL ReaderViewport/CompareViewport/new selection sources into workspace-local modules, using an explicit local module cache. First compile caught an invalid JSObject dictionary initializer; corrected to normal JSObject subscript construction before success. Executed the five test methods using the same test source with Testing assertions changed to preconditions and imports redirected to the standalone module. All cases PASS; this checks pure codec logic, not package integration or app behavior. Harness /private/tmp/berean-compare-selection-standalone-20261203.swift, result /private/tmp/berean-compare-selection-standalone-result-20261203.log, modules build/apple/compare-selection-check. SwiftPM failure logs /private/tmp/berean-compare-selection-codec{,-local-cache}-20261203.log.

## Ordered integration packet (requires host build/UI access)

1. Read current CompareView selection/arrival/history code and AppModel.update before editing. Keep stable scope, loaded-passage/current-tab/actual-column guards.
2. Replace the duplicated picker encoder and seed decoder with the validated type. Read existing version1 fixtures unchanged; support mapped version2 with selectionRows(in:column,chapter:selectedChapter), strict installed-row subset and exactly one matching UUID/origin/destination.
3. Save current manual selection via app.update(recordHistory:false), without changing primary edition/book/chapter or issuing a jump. Clear stale saved intent when the last item is deselected; preserve Clear's semantics. Do not translate an LXX verse into the primary KJVA field.
4. Acknowledge exactly the local CompareReaderSelectionIntent written, including history revision and raw saved metadata, so the incoming-intent observer does not reset manual focus/Shift anchor/Presenter focus or reveal again. External explicit picks and Back/Forward must still override.
5. Retain current memory selection snapshot after the write, with updated saved-reader intent. Audit setColumns/preserveReadingPositions/remapping, pin/change-column and collapse-to-reader code for version2 and stable UUID handling.
6. Test contiguous/disjoint selection, deselect-last/Clear, picker→manual→warm return→cold restart, repeated picks, Back/Forward, mapped chapters/prologues/missing rows, duplicate editions/reorder/pin and removal/collapse. Check scroll stays put during persistence and Presenter keeps the current user focus.
7. Full package tests + all3app builds/signatures + actual Mac/phone interactions before promoting beyond verified793. Update HANDOFF/CURRENT, parity/changelog/queue continuously. Reconcile publishing and owner-handoff copy only once approval review works; never bypass its usage-limit failure.

## Approval boundary

Same approval-service blocker as the previous turn: external publish and writes in owner checkout require review that is currently unavailable. No denied action was retried via another tool. Workspace-local inspection/compilation/tests above are unaffected work. Owner app source/builds remain793, owner docs/receipt older; current root handoff is authoritative. Broad migration remains ACTIVE and incomplete.

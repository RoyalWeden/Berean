# Compare selection persistence — December 3

## Current integration checkpoint (after 9:56 PM Pacific)

Approval review recovered after its stated availability; the original blocked CI-log action was accepted, without reset or bypass. Normal SwiftPM now runs: nine CompareVerseSelectionTests PASS. Last verified owner app793f5644 remains the runtime baseline until new builds/UI pass.

The original shared nativeSelectedVerses integration plan below is superseded: manual Compare selection uses separate **nativeCompareSelection**, added only to TabFields.local. It does not alter primary reader verse/range, legacy picker payload, sync or schema. Version2 additionally stores an independent Shift anchor and an explicit valid empty-selection tombstone; verse0 remains a real selectable verse. Validation still requires exact stable UUID, column origin/pin destination, selected chapter and an actually available nonempty chapter. Explicit picker/source intent overrides manual intent, including byte-identical repeated picker choices. Primary selection changes invalidate manual intent regardless of history-recording mode, normalizing absent/null. Explicit source jumps remove Compare-tagged legacy payloads while preserving plain reader disjoint selections.

CompareView integration acknowledges its complete local write once (passage, metadata, history and jump revisions) to retain Shift/Presenter focus without scroll/reveal. Pin/reorder remaps metadata by stable identity and effective origin; unavailable/damaged saved selection cannot silently intersect away verses. Pending picker loads validate stable identity and source jump revision. No app compilation or actual warm/cold UI acceptance is claimed yet. Next: all package/regression checks, all3 owner builds/signatures, isolated Mac and synthetic-phone retention/empty/picker/Shift/column matrix, then owner-ready receipts/docs and exact-source hosted CI.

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

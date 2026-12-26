# Notes departure and Compare additions — December 11

## In progress

`7ba42e16` guards explicit Notes Back, Open in Notes and in-app reference/video/wiki/Berean navigation when a loaded dirty draft cannot save. Previously those actions ignored saveNow() failure and unmounted the editor. Versions could retain a draft if their independent write succeeded, but that did not make the requested save successful. Unchanged and unloaded editors still leave. System dismissal, parent-owned Scripture note-sheet Back, tab-close and app lifecycle remain outside this bounded patch. No cache, schema or persistence format changes.

`f836570f` fixes Add Another Passage with a verse reference. Actual afda83e2 Mac QA entered Psalm119:2 to add a third column; the sheet dismissed but two columns remained. The async reference guard incorrectly required the new, unpersisted column's stable ID to exist in current columns. The fix captures the validated add intent and source visit/configuration, permits the unused slot under the four-column limit, and retains existing-column stable-ID validation. Delayed callbacks reject navigation changes, configuration changes, reused slots and superseded requests.

All3 owner builds/signatures passed for f836570f in session32225. Runtime checks pending. Existing install-ready artifacts must be refreshed with current Debug dylib hashes after acceptance. No physical install.

## Notes cache audit

Current Notes Home takes fresh SQLite snapshots and can observe committed writes before AppModel's asynchronously published notesRevision. That revision is not a sound cache key. The e-Sword importer writes imported_at after create events, folder deletion can mutate notes while emitting folder events, and savepoint release inside an outer transaction is not a commit proof. CC28 stays a design/audit task; no speculative cache added. A future bounded cache needs synchronous transaction-aware same-connection invalidation plus external-connection commit detection and measured benefit. Preserve strict failed-read/Retry behavior and typing/search-seed ownership.

## Actual f836570f Mac acceptance

Add Another Passage with Psalm119:2 produced a third KJV column, then Psalm119:100 produced a fourth and selected verse100 in that column. Duplicate editions remained separate. Presenter exposed four independent audience areas/headings, but the ordinary ~823x540 window hid later panes to the right because each had a minimum width. That is a confirmed all-visible layout gap, now addressed by the adaptive grid candidate; its runtime acceptance is pending.

Created owned note0c4ecfd0-0672-4d57-b0a5-7564059ab456 through New Note, title QA Save Departure20261211, committed body Committed baseline. A note-ID-specific BEFORE UPDATE title/content trigger rejected saves. Appending Unsaved retry draft. then Back displayed the save error and retained the editor and draft. Read-only SQLite confirmed committed content remained the baseline. After removing the trigger, Back saved the draft and returned to Notes. Reopening showed the retry text. The note was recoverably trashed through the app and its tab closed. No failure trigger remains. The owned four-column Compare tab is retained for final grid QA (11active tabs), regular production library untouched.

## Final 45a101aa acceptance

All3 owner builds/signatures passed in session91386. Adaptive grid and four existing Presenter geometry/follow groups passed. Actual Mac small Presenter showed four bordered panes in a2x2 grid, preserving source order and the fourth duplicate's distinct position near verse102. Native zoom expanded to one row; Window→Zoom returned to2x2 with the distinct positions retained. An attempt to reuse the old zoom index while expanded returned cannotClickOffscreenElement; current AX exposed the Window menu, whose Zoom restored the ordinary size. No app failure or reset.

Pause retained all panes while the first independent source scrollbar moved0.02257→0.07406. Resume and Show output showed the first audience near verse16 while other duplicate panes remained near3 and103. Hide removed all audience areas; Show restored four headings/scroll areas. Opening the main Study Panel changed the source to a true stacked view (one scroll area); its wheel input still yielded four audience areas. A separate dashed source coverage rectangle was visible in the active stacked section. Full four-outline simultaneous geometry, reorder/local handoff timing/VoiceOver/external-monitor acceptance remain open. All owned Compare tabs closed, restoring ten active originals; copy quit.

D50 installed45a101aa. Explicit New Tab→Psalm3:2 raised9→10, Compare opened two passages, Manage Translations→Add Another Passage→searchPsalm3:3 added a third KJV column and selected verse3. The count stayed10. Closing that owned tab restored9 and Alias. ContainerE04899F8-E62D-43F2-8FB5-20D47296DEC8; Home/portrait, simulator keyboard capture released (OFF). No physical install. iPhone dirty-save failure UI remains untested; the Notes code is shared and both apps build.

Read-only reliability-final-data.json: Mac all4 original note rows and35 pre-pass tab rows unchanged,10active tabs, one added recoverably trashed note and3closed test-tab rows. Phone original3notes and all recorded fields for9baseline tabs unchanged,9active, no new notes. Both quick_checkOK. The failed-save trigger was removed before retry and verified absent.

## Remaining picker callback lease

Independent source review identified a pre-parent callback interleaving, not runtime-reproduced: PassagePicker.openVerseHit awaits a chapter before invoking Compare. A canceled old picker can theoretically return just as a new add sheet reserves the same integer slot, before the child disappearance token invalidates it. Parent post-pick generation/configuration guards are delivered, but opening-specific sheet/popover UUIDs and guarded dismissal remain a follow-up. Preserve legitimate iPhone existing-column previews by advancing their visit lease intentionally. Do not call the entire stale-callback matrix accepted from the positive Add checks.

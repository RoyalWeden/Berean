# iPhone workspace save recovery — verified November27

App source **ad2f8ea2** (recovery6fce7552, modal32030dbc, final healthy-save guardad2). Later documentation commits do not alter binaries. [Historical work log](IOS-SAVE-RECOVERY-2026-11-27-WORKLOG.md), [canonical writer/lifecycle](WORKSPACE-WRITER-2026-11-27.md), [DX05 next gates](DX05-WINDOW-PARITY-EVIDENCE-2026-11-27.md).

## Behavior now used by the apps

WorkspaceSaveRecovery is transient, never serialized/synced. Failed saves keep one recovery episode through automatic attempts and alert dismissal. Explicit failed Retry advances its presentation; an older dismissal cannot erase a newer error. Success clears only the owned workspace error and preserves an unrelated library diagnosis. The current string-based ownership assumes distinct error text; future callers needing identical unrelated messages should use explicit error identity.

iPhone retries only a pending failure when the scene becomes active. One snapshotted root notice presenter provides Retry/Later and preserves unrelated notices; More→Retry Saving Workspace exists only while pending. Native presentation IDs, cancellation guards and a weak window-scoped public UIKit presentation probe prevent stale dismissal and wait for root/child sheets without destroying their choices or drafts. No normal idle polling. The normal healthy-save path skips redundant recovery-state notifications; no frame-rate claim.

The DEBUG Mac ten-second save test flag now also requires the native Dev bundle ID. GoTip is source-gated during onboarding/root modals after a fresh Simulator exposed it above Welcome, hiding Continue from AX. The new optional-tip guard compiles; an entirely fresh TipKit-eligible launch was not repeated after that cosmetic change. No datastore/usage/cache reset.

## Verification

- Focused14801 **30 tests/6 suites PASS**, /private/tmp/berean-workspace-recovery-focused-retry-20261127.log. Five new tests cover retained episodes, explicit retry/stale dismissal, own/unrelated error clearing and real migrated SQLite failure→dismiss→edit-latest→successful commit. Initial throwing assertion macro issue was corrected before the passing run.
- Full97317 **435 tests/104 suites PASS**,89.683s, /private/tmp/berean-ios-recovery-full-20261127.log. Package source is unchanged by later app-only modal/healthy-save guards.
- Final owner build37304 **Mac, Simulator and signed device PASS, exit0** atad2. Logs /private/tmp/berean-ios-recovery-final-{mac,simulator,device}-20261127.log. All3 strict signatures/native DevIDs/no iCloud or AppGroups PASS; Signing.xcconfig SHA256 unchanged a3d547c3821b3d164f2685c45a4e0902189a74f9cff0ff11d92b209d3e40225b. Ignored ios-recovery-final-artifacts-and-data.json records paths/data/IDs. No physical installation/launch/provisioning change.

## Real iPhone failure matrix

A fresh wholly synthetic **iPhone18Pro/iOS27.0** was created: **06168DE8-87CF-405A-BBD8-A739F216FA57**, name **Berean Recovery QA 20261127**.0notes/1starterworkspace+tab before testing. D0CC/E8B/physical applications were not installed, restarted or edited; DeviceHub host navigation selected this new device explicitly. Every injected trigger asserted the fresh device ID and0notes. No production data or sync.

| Scenario at32030dbc | Actual result |
| --- | --- |
| Go→voiceofjoy under named local-state failure | Pending Search2tabs/19results remained live; Retry/Later alert appeared. |
| Retry while failure active | Error re-presented with recovery available. |
| Later, then change query to voiceofgladness |11results/latest edits retained, no repeated interruption; More Retry remained accessible. |
| More Retry, then remove failure and alert Retry | Latestquery committed; alert/More Retry cleared. |
| Settings open→Home→warm foreground, failure still active | SamePID52551, Settings remained usable; Done released queued error. |
| ChildSearchOptions reverse-order change→Home; remove failure backgrounded→warm foreground | Sheet/reverse choice retained. Without editing, direct DB read showed bookOrderReverse committed; Done showed no stale error. |
| Fresh childSearchOptions failure, reset order, Done while still failing | Sheet retained choice; queued error arrived after dismissal. Retry saved explicit defaultbookOrder. |
| Tabs open→Home/warm foreground while failing | Tabs remained usable; select current tab released queued error; Retry recovered. |
| Cold launch54030 after all recoveries | Search voiceofgladness11/2tabs/defaultorder restored, no error. |

Every failed episode left exact saved sessions/tabs/local-state rows equal to its armed baseline. All exact named triggers removed. Final data has0notes/highlights/chats/tags, original generated tab ID retained plus ownedSearchd05df882-5f8f-47cc-99eb-1c5a0528153c. Selecting the default order stores an explicit bookOrder option; absence of that key is not required. Ignored ios-recovery-{manual,settings,options,child-dismiss,tabs}-*.json and ios-recovery-foreground-committed.json are the receipts.

Finalad2 installed/launch55304 smoke retained query11/2tabs with no stale alert or Retry command, thenHome. Final data/signature audit passed again. The synthetic Simulator is shut down after verification, data preserved; boot only its exact UDID to resume and requery the app container after any install. Do not substitute existing Simulators.

## Mac shared-code regression

Source320 copy build/apple/QA-Save-Recovery-Mac-20261127/BereanMac.app used existing owned profile codex-workspace-store-20261127 (0notes/2workspaces/2live tabs). Study/Search19→CmdQ with own named failure cancelled Quit and displayed the localized Library error. Exact trigger removed; OK→Quit retry succeeded; QAclosed. Original2Mac QA activeIDs retained. Owner Mac10461 and normal library untouched. Finalad2 app-only success guard leaves the tested failure branch unchanged, all3final builds/signatures pass.

## Remaining scope / resume

Physical-phone failure recovery, every system/child modal, simultaneous unrelated live notices and Mac only-Messages/Settings/no-study-window error presentation are not claimed fully verified. Unit tests cover unrelated error preservation. Mac late teardown/note draft ordering remains CC12. iOS cannot veto suspension or recover uncommitted memory after forced process termination while storage stays unavailable.

Next substantive work is DX05: shared library/service/revision/editor ownership, canonical topology mutations and shared save scheduling, then independent window navigation/focus/commands/Presenter source and generic panes. Do not instantiate a fresh DB/model snapshot per window. Consider measuring duplicate lifecycle snapshot cost while moving scheduling; no speculative performance cache or FPS claim. CC10 imports, CC12 note-draft Quit checks and CC13 Presenter reflow stay ready for Claude with explicit ownership coordination. Keep current checkpoints/queue continuously updated.

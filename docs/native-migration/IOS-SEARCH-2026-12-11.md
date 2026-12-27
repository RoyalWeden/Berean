# iPhone Find and current-tab search navigation — December 11

## Owner steering

Find should sit just above the keyboard on iPhone. Ordinary verse, Strong's, Go and search-result taps must change the current tab, not add one or switch to a matching existing tab. Only explicit New Tab actions add a tab. Reconsider advanced search as a sheet or another lightweight presentation, while preserving results and Back. This continues the December9 current-tab principle, not the older fresh-document-reader preference.

## Implemented candidate — e15b1a70

ScriptureView's iPhone Find moves to a bottom overlay that follows the keyboard-safe viewport. It stays glassy with44pt controls and does not reserve reading space. Verse-action controls temporarily yield that same surface while Find is open; selected verses and native inset clearance remain intact. macOS Find position is unchanged. All3 owner builds are running in session70051; runtime pending.

Routing audit confirms automatic iPhone intent is currentTab even when older callers pass legacy newTab:true; explicit NewTab still wins. Ordinary Search results and Strong's routes use that policy. A direct Go result section for other workspaces bypassed it by selecting a different workspace/tab; that redundant section is removed from ordinary iPhone Go, preserving explicit workspace management. Source review/runtime pending.

Compare picker opening leases are being integrated separately: every opening has a UUID and source visit/ordered IDs; stale result/dismiss callbacks cannot clear a newer same-slot picker; intentional iPhone chapter previews advance their owned visit. Final candidate and actual dismiss/reopen/preview acceptance pending.

## Advanced search presentation decision pending

Do not simply place the entire Search tab in a second modal while result navigation also replaces the active tab: that can leave an old sheet covering the destination or make Back lose its scroll/results. First verify one-tab Search→verse→Back at the clicked result and Search→Strong's→Back. Current-tab navigation preserves the main request. A sheet-style quick-search entry can then share query/options/result-state ownership without duplicating history or creating tabs. Keep full search filters legible, accessible and reachable at large text sizes. No full-search sheet delivered in this checkpoint yet.

80535f76 owns every Compare picker opening using a typed UUID/surface/source-visit/ordered-column lease. Callback, binding dismissal and disappearance validate the same opening; legitimate iPhone chapter previews update their own target/visit synchronously. Add Another Passage remains direct chapter commit, with no preview. Both SDK parses passed; the parent async verse-request checks are unchanged. 3b0da0da removes only the direct Go cross-workspace result section. Existing intent-matrix and7tab replacement/history tests passed from cached compiled package tests; no new package code. These are model-level proofs, not UI acceptance of every route.

## Scoped e15b1a70 runtime and follow-ups

On D50 owned host58e96e74-59fe-4dd2-bf10-53d3b1e23afe, explicit New Tab→Psalm119:176 raised9→10. Find appeared above the actual software keyboard with44pt match/close controls. Typing law showed23of25; Next gave24of25; Close restored verse actions. With a hardware keyboard and software keyboard hidden, the root dock overlapped Find;34cf6038 makes the dock yield to the active tab's Find visibility, without changing native inset clearance. Its all3 builds/signatures passed, final hardware fallback acceptance pending.

Software-keyboard test control: DeviceHub Device→Keyboard→Toggle Software Keyboard. Native menu Escape was captured into the Simulator while Capture Keyboard was ON, so use the menu's exposed secondary Cancel action before releasing Capture Keyboard. Capture was verified OFF before continuing; OS permissions unchanged. No need to disable macOS input or Accessibility access.

The same host's ordinary Go→H7225 (already open elsewhere) changed that owned host into Lexicon at10tabs; read-only search-owned-strongs.json and session_local_state active map verified its UUID, not just its title/count. Search Scripture→H7225 results→Genesis1:1→edgeBack returned to the results with10tabs throughout. Original records will be verified after cleanup. The owned host remains active in Search while final builds run.

For advanced search, retain full-height results/filters for now and add a visible native Back control with tab/visit ownership checks, rather than introducing a second modal owner over the same replaced tab. The iPhone title becomes Search because the query is already in its field. Desktop title stays unchanged.5060a159's initial platform-title placement was corrected before building in0f6e41e0; both SDK syntax checks passed. All3 final owner builds run in session20203. This is a navigation treatment; a full Search sheet is not claimed delivered.

## Final0f6e41e0 acceptance

All3 owner builds and strict signatures passed, session20203 terminal0. Final D50 tested Search→GoH7225 (matching an existing Lexicon tab)→Search Scripture: the native Back button appeared with titleSearch and returned to Lexicon at10tabs. Opening Genesis1:1 kept10. Find showed alone at the bottom with hardware/software keyboard hidden; no dock overlap. Device→Keyboard→Toggle Software Keyboard then put Find directly above the software keyboard. Close restored the dock and verse actions, keyboard hidden; Capture Keyboard stayedOFF throughout this final run.

Final Compare existing KJVGenesis1 picker: bookGenesis→chapter2 preview→verse3 committed KJVGenesis2selected3, retained LXXGenesis1 and10tabs. LXX picker→nested Texts→sameLXX returned to the still-open Go to sheet; Done dismissed. A fresh Add Another Passage→Genesis3:4 added a third column and selected4 without changing10tabs. Owned host58e96e74 closed;9originaltabs/Alias/Home/portrait restored. ContainerA1CAD2FF-6FA3-48C9-8512-FD8383BB48B9.

Final Mac copied0f6 QA: ownedPsalm3:2 Compare, cancel KJVpopover→openLXXpopover; native field+Return appliedPsalm4:3 LXX to only that column and selected3. An initial proxy click/type lost field focus and an ordinal row click did not establish a change; native setValue plus Return provided definitive commit acceptance. Add Another Passage sheet→Done→reopen→Psalm5:4 added a third column and selected4. Owned fixture closed,10active originals restored, copy quit. Deliberately delayed child callback injection, rapid A→B→A, max text/VoiceOver and real cross-workspace matched-passage fixture remain unverified.

Read-only search-phone-final-data.json: original3notes and recorded9tab fields unchanged,9active, quick_checkOK. search-mac-final-data.json: original4notes and35baseline tab rows unchanged,10active, quick_checkOK; prior owned retry note remains recoverably trashed. No physical install, no OS permissions/input configuration changed; Simulator captureOFF verified. Final signed artifacts remain in Berean-native with source-qualified receipt and Debug dylib hashes.

## Workspace checkpoint routing recheck — 4ac46438

Dedicated Simulator: one explicit New Tab → H7225 raised nine → ten. Search Scripture replaced that host; scope KJVA → Books → Apocrypha and Reset → All Texts worked. Tapping Genesis1:1 kept ten. Left-edge Back returned Search; its native Back returned H7225. Capture Keyboard OFF was verified after lookup typing and at cleanup. The owned host was recoverably closed at December12 resumption, restoring nine and QA Alias Blocks/Home. This pass rechecks the ordinary one-tab result/history route; it does not replace the prior Find keyboard acceptance or close the larger accessibility/race matrix.

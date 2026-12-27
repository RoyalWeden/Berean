# Compare Presenter motion and partial edition feedback

`495a9eb7` supersedes selected-only Compare Presenter. Every available passage has a labeled audience pane in source order and its own coverage outline in the main window. Stable IDs keep duplicate editions distinct. Aligned, independent and stacked panes derive their own fractions from rendered cells and immediate installed neighbors. Workspace, tab, owner, visit, layout, rendering, stable ID, destination and edition qualify the samples. Invalid geometry retains the last matching sample. Motion writes no bookmark or workspace state.

A picked verse retains explicit focus through programmatic placement until its source viewport moves under user input. Manual verse selection can focus its own Presenter pane while the source remains stationary. Pause and Hide retain all panes and their positions. The affected audience pane applies the latest valid request received during a local gesture when that gesture ends.

Partial edition matches now add a compact source-match count inside the existing floating action glass instead of opening app.userMessage. Many-to-one mappings count original matched source rows, not displayed destination records; zero matches still show status and Clear. The scope-qualified popover explains how to restore the exact original selection and closes with destination/selection invalidation. No extra reserved reader strip or dock.

The active selected verse determines the destination chapter across a split (`37d93957`). An untouched return still restores the prior selection and edition, including literal `kjv` on a saved tab (`f502fc69`). Each flip still displays and projects onto one chapter.

## Verification

The standalone Compare geometry and scope harness passed and is wired into native CI. It uses a test-only gate for the Observation macro and compiles the store and scope logic. macOS and iOS SDK parsing and the diff check passed. The full native package Release suite passed (509 tests in 123 suites), as did 21 focused projection tests. The first `dsymutil` build attempt failed with `OperationNotPermitted`. The retry with normal build permissions completed with status 0. Both logs are under ignored `qa-evidence/20261210`.

Owner builds for `bba9876a` and `37d93957` passed for Mac, signed iPhone and iPhone Simulator, with strict signature checks. All three owner builds for `f502fc69` also passed (session 37935 exited 0), with strict signatures, expected developer identities, no cloud or app-group entitlements, and an unchanged signing configuration SHA. All three post-UI binary hashes and strict signatures passed under normal trust, as recorded in the final `f502fc69` artifact receipt. A constrained signature check reported `CSSMERR_TP_NOT_TRUSTED`. The normal-permission rerun passed. Published through `f502fc69` on GitHub. PR 24 is open and draft against `native/m6-navigation`. Exact-head run 48660008395 was superseded and cancelled. Prior run 48606308124 passed native and legacy for `e57b96ae`. No physical install.

In isolated Mac QA on `bba9876a`, the Presenter followed small and large native wheel movement in aligned Psalm 119 and independent Compare. Two bounded traces completed with a maximum 17 ms sample gap, one native geometry cache hit and zero misses each. Their largest scroll deltas were 23 and 139. A stacked resize attempt triggered a content drag, which Escape canceled. Later attempts also failed to exercise a real window resize.

## Mac Compare layout and Pause/Resume acceptance

On isolated `f502fc69`, an owned Psalm 119 aligned Compare tab used KJV Psalm 119 and pinned LXX Psalm 118. Selecting LXX verse 2 switched the Presenter heading to Psalm 118 LXX. Pause held verse 2 and its highlight while a native main-window wheel input (0.4) moved the reader. Resume showed the current passage from verse 9 onward.

Adding two duplicate KJV Psalm 119 columns and opening the Study Panel produced a true stacked view with one accessibility scroll area. Selecting verse 2 in the first KJV pane and sending a native main-window wheel input (0.2) moved the Presenter to Psalm 119 verse 7 onward. The owned tab closed, restoring the isolated profile to 10 tabs, and the copied app quit. Regular owner app PID 76746 was untouched.

The `149ee785` Compare harness, all four Presenter coverage harness groups, Mac and iOS SDK parsing, and the diff check passed. The deferred-follow regression covers the latest request, no request, single consumption, pause/hide and a changed source column. All three owner builds, strict signatures and binary hashes passed on `149ee785`. An LXX near-end pick highlighted verse 175. Native source scrolling then showed verse 166 while preserving the selection of 175, and a local audience scroll held its position.

## Final Mac edition acceptance

In isolated Mac QA on `f502fc69`, KJV Psalm 116:13–14 mapped to LXX Psalm 115 stored verse 4 with no partial-match count. The untouched return restored exactly 13–14. Next, Cmd-L opened Psalm 116:9–10,13–15. Toggling verse 14 off and on made it active. The flip opened LXX Psalm 115 with stored verses 1, 4 and 6 selected and a four-of-five count. The three displayed records represented four source verses. The popover opened, and Escape dismissed it while preserving selection. The untouched return restored all five original verses.

## Final iPhone Simulator edition acceptance

The fixed Tabs toolbar New Tab opened Psalm 116:13–14 and raised the count from nine to ten. The flip opened LXX Psalm 115 stored verse 4 (displayed as 4–5), and the return restored exactly 13–14. Ordinary Go to Psalm 116:9–10,13–15 kept ten tabs. With verse 9 active, the flip opened LXX Psalm 114 with stored verse 9 selected and a one-of-five count. The count opened the popover. Dismissing it and flipping back restored all five source verses. Closing the owned tab restored nine tabs. The QA app returned to Alias and the Simulator to Home in portrait, with Capture Keyboard off. The D50 data container is `BB5CFFC2-B539-4D60-9125-EBC236AFD4AC`. Final phone read-only verification passed: all nine original active IDs, content, local state and pins are restored and all three note rows match. Only the two previously documented December 9 tab updated_at differences remain; SQLite quick_check passed. Evidence: ignored `build/apple/qa-evidence/20261210/final-phone-edition-data.json`.

## QA ownership and remaining checks

The copied Compare QA app (PID 86244) was launched with verified `--qa-library --qa-profile codex-notes-readfailure-20261205 --qa-presenter-follow`. The owned Psalm 119 Compare tab and the owned Psalm 116 edition tab were closed after their respective checks, each restoring the count to 10. Both copied apps quit. The read-only proof `final-mac-compare-edition-data.json` confirms the ten original tab rows and four note rows exactly match. SQLite quick_check passed and the test trigger was removed. The regular owner app (PID 76746) was left alone. An earlier UI binding to a stopped `727c7c44` QA copy started it without flags. The regular library lock blocked access and the copy was closed before editing. Launch the QA copy and verify its arguments before binding it. Preserve existing notes and tab rows during cleanup.

On the all-column build, test four simultaneous panes with duplicate editions in aligned, independent and true stacked source layouts. Verify outlines remain isolated after reorder, reflow and rapid visits, Pause/Hide/Resume across all panes, local audience scrolling with a source update during the gesture, real resize and zoom, VoiceOver, external displays and quiet persistence. The earlier selected-only stacked pass does not verify the all-column design.

Continue with VoiceOver and largest text size, zero-match notice actions, saved plain KJV runtime return, and the broader edition matrix in CC37. Check Clear and navigation dismissal with owned fixtures. The existing projection test exercises zero matches at the data layer.

Final standalone harness rerun passed on the final source. The first command could not write the default module cache; using the existing writable build cache succeeded. The post-UI constrained signature check lacked normal macOS trust access (`CSSMERR_TP_NOT_TRUSTED`); normal-permission strict verification of all three unchanged binaries passed. These are environment failures, not silently discarded product failures.

## Stationary selection and all-column follow-up

On isolated Mac `f4b13ca1`, Psalm 119 began unselected. Scrolling to the end and selecting verse 176 preserved offset 5070 and visible verse 154 crop 49.4 exactly. The owned tab closed, restoring 10 tabs, and the QA copy quit.

On iPhone Simulator `f4b13ca1`, verse 176 moved from y=605 to y=563 while its cached database offset stayed at 9766. The `8f7a4eed` layout change also left the native jump unresolved. A temporary DEBUG trace isolated the marker edit: native offset rose from 9650 to 9708 with neither arrival nor resize. The third diagnostic build preserved the transaction around the TextKit marker update. Verse 176 stayed at y=605, and native offset was 9650 after selection and subsequent layouts. `63abac50` carries the fix with those new diagnostics removed. Recheck the rendered position on the plain final artifact. A cached offset by itself missed the earlier displacement.

## Two-pane Mac Presenter acceptance

On isolated Mac `495a9eb7`, the owned Compare tab showed two bordered, labeled audience panes for KJV Psalm 119 and LXX Psalm 118. The source had two separate coverage outlines. In aligned layout, both followed the main-window scroll. Pause kept both positions through a source wheel input of 0.3, and Resume caught both up. After Sync was turned off, a 0.3 wheel input in the right source left the audience panes at distinct positions near verses 15 and 19. The owned tab closed, restoring 10 tabs, and the QA copy quit.

The Mac build, both SDK parses, Compare geometry and per-column scope tests, and four Presenter coverage harness groups passed. The complete four-pane, duplicate-edition, true stacked, Hide/Show and reorder matrix remains open for this design.

## Compare picker and Study Panel

`905d8f27` matches the normal reader’s navigation group and anchored popover on Mac and the 44-point controls and Go to presentation on iPhone. The title badge appears only for LXX. In the diagnostic iPhone app, opening the KJV Compare heading showed Go to. Searching Psalm 3:2 retargeted KJV to Psalm 3, selected verse 2, kept LXX Psalm 118 unchanged and kept the tab count at 10. The owned tab `44075eb0` closed, restoring nine tabs and Alias. The D50 diagnostic container was `D2868B0F-CDAB-4349-83BF-6436A7A47A6D`. The Simulator returned to Home in portrait with Capture Keyboard off. Reidentify the container after installing the final artifact.

`a53cd0c4` uses Title 3 for the Study Panel Strong’s number heading and Body for inline number links. SDK parsing passed. The Mac picker styling and Strong’s rendering still need a live visual check. All three plain `63abac50` owner builds and signatures passed in session 21424. The urgent crash fix `e66eda69` also passed all three builds and signatures. Its [separate report](CRASH-2026-12-11.md) records the Simulator smoke. Urgent triage interrupted Mac picker and Strong’s visual acceptance. Hosted run 48660714808 passed native and legacy on `c40e82e4`. Run 48714926464 on `149ee785` was in progress at the last check. Published through `e66eda69`. Exact-head hosted CI is pending.

### QA viewport difference after the tool refresh

The final `149ee785` read-only check retained all ten original Mac tab IDs and all four note rows, with quick_check OK. One original synthetic tab (`f90db054-e055-440a-ab71-0316ffeb8fde`) saved a different local John 3 viewport after the app reopened onto that tab: width 862→847, offset 581→565 and relative verse-13 crop 31.6→47.6. Its synced content and pin were unchanged. Do not claim all original local rows are byte-identical for this pass or rewrite the database to hide the difference. The owned Compare tab was closed.

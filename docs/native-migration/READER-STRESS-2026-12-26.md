# Long reading history and word study · December 26

## CC73c · Baseline through 39484033

Ran Debug on the isolated Mac study profile with 3 tabs and the dedicated iOS simulator with 25 tabs. A temporary test harness in the app navigated one real reader and sampled its actual native viewport. It checked the active tab ID, tab count and expected rendered passage on each transition. All data was synthetic except installed read-only texts. The running Applications copy, owner library and physical phone were left alone.

After selecting two lines at the end of LXX Psalm 3, toggle inline Strong’s codes on and off three times, scroll to the end, clear both selections, then open Genesis 1. Advance to Genesis 48 in the same tab, selecting verse 2 on alternating visits. Return 40 steps to Genesis 8 and branch to Genesis 50. Call the inactive-cache cleanup path, then open H7225, H3068, G3588, H7225, G3588 and Psalm 119. Run cleanup again, sample at 4 and 30 seconds. Pressure in this table means the ordinary inactive-cache function, without forcing OS memory pressure. Instrumentation never ships in an app build.

Physical footprint / resident memory in MiB, rounded, from task_vm_info. These are sampled values from one run. A simulator's RSS includes mapped resources. Neither metric establishes physical iPhone safety or a peak during allocation.

| Checkpoint | Mac | iPhone simulator |
| --- | --- | --- |
| Genesis 1 | 140.0 / 195.9 | 55.7 / 424.3 |
| Genesis 48 | 141.1 / 179.3 | 71.4 / 427.6 |
| Back to Genesis 8 | 150.0 / 186.7 | 57.5 / 425.0 |
| Branch to Genesis 50 | 149.8 / 187.0 | 63.0 / 429.9 |
| Cleanup | 104.1 / 186.7 | 56.0 / 430.0 |
| G3588 first visit | 191.8 / 289.6 | 95.8 / 525.5 |
| G3588 repeat | 143.2 / 298.3 | 74.3 / 523.7 |
| Psalm 119 after cleanup | 112.8 / 285.2 | 62.2 / 514.2 |
| 30 seconds idle | 111.3 / 283.4 | 62.3 / 511.5 |

- Both retained tab ID, count and rendered passage across the full loop. All 40 simulator Back destinations had an image. At Genesis 48 the simulator retained 42 previews totaling 9,797,175 bytes. Branching left three, cleanup left one. Final state on each platform was one warm chapter and no cached lexicon entries.
- The 87 synchronous navigation calls before the branch took 1.1 ms median and 2.2 ms p95 on Mac, 64.7 and 78.2 ms on the simulator. These timings omit the wait for the next frame. Investigate the phone snapshot path with the same fixture. Preserve full swipe previews and avoid losing any scroll or selection state.
- H7225 loaded 49 rows, H3068 loaded 5,517, and G3588 loaded 27,490. Time from opening to observing those rows included an 80 ms poll and 300 ms settle. G3588 took 16.6 s then 14.9 s on Mac and 8.8 s then 8.7 s on the simulator. Profile separately before drawing conclusions about throughput. Avoid caching the full large entries.
- Clearing the last selection left the offset unchanged on both. The Mac selected range stayed visible in this configuration. On iPhone the first display of codes ended at y 717.6 under the dock at y 666.0. Subsequent toggles measured y 725.7 for the lower viewport boundary and exposed both verses. Keep this as a cold-run regression case.
- Local raw measurements are in the ignored build/apple/cc73/{mac,iphone}-stress-1.txt. Older scenarios and simulator limitations are in [December 22](READER-STRESS-2026-12-22.md).

## CC73d · Repeat after 7bdd636c and 1efca275

Same scenario and test profiles. The reader now checks the selected range after TextKit has committed the changed height. On the first iPhone toggle the last line ended at 717.65 and the readable viewport at 725.67. All three on / off pairs kept the selection in view on each platform. Clearing the selection at the bottom left the simulator at 26.0 points and the Mac at −6.0.

The lexicon now installs the first 40 marked previews before building the rest of its index. “First” measures when the app installed that data, not the time pixels reached the display. Full includes polling and 300 ms settle as before. Times are seconds. Debug builds and host contention make exact times variable.

| Visit | Mac first | Mac full | iPhone simulator first | iPhone simulator full |
| --- | ---: | ---: | ---: | ---: |
| H7225 · 49 verses | 0.384 | 0.694 | 0.550 | 0.863 |
| H3068 · 5,517 | 0.314 | 3.506 | 0.233 | 2.309 |
| G3588 · 27,490 | 0.536 | 7.071 | 0.317 | 6.340 |
| H7225 again | 0.223 | 0.538 | 0.129 | 0.436 |
| G3588 again | 0.379 | 7.063 | 0.384 | 6.988 |

- Footprint / RSS in MiB at the first completed G3588 on Mac was 143.1 / 273.4 and on simulator 70.9 / 480.9. At repeat, 122.3 / 275.4 and 54.2 / 482.3. At idle, 125.7 / 277.3 and 58.8 / 486.5. Mac idle footprint was higher than the baseline. The smaller large-entry samples do not prove a general reduction or a peak limit.
- The 87 navigation calls took 1.2 ms median and 2.2 ms p95 on Mac, 56.1 and 75.6 ms on simulator. Both kept the same tab count, identity and destinations. All 40 simulator Back targets had previews. Cleanup left one image. A layer-only capture experiment dropped floating controls, so keep the existing full hierarchy until a replacement preserves the scene.
- Raw local evidence is under build/apple/cc73/{mac,iphone}-stress-2.txt and iphone-pair-fix1.txt. The runners in scripts/native/lexicon-occurrence and scripts/native/reader-word-lookup use installed read-only texts. Do not time tests against personal notes, the owner’s live library or a production app.

## CC73e · Where the time goes

Instrumented a third simulator pass with the measured margin. This run ends after navigation, cleanup and idle, skipping the separate lexicon phase. The debug build retained the same 25 tabs, all 40 history target images and a single preview after cleanup. The first Strong’s toggle placed the last line at 719.18 with viewport bottom at 727.33. All three toggles kept the selected range visible. Clearing it kept y at 27.0.

| 87 calls in milliseconds | Median | p95 |
|---|---:|---:|
| Navigation | 76.245 | 85.499 |
| Capture the foreground | 68.203 | 75.844 |
| JPEG | 5.665 | 6.286 |
| Retain compressed data | 0.037 | 0.067 |

Do not add independent percentiles to estimate frame time. The timings cover synchronous navigation only. At Genesis 48 the app retained 41 compressed frames using 9,763,312 bytes. Branching released abandoned forward frames, leaving two. After cleanup one image used 230,929 bytes. At 30 seconds footprint was 54.3 MiB and RSS 427.5 MiB. See ignored build/apple/cc73/iphone-stress-3.txt. The full hierarchy includes controls that a layer-only render lost. Benchmark any replacement with those controls and a selection visible. Capture only the active application scene and keep images in memory.

## CC73h · History previews and fast reversals

926a6bd6. The case that caught the issue was Go To opened and cancelled during a single update, then a trip to Notes. A retained undimmed Go image was reused after leaving Scripture. A second case opened an editor, then Genesis 44 and G3056 in one call. Genesis 44 must have a title fallback and never the editor's pixels. A deferred display marker initially dropped eleven real previews out of forty. Marking the generation applied by SwiftUI fixed the loss. Check against the actual outgoing visit when capturing, even if another tab has since become active.

The isolated iPhone simulator repeated the LXX Psalm 3 selection and Strong’s reflow, then 47 chapter changes and 40 Back actions with 25 tabs. Selection cleared at y 27.0 with no move. Same tab throughout. All 40 Back previews were available. Examined eight images of Genesis 2, 7, 10, 17, 22, 27, 35 and 43. All showed their correct text, title, controls and the expected presence or absence of a verse selection. New Tab drew zero previews. Ordinary Go drew one. Scripture to Notes, query edits, entering and leaving the editor each drew once. An immediate Back image was available before JPEG completion. The skipped Genesis 44 had no image and the prior note retained its own.

- 87 synchronous calls, median 62.89 ms, p95 82.52 ms. The earlier 76.25/85.50 sample and this pass are separate Debug runs. Screen capture still costs time, and neither run measures physical display frame pacing.
- At Genesis 48 there were 41 compressed previews using 9,763,443 bytes. After branching, two remained. Cleanup left one with 231,064 bytes. At 30 s footprint was 66.5 MiB and RSS 482.3 MiB, both higher than the simpler earlier run. This sequence also exercised Notes, the editor and lexicon. No conclusion about total device memory from differing workloads.
- The new queue retains at most a running and a latest pending frame. The Swift 6 harness in scripts/native/navigation-pages holds the encoder, tests immediate access, replacement, trim, a dropped history entry, failure and oversized images. An encode finishing after release cannot restore evicted content.
- Ignored evidence in build/apple/cc73/iphone-stress-{4,5,6}.txt and before-*.jpg. Temporary probes only in the isolated simulator build, removed before delivery. No user content or device required.

## CC74l · Mac Compare with a cropped first row

A real wheel exercise in the isolated Mac app moved down twice, then reversed. The top row was verse 34 at −8.5 pt, scroll y 1950. Search → Back → Forward → Back kept the same crop on both returns.

In a scripted fast reversal, the first attempt appeared to save verse 22 instead of 28. Investigation found a delayed cleanup in the temporary input driver clearing a newer simulated scroll. Guarded the driver by generation and repeated six times, including three reversals separated by 120 ms. Each run showed verse 28 after the reversal and on both returns, with at most 0.23 pt drift in the visible line. Raw offsets sometimes changed from 1616 to 1598 or 1603 as virtual rows acquired measured heights. Test the visible verse and crop. No production scrolling change for this result.

## CC74m · December 26 · History motion and heavy workspaces

With the temporary Debug host, navigate from John 3:16–18 to Psalms 119:103–105 in one tab. From the mounted window, deliver 32 progress updates for each of a cancellation, Back, Forward, Back and Forward. Run this sequence three times in each build. Count body evaluations during progress only. First capture and finishing the visit are separate. The 17 ms scheduled pause is included in each interval. These intervals reflect simulator scheduling under load and are not frame times on a phone.

| Observation | Before | After f2c4c650 |
| --- | --- | --- |
| Progress callbacks | 480 | 480 |
| Root / entire document / moving card body evaluations | 479 / 479 / 479 | 0 / 0 / 480 |
| Median interval per run, ms | 55.00 / 51.66 / 50.44 | 18.37 / 18.37 / 18.28 |
| 95th percentile per run, ms | 87.75 / 87.48 / 87.62 | 30.53 / 26.73 / 23.55 |
| Median start cost per run, ms | 75.50 / 80.22 / 79.04 | 72.60 / 65.35 / 46.76 |
| Final footprint per run, KiB | 79,938 / 83,058 / 76,066 | 79,538 / 77,202 / 75,202 |

The important result is the amount of work avoided during a drag. The footprint ranges overlap. Initial capture is still costly. Rejected two quicker snapshot paths after a white preview and missing glass controls in test captures. Keep the current scale and pixel caps. Run the new `--cards-74` case in the [isolated host](../../scripts/native/study-navigation/README.md) before modifying this again. It checks eight alternating releases, duplicate release, rollback, replacing a cancelled drag and a memory warning while dragging. A stale release must never apply. Rebuild both images only on demand.

For Mac, use 500 different tab IDs with the same chapter, scroll to the last, request eight adjacent tabs and count re-evaluations. At `1b61e982`, 16 row bodies and 16 menus re-evaluated during the eight moves. The selection change alone used to invalidate all visible controls. The rows at indices 0, 3, 255, 499, 498, 232 and 7 were all fully visible when selected on both repeats. Moving from 499 to 498 kept exactly the same scroll offset. A first attempt with the default anchor left the middle row partially clipped. The new policy checks visibility before scrolling, allows half a point for rounding, and centres a clipped target when possible.

- Last active tab in that workspace, five groups of 200 reads, median per read in the closest Debug runs, 126 µs before, 5 µs after `164136b3`. The arbitrary-ID path still took 125 µs. No tab copies kept by the new lookup. Test duplicates, replacements, active space, reorder, removal, observation and persistence.
- The separate mounted Mac fixture ended at 142,241 KiB after 300 previews and eight switches. Its median preview calculation was 33 µs. Full window switching still pauses visibly. Isolating the reader reduced the delay substantially. Re-check full tab, toolbar, scroll position and editor ownership together before changing document identity.

## CC74o · Saved positions before the first Mac layout

Run `--reader-visits-74` with the disposable study-navigation host. Keep the two copies of Psalm 119:12–14 at 345 and 1,710 points and Psalm 119:16 at 725. The fixture intentionally retains an outgoing AppKit clip and reports a scroll to 53, then lets the idle timer expire. Reading positions must survive. Also check keyboard switching while Find or a popover is active and ordinary wheel input immediately after arrival. Check for toolbar flashing, focus theft, stale selection and layout changes after the initial render.

- Separate comparison probes before release, same app and workspace, 500 tabs, eight switches. Recreating the reader container and using the previous active-tab gate preserved 1 of 9 observed toolbar views. Median first reader redraw was 545 ms. With both fixes, 9 of 9 survived and the medians in two passes were 265 and 308 ms. A busy Debug host can still show a pause. These figures measure a redraw probe, not gesture latency or frame rate.
- In a smaller ten-tab window, the ordinary mounted checks sampled at the first opportunity after 75 ms and layout. In the old reader 2 of 26 positions were already correct. In the revised reader, 26 of 26 were correct, also 26 of 26 in the slower 280 ms pass. Two Compare visits counted separately. SwiftUI can block the main actor past the requested interval. Do not interpret this as a 75 ms guarantee.
- A 950 ms diagnostic delay before applying the requested position during a 16-switch burst reproduced 53 and later 0 with the partial fix. Deliberately using the deferred path even for a plain saved position passed twice after the old clip was disconnected. Additional ordinary passes also passed. The disposable controls are absent from the production source.
- On iPhone, the separately instrumented Compare fling produced 291 save attempts at 141 offsets (up to 34 repeats at one offset) before `7665f9ad` and 326 at 296 offsets (up to 3) afterwards. The releases had different velocities and distances. Compare per-position work, not total frames. Separately test a real phone in dark mode with a selected red-letter passage.

## Reader lifetime and memory pressure

Follow the [isolated host instructions](../../scripts/native/study-navigation/README.md) with `--reader-lifetime-74` on Mac and the dedicated simulator. Never run a lifetime route against the signed owner build. Do not use physical keyboard events to make the test complete.

- `a2aa9a85` checks 70 mounted positions and 60 rapid requests on each platform. This includes copies of Psalm 119, selected sets and Strong’s. Check the actual scroll position and set on the mounted reader. The test must fail if the final rapid request has to be sent again.
- Track weak references to the platform text view, coordinator, storage, layout manager and container. A sampled reader can be active at a cycle boundary. After opening Notes all five counts must reach zero. Drop unused chapters under simulated pressure after cycle three and keep the active chapter usable. This is a cache eviction test, not an OS memory warning on a physical phone.
- December 26, first / fifth cycle / after leaving Scripture, physical footprint in KiB. Mac 149,137 / 151,601 / 101,361. iPhone Simulator 57,922 / 57,698 / 48,370. Both had one live instance of each kind at each cycle boundary and zero on exit from the reader. Pressure trimmed each cache to one. The cache recovered as more chapters were visited. Do not equate resident pages with footprint.
- An earlier Mac diagnostic retained 11–17 groups of text objects after releasing the native views. Waiting and changing background layout did not reliably clear them. One normal application-defined event released the remaining 11 in the control run. Let the application event pool drain before diagnosing a leak from a synthetic test. Leave production text layout alone. Verify again under real input, including compare and split views, and on device before asserting a general memory bound.

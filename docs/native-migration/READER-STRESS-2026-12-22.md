# Rapid navigation and memory checks · December 22

These are isolated Debug runs on the development Mac and iOS 27 simulator. No owner library or physical phone. Use [the checklist](COMPLETION-CHECKLIST.md) for the remaining gates. Keep Device Hub keyboard capture off and select the disposable simulator by both name and identifier. Never run a fixture in the owner's Dev library.

## Memory measurements

Each cell is physical footprint / resident size in MiB from TASK_VM_INFO, rounded to one decimal. Footprint and RSS account for different resources. Max is the largest sample from these checkpoints and every fifth cycle, not an Instruments peak. Pressure means explicitly calling the same cache cleanup as a low-memory notification, not forcing OS pressure.

| Run | Start | 20 | 40 | 60 | Max sampled | After cleanup | 30 s later |
|---|---:|---:|---:|---:|---:|---:|---:|
| iPhone before | 51.8 / 422.2 | 69.0 / 449.2 | 69.1 / 448.6 | 71.9 / 461.5 | 71.9 / 461.5 | 57.5 / 461.5 | 64.3 / 392.3 |
| iPhone after | 52.3 / 410.1 | 69.3 / 448.8 | 69.5 / 449.1 | 73.6 / 463.7 | 75.3 / 463.7 | 57.5 / 463.7 | 64.7 / 418.8 |
| Mac paced | 176.1 / 183.6 | 174.5 / 172.4 | 174.3 / 156.0 | 167.9 / 156.5 | 190.8 / 185.6 | 149.8 / 162.0 | 103.2 / 154.0 |
| Mac rapid after recovery | 173.8 / 179.0 | 213.4 / 183.1 | 168.2 / 183.3 | 168.0 / 179.3 | 256.9 / 185.2 | 150.5 / 185.2 | 103.0 / 132.8 |

- Temporary QA extensions sampled the running apps after real view changes. The extensions were removed before signing. Baseline 6c8841e9 and reader changes through a508644d. The phone comparison predates the shared loading-indicator fallback and subsequent fast-flick change. Do not generalize these numbers to a physical device.
- iPhone with 23 fixture tabs. Starting at KJVA Genesis 1, alternate chapter 2 and 1 for 60 cycles. Invoke the actual reader preview at 130 points of 402, hold 95 ms and commit. Invoke Back and Forward through history previews held for 40 ms. Poll the displayed coordinator and completed animation for each destination. Select verse 2 before the final 20 cycles. Clear inactive caches before every tenth cycle and after the loop. The first run had six empty previews at the 95 ms check. After on-demand loading all six rendered. Both completed 180 transitions with 23 tabs. The prepared chapter count fell to one after cleanup. No overall memory reduction demonstrated. Profile the increase in the final selection batch and the reactivation after cleanup.
- Mac with one fixture tab. Visit Genesis 2 through 18 then 1, repeating for 60 cycles. Back then Forward on each cycle. Check ReaderTextView passage identity every 35 ms. Finally open Psalm 119 and return ten times. The paced control added 80 ms before each history action. Without the delay two pre-fix runs lost the reader around the first wrap. One showed Genesis 1 active, no cache row or pending load and no text view for over seven seconds. After tying a load to the missing-content branch the rapid test passed 200 transitions. Cache capped at ten sampled chapters and fell to one after cleanup. Investigate transient footprint spikes with Instruments.
- Note image probes on both platforms allocated 48 independent 4 MiB images. Mac retained eight, simulator four. Both reached zero after purge. Repeat with `python3 scripts/native/note-image-memory/check.py` and add `--simulator <isolated-booted-UDID>` for iOS.
- Simulator driver and samples are local under build/apple/cc71 in the Codex checkout. The app code has no test navigation on launch. Raw gesture checks are separate below.

## Device Hub input

Use compact window mode. Verify the visible screen boundary and scale, then confirm the touch x coordinate in the simulator-only aggregate counters enabled by `--qa-navigation-gestures`. The edge zone is 24 iOS points. Run central chapter changes, left and right history edges, reversals, short drags and diagonal cancellation. Always check the final visible page as well as the commit counts.

- Before the fast-flick fixes, a burst of eight identical left drags moved Genesis 1 to 4. Seven releases reached the handler. Instrumentation on an intermediate 14-drag run showed four touches reaching an old view before the previous chapter had rendered. Waiting for a card animation and invalidating a newly arrived touch both mattered.
- On 79d1f7c0, the final QA simulator process recorded 50 chapter commits, 34 history commits, two short chapter cancellations, one history cancellation and one vertical rejection. Counts come from aggregate recognizer diagnostics. Direct input was via Device Hub, not the temporary callback driver. These totals exclude prior iterations. The compact simulator was 402 iOS points wide. The left and right test starts measured about 10 and 391.
- Eight same-line left flicks without added delays moved Genesis 24 to 31, one short. Eight opposite flicks reached 23. Across the two bursts only 15 interior touches reached the chapter recognizer and all 15 committed. Do not synthesize a missing gesture. Investigate recognizer delivery under load on hardware, especially consecutive identical start points. Ten varied-line flicks reached Genesis 33 from 23 and ten reverse flicks returned to 23.
- Six edge Back swipes from 23 reached 29 in that trail. Six Forward returned to 23. Short drags stayed at 23. Eight alternating chapter directions ended at 23. Tapped the text of Genesis 23 verses 2 and 3, saw the grouped outline and action bar, swiped to 24 and used Back to restore both selections. Ten alternating Forward and Back gestures returned to the selected group.
- From the More menu switched to LXX. Four chapter swipes advanced Genesis 23 to 27. Four Back swipes returned to 23. Two previous-chapter gestures reached 21. Go → Notes stayed at 23 open tabs. Left edge returned to LXX Genesis 21, right edge to Notes. Another five alternating gestures ended on LXX 21. This resolves the CC70 uncertainty about the Notes edge for the tested fixture. Restored Device Hub's prior device selection and window mode, with keyboard capture off.
- Test limitations include unmeasured frame pacing and haptics, actual physical phone behavior, pressure during an active swipe, long-press text handles and rotation. Simulator movement is coalesced and exact timings vary. Retain the version and workspace guards. A stale touch must never advance an unrelated location.

## CC72 · Branch ownership and rapid gestures · December 26

The isolated 23-tab simulator exercise walked 48 Genesis chapters, selected verse 2 on alternating visits, backed up 40 entries, then branched to chapter 50. Compare the before and after traces under ignored `build/apple/cc72/{A,B}.txt`. A cache keyed by destination can attach a different visit’s pixels or keep the abandoned Forward stack alive. In 683b6df9 the entry owns its compressed image and the bounded eviction order uses weak references. No image goes into sync or persistent tab state.

| Sample | Before | After |
|---|---:|---:|
| Back preview hits | 21/40 | 40/40 |
| Retained previews after branching | 41 | 2 |
| Compressed bytes after branching | 9,811,020 | 472,369 |
| Footprint after branching, KiB | 55,602 | 55,058 |
| Resident size after branching, KiB | 451,312 | 454,464 |
| Synchronous move median / p95, ms, 87 samples | 41.35 / 61.23 | 35.40 / 39.36 |
| After explicit pressure cleanup | 1 image | 1 image |

These are individual simulator samples. They demonstrate fewer abandoned bytes, not lower app-wide RSS or a frame-time guarantee. Repeat on hardware, including accessibility sizes and note drafts.

Direct testing reproduced an old heading after a committed swipe twice. The completion fallback and visit validation now protect accepted moves against lost completion callbacks and overlapping history. The instrumented overlap run ended with 12 chapter changes and 36 history moves. A separate Device Hub sequence went Genesis 2 → 10 in eight swipes, eight Back, eight Forward, six reversal pairs, then selected 2 and 3, cancelled a short drag, advanced and went Back to the selection. `first-direct.json` recorded 9 chapter commits, 1 cancellation and 29 history commits. See `races3.txt` for the separate overlap run. Development-only trace drivers stayed out of the signed deliverables.

Repeat the standalone checks from the repository root using a distinct writable output folder.

```sh
mkdir -p build/apple/reader-check
xcrun swiftc apple/BereanIOS/NavigationPageStore.swift Packages/BereanKit/Sources/BereanWorkspace/TabNavigation.swift scripts/native/navigation-pages/main.swift -o build/apple/reader-check/pages
build/apple/reader-check/pages
xcrun swiftc apple/Shared/HorizontalNavigationIntent.swift scripts/native/horizontal-navigation/main.swift -o build/apple/reader-check/gestures
build/apple/reader-check/gestures
```

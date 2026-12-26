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

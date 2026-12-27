# Study-navigation fixtures

From the repository root, run `python3 scripts/native/study-navigation/prepare.py`. It prints a new checkout in `/private/tmp` and its unique QA profile. It copies the current app and package sources, links the bundled corpus data, and adds the study fixtures to the copied Debug targets. Preparation only creates files inside that checkout.

For iPhone checks, first verify the UDID in `xcrun simctl list devices` belongs to the dedicated synthetic QA simulator. Pass that exact UDID as `--simulator-udid "$qa_udid"` when preparing. The copied iOS app requires the same host UDID and an explicit launch argument before opening its library. Use that exact UDID for the build, install, launch, and report lookup. The staged targets reject Release and physical device builds. A checkout prepared without a UDID also rejects iOS Simulator builds.

## One-tab search and return checks

Use disposable notes and one synthetic reader tab. Keep the regular library closed to the test runner. For the automated route checks wait for both the listed books and explicit legacy KJV. A fixed delay alone can produce false scope failures on a busy simulator.

1. Start with John 1:3 selected. Seed an exact title, a short note with the same words, a note with its only rich match beyond 40,000 characters, and a sticky note. Run the lookup and rendering checks in the two sibling directories before UI work.
2. Type an exact title. Try immediate Return and a delayed tap. Check the editor, tab count, Back destination and Forward destination. Repeat with a different query before the previous results arrive.
3. On Mac choose Search Notes with the arrows, press Tab and move through all three hits. A distant match appears above the opening text. Nearby matches use a single preview. Escape restores the query and row. Command-Return opens full Notes search. Check both light and dark with the real window compositor since cached display bitmaps can omit glass.
4. With the Mac study pane open, resize it, open a note, go Back and repeat. Record the window and both column widths before and after. Include a narrow window. The inspector must stay inside the window and the divider must remain draggable.
5. In the iPhone simulator, open a note from the selected-verse search button. Swipe back and forward, search for a sticky from that note, and try both a cancelled drag and two full swipes back. Expect the same tab and the verse selection. Leave keyboard capture off.

## Mac

Set `stage` to the printed checkout path. Build and run the copied executable directly.

```sh
cd "$stage"
xcodebuild -project apple/Berean.xcodeproj -scheme BereanMac -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath "$stage/DerivedData" build
mac="$stage/DerivedData/Build/Products/Debug/BereanMac.app/Contents/MacOS/BereanMac"
"$mac" --study-73
"$mac" --study-73 --markers-74
"$mac" --study-73 --draft-74
"$mac" --study-73 --panes-74
```

The four launches run the route matrix, marker checks, an editor save test and a split-window check. The editor test uses a temporary SQLite trigger on one synthetic note, verifies a blocked save leaves the editor open, then removes the trigger and retries. The Mac opens the pinned QA profile even when started without arguments, and only runs a fixture with `--study-73`. Each run writes its report into its profile's `BereanNativeQA-<profile>` directory under the Mac app container's `Data/Library/Application Support`. The fixture exits the copied app when done.

The split report should reach 182 ordered pairs from 14 real document views, rotating among the four edges. It checks that the two native views mount without overlapping, the intended tab has focus, only the active note editor accepts edits, and removing the split restores the original tab without changing the order. It exercises the split command directly. Also test dragging a tab from the sidebar, cancelling at the center, resizing the divider and changing focus by clicking the other document. The fixture excludes PDFs and network video.

To exercise the page drop handlers, repeat the same Mac matrix with `"$mac" --study-73 --drops-74`. The `drops` report verifies the preview document and neighbor, edge, neutral release, second valid release and final mounted documents for every pair. This uses the real page geometry and release handlers. Mouse tracking, live preview appearance and sidebar autoscroll still need interactive testing.

For the separate sidebar ordering and edge-scroll checks, run these from the source repository root with the same temporary output directory.

```sh
swiftc -swift-version 6 -module-cache-path "$stage/sidebar-modules" \
  Packages/BereanKit/Sources/BereanWorkspace/PaneLayout.swift \
  apple/BereanMac/SidebarTabDrag.swift scripts/native/sidebar-drag/main.swift \
  -o "$stage/sidebar-check"
"$stage/sidebar-check"
```

For an optional Mac scale check, run `"$mac" --study-73 --pane-scale-74`. Expect a `scale` report with 500 synthetic tabs, 300 validated previews and eight tab switches with unchanged order. Compare the same build configuration, viewport and machine across runs. Whole-process physical footprint and time spent evaluating previews are diagnostic samples. The timings exclude drag event delivery and painting. The same run then reveals seven near and distant destinations. Each selected row must be fully in view after layout, a visible neighbour must keep its position, and order must remain unchanged. Keep the QA sidebar visible during this check.

For repeated reader switches, run `"$mac" --study-73 --reader-visits-74`. Expect a `visits` report with 32 checked switches and a 16-switch burst. Two tabs share Psalm 119:12–14 at different positions. The test reads the mounted TextKit selection and position, crosses Strong’s, a study panel, embedded notes, Reading, Focus and Compare, then fires an outgoing reader’s verse callback and a late scroll reflection. Both saved positions must survive the idle checkpoint. It does not measure display latency. Also try switching with Find, the passage picker and Scripture Display open. Check the incoming tab’s controls and confirm the prior popover closes.

## Reader memory on both platforms

On Mac run `"$mac" --study-73 --reader-lifetime-74`. On the dedicated simulator add the lifetime flag to the launch below. Run each in its own process. The fixture creates a disposable workspace, checks 70 mounted positions with their selections, including the destinations of five bursts of 12 rapid requests, and leaves for Notes in the same tab. It checks tab order and identity and samples the actual TextKit objects by weak pointer identity. Repeated copies of the same chapter have equal text and must count separately.

Compare `CYCLE`, `PRESSURE` and `LEFT` in the lifetime report. The third cycle trims inactive caches on Mac and posts the memory warning notification in the simulator. These are simulated signals. On Mac, the fixture posts application-defined events only inside the QA process so AppKit can drain temporary objects even when a script runs without pointer or keyboard input. Compare `BEFORE EVENT` with `LEFT`. A pass requires every sampled reader, coordinator, text storage, layout manager and text container to release. Treat process footprint and resident memory as measurements on this machine, never as a fixed pass threshold or a physical iPhone measurement. This test does not change memory pressure system-wide.

## iPhone Simulator

Use a checkout prepared with the dedicated simulator's exact UDID. With that simulator booted, build and install the copy.

```sh
cd "$stage"
xcodebuild -project apple/Berean.xcodeproj -scheme BereanIOS -configuration Debug \
  -destination "platform=iOS Simulator,id=$qa_udid" -derivedDataPath "$stage/DerivedData" build
xcrun simctl install "$qa_udid" "$stage/DerivedData/Build/Products/Debug-iphonesimulator/BereanIOS.app"
xcrun simctl launch --terminate-running-process "$qa_udid" com.berean.native.ios.dev \
  --study-73 "--study-simulator=$qa_udid"
```

The launch above runs the route matrix. For each additional fixture, repeat the launch with the flags below. Wait for the current report to finish before starting the next fixture.

| Fixture | Additional flags | Report suffix |
| --- | --- | --- |
| Route matrix | None | `routes` |
| Reader markers | `--markers-74` | `markers` |
| Rejected note save and retry | `--draft-74` | `draft` |
| Reader object lifetime | `--reader-lifetime-74` | `lifetime` |
| Live viewport | `--live-74` | `live` |
| History cards | `--cards-74` | `cards` |
| Paired tabs | `--pairs-74` | `pairs` |
| Nested verse editor | `--note-return-74` | `verse-nested` |
| Direct verse editor | `--note-return-74 --direct-74` | `verse-direct` |

Find the iPhone reports in `Documents` inside the data directory printed by `xcrun simctl get_app_container "$qa_udid" com.berean.native.ios.dev data`. On both platforms the reports are named `study-navigation-<profile>-<suffix>.txt`. Check for `START`, the fixture's summary (`MATRIX`, `MARKERS`, `DRAFT`, `LIVE`, or `EDITOR`), and `DONE` with zero failures. Both editor modes should finish with their own `EDITOR` line. A `DONE` line alone can follow a failed assertion.

The `cards` fixture starts with two selected ranges. Verify a cancelled swipe, a replacement gesture, 128 progress updates, eight alternating releases, repeated release of each visit, and a memory-warning notification during another drag. The notification is sent only in the temporary simulator app. It tests cleanup and retry, without applying system memory pressure. Repeat with an actual finger to assess perceived smoothness.

The `pairs` fixture shares the Mac split fixture's 14 documents. Expect 182 ordered pairs. Each one opens the partner, returns to the source, reselects the partner and unpairs without changing order or count. A view probe checks that only one tab host is visible. The first case also rejects leaving a document during pairing and during a side switch. Separately tap the passage controls, edit a note and try the two sides with VoiceOver. Only these interactive checks can establish whether the controls are accessible under the pair row.

For both verse-editor reports, compare the caret and vertical offset on `MISSING`, `TRASH` and `UNKNOWN` with `PILL`, `BACK` and `SAME`. The first three stay in the original editor. The last three leave it and return. The final check removes the generated source note and verifies a reader fallback. For `draft`, verify a rejected tab departure leaves the same native editor mounted, then a successful retry preserves the exact draft. The same fixture must also report `SEARCH` after opening a note from a search in the current tab. An earlier hidden matching link must yield to the visible match. Look for an insertion point after the match, unchanged source and the same vertical position after Back and Forward without a second highlight. Never install a failure trigger on an existing user note.

## Study pane, history and note titles

Use a fresh QA profile on each platform. Attach two notes with different titles to John 1:3 and two to 1:47. Put John 3:16 and Psalm 33:6 in one of the latter notes, with a distinctive title. Include unrelated notes throughout the chapter so the two groups cannot be seen at once.

1. From John 1:3, open Cross References → My Notes. Expand the chapter and verses 3 and 47. Verify the links and note names under both headings. Open the distinctive note, go Back, then Forward and Back. Both groups should still be expanded, the opened link visible, and the original tab count unchanged. Collapse one group and repeat. Confirm that it stays collapsed. On iPhone repeat with a swipe from the screen edge.
2. Repeat with one selected verse and at least 30 notes on that verse. Return from a row in the middle. The opening row should remain visible. Recheck after changing the source or selection to confirm another passage does not inherit the expansion.
3. Give a note the title `All things through **the Word**`. Compare its list, tab, editor and Mac window titles. Focus the title, append a word, then press Return. Verify that the emphasis returns and the body and number of notes are unchanged. A folder or search named `**Light**` must retain the punctuation.
4. Put a sentence with an emphasized Greek word and a link beyond the first 80,000 characters of a synthetic note. Search in the attached passage, all notes, Go To and the Mac search palette. Verify the match and formatting are visible. Open by ID and confirm the entire document is still there.

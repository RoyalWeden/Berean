# Study-navigation fixtures

From the repository root, run `python3 scripts/native/study-navigation/prepare.py`. It prints a new checkout in `/private/tmp` and its unique QA profile. It copies the current app and package sources, links the bundled corpus data, and adds the four existing fixtures to the copied Debug targets. Preparation only creates files inside that checkout.

For iPhone checks, first verify the UDID in `xcrun simctl list devices` belongs to the dedicated synthetic QA simulator. Pass that exact UDID as `--simulator-udid "$qa_udid"` when preparing. The copied iOS app requires the same host UDID and an explicit launch argument before opening its library. Use that exact UDID for the build, install, launch, and report lookup. The staged targets reject Release and physical device builds. A checkout prepared without a UDID also rejects iOS Simulator builds.

## Mac

Set `stage` to the printed checkout path. Build and run the copied executable directly.

```sh
cd "$stage"
xcodebuild -project apple/Berean.xcodeproj -scheme BereanMac -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath "$stage/DerivedData" build
mac="$stage/DerivedData/Build/Products/Debug/BereanMac.app/Contents/MacOS/BereanMac"
"$mac" --study-73
"$mac" --study-73 --markers-74
```

The two launches run the route matrix and marker checks, respectively. The Mac opens the pinned QA profile even when started without arguments, and only runs a fixture with `--study-73`. Each run writes its report into its profile's `BereanNativeQA-<profile>` directory under the Mac app container's `Data/Library/Application Support`. The fixture exits the copied app when done.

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
| Live viewport | `--live-74` | `live` |
| Nested verse editor | `--note-return-74` | `verse-nested` |
| Direct verse editor | `--note-return-74 --direct-74` | `verse-direct` |

Find the iPhone reports in `Documents` inside the data directory printed by `xcrun simctl get_app_container "$qa_udid" com.berean.native.ios.dev data`. On both platforms the reports are named `study-navigation-<profile>-<suffix>.txt`. Check for `START`, the fixture's summary (`MATRIX`, `MARKERS`, `LIVE`, or `EDITOR`), and `DONE` with zero failures. Both editor modes should finish with their own `EDITOR` line. A `DONE` line alone can follow a failed assertion.

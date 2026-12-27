#!/usr/bin/env python3
"""Stage the existing study-navigation fixtures in a disposable Debug checkout."""

import argparse
from pathlib import Path
import shutil
import tempfile
from uuid import UUID, uuid4


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SOURCE_TREES = ("apple", "Packages/BereanKit")
FIXTURES = ("RouteCheck.swift", "MarkerCheck.swift", "LiveViewportCheck.swift", "VerseNoteCheck.swift", "DraftDepartureCheck.swift", "PaneCheck.swift",
            "PairCheck.swift", "HistoryCardCheck.swift", "ReaderVisitCheck.swift", "ReaderLifetimeCheck.swift")
ROOT_ANCHORS = {
    "apple/BereanMac/MacRootView.swift": "        .background { NativeDividerCursorRegions() }",
    "apple/BereanIOS/IOSRootView.swift": (
        "        .background { IOSHistorySnapshotSource(controller: historySnapshotSource) }"
    ),
}
LIBRARY = "apple/Shared/AppModel.swift"
PROFILE_ANCHOR = r"""        guard Bundle.main.bundleIdentifier == "com.berean.native.mac.dev" else { return nil }
        do { return try DevelopmentLibraryProfile.parse(arguments: ProcessInfo.processInfo.arguments) }
        catch { fatalError("Invalid QA profile. Refusing to open another library: \(error)") }
        #else
        return nil"""
EXCLUDED = shutil.ignore_patterns(
    ".git", ".build", "build", "DerivedData*", ".swiftpm", "*.xcarchive", "*.app",
    "Signing.xcconfig", "*.mobileprovision", "*.provisionprofile", "*.p12", "*.cer",
    "xcuserdata", "*.xcuserstate", ".DS_Store", "._*", "__MACOSX",
)


def ignore_local_files(directory, names):
    excluded = EXCLUDED(directory, names)
    for name in names:
        if (Path(directory) / name).is_symlink():
            excluded.add(name)
    return excluded


def replace_once(source, anchor, replacement, path):
    if source.count(anchor) != 1:
        raise ValueError(f"{path}: expected exactly one staging anchor")
    return source.replace(anchor, replacement, 1)


def prepare(destination, profile, simulator):
    for relative in SOURCE_TREES:
        source = ROOT / relative
        if source.resolve() != source:
            raise ValueError(f"{source}: expected a local source directory")
        shutil.copytree(source, destination / relative, ignore=ignore_local_files)
    data = ROOT / "data"
    if not data.is_dir():
        raise ValueError(f"{data}: bundled corpus directory is missing")
    (destination / "data").symlink_to(data, target_is_directory=True)

    library = destination / LIBRARY
    staged_profile = r"""        guard Bundle.main.bundleIdentifier == "com.berean.native.mac.dev" else {
            fatalError("Study-navigation QA requires the native Mac development identity")
        }
        do {
            guard let profile = try DevelopmentLibraryProfile.parse(
                arguments: ["--qa-library", "--qa-profile", "__QA_PROFILE__"]
            ) else { fatalError("Missing study-navigation QA profile") }
            return profile
        } catch { fatalError("Invalid study-navigation QA profile: \(error)") }
        #elseif DEBUG && targetEnvironment(simulator)
        StudyNavigationDebugHost.requireSimulator()
        return nil
        #else
        return nil""".replace("__QA_PROFILE__", profile)
    library.write_text(
        replace_once(library.read_text(encoding="utf-8"), PROFILE_ANCHOR, staged_profile, LIBRARY),
        encoding="utf-8",
    )

    fixtures = "\n".join((HERE / name).read_text(encoding="utf-8") for name in FIXTURES)
    original_profile = "BereanNativeQA-codex-study-73"
    if fixtures.count(original_profile) != 4:
        raise ValueError("Expected the route, marker, editor and split fixtures to guard the original Mac QA profile")
    fixtures = fixtures.replace(original_profile, f"BereanNativeQA-{profile}")
    host = (HERE / "DebugHost.swift").read_text(encoding="utf-8")
    host = replace_once(host, "__QA_PROFILE__", profile, "DebugHost.swift")
    host = replace_once(host, "__QA_SIMULATOR__", simulator, "DebugHost.swift")

    # Observe the active and secondary hosting boundaries in the staged
    # Mac target only. No test entry point or overlay goes in the shipping app.
    canvas = destination / "apple/BereanMac/MacPaneCanvas.swift"
    content = canvas.read_text(encoding="utf-8")
    for tab, active in (("frame.tabID", "true"), ("tabID", "false")):
        host_call = f"MacTabContentHost(tabID: {tab})"
        probe = f".background(StudyPaneProbe(tab: {tab}, active: {active}))"
        content = replace_once(content, host_call, host_call + probe, canvas.name)
    canvas.write_text(content, encoding="utf-8")

    # The production drag map owns the measured, visible sidebar frames.
    # A weak reference in the disposable fixture lets us check actual reveal.
    sidebar = destination / "apple/BereanMac/Sidebar.swift"
    content = replace_once(sidebar.read_text(encoding="utf-8"), "action: { dragMap.bounds = $0 }",
                           "action: { StudyPaneCheck.sidebar = dragMap; dragMap.bounds = $0 }", sidebar.name)
    sidebar.write_text(content, encoding="utf-8")

    for relative, anchor in ROOT_ANCHORS.items():
        path = destination / relative
        if path.name == "MacRootView.swift":
            parameters = "app, panes: panes"
        else:
            parameters = "app, phone: self"
            anchor_id = "                .id(tab.id)\n        } else {\n            ContentUnavailableView"
            probe = ("                .overlay { StudyPhonePaneProbe(tab: tab.id).frame(width: 2, height: 2)"
                     ".allowsHitTesting(false).accessibilityHidden(true) }\n")
            path.write_text(replace_once(path.read_text(encoding="utf-8"), anchor_id, probe + anchor_id, relative),
                            encoding="utf-8")
        task = anchor + "\n        .task { await StudyNavigationDebugHost.start(" + parameters + ") }"
        staged = replace_once(path.read_text(encoding="utf-8"), anchor, task, relative)
        if path.name == "IOSRootView.swift" and not simulator:
            staged += '\n#error("Prepare this checkout with --simulator-udid to enable iOS QA.")\n'
        path.write_text(staged + "\n" + fixtures + "\n" + host, encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--simulator-udid", help="exact UDID of a dedicated synthetic iPhone QA simulator")
    options = parser.parse_args()
    simulator = ""
    if options.simulator_udid is not None:
        try:
            simulator = str(UUID(options.simulator_udid)).upper()
        except ValueError:
            parser.error("--simulator-udid must be a simulator UUID")

    destination = None
    profile = "study-nav-" + uuid4().hex
    try:
        destination = Path(tempfile.mkdtemp(prefix="berean-study-nav.", dir="/private/tmp"))
        prepare(destination, profile, simulator)
    except (OSError, ValueError, KeyboardInterrupt) as error:
        if destination is not None:
            shutil.rmtree(destination)
        parser.exit(1, f"Study-navigation staging failed: {error}\n")
    print(f"Checkout: {destination}")
    print(f"QA profile: {profile}")
    print(f"QA simulator: {simulator or 'disabled'}")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Run Mac study mode and pane checks against the real workspace model, without a GUI."""
from pathlib import Path
import os
import subprocess

here = Path(__file__).resolve().parent
root = here.parents[2]
scratch = Path(os.getenv("BEREAN_STUDY_CHECK_DIR", root / "build/apple/study-inspector"))
scratch.mkdir(parents=True, exist_ok=True)
os.environ["CLANG_MODULE_CACHE_PATH"] = str(scratch / "clang-cache")
os.environ["SWIFTPM_MODULECACHE_OVERRIDE"] = str(scratch / "package-cache")
if existing := os.getenv("BEREAN_STUDY_BIN"):
    binary = Path(existing)
else:
    build = [
        "swift", "build", "--build-system", "native", "--jobs", "2", "-c", "release",
        "--package-path", str(root / "Packages/BereanKit"), "--scratch-path", str(scratch),
    ]
    subprocess.run([*build, "--target", "BereanWorkspace"], check=True)
    binary = Path(subprocess.check_output([*build, "--show-bin-path"], text=True).strip())
modules = binary / "Modules" if (binary / "Modules").is_dir() else binary
objects = []
for target in ("BereanWorkspace", "BereanCore", "BereanStore", "BereanSync", "BereanSQLite"):
    aggregate = binary / (target + ".o")
    objects.extend([aggregate] if aggregate.exists() else (binary / (target + ".build")).glob("*.swift.o"))

# Keep the model next to the Mac menu, without compiling any SwiftUI views here.
source = (root / "apple/BereanMac/ScriptureLayouts.swift").read_text()
model = scratch / "StudyLayouts.swift"
shared = root / "apple/Shared"
inspector = (shared / "StudyInspector.swift").read_text()
focus = inspector[inspector.index("extension StudyPanelSlots"):inspector.index("struct StudyInspector: View")]
reader = (shared / "AppModel.swift").read_text()
passage = (shared / "PassageResolver.swift").read_text()
view = (shared / "ScriptureView.swift").read_text()
model.write_text("\n".join((
    source[:source.index("enum MacLayoutLimits")].replace("import SwiftUI", "import Foundation"),
    reader[reader.index("struct BibleState:"):reader.index("\n}", reader.index("struct BibleState:")) + 2],
    passage[passage.index("struct ResolvedPassage:"):passage.index("    var label: String")] + "}",
    view[view.index("func consecutiveVerseRuns("):view.index("\n}", view.index("func consecutiveVerseRuns(")) + 2],
    focus,
)))
output = scratch / "check-study"
subprocess.run([
    "xcrun", "swiftc", "-swift-version", "6", "-I", str(modules),
    "-module-cache-path", str(scratch / "check-module-cache"), str(model), str(here / "main.swift"),
    *map(str, objects), "-lsqlite3", "-o", str(output)
], check=True)
subprocess.run([str(output)], check=True)

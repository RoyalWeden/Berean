#!/usr/bin/env python3
"""Compile the search display code with its engine. No app or personal library required."""

import os
from pathlib import Path
import subprocess

here = Path(__file__).resolve().parent
root = here.parents[2]
scratch = Path(os.getenv("BEREAN_SEARCH_CHECK_DIR", root / "build/apple/scripture-match-display"))
scratch.mkdir(parents=True, exist_ok=True)
os.environ["CLANG_MODULE_CACHE_PATH"] = str(scratch / "clang-cache")
os.environ["SWIFTPM_MODULECACHE_OVERRIDE"] = str(scratch / "package-cache")
build = [
    "swift", "build", "--build-system", "native", "--jobs", "2", "-c", "release",
    "--package-path", str(root / "Packages/BereanKit"), "--scratch-path", str(scratch),
]
subprocess.run([*build, "--target", "BereanBible"], check=True)
binary = Path(subprocess.check_output([*build, "--show-bin-path"], text=True).strip())
modules = binary / "Modules" if (binary / "Modules").is_dir() else binary
objects = []
for target in ("BereanBible", "BereanCore", "BereanReference", "BereanSQLite", "BereanText"):
    aggregate = binary / (target + ".o")
    objects.extend([aggregate] if aggregate.exists() else (binary / (target + ".build")).glob("*.swift.o"))

output = scratch / "check-matches"
subprocess.run([
    "xcrun", "swiftc", "-swift-version", "6", "-I", str(modules),
    "-module-cache-path", str(scratch / "check-module-cache"),
    str(root / "apple/Shared/ScriptureMatchDisplay.swift"), str(here / "main.swift"),
    *map(str, objects), "-lsqlite3", "-o", str(output)
], check=True)
database = root / "data/kjva.db"
if database.is_file() and database.stat().st_size > 1024:
    subprocess.run([str(output), str(database.parent)], check=True)
else:
    print("Bundled KJVA unavailable. Running synthetic cases only.", flush=True)
    subprocess.run([str(output)], check=True)

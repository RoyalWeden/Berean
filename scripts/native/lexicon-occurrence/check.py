#!/usr/bin/env python3
"""Check the occurrence display model with read-only bundled editions. No user library."""
import os
from pathlib import Path
import subprocess

here = Path(__file__).resolve().parent
root = here.parents[2]
scratch = Path(os.getenv("BEREAN_OCCURRENCE_CHECK_DIR", root / "build/apple/lexicon-occurrence"))
scratch.mkdir(parents=True, exist_ok=True)
os.environ["CLANG_MODULE_CACHE_PATH"] = str(scratch / "clang-cache")
os.environ["SWIFTPM_MODULECACHE_OVERRIDE"] = str(scratch / "package-cache")
if existing := os.getenv("BEREAN_OCCURRENCE_BIN"):
    binary = Path(existing)
else:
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
output = scratch / "check-lexicon"
subprocess.run([
    "xcrun", "swiftc", "-swift-version", "6", "-O", "-I", str(modules),
    "-module-cache-path", str(scratch / "module-cache"),
    str(root / "apple/Shared/LexiconOccurrenceDisplay.swift"),
    str(root / "apple/Shared/LexiconOccurrenceIndex.swift"), str(here / "main.swift"),
    *map(str, objects), "-lsqlite3", "-o", str(output),
], check=True)
data = root / "data"
editions = [data / (name + ".db") for name in ("strongs_hebrew", "strongs_greek", "kjva", "lxx_brenton")]
if all(path.is_file() and path.stat().st_size > 1024 for path in editions):
    subprocess.run([str(output), str(data)], check=True)
else:
    print("Bundled editions unavailable. Running synthetic checks only.", flush=True)
    subprocess.run([str(output)], check=True)

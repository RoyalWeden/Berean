#!/usr/bin/env python3
"""Compile the real search helper and parser against read-only Scripture editions."""
import argparse
from pathlib import Path
import subprocess
import tempfile

here = Path(__file__).resolve().parent
root = here.parents[2]
shared = root / "apple/Shared"
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("products", type=Path, help="Existing SwiftPM products directory containing BereanBible")
parser.add_argument("--scratch", type=Path, help="Reuse a Swift module cache under this directory")
args = parser.parse_args()
products = args.products.resolve()
modules = products / "Modules" if (products / "Modules").is_dir() else products
objects = []
for name in ("BereanBible", "BereanCore", "BereanReference", "BereanSQLite", "BereanText"):
    aggregate = products / (name + ".o")
    files = [aggregate] if aggregate.exists() else list((products / (name + ".build")).glob("*.swift.o"))
    if not files:
        parser.error(f"Missing {name} objects in {products}")
    objects.extend(files)

# Compile the real address and qualifier methods on a catalog value. No app,
# personal database, navigation, defaults or history services are constructed.
app = (shared / "AppModel.swift").read_text()
passages = (shared / "PassageResolver.swift").read_text()
picker = (shared / "PassagePicker.swift").read_text()
reader = (shared / "ScriptureView.swift").read_text()
chapter = picker.index("    static func readerChapterLabel(")
runs = reader.index("func consecutiveVerseRuns(")
catalog = "\n".join((
    "import Foundation\nimport BereanBible\nimport BereanReference",
    app[app.index("struct TextInfo: Identifiable"):app.index("/// Display info for any text id")],
    picker[picker.index("struct CatalogBook:"):picker.index("private struct PassageBookSection")],
    "extension Reference {\n" + picker[chapter:picker.index("\n    }", chapter) + 6] + "\n}",
    reader[runs:reader.index("\n}", runs) + 2],
    passages[passages.index("struct ResolvedPassage:"):passages.index("    var savedSelection:")],
    passages[passages.index("    var label: String {"):passages.index("    /// Ordinary Go reuse")] + "}",
    """struct DiscoveryCatalog {
        struct Reader { let translation: String }
        let activeReaderState: Reader? = nil
        let defaultText = "kjva"
        let hermasEdition = HermasText.taylor
        let bookCatalog: [CatalogBook]
        let explicitKJVBooks: [BookRow]?""",
    passages[passages.index("    func letterOfJeremiahEdition("):],
))
if args.scratch:
    args.scratch.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(prefix="berean-discovery-", dir=args.scratch) as folder:
    work = Path(folder)
    source = work / "Catalog.swift"
    source.write_text(catalog)
    out = work / "check-discovery"
    subprocess.run([
        "xcrun", "swiftc", "-swift-version", "6", "-I", str(modules),
        "-module-cache-path", str((args.scratch or work) / "modules"),
        str(shared / "ScriptureMatchDisplay.swift"), str(shared / "ScriptureDiscovery.swift"),
        str(source), str(here / "main.swift"), *map(str, objects), "-lsqlite3", "-o", str(out)
    ], check=True, cwd=root)
    subprocess.run([str(out), str(root / "data")], check=True, cwd=root)

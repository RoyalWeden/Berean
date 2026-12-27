#!/usr/bin/env python3
"""Verify the settings directory and the fixed Scripture sample, without launching Berean."""
from pathlib import Path
import os
import re
import sqlite3
import subprocess

here = Path(__file__).resolve().parent
root = here.parents[2]
shared = root / "apple/Shared"
output = Path(os.getenv("BEREAN_SETTINGS_CHECK_DIR", root / "build/apple/settings-check"))
output.mkdir(parents=True, exist_ok=True)
source = (shared / "SettingsView.swift").read_text()
start = source.index("static let shortcuts:") + len("static ")
shortcuts = source[start:source.index("\n}", start)]
main = output / "main.swift"
main.write_text(shortcuts + "\n\n" + (here / "main.swift").read_text())
subprocess.run(["xcrun", "swiftc", "-swift-version", "6", "-module-cache-path", str(output / "module-cache"),
                str(shared / "SettingsDirectory.swift"), str(main), "-o", str(output / "check")], check=True)
subprocess.run([str(output / "check")], check=True)

edition = root / "data/kjva.db"
if edition.is_file() and edition.stat().st_size > 1024:
    preview = (shared / "SettingsPreviews.swift").read_text()
    row = re.search(r'bookId: "([^"]+)", chapter: (\d+), verseNum: (\d+),\s*'
                    r'text: "([^"]+)",\s*textTagged: "([^"]+)"', preview)
    assert row, "Expected a fixed tagged Scripture sample"
    with sqlite3.connect(edition.as_uri() + "?mode=ro", uri=True) as database:
        verse = database.execute("SELECT text, text_tagged FROM verses WHERE book_id=? AND chapter=? AND verse_num=?",
                                 row.groups()[:3]).fetchone()
    assert verse == row.groups()[3:], "Settings sample differs from bundled KJVA"
    print("Settings sample matches the exact KJVA text and word tags")
else:
    print("KJVA unavailable. Skipped the sample comparison.")

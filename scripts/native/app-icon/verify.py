"""Check both icon appearances in all three built Debug apps. Run from the repo root."""
from pathlib import Path
import json
import subprocess
import sys


def check_catalog(path, name, kind, expected):
    data = subprocess.check_output(["xcrun", "assetutil", "--info", str(path)])
    entries = [entry for entry in json.loads(data)
               if entry.get("Name") == name and entry.get("AssetType") == kind]
    for appearance, filename in expected.items():
        if not any(entry.get("Appearance") == appearance and
                   (filename is None or entry.get("RenditionName") == filename)
                   for entry in entries):
            raise SystemExit(f"{path} missing {name} appearance {appearance or 'default'}")
    print(f"{path}: light and dark icons present")


if __name__ == "__main__":
    root = Path(sys.argv[1] if len(sys.argv) > 1 else "build/apple/DerivedData/Build/Products")
    check_catalog(root / "Debug/BereanMac.app/Contents/Resources/Assets.car",
                  "Berean", "IconImageStack",
                  {"NSAppearanceNameAqua": None, "NSAppearanceNameDarkAqua": None})
    for sdk in ("iphoneos", "iphonesimulator"):
        check_catalog(root / f"Debug-{sdk}/BereanIOS.app/Assets.car",
                      "AppIcon", "Icon Image",
                      {None: "Berean-1024.png", "UIAppearanceDark": "Berean-Dark.png"})

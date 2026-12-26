#!/usr/bin/env python3
"""Build and atomically install only the signed native Mac development app."""
import argparse
import ctypes
import os
from pathlib import Path
import plistlib
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
PRODUCT = ROOT / "build/apple/DerivedData/Build/Products/Debug/BereanMac.app"
TARGET = Path("/Applications/Berean Native Dev.app")
IDENTITY = "com.berean.native.mac.dev"


def verify(app):
    if not app.is_dir() or app.is_symlink():
        raise ValueError(f"Expected a regular application bundle at {app}")
    with (app / "Contents/Info.plist").open("rb") as source:
        info = plistlib.load(source)
    if info.get("CFBundleIdentifier") != IDENTITY or info.get("CFBundleExecutable") != "BereanMac":
        raise ValueError(f"Refusing to replace or install an unrelated app at {app}")
    subprocess.run(["/usr/bin/codesign", "--verify", "--strict", "--deep", app], check=True)
    ent = plistlib.loads(subprocess.check_output(["/usr/bin/codesign", "-d", "--entitlements", "-", "--xml", app],
                                                stderr=subprocess.PIPE))
    if not isinstance(ent, dict) or ent.get("com.apple.security.app-sandbox") is not True or any(
            part in k.lower() for k in ent for part in ("icloud", "ubiquity", "application-groups")):
        raise ValueError(f"Unexpected development entitlements in {app}")
    output = subprocess.check_output(["/usr/bin/codesign", "-dv", "--verbose=3", app],
                                     stderr=subprocess.STDOUT, text=True)
    for line in output.splitlines():
        if line.startswith("CDHash=") and line[7:]:
            return line[7:]
    raise ValueError(f"Could not verify code directory for {app}")


def publish(src, dst, replace):
    # Same-volume swap keeps the old bundle intact until the new copy is verified.
    # First install is exclusive, so a name collision cannot overwrite another app.
    rename = ctypes.CDLL(None, use_errno=True).renamex_np
    rename.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_uint]
    rename.restype = ctypes.c_int
    if rename(os.fsencode(src), os.fsencode(dst), 0x2 if replace else 0x4):
        code = ctypes.get_errno()
        raise OSError(code, os.strerror(code), str(dst))


def require_idle(target):
    processes = subprocess.check_output(["/bin/ps", "-axww", "-o", "comm="], text=True).splitlines()
    if str(target / "Contents/MacOS/BereanMac") in (p.strip() for p in processes):
        raise ValueError("Berean Native Dev in Applications is open. Your build is ready. "
                         "After saving and quitting the app, run npm run native:mac:install -- --built")


def install(product, target):
    expected = verify(product)
    replacing = os.path.lexists(target)
    if replacing:
        prior = verify(target)
        if prior == expected:
            print(f"Already up to date — {target}")
            return
        require_idle(target)
    with tempfile.TemporaryDirectory(prefix=".berean-update-", dir=target.parent) as tmp:
        staged = Path(tmp) / target.name
        subprocess.run(["/usr/bin/ditto", product, staged], check=True)
        if verify(staged) != expected:
            raise ValueError("The staged application differs from the build. Nothing installed.")
        # Staging is slow on some disks. The user can open the old app, or a
        # second installer can finish, while this copy is in progress.
        if replacing:
            if verify(target) != prior:
                raise ValueError("The installed application changed during staging. Recheck it before updating.")
            require_idle(target)
        publish(staged, target, replacing)
        try:
            if verify(target) != expected:
                raise ValueError("The installed application differs from the build.")
        except BaseException:
            if replacing:
                publish(staged, target, True)
            else:
                publish(target, staged, False)
            raise
    print(f"{'Updated' if replacing else 'Installed'} — {target}")
    print('Quit older development copies before opening the app from Applications.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--built", action="store_true", help="Install the existing verified Debug product")
    args = parser.parse_args()
    if not args.built:
        subprocess.run([ROOT / "scripts/native/build.sh", "mac"], cwd=ROOT, check=True)
    install(PRODUCT, TARGET)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, plistlib.InvalidFileException, subprocess.CalledProcessError) as exc:
        raise SystemExit(f"Mac development install failed — {exc}")

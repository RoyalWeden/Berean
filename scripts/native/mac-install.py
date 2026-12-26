#!/usr/bin/env python3
"""Build and atomically install only the signed native Mac development app."""
import argparse
from contextlib import contextmanager
import ctypes
import fcntl
import os
from pathlib import Path
import plistlib
import shutil
import stat
import subprocess
import sys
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


@contextmanager
def installation_lock():
    # Both checkouts publish the same development identity. Use one per-user
    # advisory lock without locking /Applications or any other app's bundle.
    # Leave the empty marker in the temporary directory. Removing the name
    # while a contender has it open creates two independently locked files.
    lock = Path(tempfile.gettempdir()) / (IDENTITY + ".install.lock")
    fd = os.open(lock, os.O_CREAT | os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
    try:
        metadata = os.fstat(fd)
        if metadata.st_uid != os.geteuid() or not stat.S_ISREG(metadata.st_mode):
            raise ValueError("The development app's update lock is unavailable.")
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise ValueError("Another Mac installer is running. Recheck the installed app before retrying.") from None
        yield
    finally:
        os.close(fd)


def identity(path):
    try:
        stat = path.lstat()
        return stat.st_dev, stat.st_ino
    except FileNotFoundError:
        return None


def install(product, target):
    with installation_lock():
        install_locked(product, target)


def install_locked(product, target):
    expected = verify(product)
    replacing = os.path.lexists(target)
    prior_identity = identity(target)
    if replacing:
        prior = verify(target)
        if prior == expected:
            print(f"Already up to date — {target}")
            return
        require_idle(target)
    tmp = Path(tempfile.mkdtemp(prefix=".berean-update-", dir=target.parent))
    cleanup = True
    try:
        staged = tmp / target.name
        subprocess.run(["/usr/bin/ditto", product, staged], check=True)
        if verify(staged) != expected:
            raise ValueError("The staged application differs from the build. Nothing installed.")
        # Staging is slow on some disks. The user can open the old app, or a
        # second installer can finish, while this copy is in progress.
        if replacing:
            if identity(target) != prior_identity or verify(target) != prior:
                raise ValueError("The installed application changed during staging. Recheck it before updating.")
            require_idle(target)
        staged_identity = identity(staged)
        if staged_identity is None:
            raise ValueError("The staged application disappeared before installation.")
        # From this point an interruption may leave the previous app in tmp.
        # Never remove tmp until the exchange or its reversal is confirmed.
        cleanup = False
        try:
            publish(staged, target, replacing)
            if identity(target) != staged_identity or (replacing and identity(staged) != prior_identity):
                raise ValueError("The installed application changed during publication.")
            if verify(target) != expected:
                raise ValueError("The installed application differs from the build.")
            if identity(target) != staged_identity or (replacing and identity(staged) != prior_identity):
                raise ValueError("The installed application changed during verification.")
            cleanup = True
        except BaseException as failure:
            # renamex_np failed before moving our verified copy. No previous
            # application can be at the staging path, so it is safe to tidy up.
            if identity(staged) == staged_identity:
                cleanup = True
                raise
            try:
                # Only reverse our own publication. A third party may have changed
                # the destination after the exchange.
                if identity(target) != staged_identity:
                    raise ValueError("The destination no longer contains this installation.")
                displaced_identity = identity(staged) if replacing else None
                if replacing and displaced_identity is None:
                    raise ValueError("The displaced application is missing.")
                if replacing:
                    publish(staged, target, True)
                    if identity(target) != displaced_identity or identity(staged) != staged_identity:
                        raise ValueError("The rollback could not be confirmed.")
                else:
                    publish(target, staged, False)
                    if identity(staged) != staged_identity:
                        raise ValueError("The removal could not be confirmed.")
                cleanup = True
            except BaseException as rollback_failure:
                message = (f"Installation or rollback failed. Preserved recovery directory: {tmp}. "
                           f"Inspect {staged} and {target} before retrying. "
                           f"Rollback error: {rollback_failure}")
                if isinstance(failure, (KeyboardInterrupt, SystemExit)):
                    print(message, file=sys.stderr)
                    raise failure
                raise ValueError(message) from failure
            raise
    finally:
        if cleanup:
            shutil.rmtree(tmp)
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

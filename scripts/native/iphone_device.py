#!/usr/bin/env python3
"""Find a real, reachable iPhone without parsing Xcode's human-readable columns."""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from dataclasses import dataclass
from pathlib import Path

UDID = re.compile(r"(?:[a-f0-9]{8}-[a-f0-9]{16}|[a-f0-9]{40})", re.I)


@dataclass(frozen=True)
class Phone:
    identifier: str
    name: str
    transport: str
    ready: bool
    reason: str = ""

    def describe(self, full=False):
        suffix = self.identifier if full else "…" + self.identifier[-6:]
        state = "available" if self.ready else self.reason or "not reachable"
        return f"{self.name} ({suffix}) — {self.transport}, {state}"


def xcphones(devices):
    """xcdevice observes available paired phones before a CoreDevice tunnel opens."""
    for item in devices:
        uid = item.get("identifier", "")
        if (item.get("simulator") is not False or item.get("platform") != "com.apple.platform.iphoneos"
                or not (item.get("modelCode") or item.get("modelName") or "").startswith("iPhone")
                or not UDID.fullmatch(uid)):
            continue
        error = item.get("error") or {}
        yield Phone(uid, item.get("name") or "iPhone", item.get("interface") or "device",
                    item.get("available") is True and not error,
                    error.get("recoverySuggestion") or error.get("description") or "not reachable")


def corephones(response):
    for item in response["result"]["devices"]:
        props = item.get("properties") or {}
        hw = props.get("hardware") or item.get("hardwareProperties", {})
        link = props.get("connection") or item.get("connectionProperties", {})
        state = props.get("state") or item.get("deviceProperties", {})
        uid = hw.get("udid", "")
        if (hw.get("deviceType") != "iPhone" or (hw.get("reality") or hw.get("fidelity")) != "physical"
                or not UDID.fullmatch(uid)):
            continue
        paired = link.get("pairingState") == "paired"
        connected = (link.get("state") or link.get("tunnelState")) in ("connected", "available")
        reason = "waiting for connection" if paired else "unlock and trust this Mac"
        yield Phone(uid, state.get("name") or "iPhone", link.get("transportType") or "device",
                    paired and connected, reason)


def probe():
    # The device can be ready on Wi-Fi while devicectl reports "disconnected".
    # A fresh xcdevice record is authoritative, including lock/trust errors.
    phones = {}
    errors = []
    with tempfile.TemporaryDirectory(prefix="berean-devices-") as tmp:
        report = Path(tmp) / "devices.json"
        for tool in ("devicectl", "xcdevice"):
            try:
                if tool == "devicectl":
                    subprocess.run(["xcrun", tool, "list", "devices", "--timeout", "5",
                                    "--json-output", report], capture_output=True, check=True, timeout=8)
                    found = corephones(json.loads(report.read_text()))
                else:
                    result = subprocess.run(["xcrun", tool, "list", "--timeout", "3"],
                                            capture_output=True, check=True, timeout=9)
                    found = xcphones(json.loads(result.stdout))
                for phone in found:
                    key = phone.identifier.upper()
                    # Never let an inactive tunnel hide an available Wi-Fi device.
                    # Keep a connected fallback when xcdevice has no better signal.
                    if key in phones and phones[key].ready and not phone.ready and phone.reason == "not reachable":
                        continue
                    phones[key] = phone
            except (OSError, subprocess.SubprocessError, ValueError, KeyError, TypeError, AttributeError) as exc:
                errors.append(f"{tool} ({type(exc).__name__})")
    return list(phones.values()), errors


def choose(phones, target):
    ready = [p for p in phones if p.ready and (not target or p.identifier.upper() == target.upper())]
    if len(ready) > 1:
        raise ValueError("More than one iPhone is available. Use npm run native:ios:device -- --list "
                         "then npm run native:ios:device -- <UDID>.")
    return ready[0] if ready else None


def discover(target="", wait=35, check=False, listing=False, probe_devices=probe):
    if target and not UDID.fullmatch(target):
        raise ValueError("Expected an iPhone UDID. Use npm run native:ios:device -- --list.")
    deadline = time.monotonic() + wait
    first = True
    while True:
        phones, errors = probe_devices()
        if listing:
            for phone in phones:
                print(phone.describe(full=True))
            if not phones:
                print("No physical iPhone found.")
            if errors:
                print("Xcode discovery unavailable via " + ", ".join(errors), file=sys.stderr)
            return
        selected = choose(phones, target)
        if selected:
            print("Found " + selected.describe(), file=sys.stderr)
            if not check:
                print(selected.identifier)
            return
        if len(errors) == 2 and time.monotonic() >= deadline:
            raise ValueError("Xcode could not list devices through " + ", ".join(errors)
                             + ". Open Xcode and check Settings → Locations → Command Line Tools.")
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            break
        if first:
            print("Waiting for the iPhone. Unlock it and connect by cable or paired Wi-Fi…", file=sys.stderr)
            first = False
        time.sleep(min(2, remaining))
    for phone in phones:
        print(phone.describe(), file=sys.stderr)
    if target:
        raise ValueError("The requested iPhone is not available. No other phone will be used. "
                         "Check npm run native:ios:device -- --list.")
    raise ValueError("No reachable iPhone. Unlock it, connect by cable, confirm Trust and check Developer Mode. "
                     "For wireless installs, pair it with Xcode first and use the same network.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("udid", nargs="?", default=os.environ.get("BEREAN_IOS_DEVICE", ""))
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--list", action="store_true", help="List iPhones and their UDIDs without installing")
    mode.add_argument("--check", action="store_true", help="Check availability without installing")
    args = parser.parse_args()
    try:
        discover(args.udid, wait=0 if args.list else 35, check=args.check, listing=args.list)
    except ValueError as exc:
        raise SystemExit(str(exc))

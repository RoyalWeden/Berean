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
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, replace
from pathlib import Path

UDID = re.compile(r"(?:[a-f0-9]{8}-[a-f0-9]{16}|[a-f0-9]{40})", re.I)


@dataclass(frozen=True)
class Phone:
    identifier: str
    name: str
    transport: str
    ready: bool
    reason: str = ""
    reported_error: bool = False
    disputed: bool = False
    needs_confirmation: bool = False

    def describe(self, full=False):
        suffix = self.identifier if full else "…" + self.identifier[-6:]
        state = "connection unconfirmed" if self.needs_confirmation else (
            "available" if self.ready else self.reason or "not reachable")
        return f"{self.name} ({suffix}) — {self.transport}, {state}"


def _records(items):
    # Do not abandon a whole scan at a partial record. In particular a second
    # eligible phone later in the response must still trigger the ambiguity guard.
    if not isinstance(items, list):
        raise ValueError("Expected an Xcode device list")
    return (item for item in items if isinstance(item, dict))


def _object(value):
    return value if isinstance(value, dict) else {}


def xcphones(devices):
    """xcdevice observes available paired phones before a CoreDevice tunnel opens."""
    for item in _records(devices):
        uid = item.get("identifier", "")
        model = item.get("modelCode") or item.get("modelName") or ""
        if (item.get("simulator") is not False or item.get("platform") != "com.apple.platform.iphoneos"
                or not isinstance(model, str) or not model.startswith("iPhone")
                or not isinstance(uid, str) or not UDID.fullmatch(uid)):
            continue
        error = item.get("error")
        details = _object(error)
        reason = details.get("recoverySuggestion") or details.get("description")
        if not reason and error:
            reason = error if isinstance(error, str) else "Xcode reported a device error"
        yield Phone(uid, item.get("name") or "iPhone", item.get("interface") or "device",
                    item.get("available") is True and not error, reason or "not reachable", bool(error))


def corephones(response):
    for item in _records(response["result"]["devices"]):
        props = _object(item.get("properties"))
        hw = _object(props.get("hardware") or item.get("hardwareProperties"))
        link = _object(props.get("connection") or item.get("connectionProperties"))
        state = _object(props.get("state") or item.get("deviceProperties"))
        uid = hw.get("udid", "")
        if (hw.get("deviceType") != "iPhone" or (hw.get("reality") or hw.get("fidelity")) != "physical"
                or not isinstance(uid, str) or not UDID.fullmatch(uid)):
            continue
        paired = link.get("pairingState") == "paired"
        # Being discoverable is not evidence of an active tunnel. Wi-Fi
        # phones without a tunnel are confirmed independently by xcdevice.
        states = (link.get("state"), link.get("tunnelState"))
        connected = "connected" in states and all(s in (None, "", "connected", "available") for s in states)
        reason = "waiting for connection" if paired else "unlock and trust this Mac"
        yield Phone(uid, state.get("name") or "iPhone", link.get("transportType") or "device",
                    paired and connected, reason)


def _scan(tool, report, deadline):
    timeout = 8 if tool == "devicectl" else 9
    if deadline is not None:
        timeout = min(timeout, deadline - time.monotonic())
        if timeout <= 0:
            raise subprocess.TimeoutExpired(tool, 0)
    if tool == "devicectl":
        subprocess.run(["xcrun", tool, "list", "devices", "--timeout", "5",
                        "--json-output", report], capture_output=True, check=True, timeout=timeout)
        return list(corephones(json.loads(report.read_text())))
    result = subprocess.run(["xcrun", tool, "list", "--timeout", "3"],
                            capture_output=True, check=True, timeout=timeout)
    return list(xcphones(json.loads(result.stdout)))


def probe(deadline=None, blocked=None):
    # Both are read-only. Start together so Wi-Fi discovery need not wait on
    # CoreDevice. Always merge both responses before choosing a destination.
    if blocked is None:
        blocked = {}
    observations = {}
    errors = []
    with tempfile.TemporaryDirectory(prefix="berean-devices-") as tmp, ThreadPoolExecutor(max_workers=2) as pool:
        report = Path(tmp) / "devices.json"
        scans = {tool: pool.submit(_scan, tool, report, deadline) for tool in ("devicectl", "xcdevice")}
        for tool, scan in scans.items():
            try:
                for phone in scan.result():
                    key = phone.identifier.upper()
                    observations.setdefault(key, {}).setdefault(tool, []).append(phone)
            except (OSError, subprocess.SubprocessError, ValueError, KeyError, TypeError, AttributeError) as exc:
                errors.append(f"{tool} ({type(exc).__name__})")
    phones = []
    for key, reports in observations.items():
        # A fresh Xcode record supersedes a cached tunnel in both directions.
        # Preserve errors across duplicate transports. A contradicted positive
        # still counts toward ambiguity so a second phone cannot win silently.
        records = reports.get("xcdevice") or reports["devicectl"]
        chosen = max(records, key=lambda item: (item.reported_error, item.ready))
        # A later timeout or omission must not revive a tunnel that Xcode
        # already ruled out in this invocation. A fresh positive unblocks it.
        if "xcdevice" in reports:
            if chosen.ready:
                blocked.pop(key, None)
            else:
                blocked[key] = chosen
        elif key in blocked:
            chosen = blocked[key]
        elif chosen.ready:
            # CoreDevice can retain an apparently live tunnel after loss of
            # Wi-Fi. Confirm only the intended phone, after ambiguity checks.
            chosen = replace(chosen, needs_confirmation=True)
        if not chosen.ready and any(p.ready for group in reports.values() for p in group):
            chosen = replace(chosen, disputed=True)
        phones.append(chosen)
    return phones, errors


def choose(phones, target):
    ready = [p for p in phones if p.ready and (not target or p.identifier.upper() == target.upper())]
    if ready and not target and any(p.disputed for p in phones):
        raise ValueError("Xcode reported conflicting readiness for another iPhone. "
                         "Use npm run native:ios:device -- --list, then specify the intended UDID.")
    if len(ready) > 1:
        raise ValueError("More than one iPhone is available. Use npm run native:ios:device -- --list "
                         "then npm run native:ios:device -- <UDID>.")
    return ready[0] if ready else None


def confirm_connection(phone, deadline):
    """A live, read-only device request when xcdevice has no matching record."""
    timeout = min(5, deadline - time.monotonic()) if deadline is not None else 5
    if timeout <= 0:
        return False
    try:
        # Getting an answer establishes reachability. A locked phone is
        # still a phone, and no lock state or other device data is logged.
        subprocess.run(["xcrun", "devicectl", "device", "info", "lockState",
                        "--device", phone.identifier, "--timeout", "4", "--quiet"],
                       capture_output=True, check=True, timeout=timeout)
    except (OSError, subprocess.SubprocessError):
        return False
    return True


def discover(target="", wait=35, check=False, listing=False, probe_devices=None):
    if target and not UDID.fullmatch(target):
        raise ValueError("Expected an iPhone UDID. Use npm run native:ios:device -- --list.")
    deadline = time.monotonic() + wait
    first = True
    blocked = {}
    listed_once = False
    completed_pair = False
    last_unavailable = {}
    pending_phone = None
    while True:
        started = time.monotonic()
        phones, errors = probe_devices() if probe_devices else probe(deadline if wait > 0 else None, blocked)
        if listing:
            if len(errors) == 2:
                break
            for phone in phones:
                print(phone.describe(full=True))
            if not phones:
                print("No physical iPhone found.")
            if errors:
                print("Xcode discovery unavailable via " + ", ".join(errors), file=sys.stderr)
            return
        listed_once |= len(errors) < 2
        completed_pair |= not errors
        selected = choose(phones, target)
        if selected and pending_phone and selected.identifier.upper() != pending_phone:
            raise ValueError("A different iPhone appeared while checking the connection. "
                             "Use npm run native:ios:device -- --list, then specify the intended UDID.")
        if selected and selected.needs_confirmation:
            if confirm_connection(selected, deadline if wait > 0 else None):
                selected = replace(selected, needs_confirmation=False)
            else:
                pending_phone = selected.identifier.upper()
                phones = [replace(p, ready=False, needs_confirmation=False,
                                  reason="waiting for a live connection") if p == selected else p
                          for p in phones]
                selected = None
        if selected:
            print("Found " + selected.describe(), file=sys.stderr)
            if not check:
                print(selected.identifier)
            return
        # Keep actionable diagnostics, never a candidate for a later install.
        for phone in phones:
            if not phone.ready and (not target or phone.identifier.upper() == target.upper()):
                last_unavailable[phone.identifier.upper()] = phone
        finished = time.monotonic()
        remaining = deadline - finished
        # Don't sleep only to launch two probes with no usable time left.
        if remaining <= 4 or (len(errors) == 2 and all("FileNotFoundError" in error for error in errors)):
            break
        if first:
            print("Waiting for the iPhone. Unlock it and connect by cable or paired Wi-Fi…", file=sys.stderr)
            first = False
        # The tool's three seconds exclude Xcode startup. While a build
        # is running, one full probe can take five seconds or more. Leave
        # the next attempt as much time as this one took, plus some slack.
        # Shorten only the gap, never either scan or the overall deadline.
        duration = finished - started
        reserve = max(4, duration + 0.75)
        # With a busy Xcode, successive passes can each take eight seconds.
        # Pace starts about six seconds apart when possible. Leave a short
        # pause after longer scans unless it would crowd out the final pass.
        gap = min(2, max(0.5, 6 - duration))
        delay = min(gap, remaining - reserve)
        if delay > 0:
            time.sleep(delay)
        if time.monotonic() >= deadline - 1:
            break
    if len(errors) == 2 and not listed_once:
        raise ValueError("Xcode could not list devices through " + ", ".join(errors)
                         + ". Open Xcode and check Settings → Locations → Command Line Tools.")
    if errors:
        if (completed_pair and wait > 0 and remaining <= 0.1
                and all(error.endswith("(TimeoutExpired)") for error in errors)):
            print("The last connection check reached the time limit.", file=sys.stderr)
        else:
            print("Xcode discovery unavailable via " + ", ".join(errors), file=sys.stderr)
    for phone in phones:
        print(phone.describe(), file=sys.stderr)
        last_unavailable.pop(phone.identifier.upper(), None)
    for phone in last_unavailable.values():
        print("Last seen: " + phone.describe(), file=sys.stderr)
    if target:
        raise ValueError("The requested iPhone is not available. No other phone will be used. "
                         "Check npm run native:ios:device -- --list.")
    raise ValueError("No reachable iPhone. Unlock it, connect by cable, confirm Trust and check Developer Mode. "
                     "For wireless installs, pair it with Xcode first and use the same network.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("udid", nargs="?")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--list", action="store_true", help="List iPhones and their UDIDs without installing")
    mode.add_argument("--check", action="store_true", help="Check availability without installing")
    args = parser.parse_args()
    try:
        # A quoted empty shell variable is an explicit but invalid destination.
        # Do not let it override an intended phone and enable auto-selection.
        if args.udid == "":
            raise ValueError("Expected an iPhone UDID. Use npm run native:ios:device -- --list.")
        target = args.udid or ("" if args.list else os.environ.get("BEREAN_IOS_DEVICE", ""))
        discover(target, wait=0 if args.list else 35, check=args.check, listing=args.list)
    except ValueError as exc:
        raise SystemExit(str(exc))

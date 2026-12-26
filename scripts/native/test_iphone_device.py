"""Offline checks. No paired phone, Xcode install, network or account needed."""
import contextlib
import io
import unittest
from threading import Barrier
from unittest.mock import patch

from iphone_device import choose, corephones, discover, xcphones, probe
import json
import subprocess

DEVICE = "00008140-0123456789ABCDEF"
OTHER = "a" * 40
IOS = dict(identifier=DEVICE, name="QA Phone", platform="com.apple.platform.iphoneos",
           modelCode="iPhone17,5", simulator=False, interface="network", available=True)


class PhoneDiscoveryTests(unittest.TestCase):
    def test_available_over_wifi_and_cable(self):
        for transport in ["network", "usb"]:
            with self.subTest(transport=transport):
                phone, = xcphones([dict(IOS, interface=transport)])
                self.assertTrue(phone.ready)
                self.assertEqual(phone.transport, transport)
                self.assertNotIn(DEVICE, phone.describe())

    def test_no_simulated_or_non_phone_devices(self):
        for overrides in [dict(simulator=True), dict(modelCode="iPad14,1"),
                          dict(platform="com.apple.platform.appletvos"), dict(identifier="arbitrary")]:
            self.assertEqual(list(xcphones([dict(IOS, **overrides)])), [])

    def test_legacy_and_new_core_device_formats(self):
        hw = dict(deviceType="iPhone", udid=OTHER, reality="physical")
        link = dict(pairingState="paired", tunnelState="connected")
        old = dict(hardwareProperties=hw, connectionProperties=link)
        new = dict(properties=dict(hardware=hw, connection=dict(state="connected", pairingState="paired")))
        for record in [old, new]:
            phone, = corephones(dict(result=dict(devices=[record])))
            self.assertTrue(phone.ready)
        link["pairingState"] = "unpaired"
        self.assertFalse(next(corephones(dict(result=dict(devices=[old])))).ready)
        hw["reality"] = "simulated"
        self.assertEqual(list(corephones(dict(result=dict(devices=[old, new])))), [])

    def test_paired_disconnected_needs_live_availability(self):
        disconnected = dict(hardwareProperties=dict(udid=DEVICE, deviceType="iPhone", reality="physical"),
                            connectionProperties=dict(tunnelState="disconnected", pairingState="paired"))
        phone, = corephones(dict(result=dict(devices=[disconnected])))
        self.assertFalse(phone.ready)
        self.assertTrue(next(xcphones([IOS])).ready)

    def test_wifi_probe_merges_same_physical_phone(self):
        def run(args, **kwargs):
            if args[1] == "devicectl":
                report = args[-1]
                device = dict(properties=dict(hardware=dict(udid=DEVICE.lower(), deviceType="iPhone", reality="physical"),
                                              connection=dict(pairingState="paired", state="disconnected")))
                report.write_text(json.dumps(dict(result=dict(devices=[device]))))
                return
            return subprocess.CompletedProcess(args, 0, stdout=json.dumps([IOS]))
        with patch("iphone_device.subprocess.run", side_effect=run):
            phones, errors = probe()
        self.assertEqual(errors, [])
        self.assertEqual(len(phones), 1)
        self.assertEqual(choose(phones, "").identifier, DEVICE)

    def test_discoverable_without_a_connected_tunnel_needs_xcdevice(self):
        for link in (dict(state="available"), dict(state="available", tunnelState="disconnected"),
                     dict(state="connected", tunnelState="unavailable")):
            record = dict(properties=dict(hardware=dict(udid=DEVICE, deviceType="iPhone", reality="physical"),
                                          connection=dict(link, pairingState="paired")))
            with self.subTest(link=link):
                self.assertFalse(next(corephones(dict(result=dict(devices=[record])))).ready)

    def test_conflicting_device_must_not_select_a_different_phone(self):
        def run(args, **kwargs):
            if args[1] == "devicectl":
                device = dict(properties=dict(hardware=dict(udid=DEVICE.lower(), deviceType="iPhone", reality="physical"),
                                              connection=dict(pairingState="paired", state="connected")))
                args[-1].write_text(json.dumps(dict(result=dict(devices=[device]))))
                return
            return subprocess.CompletedProcess(args, 0, stdout=json.dumps(records + [dict(IOS, identifier=OTHER)]))
        locked = dict(IOS, available=False, error=dict(code=-1))
        wired = dict(IOS, interface="usb")
        for records in ([dict(IOS, available=False)], [locked, wired], [wired, locked]):
            with self.subTest(records=records), patch("iphone_device.subprocess.run", side_effect=run):
                phones, errors = probe()
                self.assertEqual(errors, [])
                self.assertIsNone(choose(phones, DEVICE))
                self.assertEqual(choose(phones, OTHER).identifier, OTHER)
                with self.assertRaisesRegex(ValueError, "conflicting"):
                    choose(phones, "")

    def test_ambiguity_and_explicit_target(self):
        phones = list(xcphones([IOS, dict(IOS, identifier=OTHER)]))
        with self.assertRaisesRegex(ValueError, "More than one"):
            choose(phones, "")
        self.assertEqual(choose(phones, DEVICE.lower()).identifier, DEVICE)
        self.assertIsNone(choose(phones[1:], DEVICE))

    def test_partial_records_do_not_hide_another_available_phone(self):
        items = [IOS, None, dict(IOS, identifier=None), dict(IOS, modelCode=5),
                 dict(IOS, identifier=OTHER)]
        with patch("iphone_device.subprocess.run", side_effect=[
                subprocess.TimeoutExpired("devicectl", 8),
                subprocess.CompletedProcess([], 0, stdout=json.dumps(items))]):
            phones, errors = probe()
        self.assertEqual(len(errors), 1)
        self.assertEqual(len(phones), 2)
        with self.assertRaisesRegex(ValueError, "More than one"):
            choose(phones, "")

    def test_partial_core_records_do_not_drop_the_next_valid_phone(self):
        hw = dict(deviceType="iPhone", udid=DEVICE, reality="physical")
        link = dict(pairingState="paired", tunnelState="connected")
        records = [None, dict(properties=None, hardwareProperties=None),
                   dict(hardwareProperties=dict(hw, udid=None)),
                   dict(hardwareProperties=hw, connectionProperties=link)]
        phone, = corephones(dict(result=dict(devices=records)))
        self.assertTrue(phone.ready)

    def test_xcode_errors_override_connected_tunnel_even_without_recovery_text(self):
        for issue in ("Device locked", {"code": -1}, {"recoverySuggestion": "Unlock"}):
            def run(args, **kwargs):
                if args[1] == "devicectl":
                    item = dict(hardwareProperties=dict(deviceType="iPhone", udid=DEVICE, reality="physical"),
                                connectionProperties=dict(pairingState="paired", tunnelState="connected"))
                    args[-1].write_text(json.dumps(dict(result=dict(devices=[item]))))
                    return
                return subprocess.CompletedProcess(args, 0, stdout=json.dumps([dict(IOS, error=issue)]))
            with self.subTest(issue=issue), patch("iphone_device.subprocess.run", side_effect=run):
                phones, errors = probe()
                self.assertIsNone(choose(phones, DEVICE))
                self.assertEqual(errors, [])

    def test_locked_error(self):
        phone, = xcphones([dict(IOS, error=dict(recoverySuggestion="Unlock the phone"))])
        self.assertFalse(phone.ready)
        self.assertIn("Unlock", phone.describe())

    @patch("iphone_device.time.sleep")
    def test_delayed_discovery_and_check_mode(self, sleep):
        for check in (True, False):
            scans = iter([([], []), (list(xcphones([IOS])), [])])
            output = io.StringIO()
            with contextlib.redirect_stdout(output), contextlib.redirect_stderr(io.StringIO()):
                discover(check=check, probe_devices=lambda: next(scans))
            self.assertEqual(output.getvalue().strip(), "" if check else DEVICE)
        self.assertEqual(sleep.call_count, 2)

    def test_never_retargets_after_build(self):
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaisesRegex(ValueError, "No other phone"):
            discover(OTHER, wait=0, probe_devices=lambda: (list(xcphones([IOS])), []))

    def test_probes_share_a_deadline_and_leave_time_for_wifi(self):
        def advance(seconds):
            nonlocal now
            now += seconds
        def run(command, timeout, **kwargs):
            calls.append((command[1], now, timeout))
            # The two read-only tools must actually overlap, and neither
            # may choose a destination before the other has responded.
            both_started.wait(timeout=3)
            if command[1] == "xcdevice":
                advance(min(8, timeout))
            raise subprocess.TimeoutExpired(command, timeout)
        for budget in (5, 35):
            now, calls, both_started = 0, [], Barrier(2)
            with self.subTest(budget=budget), patch("iphone_device.time.monotonic", side_effect=lambda: now), \
                    patch("iphone_device.time.sleep", side_effect=advance), \
                    patch("iphone_device.subprocess.run", side_effect=run), \
                    contextlib.redirect_stderr(io.StringIO()), self.assertRaisesRegex(ValueError, "Xcode"):
                discover(wait=budget)
            self.assertLessEqual(now, budget)
            self.assertTrue(all(start < budget for _, start, _ in calls))
            self.assertCountEqual([tool for tool, _, _ in calls], ["devicectl", "xcdevice"] * (4 if budget == 35 else 1))
            for first, second in zip(calls[::2], calls[1::2]):
                self.assertEqual(first[1], second[1])

    def test_listing_failure_does_not_claim_there_are_no_phones(self):
        output = io.StringIO()
        with contextlib.redirect_stdout(output), self.assertRaisesRegex(ValueError, "Xcode could not list"):
            discover(listing=True, probe_devices=lambda: ([], ["devicectl", "xcdevice"]))
        self.assertFalse(output.getvalue())

    @patch("iphone_device.time.sleep")
    def test_timeout_or_omission_cannot_revive_a_blocked_tunnel(self, sleep):
        for outcome in ("missing", "timeout"):
            attempts = []
            def run(args, **kwargs):
                if args[1] == "devicectl":
                    item = dict(hardwareProperties=dict(deviceType="iPhone", udid=DEVICE, reality="physical"),
                                connectionProperties=dict(pairingState="paired", tunnelState="connected"))
                    args[-1].write_text(json.dumps(dict(result=dict(devices=[item]))))
                    return
                attempts.append(args[1])
                if len(attempts) == 2 and outcome == "timeout":
                    raise subprocess.TimeoutExpired(args, 9)
                rows = [[dict(IOS, available=False, error="Locked")], [], [IOS]][len(attempts)-1]
                return subprocess.CompletedProcess(args, 0, stdout=json.dumps(rows))
            with self.subTest(outcome=outcome), patch("iphone_device.subprocess.run", side_effect=run), \
                    contextlib.redirect_stderr(io.StringIO()):
                discover(target=DEVICE, check=True)
                self.assertEqual(len(attempts), 3)

    def test_missing_tools_and_bad_ids(self):
        with self.assertRaisesRegex(ValueError, "Xcode"):
            discover(wait=0, probe_devices=lambda: ([], ["xcdevice", "devicectl"]))
        with self.assertRaisesRegex(ValueError, "UDID"):
            discover("simulator-or-untrusted-input")


class DiscoveryDeadlineTests(unittest.TestCase):
    def retry(self, outcome):
        # Five slow but successful pairs of read-only scans use 30.5s
        # (5 * 4.5s plus 4 * 2s). There is still 4.5s to discover this phone.
        now, attempts = 0, []
        locked = dict(IOS, available=False, error=dict(recoverySuggestion="Unlock QA Phone"))
        out, err = io.StringIO(), io.StringIO()

        def advance(seconds):
            nonlocal now
            now += seconds

        def fake_probe(deadline, blocked):
            attempts.append((now, deadline - now))
            self.assertEqual(deadline, 35)
            if len(attempts) <= 5:
                advance(4.5)
                return list(xcphones([locked])), []
            if outcome == "omission":
                advance(1)
                return list(xcphones([dict(IOS, identifier=OTHER, name="Different phone")])), []
            if outcome == "timeouts" or deadline - now < 3.2:
                advance(deadline - now)
                return [], ["devicectl (TimeoutExpired)", "xcdevice (TimeoutExpired)"]
            advance(3.2)
            return list(xcphones([IOS])), []

        with patch("iphone_device.probe", side_effect=fake_probe), \
                patch("iphone_device.time.monotonic", side_effect=lambda: now), \
                patch("iphone_device.time.sleep", side_effect=advance), \
                contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            try:
                discover(target=DEVICE)
            except ValueError as exc:
                print(exc, file=err)
        self.assertLessEqual(now, 35)
        self.assertNotIn(DEVICE, err.getvalue())
        return out.getvalue().strip(), err.getvalue(), attempts

    def test_unlock_while_one_full_scan_still_fits(self):
        selected, diagnostics, attempts = self.retry("ready")
        self.assertEqual(selected, DEVICE, (attempts, diagnostics))

    def test_terminal_timeout_preserves_actionable_error(self):
        selected, diagnostics, _ = self.retry("timeouts")
        self.assertEqual(selected, "")
        self.assertIn("Last seen", diagnostics)
        self.assertIn("Unlock QA Phone", diagnostics)
        self.assertNotIn("Command Line Tools", diagnostics)

    def test_target_missing_on_last_attempt_retains_reason_without_retargeting(self):
        selected, diagnostics, _ = self.retry("omission")
        self.assertEqual(selected, "")
        self.assertIn("No other phone", diagnostics)
        self.assertIn("Last seen", diagnostics)
        self.assertIn("Unlock QA Phone", diagnostics)


if __name__ == "__main__":
    unittest.main()

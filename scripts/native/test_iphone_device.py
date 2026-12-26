"""Offline checks. No paired phone, Xcode install, network or account needed."""
import contextlib
import io
import unittest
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

    def test_missing_tools_and_bad_ids(self):
        with self.assertRaisesRegex(ValueError, "Xcode"):
            discover(wait=0, probe_devices=lambda: ([], ["xcdevice", "devicectl"]))
        with self.assertRaisesRegex(ValueError, "UDID"):
            discover("simulator-or-untrusted-input")


if __name__ == "__main__":
    unittest.main()

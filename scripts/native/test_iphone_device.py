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

    def core_only(self, xc_timeout=True):
        item = dict(hardwareProperties=dict(deviceType="iPhone", udid=DEVICE, reality="physical"),
                    connectionProperties=dict(pairingState="paired", tunnelState="connected"))

        def scan(tool, report, deadline):
            if tool == "xcdevice":
                if xc_timeout:
                    raise subprocess.TimeoutExpired(tool, 9)
                return []
            return list(corephones(dict(result=dict(devices=[item]))))

        with patch("iphone_device._scan", side_effect=scan):
            return probe()

    def test_cached_tunnel_never_suffices_after_timeout_or_omission(self):
        for timeout in (True, False):
            result = self.core_only(timeout)
            with self.subTest(timed_out=timeout), \
                    patch("iphone_device.subprocess.run", side_effect=subprocess.TimeoutExpired("info", 5)) as run, \
                    contextlib.redirect_stderr(io.StringIO()) as errors, \
                    contextlib.redirect_stdout(io.StringIO()) as destination, \
                    self.assertRaisesRegex(ValueError, "No reachable"):
                discover(wait=0, probe_devices=lambda: result)
            self.assertEqual(destination.getvalue(), "")
            self.assertIn("waiting for a live connection", errors.getvalue())
            self.assertIn("lockState", run.call_args.args[0])

    def test_live_coredevice_fallback_checks_only_the_intended_phone(self):
        result = self.core_only()
        with patch("iphone_device.subprocess.run") as run, contextlib.redirect_stderr(io.StringIO()), \
                contextlib.redirect_stdout(io.StringIO()) as destination:
            discover(DEVICE.lower(), wait=0, probe_devices=lambda: result)
        self.assertEqual(destination.getvalue().strip(), DEVICE)
        self.assertEqual(run.call_count, 1)
        self.assertEqual(run.call_args.args[0][2:7], ["device", "info", "lockState", "--device", DEVICE])
        self.assertTrue(run.call_args.kwargs["check"])
        self.assertLessEqual(run.call_args.kwargs["timeout"], 5)

    def test_coredevice_listing_and_ambiguity_do_not_contact_any_phone(self):
        result = self.core_only()
        with patch("iphone_device.subprocess.run") as run, contextlib.redirect_stderr(io.StringIO()), \
                contextlib.redirect_stdout(io.StringIO()) as output:
            discover(listing=True, probe_devices=lambda: result)
            self.assertIn("connection unconfirmed", output.getvalue())
            result[0].extend(xcphones([dict(IOS, identifier=OTHER)]))
            with self.assertRaisesRegex(ValueError, "More than one"):
                discover(wait=0, probe_devices=lambda: result)
            run.assert_not_called()

    @patch("iphone_device.time.sleep")
    def test_coredevice_retry_does_not_switch_to_a_new_phone(self, sleep):
        for identifier in (DEVICE.lower(), OTHER):
            scans = iter([self.core_only(), (list(xcphones([dict(IOS, identifier=identifier)])), [])])
            with self.subTest(identifier=identifier), patch("iphone_device.confirm_connection", return_value=False), \
                    contextlib.redirect_stderr(io.StringIO()), contextlib.redirect_stdout(io.StringIO()) as output:
                if identifier == OTHER:
                    with self.assertRaisesRegex(ValueError, "different iPhone"):
                        discover(probe_devices=lambda: next(scans))
                    self.assertEqual(output.getvalue(), "")
                else:
                    discover(probe_devices=lambda: next(scans))
                    self.assertEqual(output.getvalue().strip(), DEVICE.lower())

    def test_missing_tools_and_bad_ids(self):
        with self.assertRaisesRegex(ValueError, "Xcode"):
            discover(wait=0, probe_devices=lambda: ([], ["xcdevice", "devicectl"]))
        with self.assertRaisesRegex(ValueError, "UDID"):
            discover("simulator-or-untrusted-input")


class DiscoveryDeadlineTests(unittest.TestCase):
    def retry(self, outcome, delay=4.5, final=3.2, schedule=None):
        # Replay complete discovery passes before the final response.
        schedule = schedule or [delay] * 5
        now, attempts = 0, []
        locked = dict(IOS, available=False, error=dict(recoverySuggestion="Unlock QA Phone"))
        out, err = io.StringIO(), io.StringIO()

        def advance(seconds):
            nonlocal now
            now += seconds

        def fake_probe(deadline, blocked):
            attempts.append((now, deadline - now))
            self.assertEqual(deadline, 35)
            if len(attempts) <= len(schedule):
                advance(schedule[len(attempts) - 1])
                return list(xcphones([locked])), []
            if outcome == "omission":
                advance(1)
                return list(xcphones([dict(IOS, identifier=OTHER, name="Different phone")])), []
            if outcome == "timeouts" or deadline - now < final:
                advance(deadline - now)
                return [], ["devicectl (TimeoutExpired)", "xcdevice (TimeoutExpired)"]
            advance(final)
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

    def test_slow_final_scan_gets_room_to_finish(self):
        # xcdevice --timeout 3 often takes 4–5s with Xcode building.
        # These schedules leave enough time for a sixth complete scan
        # only if the remaining budget is not spent on the retry pause.
        for delay, final in ((4.5, 4.4), (4.2, 4.9), (4.1, 4.6)):
            with self.subTest(delay=delay, final=final):
                selected, diagnostics, attempts = self.retry("ready", delay, final)
                self.assertEqual(selected, DEVICE, (attempts, diagnostics))
                self.assertEqual(len(attempts), 6)
                self.assertGreaterEqual(attempts[-1][1], final)
                self.assertNotIn("TimeoutExpired", diagnostics)

    def test_late_arrival_with_xcode_compiling(self):
        # Pairs measured during an actual simulator build. An extra two
        # seconds after each scan can cost the last useful chance to connect.
        for schedule, final in (([7.84, 8.51, 7.63], 8.6), ([5.2] * 5, 5.1), ([4.95, 4.67, 5.28, 5, 5], 5.4)):
            with self.subTest(schedule=schedule):
                selected, diagnostics, attempts = self.retry("ready", final=final, schedule=schedule)
                self.assertEqual(selected, DEVICE, (attempts, diagnostics))
                self.assertGreaterEqual(attempts[-1][1], final)
                self.assertEqual(len(attempts), len(schedule) + 1)

    def test_wait_expiry_after_success_is_not_a_missing_xcode_tool(self):
        selected, diagnostics, _ = self.retry("timeouts")
        self.assertEqual(selected, "")
        self.assertIn("connection check reached", diagnostics)
        self.assertNotIn("TimeoutExpired", diagnostics)
        self.assertIn("Unlock QA Phone", diagnostics)

    def test_last_scan_does_not_select_a_stale_or_different_device(self):
        for outcome in ("timeouts", "omission"):
            with self.subTest(outcome=outcome):
                selected, diagnostics, attempts = self.retry(outcome, 4.4, 4.9)
                self.assertEqual(selected, "")
                self.assertIn("No other phone", diagnostics)
                self.assertIn("Unlock QA Phone", diagnostics)
                self.assertNotIn(OTHER, diagnostics)
                # A fast omission leaves room for one more pass. Both
                # passes report the other phone and must refuse it.
                self.assertEqual(len(attempts), 7 if outcome == "omission" else 6)
                self.assertTrue(all(start < 35 for start, _ in attempts))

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

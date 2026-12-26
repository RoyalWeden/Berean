#!/usr/bin/env python3
"""Offline end-to-end tests for ios-device.sh. Never uses the owner's tools or phone."""
import json
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
PHONE = "00008140-0123456789ABCDEF"
OTHER = "a" * 40
BUNDLE = "com.berean.native.ios.dev"
APP = "build/apple/DerivedData/Build/Products/Debug-iphoneos/BereanIOS.app"

# These three executables are the only Xcode-related programs on the private PATH.
# Changing the device list between probes exercises the unmodified Python helper.
TOOL = r'''
import json, os, plistlib, sys
from pathlib import Path

name, args = Path(sys.argv[0]).name, sys.argv[1:]
settings = json.loads(os.environ["FIXTURE"])
log = Path("events")
previous = log.read_text().splitlines() if log.exists() else []
with log.open("a") as output:
    print(name, *args, file=output)
def count(command):
    return sum(line.startswith(command) for line in previous)

if name == "xcrun":
    if args[:3] == ["devicectl", "list", "devices"]:
        report = dict(result=dict(devices=settings.get("core", [])))
        Path(args[args.index("--json-output") + 1]).write_text(json.dumps(report))
    elif args[:2] == ["xcdevice", "list"]:
        scans = settings["scans"]
        devices = scans[min(count("xcrun xcdevice"), len(scans) - 1)]
        print(json.dumps([dict(identifier=uid, simulator=False, modelCode="iPhone17,5",
                               platform="com.apple.platform.iphoneos", available=uid not in settings.get("unavailable", []))
                          for uid in devices]))
    elif args[:4] == ["devicectl", "device", "install", "app"]:
        sys.exit(settings.get("install", 0))
    elif args[:4] == ["devicectl", "device", "process", "launch"]:
        sys.exit(settings.get("launch", 0))
    else:
        sys.exit("Unexpected xcrun call")
elif name == "xcodebuild":
    steps = settings["builds"]
    action = steps[min(count(name), len(steps) - 1)]
    if action == "missing-platform":
        print("xcodebuild: error: Unable to find a destination matching the provided destination specifier:")
        print("{ platform:iOS, error:iOS 26.2 is not installed. Please download and install the platform. }")
        sys.exit(70)
    if action in ("missing", "timeout", "broken"):
        reason = {"missing": "Unable to find a destination matching the provided destination specifier:",
                  "timeout": "Timed out waiting for all destinations matching the provided destination specifier to become available",
                  "broken": "The project cannot be opened"}[action]
        print("xcodebuild: error: " + reason, file=sys.stderr)
        sys.exit(70)
    if action == "failed":
        print("error: compilation failed for destination iOS", file=sys.stderr)
        sys.exit(65)
    if action != "no-product":
        product = Path(settings["app"])
        product.mkdir(parents=True, exist_ok=True)
        identifier = settings["bundle"] if action != "wrong" else "com.berean.app"
        (product / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": identifier}))
    print("** BUILD SUCCEEDED **")
elif name == "codesign":
    if args[:3] == ["--verify", "--deep", "--strict"]:
        sys.exit(int(count("codesign --verify") < settings.get("invalid", 0)))
    if args != ["-d", "--entitlements", "-", "--xml", settings["app"]]:
        sys.exit("Unexpected codesign call")
    ent = {"application-identifier": "TEST123456." + settings["bundle"]}
    mode = settings.get("entitlements")
    if mode == "unreadable":
        sys.exit(1)
    if mode == "malformed":
        print("<plist><dict>")
        sys.exit(0)
    if mode == "empty":
        sys.exit(0)
    if mode == "wrong":
        ent["application-identifier"] = "TEST123456.com.berean.app"
    elif mode:
        ent[mode] = ["protected"]
    sys.stdout.buffer.write(plistlib.dumps(ent))
else:
    sys.exit("Unexpected tool")
'''


class InstallTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="berean offline ")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.tools = self.root / "bin"
        self.tools.mkdir()
        # Never fall through to the host's xcrun, xcodebuild, or codesign.
        for name in ("dirname", "sed", "head", "grep", "awk", "mktemp", "mv"):
            (self.tools / name).symlink_to(shutil.which(name, path="/usr/bin:/bin"))
        (self.tools / "python3").symlink_to(sys.executable)
        for tool in ("xcrun", "xcodebuild", "codesign"):
            target = self.tools / tool
            target.write_text("#!" + sys.executable + "\n" + TOOL)
            target.chmod(0o755)
        scripts = self.root / "scripts/native"
        scripts.mkdir(parents=True)
        for filename in ("ios-device.sh", "iphone_device.py"):
            shutil.copy2(HERE / filename, scripts)
        (scripts / "gen_xcodeproj.py").write_text("open('generated', 'w').close()\n")
        # Accelerate only discovery's waiting interval after a missing phone.
        (self.tools / "sitecustomize.py").write_text(
            "import sys, time\n"
            "if sys.argv[0].endswith('iphone_device.py'):\n"
            "    now = time.monotonic\n"
            "    def advance(seconds): time.monotonic = lambda: now() + 60\n"
            "    time.sleep = advance\n")
        config = self.root / "apple/Config"
        config.mkdir(parents=True)
        self.identity = config / "BereanIOS.xcconfig"
        self.identity.write_text("PRODUCT_BUNDLE_IDENTIFIER = " + BUNDLE + "\n")
        self.signing = config / "Signing.xcconfig"
        self.signing.write_text("DEVELOPMENT_TEAM = TEST123456\n")

    def run_wrapper(self, *arguments, expected=0, env_target="", **options):
        fixture = dict(app=APP, bundle=BUNDLE, scans=[[PHONE]], builds=["normal"])
        fixture.update(options)
        result = subprocess.run(
            ["/bin/zsh", "-f", "scripts/native/ios-device.sh", *arguments], cwd=self.root,
            env=dict(PATH=str(self.tools), HOME=str(self.root), TMPDIR=str(self.root),
                     BEREAN_IOS_DEVICE=env_target, PYTHONPATH=str(self.tools), PYTHONDONTWRITEBYTECODE="1",
                     FIXTURE=json.dumps(fixture)), text=True, capture_output=True, timeout=12)
        self.assertEqual(result.returncode, expected, result.stderr + result.stdout)
        log = self.root / "events"
        self.events = log.read_text().splitlines() if log.exists() else []
        if expected:
            self.assertFalse(self.calls("xcrun devicectl device process launch"))
            if "install" not in options:
                self.assertFalse(self.calls("xcrun devicectl device install"))
        return result

    def calls(self, prefix):
        return [line for line in self.events if line.startswith(prefix)]

    def test_checks_are_read_only_including_explicit_udid(self):
        self.signing.unlink()
        self.identity.unlink()
        self.run_wrapper("--check", PHONE)
        info = self.run_wrapper("--list", env_target="stale")
        self.assertIn(PHONE, info.stdout)
        self.assertFalse(self.signing.exists())
        self.assertFalse((self.root / "generated").exists())
        self.assertTrue(all(line.startswith(("xcrun xcdevice list", "xcrun devicectl list")) for line in self.events))

    def test_stale_tunnel_does_not_start_a_build(self):
        cached = dict(properties=dict(hardware=dict(udid=PHONE, deviceType="iPhone", reality="physical"),
                                      connection=dict(pairingState="paired", state="connected")))
        self.run_wrapper(PHONE, core=[cached], unavailable=[PHONE], expected=1)
        self.assertFalse((self.root / "generated").exists())
        self.assertFalse(self.calls("xcodebuild"))

    def test_ambiguous_selection_stops_before_generation(self):
        self.run_wrapper(scans=[[PHONE, OTHER]], expected=1)
        self.assertFalse((self.root / "generated").exists())

    def test_empty_argument_cannot_override_an_intended_phone(self):
        self.run_wrapper("", env_target=OTHER, expected=1)
        self.assertEqual(self.events, [])

    def test_environment_destination_is_respected(self):
        self.run_wrapper(env_target=OTHER, scans=[[PHONE, OTHER]])
        self.assertIn("platform=iOS,id=" + OTHER, self.calls("xcodebuild")[0])
        for command in self.calls("xcrun devicectl device"):
            self.assertIn("--device " + OTHER, command)

    def test_explicit_device_survives_reordered_results(self):
        self.run_wrapper(PHONE.lower(), scans=[[OTHER, PHONE], [PHONE, OTHER]], env_target=OTHER)
        self.assertEqual(len(self.calls("xcrun xcdevice")), 2)
        self.assertIn("platform=iOS,id=" + PHONE, self.calls("xcodebuild")[0])
        self.assertEqual(self.calls("xcrun devicectl device"), [
            f"xcrun devicectl device install app --device {PHONE} {APP}",
            f"xcrun devicectl device process launch --device {PHONE} {BUNDLE}"])
        self.assertLess(self.events.index(self.calls("codesign -d")[0]), len(self.events) - 4)

    def test_phone_replaced_during_build(self):
        result = self.run_wrapper(scans=[[PHONE], [OTHER]], expected=1)
        self.assertIn("No other phone", result.stderr)

    def test_failed_build_never_uses_existing_product(self):
        product = self.root / APP
        product.mkdir(parents=True)
        (product / "Info.plist").write_bytes(plistlib.dumps(dict(CFBundleIdentifier=BUNDLE)))
        self.run_wrapper(builds=["failed", "normal"], expected=65)
        self.assertEqual(len(self.calls("xcodebuild")), 1)
        self.assertFalse(self.calls("codesign"))

    def test_unrelated_xcode_failure_never_retries(self):
        self.run_wrapper(builds=["broken", "normal"], expected=70)
        self.assertEqual(len(self.calls("xcodebuild")), 1)

    def test_destination_recovers_only_after_checking_the_same_device(self):
        self.run_wrapper(builds=["missing", "normal"], scans=[[PHONE], [OTHER, PHONE], [PHONE]])
        self.assertEqual(len(self.calls("xcrun xcdevice")), 3)
        self.assertEqual(len(self.calls("xcodebuild")), 2)
        for build in self.calls("xcodebuild"):
            self.assertIn("platform=iOS,id=" + PHONE, build)
        self.assertEqual(len(self.calls("xcrun devicectl device install")), 1)

    def test_missing_platform_is_not_a_transient_destination_failure(self):
        self.run_wrapper(builds=["missing-platform"], expected=70)
        self.assertEqual(len(self.calls("xcrun xcdevice")), 1)
        self.assertEqual(len(self.calls("xcodebuild")), 1)

    def test_destination_retry_is_bounded(self):
        self.run_wrapper(builds=["timeout"], expected=70)
        self.assertEqual(len(self.calls("xcodebuild")), 2)

    def test_destination_retry_budget_is_shared_with_signature_recovery(self):
        self.run_wrapper(builds=["missing", "normal", "timeout", "normal"], invalid=1, expected=70)
        self.assertEqual(len(self.calls("xcodebuild")), 3)

    def test_destination_retry_cannot_change_phones(self):
        self.run_wrapper(builds=["missing", "normal"], scans=[[PHONE], [OTHER]], expected=1)
        self.assertEqual(len(self.calls("xcodebuild")), 1)

    def test_wrong_configuration_is_refused_before_build(self):
        self.identity.write_text("PRODUCT_BUNDLE_IDENTIFIER = " + BUNDLE + ".wrong\n")
        self.run_wrapper(expected=1)
        self.assertFalse(self.calls("xcodebuild"))
        self.assertFalse((self.root / "generated").exists())

    def test_spaces_inside_the_bundle_id_block_generation(self):
        self.identity.write_text("PRODUCT_BUNDLE_IDENTIFIER = com .berean.native.ios.dev\n")
        self.run_wrapper(expected=1)
        self.assertFalse(self.calls("xcodebuild"))
        self.assertFalse((self.root / "generated").exists())

    def test_bad_product_and_missing_product(self):
        self.run_wrapper(builds=["no-product"], expected=1)
        self.run_wrapper(builds=["wrong"], expected=1)
        self.assertFalse(self.calls("codesign"))

    def test_one_stale_product_is_preserved_then_rebuilt(self):
        self.run_wrapper(invalid=1)
        self.assertEqual(len(self.calls("xcodebuild")), 2)
        self.assertEqual(len(list(self.root.glob("berean-ios-stale.*/BereanIOS.app/Info.plist"))), 1)

    def test_invalid_rebuild_cannot_install(self):
        self.run_wrapper(invalid=2, expected=1)
        self.assertEqual(len(self.calls("xcodebuild")), 2)

    def test_wrong_rebuilt_bundle_is_refused(self):
        self.run_wrapper(builds=["normal", "wrong"], invalid=1, expected=1)

    def test_forbidden_or_unverifiable_entitlements(self):
        for mode in ("com.apple.developer.icloud-services", "com.apple.security.application-groups",
                     "com.apple.developer.ubiquity-kvstore-identifier", "wrong", "unreadable", "malformed", "empty"):
            with self.subTest(mode=mode):
                self.run_wrapper(entitlements=mode, expected=1)

    def test_install_failure_cannot_launch(self):
        self.run_wrapper(install=7, expected=7)

    def test_launch_failure_reports_the_successful_install(self):
        result = self.run_wrapper(launch=1)
        self.assertIn("Installed.", result.stdout)


if __name__ == "__main__":
    unittest.main()

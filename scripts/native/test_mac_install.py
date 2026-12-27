"""Exercise app bundle replacement in a disposable directory, never in Applications."""
import contextlib
import importlib.util
import io
import plistlib
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("mac_install", Path(__file__).with_name("mac-install.py"))
installer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(installer)


@unittest.skipUnless(sys.platform == "darwin", "macOS renamex_np and ditto")
class InstallTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="berean-installer-test-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        isolated_lock = patch.object(installer.tempfile, "gettempdir", return_value=str(self.root))
        isolated_lock.start()
        self.addCleanup(isolated_lock.stop)
        self.product = self.root / "Output.app"
        self.target = self.root / "Test Native Dev.app"
        self.product.mkdir()
        (self.product / "stamp").write_text("new")
        # Process state is supplied by individual tests. Never inspect owner processes.
        process_state = patch.object(installer.subprocess, "check_output", return_value="")
        process_state.start()
        self.addCleanup(process_state.stop)

    @staticmethod
    def stamp(path):
        return (path / "stamp").read_text()

    def seed(self):
        self.target.mkdir()
        (self.target / "stamp").write_text("old")

    def install(self):
        with contextlib.redirect_stdout(io.StringIO()):
            installer.install(self.product, self.target)

    def test_install_swap_no_op(self):
        with patch.object(installer, "verify", side_effect=self.stamp):
            self.install()
            self.assertEqual(self.stamp(self.target), "new")
            (self.product / "stamp").write_text("newer")
            self.install()
            self.assertEqual(self.stamp(self.target), "newer")
            with patch.object(installer, "publish") as publish:
                self.install()
                publish.assert_not_called()
        self.assertEqual(set(self.root.iterdir()), {self.product, self.target, self.root / (installer.IDENTITY + ".install.lock")})

    def test_app_launched_while_staging(self):
        self.seed()
        app = str(self.target / "Contents/MacOS/BereanMac")
        for snapshots in [[app], ["", "  " + app + "\n"]]:
            with patch.object(installer, "verify", side_effect=self.stamp), \
                 patch.object(installer.subprocess, "check_output", side_effect=snapshots), \
                 self.assertRaisesRegex(ValueError, "quitting"):
                self.install()
            self.assertEqual(self.stamp(self.target), "old")

    def test_second_install_cannot_overwrite_newer_bundle(self):
        self.seed()
        def changing_target(path):
            if path not in (self.target, self.product):
                (self.target / "stamp").write_text("other update")
            return self.stamp(path)
        with patch.object(installer, "verify", side_effect=changing_target), \
             self.assertRaisesRegex(ValueError, "changed during staging"):
            self.install()
        self.assertEqual(self.stamp(self.target), "other update")

    def test_bad_staged_copy_rejected(self):
        self.seed()
        with patch.object(installer, "verify", side_effect=["new", "old", "corrupt"]), \
             self.assertRaisesRegex(ValueError, "staged application"):
            self.install()
        self.assertEqual(self.stamp(self.target), "old")

    def test_failed_postcheck_restores_old_bundle_or_no_install(self):
        for replacing in (False, True):
            if replacing:
                self.seed()
            checks = ["new", "old", "new", "old", "invalid"] if replacing else ["new", "new", "invalid"]
            with patch.object(installer, "verify", side_effect=checks), \
                 self.assertRaisesRegex(ValueError, "installed application"):
                self.install()
            self.assertEqual(self.target.exists(), replacing)
            if replacing:
                self.assertEqual(self.stamp(self.target), "old")

    def test_failed_rollback_preserves_previous_bundle_and_reports_location(self):
        self.seed()
        publish = installer.publish
        calls = []

        def fail_rollback(src, dst, replace):
            calls.append(src)
            if len(calls) == 2:
                raise OSError("rollback unavailable")
            publish(src, dst, replace)

        errors = io.StringIO()
        with patch.object(installer, "verify", side_effect=["new", "old", "new", "old", "invalid"]), \
             patch.object(installer, "publish", side_effect=fail_rollback), \
             contextlib.redirect_stderr(errors), self.assertRaisesRegex(ValueError, "Preserved recovery") as failure:
            self.install()
        recovery = list(self.root.glob(".berean-update-*/" + self.target.name))
        self.assertEqual(len(recovery), 1)
        self.assertEqual(self.stamp(recovery[0]), "old")
        self.assertEqual(self.stamp(self.target), "new")
        self.assertIn(str(recovery[0]), str(failure.exception))
        self.assertEqual(errors.getvalue(), "")

    def test_failed_exchange_does_not_keep_a_spurious_recovery_bundle(self):
        self.seed()
        with patch.object(installer, "verify", side_effect=self.stamp), \
             patch.object(installer, "publish", side_effect=OSError("exchange rejected")), \
             self.assertRaisesRegex(OSError, "exchange rejected"):
            self.install()
        self.assertEqual(self.stamp(self.target), "old")
        self.assertEqual(list(self.root.glob(".berean-update-*")), [])

    def test_do_not_follow_links_at_the_lock_path(self):
        (self.root / (installer.IDENTITY + ".install.lock")).symlink_to(self.product / "stamp")
        with self.assertRaises(OSError):
            self.install()
        self.assertFalse(self.target.exists())
        self.assertEqual(self.stamp(self.product), "new")

    def test_final_gap_replacement_is_restored(self):
        self.seed()
        newer = self.root / "Other.app"
        newer.mkdir()
        (newer / "stamp").write_text("other update")
        displaced = self.root / "Original.app"
        publish = installer.publish
        calls = []

        def concurrent_publish(src, dst, replace):
            if not calls:
                self.target.rename(displaced)
                newer.rename(self.target)
            calls.append(src)
            publish(src, dst, replace)

        with patch.object(installer, "verify", side_effect=self.stamp), \
             patch.object(installer, "publish", side_effect=concurrent_publish), \
             self.assertRaisesRegex(ValueError, "changed during publication"):
            self.install()
        self.assertEqual(self.stamp(self.target), "other update")
        self.assertEqual(self.stamp(displaced), "old")
        self.assertFalse(list(self.root.glob(".berean-update-*")))

    def test_changed_destination_after_swap_preserves_recovery(self):
        self.seed()
        newer = self.root / "Other.app"
        newer.mkdir()
        (newer / "stamp").write_text("other update")
        moved = self.root / "Moved.app"
        publish = installer.publish

        def concurrent_publish(src, dst, replace):
            publish(src, dst, replace)
            self.target.rename(moved)
            newer.rename(self.target)

        with patch.object(installer, "verify", side_effect=self.stamp), \
             patch.object(installer, "publish", side_effect=concurrent_publish) as mocked, \
             contextlib.redirect_stderr(io.StringIO()), self.assertRaisesRegex(ValueError, "Preserved recovery"):
            self.install()
        self.assertEqual(mocked.call_count, 1)
        self.assertEqual(self.stamp(self.target), "other update")
        recovery = list(self.root.glob(".berean-update-*/" + self.target.name))
        self.assertEqual(self.stamp(recovery[0]), "old")

    def test_concurrent_installer_lock_fails_without_staging(self):
        self.seed()
        with installer.installation_lock(), \
             patch.object(installer, "verify", side_effect=self.stamp), \
             self.assertRaisesRegex(ValueError, "Another Mac installer"):
            self.install()
        self.assertEqual(self.stamp(self.target), "old")
        self.assertFalse(list(self.root.glob(".berean-update-*")))

    def test_rejects_links_and_unrelated_identity_before_staging(self):
        self.target.symlink_to(self.product)
        with self.assertRaisesRegex(ValueError, "regular application"):
            installer.verify(self.target)
        info = self.product / "Contents" / "Info.plist"
        info.parent.mkdir()
        info.write_bytes(plistlib.dumps(dict(CFBundleIdentifier="com.berean.app", CFBundleExecutable="BereanMac")))
        with self.assertRaisesRegex(ValueError, "unrelated"):
            installer.verify(self.product)


if __name__ == "__main__":
    unittest.main()

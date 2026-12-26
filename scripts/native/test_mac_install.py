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
        self.product = self.root / "Output.app"
        self.target = self.root / "Test Native Dev.app"
        self.product.mkdir()
        (self.product / "stamp").write_text("new")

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
        self.assertEqual(set(self.root.iterdir()), {self.product, self.target})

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

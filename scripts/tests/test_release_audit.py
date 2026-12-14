import importlib.util
import pathlib
import plistlib
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("audit", pathlib.Path(__file__).parents[1] / "ios/audit-release.py")
audit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit)

class ReleaseAuditTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.app = pathlib.Path(self.temp.name) / "Example.app"
        self.app.mkdir()
        self.info = {"CFBundleExecutable": "Example", "VisionServiceURL": "https://api.menulet.app/v1/recognize"}
        self.write_info()
        (self.app / "Example").write_bytes(b"production")

    def write_info(self):
        (self.app / "Info.plist").write_bytes(plistlib.dumps(self.info))

    def test_clean_package(self):
        self.assertEqual(audit.audit(self.app), [])

    def test_development_code_is_rejected(self):
        (self.app / "Example").write_bytes(b"prefix\0XIAOJIUDAN_VISION_TOKEN\0-seed-two-recipes\0suffix")
        self.assertEqual(len(audit.audit(self.app)), 2)

    def test_widget_keeps_fonts_without_a_second_gallery(self):
        widget = self.app / "PlugIns" / "XiaojiudanWidgets.appex"
        art = widget / "Kit_Ink.bundle"
        (art / "Fonts").mkdir(parents=True)
        (widget / "Info.plist").write_bytes(plistlib.dumps({"CFBundleExecutable": "Widget"}))
        (widget / "Widget").write_bytes(b"production")
        (self.app / "Kit_Ink.bundle" / "Coast").mkdir(parents=True)
        self.assertEqual(audit.audit(self.app), [])
        for name in ("Bottles", "Coast"):
            (art / name).mkdir()
        self.assertEqual(audit.audit(self.app), [
            "Duplicated app artwork in widget: Bottles", "Duplicated app artwork in widget: Coast"
        ])

    def test_app_artwork_must_match_and_ship_once(self):
        source = self.app.parent / "source"
        for path in ("Coast/plates/glass.webp", "Coast/cover.jpg", "Bottles/label.webp"):
            for root in (source, self.app):
                (root / path).parent.mkdir(parents=True, exist_ok=True)
                (root / path).write_bytes(b"ink")
        self.assertEqual(audit.audit_artwork(self.app, source), [])
        (self.app / "Coast/plates/glass.webp").write_bytes(b"old")
        (self.app / "Bottles/label.webp").unlink()
        (self.app / "Kit_Ink.bundle/Bottles").mkdir(parents=True)
        self.assertEqual(len(audit.audit_artwork(self.app, source)), 3)

    def test_test_only_bar_reset_is_rejected(self):
        (self.app / "Example").write_bytes(b"-reset-coast")
        self.assertEqual(audit.audit(self.app), ["Example.app: development marker -reset-coast"])

    def test_test_resources_are_rejected(self):
        (self.app / "Menulet.storekit").touch()
        self.assertIn("Test-only resource", audit.audit(self.app)[0])

    def test_nonproduction_endpoint_is_rejected(self):
        self.info["VisionServiceURL"] = "http://localhost:8787/v1/recognize"
        self.write_info()
        self.assertEqual(audit.audit(self.app), ["Unexpected recognition endpoint"])

if __name__ == "__main__":
    unittest.main()

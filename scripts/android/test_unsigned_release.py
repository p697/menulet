"""Negative tests for delivery gates; no Gradle, device, keys or network required."""
import io
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import build_unsigned_release as release


class ReleaseGateTest(unittest.TestCase):
    def test_elf_rejects_4kb_or_incongruent_64bit_segments(self):
        def elf(alignment, virtual_address=0):
            header = bytearray(64)
            header[:6] = b"\x7fELF\x02\x01"
            struct.pack_into("<Q", header, 32, 64)
            struct.pack_into("<HH", header, 54, 56, 1)
            return io.BytesIO(header + struct.pack("<IIQQQQQQ", 1, 5, 0, virtual_address, 0, 1, 1, alignment))
        self.assertTrue(release.inspect_elf(elf(16384), "lib.so")["checked_16kb"])
        for alignment, virtual_address in ((4096, 0), (16384, 4096)):
            with self.assertRaisesRegex(ValueError, "not 16 KB aligned"):
                release.inspect_elf(elf(alignment, virtual_address), "lib.so")

    def test_bundle_rejects_signature_and_stale_asset(self):
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            source = folder / "locale.json"
            source.write_text('{"保存":"Save"}')
            bundle = folder / "app.aab"
            def write_bundle(signed=False, stale=False):
                with zipfile.ZipFile(bundle, "w") as archive:
                    archive.writestr("base/manifest/AndroidManifest.xml", b"manifest")
                    archive.writestr("base/dex/classes.dex", b"dex")
                    archive.writestr("base/assets/locale.json", b"{}" if stale else source.read_bytes())
                    if signed:
                        archive.writestr("META-INF/UPLOAD.RSA", b"signature")
            with patch.object(release, "expected_assets", return_value={"base/assets/locale.json": source}):
                write_bundle()
                self.assertTrue(release.inspect_bundle(bundle)["unsigned"])
                write_bundle(signed=True)
                with self.assertRaisesRegex(ValueError, "signing block"):
                    release.inspect_bundle(bundle)
                write_bundle(stale=True)
                with self.assertRaisesRegex(ValueError, "Stale or changed"):
                    release.inspect_bundle(bundle)

    def test_manifest_rejects_debug_flags_before_publishing_report(self):
        with tempfile.TemporaryDirectory() as directory:
            manifest = Path(directory) / "AndroidManifest.xml"
            for flag in ("debuggable", "testOnly"):
                manifest.write_text(f'''<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="{release.PACKAGE}">
                    <uses-sdk android:minSdkVersion="26" android:targetSdkVersion="36"/>
                    <application android:{flag}="true"/>
                </manifest>''')
                with self.assertRaisesRegex(ValueError, flag + "=true"):
                    release.inspect_manifest(manifest)


if __name__ == "__main__":
    unittest.main()

#!/usr/bin/env python3
"""Inspect the actual Release app (and, when supplied, its archive symbols/signing).
Usage: audit-release.py /path/to/Xiaojiudan.app [--archive /path/to/App.xcarchive]
A simulator bundle checks packaging; --archive also checks production App Attest.
"""
import argparse
import pathlib
import plistlib
import subprocess
import sys

MARKERS = (
    b"XCTestConfigurationFilePath", b"XIAOJIUDAN_VISION_TOKEN", b"XIAOJIUDAN_VISION_URL",
    b"MENULET_UI_SCAN_PHOTO", b"-seed-default-menus", b"-seed-brand-bottles",
    b"-seed-all-brand-bottles", b"-seed-brand-products", b"-seed-two-recipes",
    b"-reset-photo-consent", b"-reset-coast", b"-skip-onboarding", b"UITestSeed", b"CloudKitSchemaBootstrap",
)

def audit_artwork(app, resources):
    """A single byte-identical edition in the host, never in its extensions."""
    errors = []
    for name in ("Coast", "Bottles"):
        source = resources / name
        if not source.is_dir():
            errors.append(f"Missing artwork source: {name}")
            continue
        for path in source.rglob("*"):
            if path.suffix.lower() not in (".jpg", ".webp"):
                continue
            relative = path.relative_to(resources)
            copy = app / relative
            if not copy.is_file() or copy.read_bytes() != path.read_bytes():
                errors.append(f"Missing or changed artwork: {relative}")
        if (app / "Kit_Ink.bundle" / name).exists():
            errors.append(f"Duplicated app artwork in Ink: {name}")
    return errors


def audit(app, archive=None):
    errors = []
    bundles = [app, *app.glob("PlugIns/*.appex")]
    for bundle in bundles:
        info = plistlib.loads((bundle / "Info.plist").read_bytes())
        executable = bundle / info["CFBundleExecutable"]
        binary = executable.read_bytes()
        for marker in MARKERS:
            if marker in binary:
                errors.append(f"{bundle.name}: development marker {marker.decode()}")
        if bundle.name == "XiaojiudanWidgets.appex":
            for folder in ("Bottles", "Coast"):
                if (bundle / "Kit_Ink.bundle" / folder).exists() or (bundle / folder).exists():
                    errors.append(f"Duplicated app artwork in widget: {folder}")
        if bundle == app and info.get("VisionServiceURL") != "https://api.menulet.app/v1/recognize":
            errors.append("Unexpected recognition endpoint")
        if archive:
            dwarf = archive / "dSYMs" / (bundle.name + ".dSYM") / "Contents/Resources/DWARF" / info["CFBundleExecutable"]
            if not dwarf.exists():
                errors.append(f"Missing dSYM: {bundle.name}")
            else:
                symbols = subprocess.check_output(["nm", str(dwarf)], stderr=subprocess.DEVNULL)
                for name in (b"UITestSeed", b"CloudKitSchemaBootstrap"):
                    if name in symbols:
                        errors.append(f"{bundle.name}: development symbols {name.decode()}")
    for item in app.rglob("*"):
        if item.suffix in (".storekit", ".xctest") or item.name == "StoreKitTest.framework":
            errors.append(f"Test-only resource: {item.relative_to(app)}")
    if archive:
        signed = subprocess.run(["codesign", "-d", "--entitlements", ":-", str(app)], capture_output=True, check=True)
        entitlements = plistlib.loads(signed.stdout)
        if entitlements.get("com.apple.developer.devicecheck.appattest-environment") != "production":
            errors.append("App Attest entitlement is not production")
        if entitlements.get("application-identifier") != "C8TM82D73W.com.ziweiliu.xiaojiudan":
            errors.append("Unexpected signed application identifier")
    return errors

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=pathlib.Path)
    parser.add_argument("--archive", type=pathlib.Path)
    args = parser.parse_args()
    failures = audit(args.app, args.archive)
    failures += audit_artwork(args.app, pathlib.Path(__file__).resolve().parents[2] / "Kit/Sources/Ink/Resources")
    for failure in failures:
        print("FAIL:", failure)
    if not failures:
        print("PASS: Release endpoint, app artwork, widget contents and test-only exclusions checked" +
              ("; archive symbols and App Attest signing checked" if args.archive else ""))
    sys.exit(bool(failures))

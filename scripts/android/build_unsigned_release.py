#!/usr/bin/env python3
"""Build and inspect an unsigned, minified AAB. Does not sign, install or upload."""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile

ROOT = Path(__file__).resolve().parents[2]
ANDROID = ROOT / "android"
APP = ANDROID / "app"
PACKAGE = "com.ziweiliu.xiaojiudan"
NS = "{http://schemas.android.com/apk/res/android}"
WRAPPER_SHA = "55243ef57851f12b070ad14f7f5bb8302daceeebc5bce5ece5fa6edb23e1145c"
DISTRIBUTION_SHA = "2ab2958f2a1e51120c326cad6f385153bb11ee93b3c216c5fccebfdfbb7ec6cb"
LABEL_ENUMS = ("Glassware", "Method", "Ice", "Garnish", "Flavor", "Occasion")


def stream_sha256(stream) -> str:
    digest = hashlib.sha256()
    for chunk in iter(lambda: stream.read(1024 * 1024), b""):
        digest.update(chunk)
    return digest.hexdigest()


def sha256(path: Path) -> str:
    with path.open("rb") as stream:
        return stream_sha256(stream)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def git(*args: str) -> str:
    return subprocess.check_output(["git", "-C", str(ROOT), *args], text=True).strip()


def verify_wrapper() -> None:
    wrapper = ANDROID / "gradle/wrapper"
    require(sha256(wrapper / "gradle-wrapper.jar") == WRAPPER_SHA, "Unexpected Gradle wrapper JAR checksum")
    properties = (wrapper / "gradle-wrapper.properties").read_text()
    require(f"distributionSha256Sum={DISTRIBUTION_SHA}" in properties, "Missing pinned Gradle distribution checksum")


def inspect_manifest(path: Path) -> dict:
    manifest = ET.parse(path).getroot()
    require(manifest.get("package") == PACKAGE, "Unexpected application ID")
    sdk = manifest.find("uses-sdk")
    require(sdk is not None and sdk.get(NS + "minSdkVersion") == "26", "Unexpected minimum SDK")
    require(int(sdk.get(NS + "targetSdkVersion", "0")) >= 36, "Target SDK must be at least 36")
    app = manifest.find("application")
    require(app is not None, "Missing application")
    for flag in ("debuggable", "testOnly"):
        require(app.get(NS + flag, "false") == "false", f"Release has {flag}=true")
    require(app.get(NS + "usesCleartextTraffic") == "false", "Cleartext traffic must be disabled")
    require(app.get(NS + "networkSecurityConfig") == "@xml/network_security_config", "Missing network policy")
    require(app.get(NS + "fullBackupContent") == "@xml/backup_rules", "Missing legacy backup rules")
    require(app.get(NS + "dataExtractionRules") == "@xml/data_extraction_rules", "Missing modern backup rules")
    components = [node for node in app if node.tag in ("activity", "service", "receiver", "provider")]
    require(not any(node.get(NS + "name") in (
        "androidx.compose.ui.tooling.PreviewActivity", "androidx.activity.ComponentActivity"
    ) for node in components), "Debug/test activity in release manifest")
    provider = next((node for node in components if node.get(NS + "name") == "androidx.core.content.FileProvider"), None)
    require(provider is not None and provider.get(NS + "exported") == "false", "FileProvider must not be exported")
    main = next((node for node in components if node.get(NS + "name") == PACKAGE + ".MainActivity"), None)
    require(main is not None, "Missing MainActivity")
    verified_filters = []
    for intent in main.findall("intent-filter"):
        actions = {node.get(NS + "name") for node in intent.findall("action")}
        categories = {node.get(NS + "name") for node in intent.findall("category")}
        for data in intent.findall("data"):
            if data.get(NS + "scheme") == "https" and data.get(NS + "host") == "menulet.app":
                require(intent.get(NS + "autoVerify") == "true", "Recipe HTTPS filter must request domain verification")
                require(data.get(NS + "pathPrefix") == "/r/", "Unexpected recipe link scope")
                require("android.intent.action.VIEW" in actions and {"android.intent.category.DEFAULT", "android.intent.category.BROWSABLE"} <= categories, "Incomplete HTTPS filter")
                verified_filters.append("https://menulet.app/r/")
    require(bool(verified_filters), "Missing HTTPS recipe filter")
    return {
        "package": PACKAGE, "version_code": manifest.get(NS + "versionCode"),
        "version_name": manifest.get(NS + "versionName"),
        "min_sdk": sdk.get(NS + "minSdkVersion"), "target_sdk": sdk.get(NS + "targetSdkVersion"),
        "permissions": sorted(node.get(NS + "name") for node in manifest.findall("uses-permission")),
        "exported_components": [{"name": node.get(NS + "name"), "permission": node.get(NS + "permission")} for node in components if node.get(NS + "exported") == "true"],
        "app_link_declarations": verified_filters, "domain_verification_tested": False,
    }


def inspect_elf(stream, name: str) -> dict:
    header = stream.read(64)
    require(header[:4] == b"\x7fELF", f"Invalid native library: {name}")
    elf_class = header[4]
    endian = "<" if header[5] == 1 else ">"
    if elf_class != 2:
        return {"path": name, "bits": 32, "checked_16kb": False}
    offset = struct.unpack_from(endian + "Q", header, 32)[0]
    entry_size, count = struct.unpack_from(endian + "HH", header, 54)
    require(entry_size >= 56 and count < 1024, f"Invalid ELF program header: {name}")
    alignments = []
    for index in range(count):
        stream.seek(offset + index * entry_size)
        entry = stream.read(56)
        require(len(entry) == 56, f"Truncated ELF program header: {name}")
        kind, _flags, file_offset, virtual_address, _physical, _size, _memory, alignment = struct.unpack(endian + "IIQQQQQQ", entry)
        if kind == 1:
            require(alignment >= 16384 and (virtual_address - file_offset) % 16384 == 0, f"64-bit ELF is not 16 KB aligned: {name}")
            alignments.append(alignment)
    require(bool(alignments), f"ELF has no loadable segments: {name}")
    return {"path": name, "bits": 64, "checked_16kb": True, "load_alignments": alignments}


def expected_assets() -> dict[str, Path]:
    result = {}
    for folder in (ROOT / "Kit/Sources/Catalog/Resources", ROOT / "Kit/Sources/Ink/Resources", APP / "src/main/assets"):
        for file in folder.rglob("*"):
            if file.is_file() and not any(part.startswith(".") for part in file.relative_to(folder).parts):
                result["base/assets/" + file.relative_to(folder).as_posix()] = file
    return result


def inspect_bundle(path: Path) -> dict:
    with zipfile.ZipFile(path) as bundle:
        names = set(bundle.namelist())
        require(len(names) == len(bundle.namelist()), "Duplicate entries in AAB")
        signatures = [name for name in names if re.fullmatch(r"META-INF/[^/]+\.(SF|RSA|DSA|EC)", name, re.IGNORECASE)]
        require(not signatures, "AAB contains a signing block; unsigned build required")
        require("base/manifest/AndroidManifest.xml" in names and "base/dex/classes.dex" in names, "Incomplete AAB")
        assets = expected_assets()
        missing = sorted(assets.keys() - names)
        require(not missing, f"Missing bundled assets: {missing[:10]}")
        for name, source in assets.items():
            with bundle.open(name) as stream:
                require(stream_sha256(stream) == sha256(source), f"Stale or changed bundled asset: {name}")
        native = []
        for name in sorted(names):
            if re.fullmatch(r"base/lib/[^/]+/[^/]+\.so", name):
                with bundle.open(name) as stream:
                    native.append(inspect_elf(stream, name))
        return {"sha256": sha256(path), "bytes": path.stat().st_size, "unsigned": True,
                "checked_asset_count": len(assets), "asset_contents_verified": True, "native_libraries": native,
                "generated_apk_zip_alignment_tested": False, "runtime_16kb_tested": False}


def inspect_mapping(path: Path) -> None:
    mapping = path.read_text()
    for enum in LABEL_ENUMS:
        name = PACKAGE + ".core." + enum
        require(re.search(r"^" + re.escape(name) + " -> " + re.escape(name) + r":$", mapping, re.MULTILINE) is not None,
                f"R8 changed or removed enum name used by L10n.label: {enum}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--offline", action="store_true", help="Use only cached Gradle dependencies")
    parser.add_argument("--gradle-arg", action="append", default=[], help="Extra Gradle option; use --gradle-arg=VALUE for values starting with -")
    parser.add_argument("--skip-build", action="store_true", help="Inspect existing output only; recorded explicitly in the report")
    parser.add_argument("--output-dir", type=Path, help="New output directory; never overwrites an earlier delivery")
    parser.add_argument("--source-description", default="Current working tree", help="Describe any local source overlay used for the build")
    args = parser.parse_args()
    verify_wrapper()
    timestamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S%fZ")
    output = (args.output_dir or ROOT / "artifacts/local/android-release" / timestamp).resolve()
    require(not output.exists(), "Output directory already exists; choose a new path")
    output.mkdir(parents=True)
    command = [str(ANDROID / "gradlew"), "--no-daemon", "--console=plain"]
    if args.offline:
        command.append("--offline")
    command += args.gradle_arg
    command += ["-PmenuletUnsignedRelease=true", ":app:lintRelease", ":app:bundleRelease"]
    if not args.skip_build:
        with (output / "build.log").open("w") as log:
            process = subprocess.Popen(command, cwd=ANDROID, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            assert process.stdout is not None
            for line in process.stdout:
                print(line, end="", flush=True)
                log.write(line)
            require(process.wait() == 0, f"Release build failed; see {output / 'build.log'}")
    aab = APP / "build/outputs/bundle/release/app-release.aab"
    manifests = list((APP / "build/intermediates/merged_manifests/release").glob("*/AndroidManifest.xml"))
    require(len(manifests) == 1, "Expected exactly one merged release manifest")
    mapping = APP / "build/outputs/mapping/release/mapping.txt"
    inspect_mapping(mapping)
    issues = ET.parse(APP / "build/reports/lint-results-release.xml").getroot().findall("issue")
    lint = {"errors": sum(issue.get("severity") in ("Error", "Fatal") for issue in issues),
            "warnings": sum(issue.get("severity") == "Warning" for issue in issues),
            "hints": sum(issue.get("severity") == "Hint" for issue in issues)}
    require(lint["errors"] == 0, "Release lint contains errors")
    report = {
        "created_at_utc": timestamp, "git_head": git("rev-parse", "HEAD"),
        "tracked_changes": git("diff", "--name-only", "HEAD").splitlines(),
        "source_description": args.source_description, "build_executed": not args.skip_build,
        "gradle_command": command, "manifest": inspect_manifest(manifests[0]),
        "aab": inspect_bundle(aab), "mapping_sha256": sha256(mapping),
        "lint": lint,
        "label_enum_names_preserved": list(LABEL_ENUMS),
        "signed": False, "installed": False, "uploaded": False,
    }
    for source, name in ((aab, "menulet-unsigned.aab"), (mapping, "mapping.txt"), (manifests[0], "AndroidManifest.xml")):
        shutil.copyfile(source, output / name)
    for name in ("lint-results-release.xml", "lint-results-release.html"):
        source = APP / "build/reports" / name
        if source.is_file():
            shutil.copyfile(source, output / name)
    (output / "report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
    print(f"Unsigned AAB verified: {output / 'menulet-unsigned.aab'}")
    print(f"SHA-256: {report['aab']['sha256']}")
    print("Signing, domain verification, APK ZIP alignment and 16 KB device execution remain separate checks.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError, zipfile.BadZipFile) as error:
        sys.exit(str(error))

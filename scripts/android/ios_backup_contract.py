#!/usr/bin/env python3
"""Run the actual iOS schema DTO, importer, Catalog models and ZIP reader with Swift CLI.

Only platform/module import lines are adapted. Validation and Codable implementations are
compiled from the current checkout, never duplicated in a hand-written compatibility model.
This does not build or exercise SwiftData, UIKit, app signing, or an iOS device.
"""
import hashlib
import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
SCRATCH = ROOT / ".agent-scratch" / "ios-backup-contract"


def main():
    if len(sys.argv) < 3 or sys.argv[1] not in {"generate", "validate"}:
        raise SystemExit("Usage: ios_backup_contract.py generate DIRECTORY | validate ARCHIVE [REFERENCE_ARCHIVE]")
    SCRATCH.mkdir(parents=True, exist_ok=True)
    export = ROOT / "App/Sources/Store/DataExport.swift"
    source = export.read_text()
    # Keep the original zipping implementation, nested Archive DTO and JSONValue Codable.
    start = source.index("    static func zipped(_ folder: URL)")
    generated_export = SCRATCH / "DataExport.swift"
    generated_export.write_text("import Foundation\nenum DataExport {\n" + source[start:])
    importer = ROOT / "App/Sources/Store/DataImport.swift"
    generated_import = SCRATCH / "DataImport.swift"
    generated_import.write_text("\n".join(line for line in importer.read_text().splitlines()
        if line not in {"import Catalog", "import Engine", "import SwiftData"}) + "\n")
    shim = SCRATCH / "BundleModule.swift"
    resource_path = json.dumps(str(ROOT / "Kit/Sources/Catalog/Resources"))
    shim.write_text("import Foundation\nextension Bundle { static let module = Bundle(path: " + resource_path + ")! }\n")
    catalog = sorted((ROOT / "Kit/Sources/Catalog").glob("*.swift"))
    zip_reader = ROOT / "Kit/Sources/Engine/BackupZIP.swift"
    runner = ROOT / "scripts/android/IOSBackupContract.swift"
    binary = SCRATCH / "ios-backup-contract"
    command = ["xcrun", "swiftc", "-parse-as-library", "-swift-version", "6", "-module-name", "MenuletSchemaContract",
        "-module-cache-path", str(SCRATCH / "module-cache"), *map(str, catalog), str(zip_reader),
        str(generated_export), str(generated_import), str(shim), str(runner), "-o", str(binary)]
    subprocess.run(command, check=True)
    subprocess.run([str(binary), *sys.argv[1:]], check=True)
    if sys.argv[1] == "generate":
        files = [export, importer, zip_reader, *catalog]
        fingerprints = {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest() for path in files}
        (Path(sys.argv[2]) / "source-fingerprints.json").write_text(json.dumps(fingerprints, indent=2) + "\n")


if __name__ == "__main__":
    main()

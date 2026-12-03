#!/usr/bin/env python3
"""Check shipped translations against the current catalog and localized Swift call sites."""
import argparse
import json
import re
from pathlib import Path

from assemble import INTENT_KEYS, LANGUAGES, SHORTCUT_KEYS, native_tables, placeholders
from strings import ROOT, files, key, tokens


def read(path):
    return json.loads(path.read_text())


def catalog_strings(value, field=None):
    display_fields = {"name", "tagline", "story", "steps", "tips", "versionName", "sourceNote", "note", "brand"}
    if isinstance(value, dict):
        for child_field, child in value.items():
            yield from catalog_strings(child, child_field)
    elif isinstance(value, list):
        for child in value:
            yield from catalog_strings(child, field)
    elif isinstance(value, str) and field in display_fields and re.search(r"[\u3400-\u9fff]", value):
        yield value


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--locale", action="append", choices=LANGUAGES)
    parser.add_argument("--app-bundle", type=Path, help="Also verify the actual built app and embedded widget, not only source files.")
    args = parser.parse_args()
    resources = ROOT / "Kit/Sources/Catalog/Resources"
    current, counted = set(), set()
    for path in resources.glob("*.json"):
        if not path.name.startswith("locale-"):
            current.update(catalog_strings(read(path)))
    for path in files():
        text = path.read_text()
        for start, _, parts, _ in tokens(text):
            call = re.search(r"(?:L10n\.(tr|plural|count)|(CountText))\(\s*$", text[max(0, start - 30):start])
            if call:
                # A counted sentence is read in its plural forms (listed below); only `tr` reads the plain key.
                (counted if call.group(1) in ("plural", "count") or call.group(2) else current).add(key(parts))
    manifests = ROOT / "docs/localization"
    expected = set(current)
    listed = set()
    for name in ("catalog", "ui", "ui-supplement", "review", "finishing"):
        listed.update(entry["source"] for entry in read(manifests / (name + ".json")))
    expected |= listed
    native = read(manifests / "native-ui.json")
    # Plural forms are checked only for what plurals.json lists, so every counted call site has to be listed there.
    plural_lists = read(manifests / "plurals.json")
    plurals = set(plural_lists["sources"])
    pluralized = plurals | {entry["source"] for entry in plural_lists["counts"]["sources"]}
    errors = [f"not listed in docs/localization/plurals.json: {source}" for source in sorted(counted - pluralized)]
    for language in args.locale or LANGUAGES:
        path = resources / f"locale-{language}.json"
        if not path.exists():
            errors.append(f"{language}: missing language resource")
            continue
        table = read(path)
        missing = expected - table.keys()
        errors.extend(f"{language}: missing {source}" for source in sorted(missing))
        # A translation only in the shipped table is lost the next time assemble.py runs.
        unlisted = {source for source in table if source not in listed and source not in native.get(language, {})
                    and source.split("|")[0] not in plurals}
        errors.extend(f"{language}: {source} is in no source list; add it to native-ui.json" for source in sorted(unlisted))
        for source, translation in table.items():
            if not isinstance(translation, str) or not translation.strip():
                errors.append(f"{language}: blank {source}")
            elif placeholders(source) != placeholders(translation):
                errors.append(f"{language}: placeholders changed in {source}")
            elif language not in ("zh-Hant", "ja") and translation == source and re.search(r"[\u3400-\u9fff]", source):
                errors.append(f"{language}: untranslated Chinese {source}")
        if args.app_bundle:
            for target in (args.app_bundle, args.app_bundle / "PlugIns/XiaojiudanWidgets.appex"):
                bundled = target / "Kit_Catalog.bundle" / path.name
                if not bundled.exists() or bundled.read_bytes() != path.read_bytes():
                    errors.append(f"{language}: missing or stale translation in {target.name}")
        print(f"{language}: {len(table)} translations, {len(current)} current source strings checked")
    # The tables iOS reads itself, Simplified Chinese included, must be what assemble.py writes from the current sources.
    for language in [*(args.locale or LANGUAGES), "zh-Hans"]:
        path = resources / f"locale-{language}.json"
        table = read(path) if path.exists() else {}
        for name, text in native_tables(language, lambda source: table.get(source, source)).items():
            file = ROOT / name
            if not file.exists() or file.read_text() != text:
                errors.append(f"{language}: {name} is missing or out of date; run assemble.py")
            if args.app_bundle:
                target = args.app_bundle / "PlugIns/XiaojiudanWidgets.appex" if name.startswith("App/Widget/") else args.app_bundle
                if not (target / file.parent.name / file.name).exists():
                    errors.append(f"{language}: missing {file.name} in {target.name}")
    # Those tables translate the App Intents strings, so the Swift source and assemble.py must list the same ones.
    intents = set()
    for path in (ROOT / "App/Sources/Intents").rglob("*.swift"):
        text = path.read_text()
        intents.update(key(parts) for start, _, parts, _ in tokens(text)
                       if re.search(r"[\u3400-\u9fff]", key(parts)) and not re.search(r"L10n\.\w+\(\s*$", text[max(0, start - 30):start]))
    errors.extend(f"App Intents string not in assemble.py's INTENT_KEYS or SHORTCUT_KEYS (or listed but unused): {source}"
                  for source in sorted(intents ^ {*INTENT_KEYS, *SHORTCUT_KEYS}))
    if args.app_bundle:
        for path in resources.glob("*.json"):
            if path.name.startswith("locale-"):
                continue
            for target in (args.app_bundle, args.app_bundle / "PlugIns/XiaojiudanWidgets.appex"):
                bundled = target / "Kit_Catalog.bundle" / path.name
                if not bundled.exists() or bundled.read_bytes() != path.read_bytes():
                    errors.append(f"Missing or stale catalog {path.name} in {target.name}")
    if errors:
        raise SystemExit("\n".join(errors))
    print("All selected bundled languages cover the current sources and preserve placeholders.")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Let a kept build recognise the files it was made from.

A fresh checkout dates every file today, so a build kept from the last run would start over. `save` notes the contents and
date of each file, `restore` gives a file whose contents are unchanged its old date back.

Usage: dates.py save|restore NOTES.json FOLDER...
"""
import hashlib
import json
import os
import pathlib
import subprocess
import sys


def files(folders):
    names = subprocess.check_output(["git", "ls-files", "-z", "--", *folders]).decode().split("\0")
    return [name for name in names if name and os.path.isfile(name)]


def digest(name):
    return hashlib.sha256(pathlib.Path(name).read_bytes()).hexdigest()


def save(notes, folders):
    kept = {name: [digest(name), os.stat(name).st_mtime_ns] for name in files(folders)}
    notes.write_text(json.dumps(kept))


def restore(notes, folders):
    if not notes.exists():
        return print("No earlier build")
    kept, same, names = json.loads(notes.read_text()), 0, files(folders)
    for name in names:
        if name in kept and digest(name) == kept[name][0]:
            os.utime(name, ns=(kept[name][1], kept[name][1]))
            same += 1
    print(f"{same} of {len(names)} files unchanged")


if __name__ == "__main__":
    {"save": save, "restore": restore}[sys.argv[1]](pathlib.Path(sys.argv[2]), sys.argv[3:])

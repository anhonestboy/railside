#!/usr/bin/env python3
"""Builds examples/plugins/index.json, the plugin catalog Railside reads in Settings → Plugins.

    python3 scripts/plugin-index.py           # rewrite the index
    python3 scripts/plugin-index.py --check   # CI: fail if the index is out of date or a plugin is invalid

Every folder of examples/plugins with a manifest.json is a catalog entry. All its files are listed
with their SHA-256 (Railside verifies them on install), except screenshot.png, which is only shown
in the catalog. A plugin needs: manifest.json with "name" and "description", and a run.sh.
"""
import hashlib
import json
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "examples", "plugins")
INDEX = os.path.join(ROOT, "index.json")
ID = re.compile(r"^[a-z0-9_-]{1,64}$")


def fail(message):
    print(f"✗ {message}", file=sys.stderr)
    sys.exit(1)


def entry(folder):
    path = os.path.join(ROOT, folder)
    with open(os.path.join(path, "manifest.json")) as handle:
        manifest = json.load(handle)
    if not ID.match(folder):
        fail(f"{folder}: plugin folders use lowercase letters, digits, - and _")
    for key in ("name", "description"):
        if not manifest.get(key):
            fail(f"{folder}/manifest.json: missing \"{key}\"")
    if "id" in manifest and manifest["id"] != folder:
        fail(f"{folder}/manifest.json: id doesn't match the folder name")
    if not os.path.exists(os.path.join(path, "run.sh")):
        fail(f"{folder}: missing run.sh")

    files = []
    for directory, subdirs, names in os.walk(path):
        subdirs[:] = sorted(d for d in subdirs if not d.startswith("."))
        for name in sorted(names):
            if name.startswith(".") or name in ("status.json", "settings.json", "screenshot.png"):
                continue
            full = os.path.join(directory, name)
            with open(full, "rb") as handle:
                digest = hashlib.sha256(handle.read()).hexdigest()
            files.append({"path": os.path.relpath(full, path), "sha256": digest})

    result = {
        "id": folder,
        "name": manifest["name"],
        "description": manifest["description"],
        "author": manifest.get("author"),
        "symbol": manifest.get("symbol"),
        "tags": manifest.get("tags", []),
    }
    platforms = manifest.get("platforms")
    if platforms is not None:
        if not platforms or any(p not in ("macos", "linux") for p in platforms):
            fail(f"{folder}/manifest.json: \"platforms\" lists \"macos\" and/or \"linux\"")
        result["platforms"] = platforms
    if os.path.exists(os.path.join(path, "screenshot.png")):
        result["screenshot"] = f"{folder}/screenshot.png"
    result["files"] = files
    return {key: value for key, value in result.items() if value is not None}


def build():
    folders = sorted(f for f in os.listdir(ROOT)
                     if os.path.isfile(os.path.join(ROOT, f, "manifest.json")))
    return {"version": 1, "plugins": [entry(f) for f in folders]}


if __name__ == "__main__":
    text = json.dumps(build(), indent=2, ensure_ascii=False) + "\n"
    if "--check" in sys.argv:
        current = open(INDEX).read() if os.path.exists(INDEX) else ""
        if current != text:
            fail("examples/plugins/index.json is out of date: run python3 scripts/plugin-index.py")
        print("✓ plugin index up to date")
    else:
        with open(INDEX, "w") as handle:
            handle.write(text)
        print(f"✓ {os.path.relpath(INDEX)}: {text.count('\"id\"')} plugins")

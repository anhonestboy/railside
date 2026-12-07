#!/usr/bin/env python3
"""Lists every L("…") key in Sources/ and checks Resources/<lang>.lproj/Localizable.strings covers it.
Usage: python3 scripts/check-l10n.py [lang]   (default: it)"""
import pathlib, re, sys
lang = sys.argv[1] if len(sys.argv) > 1 else "it"
root = pathlib.Path(__file__).resolve().parent.parent
keys = set()
for f in (root / "Sources").rglob("*.swift"):
    text = f.read_text()
    found = [m.group(1) for m in re.finditer(r'\bL\("((?:[^"\\]|\\.)*)"', text)]
    for m in re.finditer(r'\bLp\("((?:[^"\\]|\\.)*)",\s*"((?:[^"\\]|\\.)*)"', text):
        found += [m.group(1), m.group(2)]
    for key in found:
        keys.add(key.encode().decode("unicode_escape") if "\\" in key else key)
strings = (root / "Resources" / f"{lang}.lproj" / "Localizable.strings").read_text(encoding="utf-8")
have = {m.group(1) for m in re.finditer(r'^"((?:[^"\\]|\\.)*)"\s*=', strings, re.M)}
missing = sorted(keys - have)
unused = sorted(have - keys)
print(f"{len(keys)} keys, {len(missing)} missing, {len(unused)} unused")
for k in missing: print("  missing:", k)
for k in unused: print("  unused: ", k)
sys.exit(1 if missing else 0)

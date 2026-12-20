#!/usr/bin/env python3
"""Build the two language files and rewrite the iOS sources to use keys.

Inputs:
  /tmp/zh_translations.json  (machine translations, see fetch_translations.py)
  tools/localization/overrides.json  (reviewed UI wording)

Outputs:
  ios/Localization/tr-TR.json
  ios/Localization/en-US.json
  /tmp/nclr_source_map.json  (Chinese literal -> key, used by rewrite_sources.py)
"""
import hashlib
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CACHE = "/tmp/zh_translations.json"
OVERRIDES = os.path.join(ROOT, "tools/localization/overrides.json")
CJK = re.compile(r"[\u4e00-\u9fff]")
# These literals are persisted configuration keys, not interface text.
KEEP_LITERALS = {
    '{\\n  \\"必须使用正版账户\\": true,\\n  \\"离线登录需要正版账户\\": false\\n}\\n',
    "必须使用正版账户",
    "离线登录需要正版账户",
}


def cleanup(text):
    text = text.strip()
    text = re.sub(r"^&", "", text)
    text = re.sub(r"\\tF[0-9]+", "", text)
    text = re.sub(r"[ \t]+", " ", text)
    return text.strip()


def brand(text):
    text = text.replace("NCLR Launcher", "KTAN Launcher")
    text = re.sub(r"\bNCLR\b", "KTAN Launcher", text)
    text = text.replace("KTAN Launcher Launcher", "KTAN Launcher")
    return text


def slug(text):
    s = re.sub(r"[^a-zA-Z0-9]+", ".", text.lower()).strip(".")
    parts = [p for p in s.split(".") if p][:5]
    s = ".".join(parts) or "text"
    return s[:42].strip(".")


def main():
    cache = json.load(open(CACHE, encoding="utf-8"))
    overrides = json.load(open(OVERRIDES, encoding="utf-8"))
    strings = {}
    for zh, t in cache.items():
        if zh in KEEP_LITERALS:
            continue
        if zh in overrides:
            en, tr = overrides[zh]
        else:
            en, tr = cleanup(t.get("en", "")), cleanup(t.get("tr", ""))
        en, tr = brand(en), brand(tr)
        if not en or not tr or CJK.search(en) or CJK.search(tr):
            print("MISSING OR CHINESE TRANSLATION:", repr(zh), repr(en), repr(tr))
            sys.exit(1)
        strings[zh] = (en, tr)

    keys = {}
    used = {}
    for zh in sorted(strings, key=lambda z: (strings[z][0].lower(), z)):
        en = strings[zh][0]
        base = "ui." + slug(en)
        count = used.get(base, 0) + 1
        used[base] = count
        key = base if count == 1 else f"{base}.{count}"
        # Guarantee a short, stable suffix if two very long titles collide.
        if len(key) > 48:
            key = key[:38].rstrip(".") + "." + hashlib.sha1(zh.encode()).hexdigest()[:6]
        while key in keys.values():
            key += "x"
        keys[zh] = key

    en_file = {keys[zh]: strings[zh][0] for zh in strings}
    tr_file = {keys[zh]: strings[zh][1] for zh in strings}
    assert set(en_file) == set(tr_file) and len(en_file) == len(strings)
    directory = os.path.join(ROOT, "ios/Localization")
    os.makedirs(directory, exist_ok=True)
    for name, table in (("en-US.json", en_file), ("tr-TR.json", tr_file)):
        with open(os.path.join(directory, name), "w", encoding="utf-8") as f:
            json.dump(table, f, ensure_ascii=False, indent=2, sort_keys=True)
            f.write("\n")
    with open("/tmp/nclr_source_map.json", "w", encoding="utf-8") as f:
        json.dump(keys, f, ensure_ascii=False, indent=1)
    print(f"{len(keys)} keys written to ios/Localization")


if __name__ == "__main__":
    main()

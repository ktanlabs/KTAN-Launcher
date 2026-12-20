#!/usr/bin/env python3
"""Replace Chinese UI literals in the iOS sources with NCLRT(@"key") calls."""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MAP = "/tmp/nclr_source_map.json"
FILES = [
    "ios/main_l1.m", "ios/NCLRDownloadCenter.swift", "ios/NCLRTouchpad.m",
    "ios/NCLRLauncherPageContent.swift", "ios/NCLRModCommunity.m",
    "ios/NCLRAccountSheets.swift", "ios/NCLRAuthSession.m", "ios/NCLRSidebar.swift",
    "ios/NCLRResourceDownloader.m", "ios/main.m", "ios/main_launcher.m",
    "ios/main_launcher_only.m",
]
CJK = re.compile(r"[\u4e00-\u9fff]")
LIT = re.compile(r'(@?)"((?:[^"\\]|\\.)*)"')
KEEP_LITERALS = {
    '{\\n  \\"必须使用正版账户\\": true,\\n  \\"离线登录需要正版账户\\": false\\n}\\n',
    "必须使用正版账户",
    "离线登录需要正版账户",
}


def main():
    keys = json.load(open(MAP, encoding="utf-8"))
    missing = set()
    for rel in FILES:
        path = os.path.join(ROOT, rel)
        if not os.path.exists(path):
            continue
        swift = rel.endswith(".swift")
        source = open(path, encoding="utf-8").read()

        def repl(match):
            at, text = match.group(1), match.group(2)
            if not CJK.search(text) or text in KEEP_LITERALS:
                return match.group(0)
            # Swift interpolation is rewritten explicitly where it occurs.
            if "\\(" in text:
                return match.group(0)
            key = keys.get(text)
            if not key:
                missing.add(text)
                return match.group(0)
            if swift:
                return f'NCLRT("{key}")'
            return f'NCLRT(@"{key}")'

        updated = LIT.sub(repl, source)
        if updated != source:
            open(path, "w", encoding="utf-8").write(updated)
            print("rewrote", rel)
    if missing:
        print("MISSING KEYS:", len(missing))
        for text in sorted(missing):
            print(repr(text))
        sys.exit(1)


if __name__ == "__main__":
    main()

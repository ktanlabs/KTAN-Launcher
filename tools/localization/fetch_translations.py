#!/usr/bin/env python3
"""Collect Chinese UI literals from the iOS sources and machine-translate them.

Results are cached in /tmp/zh_translations.json. The checked-in language files
are generated from the cache after review/fixes (see build_language_files.py).
"""
import concurrent.futures
import html
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FILES = [
    "ios/main_l1.m", "ios/NCLRDownloadCenter.swift", "ios/NCLRTouchpad.m",
    "ios/NCLRLauncherPageContent.swift", "ios/NCLRModCommunity.m",
    "ios/NCLRAccountSheets.swift", "ios/NCLRAuthSession.m", "ios/NCLRSidebar.swift",
    "ios/NCLRResourceDownloader.m", "ios/main.m", "ios/main_launcher.m",
    "ios/main_launcher_only.m",
]
CACHE = "/tmp/zh_translations.json"
CJK = re.compile(r"[\u4e00-\u9fff]")
LIT = re.compile(r'@?"((?:[^"\\]|\\.)*)"')
TOKEN = re.compile(r"(%[@%][0-9.]*[a-zA-Z]*|\\n|\\t)")


def collect():
    strings = {}
    for f in FILES:
        path = os.path.join(ROOT, f)
        if not os.path.exists(path):
            continue
        s = open(path, encoding="utf-8").read()
        for m in LIT.finditer(s):
            x = m.group(1)
            if CJK.search(x):
                strings.setdefault(x, []).append(f)
    return strings


def protect(text):
    parts = []

    def sub(m):
        parts.append(m.group(1))
        return f" ⟦{len(parts) - 1}⟧ "
    return TOKEN.sub(sub, text), parts


def restore(text, parts):
    for i, p in enumerate(parts):
        text = text.replace(f"⟦{i}⟧", p).replace(f"[{i}]", p)
    return text


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    return urllib.request.urlopen(req, timeout=20).read()


def translate(text, tl):
    protected, parts = protect(text)
    last = None
    for attempt in range(3):
        try:
            url = ("https://api.mymemory.translated.net/get?q="
                   + urllib.parse.quote(protected) + "&langpair=zh-CN|" + tl)
            data = json.loads(get(url))
            out = data.get("responseData", {}).get("translatedText", "")
            if out and "MYMEMORY WARNING" not in out and data.get("responseStatus") == 200:
                return restore(html.unescape(out), parts)
            last = out
        except Exception as e:  # noqa: BLE001
            last = str(e)
        time.sleep(0.6 + attempt)
    # Fallback provider.
    for attempt in range(2):
        try:
            url = ("https://clients5.google.com/translate_a/t?client=dict-chrome-ex&sl=zh-CN&tl="
                   + tl + "&q=" + urllib.parse.quote(protected))
            data = json.loads(get(url))
            out = data[0] if isinstance(data, list) else data
            if isinstance(out, list):
                out = out[0]
            if out:
                return restore(out, parts)
        except Exception as e:  # noqa: BLE001
            last = str(e)
        time.sleep(0.6 + attempt)
    return last or ""


def main():
    strings = collect()
    cache = json.load(open(CACHE, encoding="utf-8")) if os.path.exists(CACHE) else {}
    todo = [s for s in strings if s not in cache]
    print(f"{len(strings)} unique strings, {len(todo)} to translate", flush=True)
    lock = concurrent.futures.ThreadPoolExecutor(max_workers=5)

    def job(item):
        s, tl = item
        return s, tl, translate(s, tl)

    jobs = [(s, tl) for s in todo for tl in ("en", "tr")]
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
        for i, (s, tl, out) in enumerate(pool.map(job, jobs)):
            cache.setdefault(s, {})[tl] = out
            if i % 20 == 0:
                json.dump(cache, open(CACHE, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
                print(f"{i}/{len(jobs)}", flush=True)
    json.dump(cache, open(CACHE, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("done", flush=True)


if __name__ == "__main__":
    main()

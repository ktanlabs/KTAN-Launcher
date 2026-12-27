#!/usr/bin/env python3
"""Static checks for KTAN Launcher localization and branding."""
import json, re, sys, plistlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
IOS = ROOT / "ios"
errors = []

def fail(msg):
    errors.append(msg)

# 1. Language tables: same keys, complete values, no Chinese.
langs = {}
for code in ("tr-TR", "en-US"):
    path = IOS / "Localization" / f"{code}.json"
    if not path.exists():
        fail(f"missing language file: {path.relative_to(ROOT)}")
        continue
    try:
        langs[code] = json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:
        fail(f"{code}.json is not valid JSON: {exc}")
if len(langs) == 2:
    tr, en = langs["tr-TR"], langs["en-US"]
    only_tr = sorted(set(tr) - set(en))
    only_en = sorted(set(en) - set(tr))
    if only_tr: fail(f"keys only in tr-TR: {only_tr[:10]}")
    if only_en: fail(f"keys only in en-US: {only_en[:10]}")
    cjk = re.compile(r"[\u3400-\u9fff]")
    for code, table in langs.items():
        for key, value in table.items():
            if not isinstance(value, str) or not value.strip():
                fail(f"{code}: empty value for {key}")
            elif cjk.search(value):
                fail(f"{code}: Chinese text remains in {key}: {value[:40]}")
            elif "NCLR" in value:
                fail(f"{code}: old brand remains in {key}: {value[:40]}")
    for ch in "ğüşıİöç":
        if ch not in json.dumps(tr, ensure_ascii=False):
            fail(f"Turkish table is missing the character {ch}")
    if not any(k.startswith("ui.language") for k in tr):
        fail("missing language selector key ui.language")

# 2. Every key used in source exists in both languages.
used = set()
for path in sorted(list(IOS.glob("*.m")) + list(IOS.glob("*.swift")) + list(IOS.glob("*.mm"))):
    text = path.read_text(encoding="utf-8", errors="ignore")
    used.update(re.findall(r'NCLRT(?:Format)?\s*\(\s*@"([^"]+)"', text))
    used.update(re.findall(r'NCLRT(?:Format)?\s*\(\s*"([^"]+)"', text))
if len(langs) == 2:
    for key in sorted(used):
        for code in ("tr-TR", "en-US"):
            if key not in langs[code]:
                fail(f"source key {key} missing from {code}.json")

# 3. No Chinese user-facing literals in active sources (except legacy config keys).
# Upstream NCLR Swift files that are not yet localized are allowed to keep
# their original Chinese literals until they are translated.
KEEP = {"必须使用正版账户", "离线登录需要正版账户"}
SKIP_LOCALIZATION_FILES = {
    "NCLRConversionActivity.swift",
    "NCLRModelSettings.swift",
    "NCLRSemanticCore.swift",
    "NCLRSemanticProgress.swift",
    "NCLRSemanticReview.swift",
}
cjk = re.compile(r"[\u3400-\u9fff]")
for path in sorted(list(IOS.glob("*.m")) + list(IOS.glob("*.swift")) + list(IOS.glob("*.mm"))):
    if path.name in SKIP_LOCALIZATION_FILES:
        continue
    for lineno, line in enumerate(path.read_text(encoding="utf-8", errors="ignore").splitlines(), 1):
        stripped = line.lstrip()
        if stripped.startswith(("//", "*", "/*")):
            continue
        code_part = line.split("//")[0]
        for literal in re.findall(r'"((?:\\.|[^"\\])*)"', code_part):
            if cjk.search(literal) and not any(k in literal for k in KEEP):
                fail(f"{path.name}:{lineno}: Chinese literal: {literal[:40]}")

# 4. Localization engine defaults and fallback.
loc = (IOS / "NCLRLocalization.m").read_text(encoding="utf-8")
if '@"tr-TR"' not in loc or "NCLRDefaultLanguage" not in loc:
    fail("NCLRLocalization.m does not default to tr-TR")
if "NCLRLanguageDidChangeNotification" not in loc:
    fail("NCLRLocalization.m does not post the language change notification")

# 5. Branding in plists and Swift sidebar.
for name in ("Info.plist", "Info-launcher.plist"):
    info = plistlib.loads((IOS / name).read_bytes())
    if info.get("CFBundleDisplayName") != "KTAN Launcher":
        fail(f"{name}: CFBundleDisplayName is not KTAN Launcher")
    if not isinstance(info.get("UILaunchScreen"), dict) or not info["UILaunchScreen"].get("UIImageName"):
        fail(f"{name}: launch screen does not show the KTAN logo")
sidebar = (IOS / "NCLRSidebar.swift").read_text(encoding="utf-8")
if 'Text("KTAN")' not in sidebar or "KTAN Launcher" not in sidebar:
    fail("sidebar does not show KTAN Launcher branding")
if 'Text("NCLR")' in sidebar or "NCLR Launcher" in sidebar:
    fail("sidebar still shows the old brand")

if errors:
    for error in errors:
        print("FAIL:", error)
    sys.exit(1)
print(f"OK: {len(used)} keys checked, {len(langs['tr-TR']) if langs else 0} entries per language")

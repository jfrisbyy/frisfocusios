#!/usr/bin/env python3
"""Check the app's privacy manifest against what the app collects and uses.

Exit 0 only if PrivacyInfo.xcprivacy:
  - declares each collected data type the vision lists, with Linked and
    Tracking booleans and at least one purpose;
  - declares no tracking;
  - declares every required-reason API category the Swift sources use, each
    with at least one reason code.
"""
import plistlib, re, sys
from pathlib import Path

REQUIRED_TYPES = {
    "NSPrivacyCollectedDataTypeEmailAddress": "email",
    "NSPrivacyCollectedDataTypeName": "name",
    "NSPrivacyCollectedDataTypePhotosorVideos": "photos/videos",
    "NSPrivacyCollectedDataTypeContacts": "contacts (hashed)",
    "NSPrivacyCollectedDataTypeCoarseLocation": "coarse location",
    "NSPrivacyCollectedDataTypeCrashData": "crash data",
    "NSPrivacyCollectedDataTypePerformanceData": "performance data",
    "NSPrivacyCollectedDataTypeOtherUserContent": "user content",
}
# Required-reason API categories and source patterns that mean the app uses one.
API_PATTERNS = {
    "NSPrivacyAccessedAPICategoryUserDefaults": r"\bUserDefaults\b|@AppStorage\b",
    "NSPrivacyAccessedAPICategoryFileTimestamp": r"\.(creationDate|modificationDate|contentModificationDateKey|creationDateKey)\b|attributesOfItem\(",
    "NSPrivacyAccessedAPICategorySystemBootTime": r"\bsystemUptime\b|mach_absolute_time\(",
    "NSPrivacyAccessedAPICategoryDiskSpace": r"volumeAvailableCapacity|systemFreeSize|volumeTotalCapacity",
    "NSPrivacyAccessedAPICategoryActiveKeyboards": r"activeInputModes",
}

def main(path: str) -> int:
    p = Path(path)
    m = plistlib.loads(p.read_bytes())
    errs = []
    if m.get("NSPrivacyTracking") is not False:
        errs.append("NSPrivacyTracking must be false")
    declared = {}
    for e in m.get("NSPrivacyCollectedDataTypes", []):
        t = e.get("NSPrivacyCollectedDataType")
        declared[t] = e
        for k in ("NSPrivacyCollectedDataTypeLinked", "NSPrivacyCollectedDataTypeTracking"):
            if not isinstance(e.get(k), bool):
                errs.append(f"{t}: {k} missing")
        if e.get("NSPrivacyCollectedDataTypeTracking") is True:
            errs.append(f"{t}: declared as tracking")
        if not e.get("NSPrivacyCollectedDataTypePurposes"):
            errs.append(f"{t}: no purpose")
    for t, label in REQUIRED_TYPES.items():
        if t not in declared:
            errs.append(f"missing collected type {t} ({label})")
    apis = {a.get("NSPrivacyAccessedAPIType"): a.get("NSPrivacyAccessedAPITypeReasons") or []
            for a in m.get("NSPrivacyAccessedAPITypes", [])}
    src_root = p.parent
    sources = "\n".join(f.read_text(errors="ignore") for f in src_root.rglob("*.swift"))
    for cat, pat in API_PATTERNS.items():
        if re.search(pat, sources):
            if cat not in apis:
                errs.append(f"sources use {cat} but the manifest does not declare it")
            elif not apis[cat]:
                errs.append(f"{cat} declared without a reason code")
    for e in errs:
        print("FAIL:", e)
    if not errs:
        print(f"privacy manifest ok: {len(declared)} data types, {len(apis)} API categories")
    return 1 if errs else 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "ios-frisfocus/PrivacyInfo.xcprivacy"))

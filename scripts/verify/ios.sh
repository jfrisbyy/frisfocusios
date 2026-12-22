#!/usr/bin/env bash
# Verify a requirement or gap with named XCTest/XCUITest cases.
#   bash scripts/verify/ios.sh <ID> <Target/Class/testName> [more...]
# Fails unless every named test actually RAN and passed. xcodebuild alone
# exits 0 when an -only-testing name matches nothing, which would be a
# false pass for a test that hasn't been written yet.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
id="$1"; shift
[ "$#" -ge 1 ] || { echo "usage: ios.sh <ID> <Target/Class/test>..."; exit 64; }
command -v xcodebuild >/dev/null || { echo "xcodebuild not found: iOS checks run on macOS with Xcode 26."; exit 2; }
SCHEME="${SCHEME:-FrisFocus}"
# Optional machine knobs (where tests run, not what they check): a dedicated
# simulator and build folder, so two runners on one Mac don't collide.
SIM_UDID="${FF_SIM_UDID:-${SIM_UDID:-}}"
dd=(); [ -n "${FF_DERIVED_DATA:-}" ] && dd=(-derivedDataPath "$FF_DERIVED_DATA")
if [ -z "${SIM_UDID:-}" ]; then
  SIM_UDID=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
d=json.load(sys.stdin)["devices"]
c=[(rt,x) for rt,xs in d.items() if "iOS" in rt for x in xs if x.get("isAvailable") and "iPhone" in x["name"]]
c.sort(key=lambda p:p[0]); print(c[-1][1]["udid"] if c else "")')
fi
[ -n "$SIM_UDID" ] || { echo "No available iPhone simulator."; exit 2; }
bundle=".gaps/evidence/$id.xcresult"; rm -rf "$bundle"
only=(); for t in "$@"; do only+=("-only-testing:$t"); done
set +e
xcodebuild test -project ios-frisfocus/FrisFocus.xcodeproj -scheme "$SCHEME" \
  -destination "platform=iOS Simulator,id=$SIM_UDID" "${only[@]}" \
  -resultBundlePath "$bundle" ${dd[@]+"${dd[@]}"} -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO -quiet
rc=$?
set -e
[ -d "$bundle" ] || { echo "No result bundle; build failed (exit $rc)."; exit 1; }
xcrun xcresulttool get test-results tests --path "$bundle" --format json > "$bundle.tests.json"
python3 - "$bundle.tests.json" "$@" <<'PY'
import json, sys
data = json.load(open(sys.argv[1])); wanted = sys.argv[2:]
ran = {}
def walk(n, path):
    kind = n.get("nodeType", "")
    name = n.get("name", "")
    p = path + [name]
    if kind == "Test Case":
        ran["/".join(x for x in p if x)] = n.get("result", "")
    for c in n.get("children", []) or []:
        walk(c, p if kind in ("Unit test bundle", "UI test bundle", "Test Suite") else path)
for n in data.get("testNodes", []): walk(n, [])
bad = 0
for w in wanted:
    tgt, cls, test = (w.split("/") + ["", "", ""])[:3]
    hits = [r for k, r in ran.items() if k.startswith(f"{tgt}/{cls}") and (not test or k.split("/")[-1].startswith(test))]
    if not hits: print(f"NOT RUN: {w} (test does not exist?)"); bad += 1
    elif any(h != "Passed" for h in hits): print(f"FAILED: {w} -> {hits}"); bad += 1
    else: print(f"passed: {w}")
sys.exit(1 if bad else 0)
PY
exit $rc

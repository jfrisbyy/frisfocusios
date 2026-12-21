# iOS / SwiftUI verification

Requires Xcode command line tools (`xcode-select -p`). If missing: `xcode-select --install`.
All of this runs on macOS only.

## Detect scheme, targets and a simulator (don't hardcode)

```bash
xcodebuild -list -json                         # schemes and targets (add -workspace X.xcworkspace if any)
xcrun simctl list devices available -j | python3 -c '
import json,sys
d=json.load(sys.stdin)["devices"]
ios=[(rt,x) for rt,xs in d.items() if "iOS" in rt for x in xs if x["isAvailable"]]
ios.sort(key=lambda p:p[0]); rt,x=ios[-1]; print(x["udid"], x["name"])'
```

Use the UDID: `-destination 'platform=iOS Simulator,id=<UDID>'`. `install.sh --ios` writes the
detected scheme and UDID into `.gaps/env` (`SCHEME=`, `SIM_UDID=`). Every verify command and global check runs with the
variables from `.gaps/env` exported, so the templates below work as written.

## Templates (see `presets/ios-swiftui.json`)

```bash
# build (global_checks)
xcodebuild -scheme "$SCHEME" -destination "platform=iOS Simulator,id=$SIM_UDID" -quiet build

# one unit test
xcodebuild test -scheme "$SCHEME" -destination "platform=iOS Simulator,id=$SIM_UDID" \
  -only-testing:AppTests/SettingsTests/testToggleSaves \
  -resultBundlePath .gaps/evidence/G-003.xcresult -quiet

# one UI test + screenshot
xcodebuild test -scheme "$SCHEME" -destination "platform=iOS Simulator,id=$SIM_UDID" \
  -only-testing:AppUITests/OnboardingTests/testSkipPersists \
  -resultBundlePath .gaps/evidence/G-001.xcresult -quiet \
&& xcrun simctl io "$SIM_UDID" screenshot .gaps/evidence/G-001.png
```

Notes:
- `-resultBundlePath` fails if the bundle exists. Prefix with `rm -rf .gaps/evidence/G-001.xcresult &&`.
  Open it with `open .gaps/evidence/G-001.xcresult` to inspect failures and attachments.
- Always use `-only-testing` in verify commands. The gate re-runs passed gaps after code changes;
  a full UI suite per stop will hit the gate timeout.
- For a screenshot of a specific screen, take it inside the UI test (`XCTAttachment(screenshot:)`,
  kept in the `.xcresult`) or launch the app to that screen with a launch argument, then
  `xcrun simctl io booted screenshot`.
- Persisting across relaunch: in the UI test, `app.terminate(); app.launch()` and assert.
- Reset state between runs: `app.launchArguments += ["-resetState"]` handled in the app, or
  `xcrun simctl erase "$SIM_UDID"` (slow; avoid in verify commands).

## Always `owner: human`

- Real-device checks (camera, push on device, performance on hardware).
- Code signing, certificates, provisioning profiles, capabilities in the Developer portal.
- App Store Connect: app record, TestFlight groups, build upload approval, screenshots, review notes.
- Anything requiring an Apple ID login or 2FA.

Write the exact next step, e.g. "In App Store Connect > TestFlight, create internal group 'Beta'
and add build 1.0 (12)".

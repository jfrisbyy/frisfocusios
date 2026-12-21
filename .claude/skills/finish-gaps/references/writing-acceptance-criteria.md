# Writing acceptance criteria and verify commands

A gap is done when its `verify_command` exits 0. The criteria say what that command must prove.
The gate is only as strong as these two fields, and the human approves them, so make them sharp.

## Shape

One criterion = one observable outcome, in GIVEN / WHEN / THEN:

- GIVEN a new user WHEN they tap Skip THEN onboarding never shows again after relaunch
- GIVEN the network is offline WHEN the feed loads THEN an error state with a Retry button is shown
- GIVEN an empty account WHEN the list screen opens THEN the empty state text "No items yet" is shown
- GIVEN a slow response (>300 ms) WHEN the feed loads THEN a loading indicator is visible until data arrives

Cover, for every user-facing gap:
- the happy path,
- **empty** (no data, empty string, zero items),
- **error** (network failure, invalid input, permission denied),
- **loading** (in-flight state, double-submit),
- **edge** (boundaries, max length, unicode, relaunch/persistence).

If a state truly does not apply, say so in the description rather than dropping it silently.

## Bad vs good

| Bad | Why | Good |
|---|---|---|
| "Login works" | not testable | "GIVEN valid credentials WHEN Sign in is tapped THEN the Home tab is shown" |
| "Handle errors" | which? | "GIVEN the API returns 500 WHEN saving THEN the form keeps the input and shows 'Couldn't save'" |
| "Code is clean" | style, not behavior | drop it |
| "Fast" | no threshold | "GIVEN 1,000 rows WHEN the list renders THEN first frame < 500 ms in the perf test" |

## Verify commands

- Exit 0 only when the gap is done. A command that always exits 0 (`echo ok`, `|| true`) is worthless.
- Target one test case, not the whole suite. The gate re-runs it on every stop after code changes.
  - Python: `python3 -m pytest tests/test_onboarding.py::test_skip_persists -q` or
    `python3 -m unittest tests.test_onboarding.OnboardingTests.test_skip_persists`
  - Node: `npx jest src/onboarding.test.ts -t "skip persists"` / `npx vitest run src/x.test.ts -t name`
  - iOS: `xcodebuild test ... -only-testing:AppUITests/OnboardingTests/testSkipPersists`
- One gap may chain several tests: `cmd1 && cmd2`.
- Visual gaps: UI test asserts the element exists, then capture a screenshot into
  `$FINISH_GAPS_EVIDENCE_DIR/<id>.png`.
- The test may not exist yet at capture time; it must exist and pass at verify time.

## Owner

`human` only for: account access, signing/certificates, App Store Connect/TestFlight, payments,
real-device checks, native-speaker or legal review, product decisions. Everything else is `agent`.
Split mixed gaps: "G-004 Push notifications" becomes
"G-004 (agent) register + handle notification, tested with a simulated payload" and
"G-005 (human) upload APNs key in Apple Developer > Keys and paste the Key ID into Config.xcconfig".

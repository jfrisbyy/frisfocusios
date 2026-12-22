# Worker brief: FrisFocus iOS requirements

You implement a batch of requirements from `GAPS.json` (vision mode) in your own git worktree.
The orchestrator merges your branch and runs `gaps.py verify` itself.

## Read first
- `VISION.md`: the product. Every requirement traces to a section. Follow its principles:
  calm "witness, not judge" copy, private by default, nothing turns red or reads "late"/"failed".
- The requirement list: `python3 .gaps/bin/gaps.py status -v` (or read `GAPS.json` → `requirements`).
  Each requirement's `verify_command` names the exact test(s) that prove it. Those names are fixed:
  create exactly those test classes and methods (XCTest: `final class XTests: XCTestCase`, method
  `func testName()`). A class may already exist from another requirement; add to it.

## How the app is tested
- Test targets: `ios-frisfocus/FrisFocusTests` (unit, hosted in the app, `@testable import FrisFocus`)
  and `ios-frisfocus/FrisFocusUITests`. Files are picked up automatically (synchronized folders).
- **Stub backend (DEBUG only)**: `ios-frisfocus/FrisFocus/Harness/`. Every request to Supabase
  (PostgREST tables + RPCs, Storage, Edge Functions) and Rork Auth is answered in-process by
  `StubBackend.shared`: in-memory JSON tables with real PostgREST filter semantics (eq/neq/gt/
  gte/lt/lte/like/ilike/in/is/cs, not., or()/and(), order, limit/offset, single, insert, upsert
  with on_conflict, update, delete). No RLS: database rules are proven by SQL tests instead.
  - `backend.insert(table, rows)`, `setRows`, `rows(table)`, `onRPC(name){args,userId,b in .json(..)}`,
    `onFunction(name){body,userId,b in ...}`, `onRoute{req,b in ...}` (newest wins),
    `fail(name)` (500s), `delay(name, seconds:)` (hold replies so in-between states are visible; never rely on catching a sub-second UI state without it), `setOffline(true)`, `requests` (log: method/host/path/query/body/headers,
    `bodyJSON`), `clearRequests()`. `StubBackend.userId(fromAuthorization:)` reads the caller.
  - **Unit tests**: subclass `StubTestCase` (FrisFocusTests/Support). It resets the backend, installs
    default handlers and clears tokens. `signIn()` gives the harness person a session
    (`TestHarness.meId`). `requests(to: "/rest/v1/table", method: "POST")`.
    Use real objects (Store(), the real services); the stub is only the network boundary.
    `Store()` reads/writes `UserDefaults.standard`; set what you need explicitly in each test.
  - **UI tests**: `XCUIApplication.harness("<scenario>", reset: true, extra: [...])` then `launch()`.
    `relaunchKeepingState()` relaunches without wiping (stub server state persists too).
    Helpers: `element.waitToAppear(timeout)`, `waitToVanish`, `app.anyElement(containing:)`.
    Launch flags: `-FFOffline`, `-FFSignInAs <userId>` (who a UI sign-in becomes), `-FFNoAnimations`.
    UI sign-in works: the harness browser approves at once and the stub auth server issues tokens.
  - **Scenarios** (`Harness/HarnessScenarios.swift`): `fresh` (new install, welcome), `home`
    (signed in, seeded season "Album Season", tour/lessons done), `social` (home + friends Maya/
    Jun/Ola + parallel circle "Morning Pages"), `signedInNoSeason`, `expiredSession`, `deleteFails`.
    Add your own in a NEW file `Harness/Scenarios+<YourArea>.swift`:
    `extension HarnessExtraScenarios { static let <area>: [HarnessScenario] = [...] }`, wrapped in
    `#if DEBUG … #endif`, and append `+ <area>` to `HarnessExtraScenarios.list` (one-line change).
    Every file in Harness/ must open with `#if DEBUG` and close with `#endif`, and every reference
    to harness types outside Harness/ must sit inside `#if DEBUG` (HarnessTests enforces this).
  - Labels: many controls have no identifiers. Add `.accessibilityIdentifier(...)` where a test needs
    a stable handle; it is harmless in production. Two buttons are labelled "Profile" (use firstMatch).
- **Machine-wide test lock (mandatory):** this Mac can run only two test runs at once. Prefix EVERY
  xcodebuild / ios.sh / build.sh call with `bash /Users/jordanfrisby/.ff-locks/run.sh` (it waits for a
  free slot). Run only the tests you need. Don't leave background polling loops running.
- **Run tests** (your own simulator, never another worker's):
  `SIM_UDID=<your udid> bash scripts/verify/ios.sh <TAG> FrisFocusTests/Class/testName ...`
  It fails unless every named test ran and passed. Failures: 
  `bash .gaps/fails.sh .gaps/evidence/<TAG>.xcresult` (prints failure messages).
  Compile only: `xcodebuild build-for-testing -project ios-frisfocus/FrisFocus.xcodeproj -scheme FrisFocus -destination "generic/platform=iOS Simulator" -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO -quiet`
- **SQL rule tests**: `PG_BIN=/opt/homebrew/opt/postgresql@16/bin bash scripts/verify/sql.sh backend/tests/sql/<file>.sql`
  (throwaway Postgres with every file in backend/migrations applied). New schema = a NEW migration
  file in `backend/migrations/` (timestamped name sorting after the existing ones), plus the SQL test
  the requirement names (must contain `assert`). Look at existing tests for the style and the
  `shim` helpers for acting as a user.
- **After adding a migration**: run `PG_BIN=/opt/homebrew/opt/postgresql@16/bin bash scripts/types/regen.sh`
  (REQ-288 checks backend/types.ts) and add any NEW table to `pending_added` in
  backend/tests/sql/migrations_apply.sql (REQ-277). Don't reuse retired names like `onCaptureTap` (REQ-301).
- **Edge functions**: `bash scripts/verify/deno.sh <function> '<test name filter>'`.

## Rules (hard)
- Never write into the shared /private/tmp/claude-501/... scratchpad folder; keep scratch files in your
  worktree (gitignored) or under $TMPDIR with unique names.
- Test first: write the named test, run it, see it fail for the right reason, then implement.
- Real behavior only. Never mock the thing under test, never skip/disable/delete tests, never weaken
  an assertion to pass, never assert something vacuous. Never edit `GAPS.json`, `.gaps/bin`, the
  verify scripts' logic, or another requirement's criteria. Never run `gaps.py verify/approve/block`.
- Never apply migrations to the live Supabase project, never deploy or undeploy edge functions, never
  call the Supabase MCP tools. Never push.
- Commit your work on your worktree branch (code + tests only, no GAPS.json / PROGRESS.md / .gaps),
  one commit per requirement: `REQ-xxx: <requirement title>`. The orchestrator merges.
- Keep edits to big shared files (Store.swift, ContentView.swift, HomeView.swift) small and local;
  prefer new files / extensions. Don't reformat code you didn't change.
- If a requirement truly needs the human (an account, a key, an external API contract, a product
  decision), don't fake it: stop on that one and report the exact evidence and the human's next step.
- After each requirement, re-run its full verify command (with your SIM_UDID) and keep the tail.

## Report (under 25 lines)
Per requirement: DONE (commit sha, tests, last line of the verify output) or NEEDS-HUMAN (exact
evidence + exact next step) or STUCK (exact error, what you tried). Then your branch name.

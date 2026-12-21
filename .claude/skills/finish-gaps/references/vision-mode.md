# Vision mode: writing a requirements ledger that means 100%

The ledger is the contract. When every requirement is verified and a fresh audit is CLEAN, the
work is done. If something matters and is not in the ledger, it will not get built. So the
ledger has to be complete. That is the whole game.

## From vision to requirements

Go through each vision source paragraph by paragraph. For every sentence, ask: what would a person
check to agree this is true? Each answer is a requirement.

| Vision says | Requirements |
|---|---|
| "Users sign up with email or Google" | REQ: email sign-up creates an account and lands on Home. REQ: Google sign-in creates or links the account. REQ: duplicate email shows "Account exists, sign in". REQ: offline sign-up shows a retry state. |
| "The dashboard shows live usage" | REQ: dashboard shows current-period usage from the API. REQ: updates within 10 s of a new event. REQ: empty state for a new account. REQ: error state if the API fails, with Retry. |
| "It should feel fast" | REQ: first screen interactive < 2 s on the CI perf test. REQ: list of 1,000 items scrolls without dropped frames in the perf test. |
| "Admins can manage the team" | REQ: invite by email. REQ: remove member. REQ: change role. REQ: non-admins can't see the team page (403 / hidden). |
| "Architecture: event-driven, jobs are retried" | REQ: failed job is retried 3x with backoff (integration test). REQ: poison message goes to a dead-letter queue. |

Rules:
- **One checkable outcome per requirement.** If you'd need "and" to describe it, split it.
- **States are requirements:** empty, error, loading, offline, permission denied, first run,
  relaunch/persistence, max sizes.
- **Architecture claims are requirements too** when the vision states them. Verify them with an
  integration test, not by reading code.
- **Non-functional lines** (fast, secure, accessible) become measurable checks, or they become
  `--owner human` with a description of what the human should judge. Never drop them silently.
- Use `--area` to group, so `gaps progress` shows where the % is low.
- A real product usually needs 30–150 requirements. Five requirements for a whole app means the
  ledger is wrong, not that the app is small.

## Verify commands for requirements

A requirement's `verify_command` proves the requirement, not a code unit. Prefer, in this order:
1. An end-to-end/UI test of the user flow (Playwright, XCUITest, Espresso, API-level e2e).
2. An integration test against real components (DB, queue, HTTP layer).
3. A unit test, only when the requirement really is a pure rule.

It may chain: `npm run test:e2e -- -g "signup duplicate email" && npm run test:api -- signup`.
The test usually doesn't exist yet. That's expected. Gaps under the requirement create it.

## Gaps vs requirements

- **Requirement**: what must be true for the vision (locked at approval).
- **Gap**: a unit of work toward a requirement (add freely, `--requirement REQ-...` required).
  For example, REQ-014 "Invite by email" might need G-031 (invite API endpoint plus test), G-032 (email
  template and sending, with a test using the local mail catcher) and G-033 (team page invite form, UI test).

A requirement is verified with `gaps verify REQ-014` once its gaps are done. Its own command must pass.

## Owner: human

Only for: account access, API keys and secrets, payments, signing/certificates, store listings,
real-device checks, legal or native-language review, and product decisions the vision doesn't settle.
Put the exact next step in `--description`. Split mixed items: the agent builds the integration
against a sandbox/mock server with tests, and the human pastes the production key.

## Before asking for approval

Run the vision-auditor in **ledger-check** mode and add everything it says is missing. Then show:
- `gaps progress` (the starting %; often low, and that's the honest number),
- `gaps status -v`,
- and say the ledger defines 100%.

## During the audit loop

The auditor is adversarial on purpose. Expect the first audits to find work. Each round:
add gaps, work them, re-verify, re-audit. `config.max_audit_rounds` (default 10) caps the loop. If
the cap is hit, the gate lets you stop and writes STALLED. Tell the human exactly which areas keep
failing and why.

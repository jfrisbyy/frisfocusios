# FrisFocus requirements ledger: review copy

Generated from `GAPS.json` by `scripts/ledger_review.py`. Do not edit by hand; it is rebuilt when the ledger changes.

**Status:** NOT APPROVED (waiting for you) · 393 requirements · 381 for Claude · 12 for you · 327 checked on your Mac (Xcode) · 54 checked anywhere (Deno, Postgres, code checks)

## How to read this

- This ledger **is** the definition of 100%. When every requirement is verified and a fresh audit is CLEAN, FrisFocus is finished. Anything missing here will not get built, so look for gaps, not just errors.
- Each requirement is one thing a person could check, written GIVEN / WHEN / THEN.
- **Check** says how it is proven. Every iOS check runs named tests through `scripts/verify/ios.sh`, which fails unless each named test actually ran and passed; most of those tests don't exist yet, and writing them is part of the work.
- **Runs on** says where that check can run: *Mac* (Xcode 26 + a simulator), *here* (any machine with Deno and Postgres 16), or *you* (owner-only items).
- After you approve, the requirements are locked. Claude can add work items under them but can't remove or weaken any.

## Before you approve: where the build phase must run

The Stop gate is a hook. It runs on the machine that runs the Claude Code session. If the build phase runs as a **cloud** session with your Mac attached through Remote Control, the gate runs in the cloud Linux container, where `xcodebuild` doesn't exist, so every stop fails the build check. **Run the build phase as a Claude Code session on your Mac** (Claude Code in a terminal, or a local session in the desktop app, opened in this repo), with Xcode 26, Deno (`brew install deno`) and Postgres 16 (`brew install postgresql@16`, then put its `bin` on PATH or set `PG_BIN`).

## To approve

```bash
python3 .gaps/bin/gaps.py approve
```

## Decisions from the ledger check

Recorded in VISION.md and the ledger: milestone shares never show points; time-boxed circles close with a pacts-style closing card and the owner can extend or restart; tappable people also cover the Golden Hour wall, grove trees, Discover/search/contact rows, Recent activity and cheers.

## Known limits of the checks

- **Account deletion of storage objects** (REQ-012) is tested against a stubbed storage client: it proves the function asks to delete every object, not that Supabase did. The real-device/live check is part of the release drift check (REQ-291).
- **"For everyone" outcomes** (requests, invitations, contributions, RSVPs, pacts, unsend, presence) are proven by a client test plus a database rule test, not by two simulators at once.
- **Several requirements bundle related outcomes** under one or a few named tests (e.g. push routing, the quick card, plan reminders). A failure names the test; the test's own assertions say which part.
- **Timing** (REQ-296) uses the median of 5 runs to keep the 500 ms bar from flaking.
- The ledger-check audit is in `.gaps/audit.md` (written by the fresh auditor, never by hand).

## Summary by area

| Area | Requirements | For you |
|---|---|---|
| Accounts | 17 | 0 |
| Onboarding | 30 | 0 |
| Demo | 3 | 0 |
| Navigation | 19 | 0 |
| Sun & day | 15 | 0 |
| Tasks & plan | 16 | 0 |
| Scoring rules | 9 | 0 |
| Needs You & AI | 11 | 0 |
| Focus | 14 | 0 |
| Notes & capture | 13 | 0 |
| Milestones | 11 | 0 |
| Seasons | 36 | 0 |
| Friends | 17 | 0 |
| Privacy | 6 | 0 |
| Circles | 24 | 0 |
| Circle events | 9 | 0 |
| Golden Hour | 16 | 0 |
| Pacts | 7 | 0 |
| Proofs & messages | 9 | 0 |
| Proof library | 5 | 0 |
| Stories | 12 | 0 |
| Share & cheers | 8 | 0 |
| Moderation | 6 | 0 |
| Tappable profiles | 13 | 0 |
| Notifications | 8 | 0 |
| Widget | 2 | 0 |
| Cadence | 5 | 1 |
| Sync & offline | 5 | 0 |
| Backend | 17 | 1 |
| Quality | 11 | 2 |
| Retire | 3 | 0 |
| Release (human) | 10 | 8 |
| Profile | 6 | 0 |

## Items only you can do

| ID | Area | Item | Exact next step |
|---|---|---|---|
| REQ-271 | Cadence | Decide Cadence's product relationship | Owner decision: write the Cadence product relationship into VISION.md §27, then run `python3 .gaps/bin/gaps.py confirm <this REQ>`. |
| REQ-291 | Backend | Drift check before release | Before each release: compare `supabase functions list` and `supabase migration list` for project pgrsrgctuclcmbhqnlqo against the repo (or ask Claude to compare via the Supabase connector), deploy/apply anything missing, then confirm this REQ. |
| REQ-298 | Quality | App Store privacy labels match the manifest | In App Store Connect → App Privacy, enter labels matching ios-frisfocus/PrivacyInfo.xcprivacy (Claude keeps the manifest correct under the agent requirement), then confirm this REQ. |
| REQ-302 | Release (human) | Family Controls (Distribution) entitlement | Request the Family Controls (Distribution) entitlement at developer.apple.com/contact/request/family-controls-distribution for com.frisfocus.app. Start first: weeks of lead time. |
| REQ-303 | Release (human) | Signing team and App Store Connect record | Set DEVELOPMENT_TEAM for the FrisFocus and widget targets in Xcode (Signing & Capabilities) and create the App Store Connect app record for com.frisfocus.app. |
| REQ-304 | Release (human) | Hosted legal pages and support mailbox | Publish the Privacy Policy and Terms from LegalView at the URLs in LegalContact, create support@frisfocus.app, and name the legal entity and governing law in both documents. |
| REQ-305 | Release (human) | Supabase secrets | Set APNS_KEY_ID, APNS_TEAM_ID, APNS_PRIVATE_KEY, APNS_BUNDLE_ID=com.frisfocus.app, OPENROUTER_API_KEY and MODERATOR_USER_IDS in the Supabase project's function secrets (INVITE_INSTALL_URL once there's a TestFlight/App Store link). |
| REQ-306 | Release (human) | Crash reporting account | Create a Sentry project and provide its DSN (as a new FRISFOCUS_* config key) so the SDK can be wired. |
| REQ-307 | Release (human) | Staging Supabase project | Decide on and provision a separate staging project; point FRISFOCUS_* at it for beta builds. |
| REQ-308 | Release (human) | GitHub billing for CI | Fix GitHub Settings → Billing & plans so Actions runs again; macOS runners bill at 10x. |
| REQ-310 | Release (human) | Real-device checks | On a physical iPhone: Sign in with Apple, camera capture, push delivery and taps, Screen Time blocking on chosen apps, the focus Live Activity, and the Home Screen widget. Record any failure as a gap. |
| REQ-386 | Quality | Calm-copy review | Read the strings export (ask Claude for a list grouped by screen) and flag any line that pressures; Claude fixes them as gaps; then confirm this REQ. |

## Every requirement

### Accounts

**REQ-001 · Apple button uses native Sign in with Apple**
- GIVEN the account step WHEN the person taps Sign in with Apple THEN the app requests an ASAuthorizationAppleIDCredential and exchanges it with Rork Auth (no web OAuth session is opened)
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-001 FrisFocusTests/AuthManagerTests/testAppleUsesNativeCredential`

**REQ-002 · Google sign-in runs Rork OAuth with PKCE**
- GIVEN Google is chosen WHEN the auth request is built THEN it carries a S256 code_challenge and the rork-<projectID> callback, and the code exchange sends the matching verifier
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-002 FrisFocusTests/AuthManagerTests/testGooglePKCERequest`

**REQ-003 · Sign-in upserts the profile row**
- GIVEN a successful sign-in or restore WHEN the session is established THEN profiles is upserted with id, email, name and avatar_url
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-003 FrisFocusTests/AuthManagerTests/testSignInUpsertsProfile`

**REQ-004 · Session restores on launch**
- GIVEN a valid stored access token WHEN the app launches THEN the user is signed in without any prompt; GIVEN only a valid refresh token THEN a refresh restores the session
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-004 FrisFocusTests/AuthManagerTests/testRestoreWithValidToken FrisFocusTests/AuthManagerTests/testRestoreViaRefresh`

**REQ-005 · Token refreshes ahead of expiry**
- GIVEN an access token with under 15 minutes left WHEN the app comes to the foreground THEN the token is refreshed
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-005 FrisFocusTests/AuthManagerTests/testRefreshWhenExpiringSoon`

**REQ-006 · Rejected refresh shows the session-expired banner**
- GIVEN the refresh endpoint returns 4xx WHEN the app restores THEN the person is signed out and Home shows 'You've been signed out. Your days are safe on this phone…' with inline Apple and Google buttons
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-006 FrisFocusUITests/SessionUITests/testRejectedRefreshShowsExpiredBanner`

**REQ-007 · Network failure during refresh keeps the session**
- GIVEN the refresh fails with a network error or 5xx WHEN the app restores THEN tokens are kept, no banner shows, and the next foreground retries
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-007 FrisFocusTests/AuthManagerTests/testRefreshNetworkFailureKeepsSession`

**REQ-008 · Sign out flushes pending syncs, then wipes local data**
- GIVEN unsynced season, notes and proof-library changes WHEN the person signs out THEN every pending queue is flushed before tokens are deleted
- AND THEN all local data (season, days, tasks, notes, proof cache, capture draft, season-setup snapshot, onboarding progress, social mirror) is erased and the welcome screen shows
- Check: UI test + unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-008 FrisFocusTests/AccountWipeTests/testSignOutFlushesThenWipes FrisFocusUITests/AccountUITests/testSignOutReturnsToWelcome`

**REQ-009 · A second account on the same phone starts clean**
- GIVEN account A signed out on this phone WHEN account B signs in THEN none of A's season, days, notes, friends or proofs are visible or synced into B
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-009 FrisFocusUITests/AccountUITests/testSecondAccountStartsClean`

**REQ-010 · Delete account flow in the app**
- GIVEN Account & settings WHEN the person taps Delete account and confirms THEN delete-account is called, local data is wiped, and the welcome screen shows; the confirm copy lists everything that is erased
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-010 FrisFocusUITests/AccountUITests/testDeleteAccountFlow`

**REQ-011 · Delete account reports a partial failure**
- GIVEN delete-account returns an error WHEN the person deletes THEN the app shows 'Some data couldn't be removed. Try again.' and stays signed in
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-011 FrisFocusUITests/AccountUITests/testDeleteAccountPartialFailureMessage`

**REQ-012 · delete-account erases every table and bucket the user owns**
- GIVEN a user with rows in every user-owned table and objects in every bucket WHEN delete-account runs THEN each is deleted (incl. mutes, notification_preferences, walkthrough_progress, ai_usage, proof_library) and the profile row last
- GIVEN the schema WHEN every table with a user-id column is listed THEN each is either ON DELETE CASCADE from profiles or explicitly handled by delete-account
- Check: Deno test + SQL test · runs on: here
  `bash scripts/verify/deno.sh delete-account 'erases everything' && bash scripts/verify/sql.sh backend/tests/sql/account_delete_coverage.sql`

**REQ-013 · delete-account fails loudly and is safe to re-run**
- GIVEN one deletion step errors WHEN delete-account runs THEN it returns a non-2xx with the failed steps; WHEN run again after the fault clears THEN it completes and returns ok
- Check: Deno test · runs on: here
  `bash scripts/verify/deno.sh delete-account 'partial failure'`

**REQ-014 · Reports about a deleted user are kept anonymised**
- GIVEN reports filed by and about the user WHEN delete-account runs THEN reports they filed are deleted and reports about them remain with reported_user_id null
- Check: Deno test · runs on: here
  `bash scripts/verify/deno.sh delete-account 'reports'`

**REQ-015 · Privacy Policy describes deletion truthfully**
- GIVEN the in-app Privacy Policy WHEN it describes deleting an account THEN the path it names is 'Account & settings → Delete account' and the erased-data list matches the confirm alert
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-015 FrisFocusTests/LegalCopyTests/testDeletionCopyMatchesUI`

**REQ-311 · Tokens live only in the Keychain**
- GIVEN a signed-in session WHEN storage is inspected THEN access and refresh tokens are in the Keychain and in no UserDefaults key or file
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-311 FrisFocusTests/AuthManagerTests/testTokensOnlyInKeychain`

**REQ-312 · Delete account network failure keeps the session**
- GIVEN delete-account cannot be reached (offline or 5xx) WHEN the person confirms Delete account THEN 'Couldn't delete your account. Please try again.' shows, nothing local is wiped, and the person stays signed in
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-312 FrisFocusUITests/AccountUITests/testDeleteAccountNetworkFailure`

### Onboarding

**REQ-016 · Welcome offers three ways in**
- GIVEN a fresh install WHEN the app opens THEN a non-dismissible cover shows 'Your day, lit by what you do.' with Get started, Explore a demo first, and Already have an account? Sign in
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-016 FrisFocusUITests/OnboardingUITests/testWelcomeChoices`

**REQ-017 · Manifesto cards with skip**
- GIVEN Get started WHEN the manifesto shows THEN four swipeable cards appear, each has Skip, the tap-to-try card responds, and the last CTA 'Make it yours' continues
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-017 FrisFocusUITests/OnboardingUITests/testManifestoCards`

**REQ-018 · Manifesto replays from settings**
- GIVEN a signed-in person WHEN they open Account & settings → Why FrisFocus THEN the same four cards show with a Close CTA
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-018 FrisFocusUITests/OnboardingUITests/testManifestoReplay`

**REQ-019 · Age check blocks under-13 and persists**
- GIVEN the age check WHEN a birth date under 13 is chosen THEN 'Not just yet.' shows; AFTER relaunch the block remains and no route past it is available
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-019 FrisFocusUITests/OnboardingUITests/testUnder13BlockedAcrossRelaunch`

**REQ-020 · Birth date is never stored**
- GIVEN any age-check outcome WHEN storage is inspected THEN only the pass/block flags exist and no date value is persisted locally or sent
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-020 FrisFocusTests/AgeGateTests/testBirthDateNotStored`

**REQ-021 · Every route passes the age check**
- GIVEN a fresh install WHEN the person chooses Sign in or Explore a demo THEN the age check is shown first
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-021 FrisFocusUITests/OnboardingUITests/testSignInRouteAgeGated FrisFocusUITests/OnboardingUITests/testDemoRouteAgeGated`

**REQ-022 · An account that already passed skips the age check**
- GIVEN an account whose profile records a passed age check WHEN it signs in on a new device via Sign in THEN the age check is not shown
- GIVEN the profiles table WHEN the person passes the age check THEN an age-check-passed flag is stored on their own profile, writable only by them and readable by no one else
- Check: unit test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-022 FrisFocusTests/AgeGateTests/testPassedAccountSkipsGate && bash scripts/verify/sql.sh backend/tests/sql/age_gate_flag.sql`

**REQ-023 · Sign-in resolves to the right next step**
- GIVEN sign-in succeeds WHEN the cloud restore finishes (≤ 8 s) THEN an account with a season lands on Home, one with a handle but no season lands on the fork, and one without a handle lands on Claim name
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-023 FrisFocusUITests/OnboardingUITests/testSignInResolution`

**REQ-024 · Claim a handle**
- GIVEN Claim name WHEN a handle is typed THEN only 3–20 lowercase letters, digits and _ are valid and a live badge shows Checking / available / Taken / invalid
- GIVEN a handle taken between check and save WHEN Save is tapped THEN an error explains it and the person stays on the step
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-024 FrisFocusUITests/OnboardingUITests/testClaimHandleValidation FrisFocusUITests/OnboardingUITests/testClaimHandleTakenOnSave`

**REQ-025 · The fork offers both doors**
- GIVEN a signed-in account with no season WHEN the fork shows THEN it offers 'Build it in about a minute' and 'Talk it through', the latter reading 'Pick the conversation back up' when a saved conversation exists
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-025 FrisFocusUITests/OnboardingUITests/testForkDoors`

**REQ-026 · The fork is the landing for any account without a season**
- GIVEN a signed-in account with no season WHEN the app relaunches THEN the fork shows again
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-026 FrisFocusUITests/OnboardingUITests/testForkIsLandingWithoutSeason`

**REQ-027 · Quick path builds a provisional season**
- GIVEN the quick door WHEN the person picks directions, places cards in the three bands, adds a milestone, accepts the target and names the season THEN a provisional season exists with those tasks unpinned and Today's Plan empty
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-027 FrisFocusUITests/QuickPathUITests/testQuickPathEndToEnd`

**REQ-028 · Quick path works offline**
- GIVEN no network WHEN the quick path is completed THEN it commits without any error
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-028 FrisFocusUITests/QuickPathUITests/testQuickPathOffline`

**REQ-029 · Quick path board editing**
- GIVEN a board page WHEN the person adds their own task, edits a card's name and area, removes a card, and browses more THEN each change shows on the board and in the committed season
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-029 FrisFocusUITests/QuickPathUITests/testBoardEditing`

**REQ-030 · Skipping the name gives Season One**
- GIVEN the naming step WHEN Skip is tapped THEN the season is named 'Season One' and is open-ended
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-030 FrisFocusUITests/QuickPathUITests/testSkipNameGivesSeasonOne`

**REQ-031 · Onboarding resumes after force-quit**
- GIVEN the person is at any onboarding step (manifesto, age, account, claim name, fork, a quick-path page, people, invites) WHEN the app is terminated and relaunched THEN it resumes at that step with entered data intact
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-031 FrisFocusUITests/OnboardingUITests/testResumeAfterForceQuit`

**REQ-032 · People card and invites finish onboarding**
- GIVEN a committed season WHEN the people card shows THEN 'Bring your people' opens invites (share link, find by username, connect contacts) and both 'Not now' and 'Start my season' land on Home
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-032 FrisFocusUITests/OnboardingUITests/testPeopleCardAndInvites`

**REQ-033 · Invite copy matches what links do**
- GIVEN onboarding and invite copy WHEN it describes a shared link THEN it says the link opens an add-friend prompt after sign-in, and never claims auto-friending on signup
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-033 FrisFocusTests/CopyTests/testInviteCopyHasNoAutoFriendClaim`

**REQ-034 · Mechanics tour runs once after onboarding**
- GIVEN onboarding just finished with cards on the board WHEN Home appears THEN the seven-step tour starts, never blocks touches, and Skip tour is always visible
- GIVEN the tour was finished or skipped WHEN the app relaunches THEN it does not start again; Help → Replay the guided tour runs it again
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-034 FrisFocusUITests/TourUITests/testTourRunsOnce FrisFocusUITests/TourUITests/testTourReplayFromHelp`

**REQ-035 · No OS permission dialog at startup**
- GIVEN a fresh install WHEN onboarding completes and Home first appears THEN no system permission alert has been shown
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-035 FrisFocusUITests/OnboardingUITests/testNoSystemAlertAtStartup`

**REQ-036 · Restoring-account cover on cold launch**
- GIVEN restorable credentials WHEN the app cold-launches THEN 'Restoring your account…' shows instead of the welcome screen until the restore resolves
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-036 FrisFocusUITests/OnboardingUITests/testRestoringCover`

**REQ-037 · Funnel telemetry is anonymous**
- GIVEN each funnel step (age check, signed in, each cold-start step, season-setup opened/committed, first task completed) WHEN it happens THEN a diagnostics_events row is queued with the random install id and no account id
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-037 FrisFocusTests/DiagnosticsTests/testFunnelEventsAreAnonymous`

**REQ-313 · Account step shows the privacy promise and working legal links**
- GIVEN the account step WHEN it shows THEN 'Nothing you build here is public' is visible and the Privacy Policy and Terms links each open their document
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-313 FrisFocusUITests/OnboardingUITests/testAccountStepPromiseAndLegal`

**REQ-314 · Slow cloud restore falls through and shows the restore banner**
- GIVEN the cloud season restore takes longer than 8 s WHEN sign-in completes THEN onboarding continues by the handle rule, an app-wide 'restoring' banner shows until the restore resolves, and a season that arrives late replaces nothing the person built
- Check: UI test + unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-314 FrisFocusUITests/OnboardingUITests/testSlowRestoreFallsThrough FrisFocusTests/SeasonSyncTests/testLateRestoreDoesNotClobber`

**REQ-315 · Claim name suggests a handle and takes an optional photo**
- GIVEN Claim name WHEN it opens THEN a suggested available handle is pre-filled, a photo can be added or skipped, and the saved profile carries the chosen handle and photo
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-315 FrisFocusUITests/OnboardingUITests/testClaimNameSuggestionAndPhoto`

**REQ-316 · Quick path: card rank sets its hidden value**
- GIVEN cards ranked within a band on a board page WHEN the season commits THEN higher-ranked cards and higher bands carry higher point values, without the values being shown during the quick path
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-316 FrisFocusTests/ColdStartTests/testRankSetsValue`

**REQ-317 · Quick path: 'Something else' becomes its own direction**
- GIVEN the direction picker WHEN 'Something else' is chosen with free text THEN a board page for that direction appears and its tasks commit under a season area
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-317 FrisFocusUITests/QuickPathUITests/testSomethingElseDirection`

**REQ-318 · Quick path: capstone, calibrate and season ending**
- GIVEN the capstone, calibrate and naming steps WHEN the capstone is skipped, the suggested target is changed, and 'set date' or 'when milestones land' is chosen THEN the season commits with no milestones, the adjusted daily goal, and that ending
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-318 FrisFocusUITests/QuickPathUITests/testCapstoneCalibrateEnding`

**REQ-319 · First-check coaching banner**
- GIVEN onboarding just finished WHEN Home appears THEN the cold-start coaching banner shows; WHEN the first task is checked THEN it goes away and does not return after relaunch
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-319 FrisFocusUITests/OnboardingUITests/testFirstCheckCoachBanner`

**REQ-320 · MetricKit crash and hang reports are sent anonymously**
- GIVEN a MetricKit diagnostic payload WHEN it is delivered THEN a diagnostics_events row is queued with the install id and no account id
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-320 FrisFocusTests/DiagnosticsTests/testMetricKitPayloadQueuedAnonymously`

### Demo

**REQ-038 · Demo seeds a sample life**
- GIVEN the welcome screen WHEN Explore a demo first is chosen (after the age check) THEN a sample season and social graph appear and a 'Demo — a sample life · Exit' pill stays on Home
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-038 FrisFocusUITests/DemoUITests/testDemoSeeds`

**REQ-039 · Leaving the demo wipes it**
- GIVEN demo mode WHEN Exit is tapped and 'Leave the demo?' confirmed THEN all sample data is gone and onboarding resumes at the account step
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-039 FrisFocusUITests/DemoUITests/testExitDemoWipes`

**REQ-040 · Demo never syncs, reminds, or feeds the widget**
- GIVEN demo mode WHEN data changes THEN no sync request is made, no plan reminder is scheduled, and the widget shows its placeholder
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-040 FrisFocusTests/DemoModeTests/testDemoIsLocalOnly`

### Navigation

**REQ-041 · Bottom pill navigates and badges**
- GIVEN Home WHEN the pill is used THEN Home scrolls to top, Friends opens the Friends page with an unread-DM badge, and the avatar opens the profile quick card with a dot for unseen requests; the pill hides while typing
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-041 FrisFocusUITests/NavigationUITests/testBottomPill`

**REQ-042 · Home zones and the side rail**
- GIVEN Home WHEN the side rail is tapped or dragged THEN the page jumps or scrubs between Sun, Work, Note and Milestones and the rail shows the current zone
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-042 FrisFocusUITests/NavigationUITests/testSideRail`

**REQ-043 · Edge swipe opens the camera**
- GIVEN Home or the Friends page WHEN the person swipes in from either edge THEN the proof camera opens; on a deep page the same swipe goes back
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-043 FrisFocusUITests/NavigationUITests/testEdgeSwipeCamera`

**REQ-044 · Shake to undo**
- GIVEN a plan action was just taken WHEN the device is shaken THEN it is undone and an 'Undone — …' pill shows
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-044 FrisFocusUITests/NavigationUITests/testShakeToUndo`

**REQ-045 · Profile quick card**
- GIVEN the avatar is tapped WHEN the quick card shows THEN its header opens My profile, tiles open My profile, Friends, Proofs and Help, the row opens Account & settings, and tapping the backdrop dismisses it
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-045 FrisFocusUITests/NavigationUITests/testQuickCard`

**REQ-046 · Help explains every move**
- GIVEN Help WHEN it opens THEN 'How FrisFocus moves' lists every gesture and concept card, each with a looping demo
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-046 FrisFocusUITests/NavigationUITests/testHelpCards`

**REQ-047 · Concept lessons fire once and sync**
- GIVEN a lesson's trigger WHEN it happens the first time THEN its sheet shows; the second time it does not
- GIVEN lessons seen on two devices WHEN progress syncs THEN walkthrough_progress holds the union
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-047 FrisFocusTests/WalkthroughTests/testLessonFiresOnce FrisFocusTests/WalkthroughTests/testProgressMergesByUnion`

**REQ-048 · Add-friend deep links**
- GIVEN frisfocus://add-friend?u=<id> or the hosted invite URL WHEN opened signed in THEN the Add friend sheet shows that person; a self-invite is ignored
- GIVEN the link opens while signed out WHEN the person signs in THEN the sheet shows then
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-048 FrisFocusUITests/DeepLinkUITests/testAddFriendLink FrisFocusUITests/DeepLinkUITests/testAddFriendLinkHeldThroughSignIn`

**REQ-049 · frisfocus://today opens Home**
- GIVEN the app in any state WHEN frisfocus://today is opened THEN Home shows today
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-049 FrisFocusUITests/DeepLinkUITests/testTodayLink`

**REQ-050 · Push taps route to the right screen**
- GIVEN a push of each kind (thread, friends, circles, circle, golden, milestone, stories, pacts, home, grove) WHEN tapped from cold launch and from foreground THEN the matching screen opens
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-050 FrisFocusUITests/PushRoutingUITests/testEveryRouteFromColdLaunch FrisFocusUITests/PushRoutingUITests/testEveryRouteFromForeground`

**REQ-051 · Every pushed screen can be closed**
- GIVEN a screen opened from a push WHEN it shows THEN it has a visible way to close that returns to where the person was
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-051 FrisFocusUITests/PushRoutingUITests/testPushedScreensClosable`

**REQ-052 · Invalid push targets fall back calmly**
- GIVEN a push for a deleted circle, thread or milestone WHEN tapped THEN a fallback such as 'This circle link is no longer valid.' shows with a way back
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-052 FrisFocusUITests/PushRoutingUITests/testInvalidTargetFallback`

**REQ-053 · Home banners stack in priority order**
- GIVEN several banner conditions at once WHEN Home renders THEN they appear in the order: session expired, past day, coach, friend request, activity, upcoming event, Golden Hour, award toasts, undo, season invitation
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-053 FrisFocusTests/BannerOrderTests/testBannerPriority`

**REQ-054 · Notification prime card**
- GIVEN permission undetermined and nothing deliverable yet WHEN Home shows THEN no prime card; GIVEN a cheer, friend, like, comment or request exists THEN it shows
- GIVEN 'No thanks' WHEN later conditions recur THEN it never shows again
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-054 FrisFocusTests/NotificationPrimeTests/testPrimeEligibility FrisFocusTests/NotificationPrimeTests/testNoThanksIsPermanent`

**REQ-055 · Settings can ask for notifications again**
- GIVEN Settings → Notifications WHEN the 'Allow notifications' toggle is used THEN it shows the OS prompt while undetermined, and opens iOS Settings once denied
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-055 FrisFocusUITests/NotificationsUITests/testAllowToggle`

**REQ-056 · Location is asked on first need with an explainer**
- GIVEN location never asked WHEN the sun first needs it THEN a one-line explainer ('Your sun follows your real sunrise') precedes the OS prompt, and the sun uses 6:30/20:30 until answered
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-056 FrisFocusUITests/SunUITests/testLocationExplainerBeforePrompt`

**REQ-321 · Mechanics tour offers Next and Do it for me after a pause**
- GIVEN a tour step WHEN the person has not acted for the step's delay THEN Next and 'Do it for me' appear; 'Do it for me' performs the step on the real UI and advances
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-321 FrisFocusUITests/TourUITests/testNextAndDoItForMe`

**REQ-322 · Activity glance opens Recent activity**
- GIVEN new likes, comments or cheers WHEN Home shows THEN a 'N new for you' banner shows the right N and opens Recent activity; after viewing it is gone
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-322 FrisFocusUITests/ActivityUITests/testActivityGlance`

**REQ-384 · Each concept lesson fires on its own trigger**
- GIVEN each of the 16 lessons WHEN its trigger first happens (e.g. first proof, first circle, day 2 of a season) THEN that lesson and only that lesson shows
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-384 FrisFocusTests/WalkthroughLessonTests/testDayShapeTrigger FrisFocusTests/WalkthroughLessonTests/testFullDayTrigger FrisFocusTests/WalkthroughLessonTests/testPointsPrivateTrigger FrisFocusTests/WalkthroughLessonTests/testPeoplePrivacyTrigger FrisFocusTests/WalkthroughLessonTests/testTheReadTrigger FrisFocusTests/WalkthroughLessonTests/testShareAttributionTrigger FrisFocusTests/WalkthroughLessonTests/testFirstProofTrigger FrisFocusTests/WalkthroughLessonTests/testGoldenHourWindowTrigger FrisFocusTests/WalkthroughLessonTests/testFirstCircleTrigger FrisFocusTests/WalkthroughLessonTests/testStoriesExpireTrigger FrisFocusTests/WalkthroughLessonTests/testWhoSeesThisTrigger FrisFocusTests/WalkthroughLessonTests/testCheersAreTheReplyTrigger FrisFocusTests/WalkthroughLessonTests/testPactShapeTrigger FrisFocusTests/WalkthroughLessonTests/testSafetyToolsTrigger FrisFocusTests/WalkthroughLessonTests/testTomorrowStartsNewTrigger FrisFocusTests/WalkthroughLessonTests/testWeekShapeTrigger`

### Sun & day

**REQ-057 · Day score is the sum of the day's entries**
- GIVEN completed, skipped, penalty, booster, train, milestone and step entries on a local day WHEN the score is read THEN it equals their point sum, and entries before the season's start time are excluded
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-057 FrisFocusTests/ScoringTests/testDayScoreSum FrisFocusTests/ScoringTests/testEntriesBeforeSeasonStartExcluded`

**REQ-058 · Week score follows the locale's week**
- GIVEN a locale starting weeks on Monday and one on Sunday WHEN week scores are read THEN each sums its own calendar week
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-058 FrisFocusTests/ScoringTests/testWeekFollowsLocale`

**REQ-059 · Sun size tracks progress, not time**
- GIVEN score 0, half goal, goal and past goal WHEN the sun is drawn THEN it is a small muted disc, growing, full size, and white-cored respectively
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-059 FrisFocusTests/SunModelTests/testSunScaleByRatio`

**REQ-060 · Sun position follows the real sunrise and sunset**
- GIVEN a known location and date WHEN sunrise/sunset are computed THEN they match NOAA reference times within 2 minutes
- GIVEN location denied, unavailable or polar WHEN computed THEN 6:30 and 20:30 are used
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-060 FrisFocusTests/SolarCalculatorTests/testKnownLocations FrisFocusTests/SolarCalculatorTests/testFallbackTimes`

**REQ-061 · Sun zone headline**
- GIVEN an active season WHEN Home shows THEN the headline shows season name, day N, today's score and goal, week score and weekly goal, and a 7-segment week stripe
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-061 FrisFocusUITests/SunUITests/testHeadline`

**REQ-062 · Forward sentence never pressures**
- GIVEN any score/goal/time combination WHEN the forward sentence is built THEN it is one of the calm templates and never contains words like late, behind, failed or missed
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-062 FrisFocusTests/ForwardSentenceTests/testAlwaysCalm`

**REQ-063 · Score band unfolds the season inline**
- GIVEN Home WHEN the score band is tapped THEN the season detail unfolds in place and can be minimized
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-063 FrisFocusUITests/SunUITests/testSeasonUnfoldsInline`

**REQ-064 · Time machine shows a past day**
- GIVEN a past day with entries WHEN it is picked from the date line THEN Home becomes that day's snapshot with a banner back to today, showing score, entries with proofs, tasks, to-dos, notes and milestone movement
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-064 FrisFocusUITests/TimeMachineUITests/testPastDaySnapshot`

**REQ-065 · Editing a past day asks first**
- GIVEN a past-day snapshot WHEN the person changes an entry THEN an 'editing a previous day' confirmation shows first, and the change rescores that day
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-065 FrisFocusUITests/TimeMachineUITests/testEditPastDayConfirms`

**REQ-066 · Future day shows its plan**
- GIVEN a future date WHEN picked THEN its scheduled to-dos are listed with quick-add, or 'Nothing planned yet.'
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-066 FrisFocusUITests/TimeMachineUITests/testFutureDay`

**REQ-067 · Empty past day**
- GIVEN a past day with no entries WHEN shown THEN 'No activity logged this day.' appears
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-067 FrisFocusUITests/TimeMachineUITests/testEmptyPastDay`

**REQ-068 · Day rollover does its work once**
- GIVEN the date changes (real midnight, launch or foreground) WHEN rollover runs THEN yesterday's skip penalties, week floors (first rollover of a week), assigned templates, pact settlement, carry-forward, reminders, widget and milestone nudges each run exactly once for that day
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-068 FrisFocusTests/RolloverTests/testRolloverRunsOncePerDay FrisFocusTests/RolloverTests/testMidnightTriggersRollover`

**REQ-330 · Season day readout**
- GIVEN an open-ended, a date-ending and a milestone-ending season WHEN the day readout is built THEN it reads 'day 12', 'day 12 of 90 · 79 left', and 'day 12 · 2 of 5 milestones'
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-330 FrisFocusTests/SeasonReadoutTests/testThreeForms`

**REQ-331 · Sky follows the time of day**
- GIVEN times across dawn, mid-morning, afternoon, dusk and night WHEN the sky palette is computed THEN it interpolates between those palettes, shows stars and moon only at night, and the view refreshes every 60 s
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-331 FrisFocusTests/SunSkyTests/testPaletteByTime FrisFocusTests/SunSkyTests/testRefreshInterval`

**REQ-332 · Week stripe reflects each day's goal attainment**
- GIVEN past days at 0%, 50% and 100%+ of goal WHEN the week stripe renders THEN each segment's opacity rises with attainment and future days are neutral
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-332 FrisFocusTests/WeekStripeTests/testOpacityTracksGoal`

### Tasks & plan

**REQ-069 · Create and edit a task**
- GIVEN the capture sheet WHEN a task is created with title, area, value 1–100, scoring shape, minutes, schedule and window THEN it appears in the season library with those values and edits persist across relaunch
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-069 FrisFocusUITests/TaskUITests/testCreateEditTask`

**REQ-070 · Scoring shapes price correctly**
- GIVEN flat, tiered and quantity tasks WHEN amounts are logged THEN flat pays its value, tiered pays the matching level, quantity pays base at floor plus per unit, and 0 never pays; a past completion without amount pays baseline
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-070 FrisFocusTests/ScoringShapeTests/testFlat FrisFocusTests/ScoringShapeTests/testTiered FrisFocusTests/ScoringShapeTests/testQuantity FrisFocusTests/ScoringShapeTests/testZeroNeverPays FrisFocusTests/ScoringShapeTests/testPastCompletionBaseline`

**REQ-071 · Schedules and overrides**
- GIVEN unpinned, today-only, one-date, weekdays and daily schedules plus pin-today, skip-one-day and pause-until overrides WHEN a date's plan is built THEN exactly the right tasks appear
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-071 FrisFocusTests/ScheduleTests/testSchedules FrisFocusTests/ScheduleTests/testOverrides`

**REQ-072 · To-dos and quick-add**
- GIVEN to-dos with and without date and points WHEN today's plan is built THEN only pointed to-dos due today appear; quick-add makes a 2-point to-do for today
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-072 FrisFocusTests/TodoTests/testOnlyPointedDueTodayOnPlan FrisFocusTests/TodoTests/testQuickAddIsTwoPoints`

**REQ-073 · One rule for overdue to-dos**
- GIVEN an overdue to-do WHEN any surface (plan, agenda, card, Needs You) evaluates it THEN it is not on today, is never styled red or 'late', and is offered only through the carry-forward prompt
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-073 FrisFocusTests/TodoTests/testOverdueRuleConsistent`

**REQ-074 · Carry-forward once a morning**
- GIVEN yesterday's open items WHEN the first open of a new day happens THEN the carry-forward sheet offers them once; reopening that day does not show it again
- Check: UI test + unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-074 FrisFocusTests/CarryForwardTests/testOncePerMorning FrisFocusUITests/PlanUITests/testCarryForwardSheet`

**REQ-075 · Today's Plan composition**
- GIVEN pinned tasks, buckets, linked Cadence routines and due to-dos WHEN the plan builds THEN all appear and completed items stay visible
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-075 FrisFocusTests/PlanTests/testPlanComposition`

**REQ-076 · Plan row gestures**
- GIVEN a plan row WHEN swiped right THEN it completes; on a done row swiping right opens the proof camera; swiping left removes it from today only
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-076 FrisFocusUITests/PlanUITests/testRowGestures`

**REQ-077 · Amount sheet prices live**
- GIVEN a tiered or quantity task WHEN completed THEN a sheet shows points updating as the amount is dialled, and confirming logs that amount
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-077 FrisFocusUITests/PlanUITests/testAmountSheet`

**REQ-078 · Clear today's plan**
- GIVEN recurring items today WHEN 'Clear today's plan' is used THEN they are skipped today only and return tomorrow
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-078 FrisFocusTests/PlanTests/testClearTodayOnly`

**REQ-079 · Empty plan invites pinning**
- GIVEN a season with no tasks pinned today WHEN Work shows THEN the dashed CTA 'Your tasks live in your season. Pin the ones you want…' appears and opens the library
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-079 FrisFocusUITests/PlanUITests/testEmptyPlanCTA`

**REQ-080 · Agenda bands**
- GIVEN the agenda view WHEN items are dragged between Morning, Afternoon, Evening and the Anytime tray THEN their placement persists; choosing agenda as default persists across relaunch
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-080 FrisFocusUITests/AgendaUITests/testDragBetweenBands FrisFocusUITests/AgendaUITests/testAgendaAsDefault`

**REQ-081 · Buckets score once**
- GIVEN a bucket block WHEN it is honored THEN it scores once, and naming specifics inside records them without scoring again
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-081 FrisFocusTests/BucketTests/testBucketScoresOnce`

**REQ-082 · Day templates**
- GIVEN a saved template WHEN stamped onto a day, swapped (and swapped back), or assigned to a weekday THEN the day's plan changes accordingly and an assigned template materializes at rollover
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-082 FrisFocusTests/DayTemplateTests/testStampSwapAssign`

**REQ-083 · Week schedule view**
- GIVEN tasks across the week WHEN the week schedule opens THEN seven days show their items, with arrange-by-time
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-083 FrisFocusUITests/AgendaUITests/testWeekSchedule`

**REQ-084 · Areas: slots, tiers and removal**
- GIVEN the 8 area slots WHEN a season renames/recolors them THEN names map back to slots; quiet areas never raise drift; an area with live items cannot be removed
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-084 FrisFocusTests/CategoryTests/testRenameRecolor FrisFocusTests/CategoryTests/testQuietNoDrift FrisFocusTests/CategoryTests/testCannotRemoveAreaWithItems`

### Scoring rules

**REQ-085 · Skip penalties**
- GIVEN a pinned task with a skip penalty (−1…−20) left undone WHEN the next rollover runs THEN the penalty is charged once; never on the very first rollover after install
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-085 FrisFocusTests/PenaltyTests/testSkipPenalty FrisFocusTests/PenaltyTests/testNoPenaltyOnFirstRollover`

**REQ-086 · Weekly floors and limits**
- GIVEN more-than / less-than rules by days or sum WHEN the week closes THEN each broken rule charges once at the first rollover of the new week
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-086 FrisFocusTests/PenaltyTests/testWeeklyFloors`

**REQ-087 · Behaviors to reduce**
- GIVEN every-time, in-excess (free up to N per week or month) and gets-worse items WHEN occurrences are logged THEN charges follow each shape, gets-worse totals replacing the previous charge
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-087 FrisFocusTests/AvoidanceTests/testEveryTime FrisFocusTests/AvoidanceTests/testInExcess FrisFocusTests/AvoidanceTests/testGetsWorse`

**REQ-088 · Boosters**
- GIVEN task, area and manual boosters with a days or sum threshold WHEN the threshold is met THEN the bonus pays once per period, and is revoked if the count drops below
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-088 FrisFocusTests/BoosterTests/testPaysOnce FrisFocusTests/BoosterTests/testRevokedBelowThreshold`

**REQ-089 · Habit trains**
- GIVEN a train of task and note steps WHEN every task step is done the same day THEN the bonus pays once that day
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-089 FrisFocusTests/HabitTrainTests/testTrainBonus`

**REQ-090 · Goals and provisional recalibration**
- GIVEN a new season THEN goals default to 50/350; GIVEN a provisional season WHEN its board changes THEN the daily goal recalibrates to its strong day
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-090 FrisFocusTests/GoalTests/testDefaults FrisFocusTests/GoalTests/testProvisionalRecalibrates`

**REQ-091 · Reminder value threshold**
- GIVEN Scoring settings WHEN the threshold N is set THEN only items worth N+ (default 8) drive reminders and Needs You
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-091 FrisFocusTests/GoalTests/testReminderThreshold`

**REQ-328 · Booster and train award toasts**
- GIVEN a booster threshold or a habit train completes WHEN the bonus pays THEN its award toast shows once on Home with the bonus named
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-328 FrisFocusUITests/ScoringUITests/testAwardToasts`

**REQ-329 · Manage boosters, behaviors to reduce and habit trains**
- GIVEN the season WHEN a booster, a behavior to reduce and a habit train are created, edited and deleted in their managers THEN each change persists across relaunch and scores per its rule
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-329 FrisFocusUITests/ScoringUITests/testManagers`

### Needs You & AI

**REQ-092 · Needs You ranks the right items**
- GIVEN high-value open tasks pinned today, Cadence routines with a skip penalty, and non-quiet areas idle 7+ days WHEN Needs You builds THEN all appear ranked, and nothing else
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-092 FrisFocusTests/NeedsYouTests/testSourcesAndRanking`

**REQ-093 · Needs You keeps its hours**
- GIVEN times before 10 AM, after 10 PM, or a day already at target WHEN Needs You builds THEN it is hidden
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-093 FrisFocusTests/NeedsYouTests/testHoursAndTargetHide`

**REQ-094 · Needs You card actions**
- GIVEN a card WHEN Start focus, Log it, Open, 'Not today' or 'Snooze til evening' is tapped THEN that action happens, and dismiss/snooze persist for that day only
- Check: UI test + unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-094 FrisFocusTests/NeedsYouTests/testActionsPersistPerDay FrisFocusUITests/NeedsYouUITests/testCardActions`

**REQ-095 · Needs You empty state**
- GIVEN nothing needs attention during hours WHEN shown THEN 'You're where you need to be today.' appears
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-095 FrisFocusUITests/NeedsYouUITests/testEmptyState`

**REQ-096 · Today's Read: once a day, think again sparingly**
- GIVEN a read was fetched today WHEN reopened THEN the cached read shows; 'Think again' is offered only if the day changed and at most twice a day
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-096 FrisFocusTests/TodaysReadTests/testCachedPerDay FrisFocusTests/TodaysReadTests/testThinkAgainRules`

**REQ-097 · Today's Read states**
- GIVEN a stubbed service WHEN the panel runs THEN it shows the resting prompt, the thinking state, the read with its CTA, or a calm failure note; signed out, it asks to sign in
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-097 FrisFocusUITests/TodaysReadUITests/testStates`

**REQ-098 · todays-read coerces the model's output**
- GIVEN model output with an unknown cta_type or tone WHEN parsed THEN they become none and calm; malformed JSON returns 502
- Check: Deno test · runs on: here
  `bash scripts/verify/deno.sh todays-read 'parseRead'`

**REQ-099 · Task Tune proposals apply only on tap**
- GIVEN a Task Tune reply with proposals WHEN nothing is tapped THEN nothing changes; WHEN one is tapped THEN exactly that change is applied
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-099 FrisFocusTests/TaskTuneTests/testApplyOnlyOnTap`

**REQ-100 · Task Tune reprice range**
- GIVEN a reprice proposal WHEN applied THEN the value stays within 1–100 and moves at most ±50% of the current value, enforced both by task-tune and the app
- Check: unit test + Deno test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-100 FrisFocusTests/TaskTuneTests/testRepriceBounds && bash scripts/verify/deno.sh task-tune 'reprice'`

**REQ-101 · task-tune whitelists changes**
- GIVEN model output with unknown or out-of-range changes WHEN sanitized THEN only reschedule 1–7d, shrink, reprice, pause 1–14d, drop (tasks) and push_date, add_step, reprice, drop (milestones) survive, clamped
- Check: Deno test · runs on: here
  `bash scripts/verify/deno.sh task-tune 'sanitizeChange'`

**REQ-102 · Task Tune errors show inline**
- GIVEN the service fails WHEN the person sends a message THEN the error shows inline and the message can be resent
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-102 FrisFocusUITests/TaskTuneUITests/testErrorInline`

### Focus

**REQ-103 · Start a focus session**
- GIVEN Start focus WHEN 25/45/60/custom, a label, friends, apps to silence and tasks are chosen THEN the session starts with those settings
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-103 FrisFocusUITests/FocusUITests/testStartSheet`

**REQ-104 · Leaving drops a leaf, locking doesn't**
- GIVEN a running session WHEN the app is backgrounded by switching apps THEN a leaf falls; WHEN the phone is locked THEN none does
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-104 FrisFocusTests/FocusTests/testLeaveDropsLeafLockDoesNot`

**REQ-105 · Welcome back**
- GIVEN leaves fell while away WHEN the person returns THEN 'Welcome back · N leaves fell' offers Back to it and End here
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-105 FrisFocusUITests/FocusUITests/testWelcomeBack`

**REQ-106 · Focus itself awards no points**
- GIVEN a session with attached tasks WHEN it ends THEN no points are logged unless the person checks off an attached task
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-106 FrisFocusTests/FocusTests/testNoPointsForSession`

**REQ-107 · Screen Time states explained**
- GIVEN authorization not determined, denied, or unavailable WHEN the block list opens THEN each shows plain-language help and the right next step
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-107 FrisFocusTests/FocusBlockingTests/testAuthorizationStates`

**REQ-108 · Shield is always lifted**
- GIVEN a block ended, was cancelled, or the app was killed mid-block WHEN the session ends or the app next launches THEN no shield remains
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-108 FrisFocusTests/FocusBlockingTests/testShieldLifted`

**REQ-109 · Live Activity payload**
- GIVEN a running session WHEN a leaf falls THEN the Live Activity content updates startedAt, plannedDuration, leavesFallen and canopyTotal
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-109 FrisFocusTests/FocusActivityTests/testPayloadUpdates`

**REQ-110 · Grove shows coarse presence only**
- GIVEN a grove of up to 4 WHEN a friend's tree renders THEN it shows full / thinning / sparse, never a leaf count
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-110 FrisFocusTests/GroveTests/testCoarseTierOnly`

**REQ-111 · Grove invites**
- GIVEN a running solo session or live grove WHEN a friend is invited THEN they receive the invite and appear as invited, then in-block when they join
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-111 FrisFocusTests/GroveTests/testInviteIntoRunningSession`

**REQ-112 · Scheduled grove reminders fire on chosen days**
- GIVEN a grove scheduled weekly on Mon/Wed WHEN reminders are armed THEN pending notifications exist only for Mondays and Wednesdays, 5 minutes before
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-112 FrisFocusTests/ScheduledGroveTests/testRemindersOnChosenDaysOnly`

**REQ-113 · Scheduled grove invitees get a push**
- GIVEN a scheduled grove with invitees WHEN it is saved THEN each invitee is sent a send-push invite and it syncs so they see it
- GIVEN scheduled groves WHEN saved THEN they are stored server-side, readable by host and invitees only
- Check: unit test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-113 FrisFocusTests/ScheduledGroveTests/testInviteesNotified && bash scripts/verify/sql.sh backend/tests/sql/scheduled_groves.sql`

**REQ-369 · Grove cheers, streak and history**
- GIVEN a grove WHEN a friend's tree thins THEN a nudge-back cheer can be sent; after sessions together the co-focus streak counts and the grove history lists past sessions
- Check: UI test + unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-369 FrisFocusTests/GroveTests/testCheerStreakHistory FrisFocusUITests/FocusUITests/testGroveHistory`

**REQ-370 · Screen Time explainer before the picker**
- GIVEN app blocking never used WHEN the person chooses apps to silence THEN a first-run explainer shows before Apple's authorization and picker, and only once
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-370 FrisFocusUITests/FocusUITests/testScreenTimeExplainerOnce`

**REQ-385 · Grove rows are participant-only**
- GIVEN focus_blocks and focus_participants WHEN a non-participant reads or writes them THEN nothing is returned and writes are refused; the host and participants can read
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/grove_rls.sql`

### Notes & capture

**REQ-114 · Compose a note**
- GIVEN the note composer WHEN text, two voice memos, a photo, a folder, a tag and a pin are added THEN the saved note shows all of them after relaunch
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-114 FrisFocusUITests/NotesUITests/testComposeRichNote`

**REQ-115 · Light formatting**
- GIVEN bullets, numbers, checkboxes, headings and bold markers WHEN rendered THEN each shows formatted and round-trips unchanged
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-115 FrisFocusTests/NoteFormattingTests/testRoundTrip`

**REQ-116 · Notes autosave**
- GIVEN an open note WHEN it is edited and the app is killed THEN the edit is there on relaunch
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-116 FrisFocusUITests/NotesUITests/testAutosave`

**REQ-117 · Journal zone**
- GIVEN Home's Note zone WHEN a quick note is written THEN it appears for that day; a day with none shows 'the page is blank' (today) or 'no notes were written this day' (past)
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-117 FrisFocusUITests/NotesUITests/testJournalZone`

**REQ-118 · Notes library**
- GIVEN notes in folders WHEN the library opens THEN search, folder chips, Unfiled, Pinned and day groups work; an empty search shows its empty state
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-118 FrisFocusUITests/NotesUITests/testLibrary`

**REQ-119 · Deleting a folder asks what to do with its notes**
- GIVEN a folder with notes WHEN deleted THEN the person chooses to move notes out or delete them too, and that happens
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-119 FrisFocusUITests/NotesUITests/testDeleteFolderChoice`

**REQ-120 · Notes sync offline-first**
- GIVEN edits made offline on two devices WHEN both reconnect THEN queued changes upload and the latest edit wins; the first sync after sign-in pushes all local notes
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-120 FrisFocusTests/NotesSyncTests/testOfflineQueue FrisFocusTests/NotesSyncTests/testLatestWins FrisFocusTests/NotesSyncTests/testFirstSyncPushesAll`

**REQ-121 · Camera editor**
- GIVEN a captured photo (stub camera source in tests) WHEN filters, a caption, a drawing and a task sticker are added THEN the export includes them and the task is not completed by the sticker
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-121 FrisFocusUITests/CaptureUITests/testEditor`

**REQ-122 · One capture draft**
- GIVEN an unfinished capture WHEN the camera is closed THEN one draft is kept and offered next time; a newer draft replaces it
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-122 FrisFocusTests/CaptureDraftTests/testSingleDraft`

**REQ-123 · Permission denials explain themselves**
- GIVEN camera, microphone or photo-save permission denied WHEN that feature is used THEN a plain explanation with Open Settings shows
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-123 FrisFocusTests/PermissionCopyTests/testDeniedStates`

**REQ-333 · Capture sheet offers all four kinds**
- GIVEN the + capture sheet WHEN Task, To-do, Note and Voice memo are each used THEN each saves the right kind of item to today and the season
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-333 FrisFocusUITests/CaptureUITests/testCaptureSheetFourKinds`

**REQ-334 · Camera tap and hold limits**
- GIVEN the proof, story or clip camera WHEN tapped THEN a photo is taken; WHEN held THEN video records and stops automatically at 30 s
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-334 FrisFocusTests/CaptureTests/testHoldCapsAt30Seconds`

**REQ-335 · Notes are owner-only in the database**
- GIVEN two users WHEN one reads or writes the other's notes, note_folders or note-media objects THEN nothing is returned and writes are refused; the note-media bucket accepts only image/audio/video up to 100 MB
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/notes_owner_only.sql`

### Milestones

**REQ-124 · Milestone credits**
- GIVEN a milestone with points-per-step WHEN steps are checked and it completes THEN each step credits and the remainder lands on completion day; un-completing removes the completion credit and keeps step credits
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-124 FrisFocusTests/MilestoneTests/testStepCredits FrisFocusTests/MilestoneTests/testUncomplete`

**REQ-125 · Milestone zone**
- GIVEN milestones WHEN Home's Milestone zone shows THEN the next in-motion one glows and '+ New milestone' opens the composer; with none, the empty state teaches
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-125 FrisFocusUITests/MilestoneUITests/testZone`

**REQ-126 · Milestone detail**
- GIVEN a milestone WHEN steps are added, a journey photo and voice memo attached, a note linked, and it is marked complete THEN each shows, and the celebration offers Share / Not now
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-126 FrisFocusUITests/MilestoneUITests/testDetailFlow`

**REQ-127 · Deleting a milestone**
- GIVEN a milestone with credits and linked notes WHEN deleted and confirmed THEN its steps, media and credits are removed and the notes remain; open elsewhere it shows 'This milestone is gone'
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-127 FrisFocusTests/MilestoneTests/testDeleteKeepsNotes`

**REQ-128 · Milestone nudge**
- GIVEN a dated, unfinished milestone WHEN nudges refresh THEN one notification is pending at 9 AM on that date; completing or deleting removes it; undated milestones get none
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-128 FrisFocusTests/MilestoneNudgeTests/testSingleNudge`

**REQ-129 · Milestone share attribution**
- GIVEN the milestone share camera WHEN shared outside THEN '@USERNAME · FRISFOCUS' is always present; WHEN shared in-app THEN it is absent
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-129 FrisFocusTests/ShareCardTests/testMilestoneAttribution`

**REQ-130 · No 'target week' wording remains**
- GIVEN milestone UI copy WHEN searched THEN it refers to a target date, never a target week
- Check: code check · runs on: here
  `! grep -rniE 'target week' ios-frisfocus/FrisFocus --include=*.swift`

**REQ-336 · Milestone steps can be reordered**
- GIVEN a milestone with three steps WHEN a step is dragged to a new position THEN the order persists across relaunch and sync
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-336 FrisFocusUITests/MilestoneUITests/testReorderSteps`

**REQ-337 · Undownloaded milestone media says Still syncing**
- GIVEN a milestone whose journey media has not downloaded on this device WHEN detail opens THEN 'Still syncing…' shows in place of the media, then the media once it arrives
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-337 FrisFocusTests/MilestoneTests/testStillSyncingPlaceholder`

**REQ-338 · Milestone share overlay toggles**
- GIVEN the milestone share camera WHEN journey strip, steps/LANDED, season name and timeline are toggled THEN the overlay shows exactly the enabled parts, and there is no points option and no point value on the card
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-338 FrisFocusTests/ShareCardTests/testMilestoneOverlayToggles`

**REQ-387 · Milestone shares never carry points**
- GIVEN any milestone share card, in-app or external WHEN rendered THEN no point value appears and no layer can turn one on
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-387 FrisFocusTests/ShareCardTests/testMilestoneCardHasNoPoints`

### Seasons

**REQ-131 · Season setup runs end to end**
- GIVEN a stubbed season-setup service WHEN the person goes Begin → conversation → review → shape → naming → begins THEN a season is committed with the reviewed rubric
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-131 FrisFocusUITests/SeasonSetupUITests/testEndToEnd`

**REQ-132 · Begin offers the saved conversation**
- GIVEN a saved conversation WHEN Begin shows THEN a 'continue where you left off' card with its age appears, and Begin asks Start fresh / Keep my saved conversation
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-132 FrisFocusUITests/SeasonSetupUITests/testBeginWithSave`

**REQ-133 · Conversation surface**
- GIVEN a reply with threads, a teaching note and answer options WHEN shown THEN the question types out large, thread chips (≤8) appear, the note shows, and tapping a pill sends it
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-133 FrisFocusUITests/SeasonSetupUITests/testConversationSurface`

**REQ-134 · Voice answers in the chosen language**
- GIVEN a transcription language in Settings → Language WHEN the mic is used THEN speech is transcribed in that locale into an editable transcript
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-134 FrisFocusTests/SpeechCaptureTests/testUsesChosenLocale`

**REQ-135 · Close keeps or discards**
- GIVEN the conversation WHEN Close is tapped THEN Save & exit keeps the snapshot, Discard clears it, Keep going returns
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-135 FrisFocusUITests/SeasonSetupUITests/testCloseOptions`

**REQ-136 · Review edits are saved**
- GIVEN the review stage WHEN any area, task, behavior, booster, floor or milestone is edited THEN the resume snapshot reflects it immediately
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-136 FrisFocusTests/SeasonSetupResumeTests/testReviewEditsSaved`

**REQ-137 · Shape your week**
- GIVEN the shape stage WHEN a fixed block and per-task part of day are set THEN they commit as buckets and placements; skipping it commits defaults
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-137 FrisFocusUITests/SeasonSetupUITests/testShapeYourWeek`

**REQ-138 · The intention is saved**
- GIVEN an intention typed at naming WHEN the season locks in THEN Season.intention holds it and it shows on My profile and the season card
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-138 FrisFocusTests/SeasonCommitTests/testIntentionSaved`

**REQ-139 · Committing a new season archives the old one**
- GIVEN a current season WHEN a new one is committed THEN the old one is archived restorably, to-dos clear, and logs and notes remain
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-139 FrisFocusTests/SeasonCommitTests/testNewSeasonArchivesOld`

**REQ-140 · Committing over a provisional season edits it in place**
- GIVEN a provisional cold-start season WHEN setup commits THEN it keeps id, start date and logs and is no longer provisional
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-140 FrisFocusTests/SeasonCommitTests/testProvisionalEditedInPlace`

**REQ-141 · Targets are achievable**
- GIVEN a rubric WHEN committed THEN the daily target ≤ everything possible in a day and the weekly ≤ 7×daily plus booster headroom
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-141 FrisFocusTests/SeasonCommitTests/testTargetsCapped`

**REQ-142 · Setup resumes exactly**
- GIVEN a snapshot at each stage WHEN setup reopens THEN it returns to that stage with its draft; a corrupt snapshot is dropped; days paused are sent once
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-142 FrisFocusTests/SeasonSetupResumeTests/testResumeEachStage FrisFocusTests/SeasonSetupResumeTests/testCorruptDropped FrisFocusTests/SeasonSetupResumeTests/testPausedDaysSentOnce`

**REQ-143 · Setup failures recover**
- GIVEN the service returns offline, 429, 503 or 502 WHEN a turn fails THEN the banner shows the message and Try again resends; inline from the fork it offers 'Build it in about a minute', as a sheet 'Start from a simple board'
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-143 FrisFocusUITests/SeasonSetupUITests/testFailureInline FrisFocusUITests/SeasonSetupUITests/testFailureSheet`

**REQ-144 · Setup needs sign-in**
- GIVEN signed out WHEN setup is opened THEN 'You need to be signed in to set up a season.' shows
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-144 FrisFocusUITests/SeasonSetupUITests/testSignedOut`

**REQ-145 · season-setup validates the rubric**
- GIVEN model output exceeding limits or referencing unknown tasks WHEN validated THEN categories ≤8, tasks ≤30, values and tiers clamp, bad rule references drop, length clamps to 14–365, malformed JSON retries once then 502
- Check: Deno test · runs on: here
  `bash scripts/verify/deno.sh season-setup 'validateRubric'`

**REQ-146 · Season stats**
- GIVEN logged days WHEN Stats opens THEN Week (chart, goal line, day breakdown, vs last week), Month and Season (week chart, totals, days left, hit rate) show; with no data 'A quiet season — so far.'
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-146 FrisFocusUITests/SeasonUITests/testStats`

**REQ-147 · End a season**
- GIVEN season options WHEN 'End season, keep what I choose' is used THEN the carry-forward picker brings exactly the chosen items into the new season
- Check: UI test + unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-147 FrisFocusTests/SeasonCarryForwardTests/testChosenItemsCarry FrisFocusUITests/SeasonUITests/testEndSeasonOptions`

**REQ-148 · Milestone-ending season completes**
- GIVEN a milestone-ending season WHEN the last milestone completes THEN 'Every milestone landed' offers Start the next season / Keep going and nothing is wiped
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-148 FrisFocusUITests/SeasonUITests/testMilestoneEnding`

**REQ-149 · Date-ending season completes**
- GIVEN a date-ending season WHEN its end date arrives THEN the same Start the next season / Keep going moment shows once
- Check: UI test + unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-149 FrisFocusTests/SeasonEndTests/testDateEndingMoment FrisFocusUITests/SeasonUITests/testDateEnding`

**REQ-150 · Past seasons**
- GIVEN an archived season WHEN 'Make this my season again' is confirmed THEN the current one is archived and the old one restored in full; summary-only seasons say they can't be reopened
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-150 FrisFocusTests/SeasonArchiveTests/testRestore FrisFocusTests/SeasonArchiveTests/testSummaryOnly`

**REQ-151 · Season invitation card**
- GIVEN a provisional season with a qualifying observation WHEN Home shows THEN the card appears; 'Not now' quiets that observation for good; the card retires after 3 dismissals or 30 days
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-151 FrisFocusTests/SeasonInvitationTests/testRules`

**REQ-152 · Season card is published on change**
- GIVEN a season change (commit, rename, cover, intention, milestone) WHEN saved THEN the season card is republished to season_cards
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-152 FrisFocusTests/SeasonCardTests/testPublishedOnChange`

**REQ-153 · Season sync**
- GIVEN season slices edited offline WHEN back online THEN pending slices upload, deleted entries leave tombstones, and nothing flushes before the cloud restore is confirmed
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-153 FrisFocusTests/SeasonSyncTests/testPendingSlices FrisFocusTests/SeasonSyncTests/testTombstones FrisFocusTests/SeasonSyncTests/testFlushWaitsForRestore`

**REQ-154 · Scoring settings**
- GIVEN Scoring settings WHEN an area is renamed, recolored, reset or added THEN the season reflects it
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-154 FrisFocusUITests/SeasonUITests/testScoringSettings`

**REQ-339 · Season setup opens from every entry point**
- GIVEN the fork, Scoring settings → New season, season detail 'Next season', the 'Every milestone landed' alert and the Home invitation card WHEN each is used THEN season setup opens at Begin
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-339 FrisFocusUITests/SeasonSetupUITests/testEntryPoints`

**REQ-340 · Skip to a starter board from the conversation**
- GIVEN the season conversation WHEN Skip is tapped THEN a starter board opens in review, and committing it creates a season
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-340 FrisFocusUITests/SeasonSetupUITests/testSkipToStarterBoard`

**REQ-341 · Spoken replies are optional**
- GIVEN spoken replies off (default) WHEN a question arrives THEN nothing is spoken; GIVEN it on THEN the question is read aloud and stops when the person starts answering
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-341 FrisFocusTests/SeasonSetupVoiceTests/testSpokenRepliesToggle`

**REQ-342 · Naming suggests a name and pre-selects the ending**
- GIVEN the naming stage WHEN the service suggests a name THEN it is pre-filled, or 'New Season' if none; the ending read from the conversation is pre-selected and can be changed
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-342 FrisFocusTests/SeasonSetupNamingTests/testSuggestedNameAndEnding`

**REQ-343 · Setup snapshot lifecycle**
- GIVEN setup opened WHEN the person has neither spoken nor used the starter board THEN no snapshot is saved; after they have, every exchange saves one; lock-in, Start fresh and Discard each clear it
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-343 FrisFocusTests/SeasonSetupResumeTests/testSnapshotOnlyAfterEngagement FrisFocusTests/SeasonSetupResumeTests/testClearedAtLockIn`

**REQ-344 · Scoring after lock-in makes no network or AI call**
- GIVEN a committed season WHEN tasks are completed and the day scores THEN no AI function is called and scoring works with the network off
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-344 FrisFocusTests/ScoringTests/testScoringIsLocal`

**REQ-345 · Season Tasks tab**
- GIVEN the inline season view WHEN the Tasks tab opens THEN tasks are grouped by area, mode filters narrow them, to-dos are listed, and Cadence credits show under 'Earned from Cadence'
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-345 FrisFocusUITests/SeasonUITests/testTasksTab`

**REQ-346 · Week stats day breakdown and share**
- GIVEN the Week stats WHEN a day is tapped THEN its breakdown shows entries with proof thumbnails; WHEN 'share week suns' is used THEN the share camera opens with the 7-sun week subject
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-346 FrisFocusUITests/SeasonUITests/testWeekDayBreakdownAndShare`

**REQ-347 · Past season recap**
- GIVEN an archived season WHEN its recap opens THEN cover, intention, length and each milestone's result show
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-347 FrisFocusUITests/SeasonUITests/testPastSeasonRecap`

**REQ-348 · Season card can be customised**
- GIVEN My profile WHEN the cover (one of 7 skies, a photo or a colour), accent and mood line are changed THEN the card updates and is republished for friends
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-348 FrisFocusUITests/ProfileUITests/testCustomiseSeasonCard`

**REQ-349 · Season invitation card actions**
- GIVEN the invitation card WHEN its CTA is tapped THEN it opens season setup or a Task Tune scoped to the observed task or area
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-349 FrisFocusUITests/SeasonUITests/testInvitationCardCTA`

**REQ-350 · On-device season snapshot is a fallback**
- GIVEN the primary season store is unreadable and the cloud is unreachable WHEN the app launches THEN the latest on-device snapshot is loaded and nothing is uploaded over the cloud copy
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-350 FrisFocusTests/SeasonSyncTests/testSnapshotFallback`

### Friends

**REQ-155 · Find and add by username**
- GIVEN Friends WHEN a @username, name or email is searched THEN matches show with Add; none shows 'No one found…'
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-155 FrisFocusUITests/FriendsUITests/testSearchAdd`

**REQ-156 · Invite link and QR**
- GIVEN Invite friends WHEN opened THEN share link, QR code and copy link work and carry the person's id
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-156 FrisFocusUITests/FriendsUITests/testInviteLinkAndQR`

**REQ-157 · Invite landing page**
- GIVEN GET /invite?u=<id> WHEN valid THEN an escaped page with name, photo, @username and Open FrisFocus returns; invalid → 'missing its code' page; non-GET/HEAD → 405; Cache-Control max-age=300
- Check: Deno test · runs on: here
  `bash scripts/verify/deno.sh invite 'invite'`

**REQ-158 · Add-friend sheet states**
- GIVEN a link to a person WHEN opened THEN Add / Request sent (Cancel) / Accept / Already friends reflect the real state; an unknown id shows 'We couldn't find that person'
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-158 FrisFocusUITests/FriendsUITests/testAddFriendSheetStates`

**REQ-159 · Contacts matching is hashed**
- GIVEN contacts permission WHEN matching runs THEN both emails and phone numbers leave the device only as hashes
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-159 FrisFocusTests/ContactsMatchTests/testEmailsAndPhonesHashed`

**REQ-160 · Contacts states**
- GIVEN contacts denied / no matches / matches WHEN the contacts screen opens THEN 'Contacts access is off' with Open Settings, 'No matches yet', or On FrisFocus and Invite sections show
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-160 FrisFocusUITests/FriendsUITests/testContactsStates`

**REQ-161 · Discover people**
- GIVEN Discover WHEN opened THEN live search, friends-of-friends by mutual count, newest members and opt-in Near you (coarse area) appear; empty shows 'No one new right now'
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-161 FrisFocusUITests/DiscoverUITests/testDiscoverSections`

**REQ-162 · Discover queries work under the profiles lockdown**
- GIVEN a signed-in role WHEN each discover query runs THEN it succeeds (no filter on unreadable columns) and test accounts are excluded server-side
- Check: unit test + SQL test + code check · runs on: Mac
  `bash scripts/verify/ios.sh REQ-162 FrisFocusTests/DiscoverServiceTests/testQueriesUseReadableColumnsOnly && ! grep -n '"is_test"' ios-frisfocus/FrisFocus/Services/DiscoverService.swift && bash scripts/verify/sql.sh backend/tests/sql/discover_queries.sql`

**REQ-163 · Friend requests**
- GIVEN incoming and sent requests WHEN accepted, declined or cancelled THEN friendships update on both sides and the Home banner shows on arrival and on acceptance
- GIVEN two users WHEN a request is accepted, declined or cancelled THEN the database rows are correct for both and only the right party may perform each action
- Check: UI test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-163 FrisFocusUITests/FriendsUITests/testRequests && bash scripts/verify/sql.sh backend/tests/sql/friend_requests.sql`

**REQ-164 · Friend hub**
- GIVEN a friend WHEN their profile opens THEN the day at the tier they chose, areas, shared circles and pacts, mutual friends, and Cheer / send proof / thread / propose pact / stories all work
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-164 FrisFocusUITests/FriendHubUITests/testHub`

**REQ-165 · Friend menu actions**
- GIVEN a friend WHEN What {name} sees, Mute, Report, Block or Remove friend (confirm) is chosen THEN each takes effect
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-165 FrisFocusUITests/FriendHubUITests/testMenuActions`

**REQ-166 · Blocked and test accounts never surface**
- GIVEN blocked and is_test profiles WHEN search_people, match_contacts, match_contact_keys or discover runs as an authenticated user THEN neither appears
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/people_visibility.sql`

**REQ-351 · People you may know card**
- GIVEN suggestions exist WHEN the card shows THEN each person has Add and can be dismissed; blocked and test accounts never appear; with none the card is hidden
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-351 FrisFocusUITests/DiscoverUITests/testPeopleYouMayKnow`

**REQ-352 · Discover profile preview**
- GIVEN a Discover result WHEN tapped THEN a preview shows header, current season, 'N in common' and Add, and Add sends a request
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-352 FrisFocusUITests/DiscoverUITests/testProfilePreview`

**REQ-353 · Friend row menu**
- GIVEN a row on the Friends list WHEN its menu offers Report, Remove friend and Block THEN each takes effect (remove and block after confirmation)
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-353 FrisFocusUITests/FriendsUITests/testRowMenu`

**REQ-354 · Invite landing shows Get FrisFocus only when configured**
- GIVEN INVITE_INSTALL_URL set WHEN the landing renders THEN a 'Get FrisFocus' link to it shows; unset, no such link
- Check: Deno test · runs on: here
  `bash scripts/verify/deno.sh invite 'install link'`

**REQ-355 · Near you is opt-in and coarse**
- GIVEN Near you off (default) WHEN Discover loads THEN no location is read or sent; GIVEN it on THEN only a coarse area (~50 km) is stored and matched, never coordinates
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-355 FrisFocusTests/DiscoverTests/testNearYouOptInCoarse`

### Privacy

**REQ-167 · Visibility tiers render what they promise**
- GIVEN Quiet, Open and Full WHEN a friend's view is projected THEN Quiet has season and mood only, Open has progress without task names, Full has the real day (open items only with the sub-switch)
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-167 FrisFocusTests/VisibilityTierTests/testQuiet FrisFocusTests/VisibilityTierTests/testOpen FrisFocusTests/VisibilityTierTests/testFull FrisFocusTests/VisibilityTierTests/testOpenItemsSubSwitch`

**REQ-168 · Open is the default tier**
- GIVEN a friendship with no share_tiers row WHEN read by client or get_season_cards THEN it is Open
- Check: unit test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-168 FrisFocusTests/VisibilityTierTests/testDefaultOpen && bash scripts/verify/sql.sh backend/tests/sql/season_cards.sql`

**REQ-169 · Never-shared data stays private at every tier**
- GIVEN Full tier WHEN any friend-facing payload is built THEN it contains no points, behaviors to reduce, penalty limits, private focus attachments, or Cadence points unless opted in
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-169 FrisFocusTests/VisibilityTierTests/testNeverSharedFields`

**REQ-170 · See your page as friends do**
- GIVEN My profile WHEN the eye menu previews Quiet, Open or Full THEN the page renders exactly that tier and shows no point values anywhere
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-170 FrisFocusUITests/ProfileUITests/testPreviewTiers`

**REQ-171 · Profiles are locked down**
- GIVEN anon and authenticated roles WHEN profiles is queried THEN anon reads nothing, authenticated reads public columns only, and email, season_card and is_test are unreadable
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/profiles_lockdown.sql`

**REQ-172 · Season cards are friends-only and tiered**
- GIVEN get_season_cards WHEN called by a non-friend, a blocked friend, and a Quiet-tier friend THEN they get nothing, nothing, and a card without milestones/intention/past seasons/counts
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/season_cards.sql`

### Circles

**REQ-173 · One circle surface**
- GIVEN a circle WHEN reached from the Friends page, Profile → Circles, or a push THEN the same detail screen opens with the same capabilities
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-173 FrisFocusUITests/CirclesUITests/testSingleSurfaceFromEveryEntry`

**REQ-174 · The duplicate circle stack is gone**
- GIVEN the codebase WHEN searched THEN the local-only circle detail/settings stack is removed and nothing references it
- Check: code check · runs on: here
  `! test -e ios-frisfocus/FrisFocus/Views/Circles/CircleDetailView.swift && ! grep -rn 'CircleDetailView(' ios-frisfocus/FrisFocus --include=*.swift`

**REQ-175 · Invite-and-accept everywhere**
- GIVEN a circle created with friends WHEN it syncs THEN friends receive invitations, not memberships
- GIVEN an authenticated user WHEN they insert a circle_members row for someone else THEN the database refuses it
- Check: unit test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-175 FrisFocusTests/CircleCreateTests/testCreateInvitesNotEnrolls && bash scripts/verify/sql.sh backend/tests/sql/circle_membership.sql`

**REQ-176 · Create a circle**
- GIVEN Create circle WHEN name, shape (witness/parallel/collective/hybrid), friends, list or target, window, visibility and join rule are set THEN the circle exists with those and the creator is owner
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-176 FrisFocusUITests/CirclesUITests/testCreateCircle`

**REQ-177 · Join by invitation**
- GIVEN an invitation WHEN Join circle or Decline is tapped THEN membership or removal of the invitation follows on both sides
- GIVEN an invitation WHEN the invitee (and only the invitee) accepts or declines THEN membership and invitation rows are correct
- Check: UI test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-177 FrisFocusUITests/CirclesUITests/testInvitationJoinDecline && bash scripts/verify/sql.sh backend/tests/sql/circle_invitations.sql`

**REQ-178 · Discover public circles**
- GIVEN public circles WHEN Discover circles opens THEN open ones offer Join (instant) and approval ones Ask to join → Requested
- GIVEN discover_public_circles WHEN called THEN circles owned by test accounts, already joined, or ended are excluded
- Check: UI test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-178 FrisFocusUITests/CirclesUITests/testDiscoverJoin && bash scripts/verify/sql.sh backend/tests/sql/discover_circles.sql`

**REQ-179 · Join-request queue**
- GIVEN requests to join WHEN an owner or admin approves or declines THEN the requester becomes a member or is told no
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-179 FrisFocusUITests/CirclesUITests/testJoinRequestQueue`

**REQ-180 · Invite more friends**
- GIVEN a circle WHEN Invite is opened THEN non-member friends are listed; with none left 'Everyone's already here'
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-180 FrisFocusUITests/CirclesUITests/testInviteMore`

**REQ-181 · Role and removal rules**
- GIVEN owner, admin and member WHEN removals are attempted THEN anyone can leave, owner removes non-owners, admin removes plain members only, and others are refused by the database
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/circle_roles.sql`

**REQ-182 · Ownership transfer is atomic**
- GIVEN transfer_circle_ownership WHEN called by the owner to a member THEN owner and roles change in one transaction; to a non-member, by a non-owner, or by anon it fails and changes nothing
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/circle_transfer.sql`

**REQ-183 · Parallel circle detail**
- GIVEN a parallel circle WHEN its detail opens THEN 'The work' supports check-off, link to a personal task and add to story, with Today/Overall, and 'The circle today' shows each member's done of total
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-183 FrisFocusUITests/CircleDetailUITests/testParallel`

**REQ-184 · Collective circle detail**
- GIVEN a collective circle WHEN a member logs a contribution THEN the bar and member totals update for everyone
- GIVEN members of a collective circle WHEN one logs a contribution THEN every member can read it and non-members cannot
- Check: UI test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-184 FrisFocusUITests/CircleDetailUITests/testCollective && bash scripts/verify/sql.sh backend/tests/sql/circle_contributions.sql`

**REQ-185 · Witness circle detail**
- GIVEN a witness circle WHEN its detail opens THEN 'In the room' / 'N present' shows each member at their own tier
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-185 FrisFocusUITests/CircleDetailUITests/testWitness`

**REQ-186 · Circle hero**
- GIVEN a circle WHEN its hero shows THEN the type-tinted sky, shared header photo (owner/admin can change), member stack with +N, Our story and new-clip badge appear; Add to story tags the latest finished task
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-186 FrisFocusUITests/CircleDetailUITests/testHero`

**REQ-187 · Circle governance syncs**
- GIVEN an owner changes 'Members can propose tasks', approves a task request, adds or sets aside a layer, or a chapter is recorded WHEN another member's device refreshes THEN it shows the same state
- GIVEN circle governance state WHEN stored THEN it lives in synced tables writable by owner/admin only and readable by members
- Check: unit test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-187 FrisFocusTests/CircleGovernanceSyncTests/testProposalsSetting FrisFocusTests/CircleGovernanceSyncTests/testTaskRequestQueue FrisFocusTests/CircleGovernanceSyncTests/testLayerChange FrisFocusTests/CircleGovernanceSyncTests/testChapters && bash scripts/verify/sql.sh backend/tests/sql/circle_governance.sql`

**REQ-188 · Leave or delete a circle**
- GIVEN a member or owner WHEN Leave circle or Delete circle is confirmed THEN the member leaves or the circle is gone for everyone
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-188 FrisFocusUITests/CirclesUITests/testLeaveDelete`

**REQ-189 · Circle states**
- GIVEN no circles / a deleted circle / a failed action WHEN shown THEN 'No circles yet — start one with a friend', 'This circle is no longer available' with Back to circles, or 'Something went wrong'
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-189 FrisFocusUITests/CirclesUITests/testStates`

**REQ-190 · Our story timeline**
- GIVEN a circle's history WHEN Our story opens THEN chapters show completed / set aside / returned and nothing is deleted
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-190 FrisFocusUITests/CircleDetailUITests/testOurStory`

**REQ-191 · Blocking inside a shared circle**
- GIVEN two members who block each other WHEN either views the circle THEN neither sees the other's posts, clips, presence or progress, and both stay members
- Check: unit test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-191 FrisFocusTests/CircleBlockTests/testBlockedHiddenInCircle && bash scripts/verify/sql.sh backend/tests/sql/circle_block_visibility.sql`

**REQ-356 · Circle content is members-only**
- GIVEN a private circle WHEN a non-member queries its members, shared tasks, contributions, clips or events THEN nothing is returned; a public circle exposes only its discover listing to non-members
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/circle_visibility.sql`

**REQ-357 · Governance permissions are enforced and synced**
- GIVEN owner, admin and member WHEN promote/demote, visibility, join rule, blurb and header photo are changed THEN only owner/admin succeed (only the owner deletes the circle), the database refuses others, and another member's device shows the change after refresh
- Check: unit test + SQL test · runs on: Mac
  `bash scripts/verify/sql.sh backend/tests/sql/circle_governance.sql && bash scripts/verify/ios.sh REQ-357 FrisFocusTests/CircleGovernanceSyncTests/testRolesAndSettingsSync`

**REQ-388 · A time-boxed circle closes when its window ends**
- GIVEN a time-boxed circle WHEN its end date passes THEN new check-offs, contributions and clips are refused (app and database) and the circle stays readable in Our story
- Check: unit test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-388 FrisFocusTests/CircleWindowTests/testClosedAfterWindow && bash scripts/verify/sql.sh backend/tests/sql/circle_window.sql`

**REQ-389 · Closing card for a time-boxed circle**
- GIVEN a circle whose window just ended WHEN a member next opens the app THEN a closing card shows each member's days kept side by side with no ranking, once
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-389 FrisFocusUITests/CirclesUITests/testClosingCard`

**REQ-390 · Owner extends or restarts a closed circle**
- GIVEN a closed time-boxed circle WHEN the owner extends the window or restarts it THEN it reopens for everyone with the new dates; members cannot do this
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-390 FrisFocusUITests/CirclesUITests/testExtendRestart`

### Circle events

**REQ-192 · Create an event**
- GIVEN a circle WHEN a member creates an event with title, time, place, repeat, linked task and reminder THEN members see it and the reminder is pending
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-192 FrisFocusUITests/EventsUITests/testCreateEvent`

**REQ-193 · RSVP**
- GIVEN an event WHEN members choose Going / Maybe / Can't THEN tallies update for everyone
- GIVEN members WHEN they RSVP THEN each can only write their own RSVP and every member can read the tallies
- Check: UI test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-193 FrisFocusUITests/EventsUITests/testRSVP && bash scripts/verify/sql.sh backend/tests/sql/event_rsvps.sql`

**REQ-194 · Check-in window**
- GIVEN an event WHEN 'I'm here' is tried before 1 h prior, during, and after the end (2 h if no end) THEN it is allowed only in the window, with HAPPENING NOW / STARTING SOON badges
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-194 FrisFocusTests/CircleEventTests/testCheckInWindow FrisFocusTests/CircleEventTests/testBadges`

**REQ-195 · Delete an event**
- GIVEN the creator or an owner/admin WHEN an event is deleted THEN RSVPs and check-ins go and its proofs stay; others cannot delete it
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-195 FrisFocusTests/CircleEventTests/testDeletePermissions`

**REQ-196 · Repeating events**
- GIVEN a weekly event with an end count WHEN an occurrence passes THEN the next is created, until the count is reached
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-196 FrisFocusTests/CircleEventTests/testRepeats`

**REQ-197 · Upcoming events glance**
- GIVEN an event soon WHEN Home shows THEN the glance names it and opens its detail; with none, 'No events yet' in the circle
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-197 FrisFocusUITests/EventsUITests/testGlanceAndEmpty`

**REQ-358 · New events notify members**
- GIVEN a member creates an event WHEN it saves THEN every other member who hasn't disabled circle activity is sent a push that opens the event
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-358 FrisFocusTests/CircleEventTests/testCreateSendsPush`

**REQ-359 · Monthly and end-by-date repeats**
- GIVEN a monthly event and a daily event ending on a date WHEN occurrences pass THEN the next is created on the right day, and none after the end date
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-359 FrisFocusTests/CircleEventTests/testMonthlyAndEndDate`

**REQ-360 · Event permissions are enforced by the database**
- GIVEN an event WHEN a plain member who didn't create it deletes or edits it THEN the database refuses; the creator or circle owner/admin succeeds and RSVPs/check-ins go with it
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/circle_events.sql`

### Golden Hour

**REQ-198 · Golden Hour schema is versioned**
- GIVEN a fresh database WHEN backend/migrations apply THEN golden_hour_settings, golden_hour_picks and golden_hour_posts exist with RLS and policies
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/golden_hour_schema.sql`

**REQ-199 · Moment time is the same on every device**
- GIVEN fixed, turns and surprise modes WHEN two devices in different timezones compute today's moment THEN they get the same instant; surprise falls 9 AM–6 PM in the configurer's zone; turns falls back to surprise if nobody picks
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-199 FrisFocusTests/GoldenHourTimeTests/testFixed FrisFocusTests/GoldenHourTimeTests/testTurns FrisFocusTests/GoldenHourTimeTests/testSurprise FrisFocusTests/GoldenHourTimeTests/testCrossTimezone`

**REQ-200 · Only owners and admins change Golden Hour**
- GIVEN a member WHEN they try to change settings THEN the UI shows a read-only summary and the database refuses the write
- Check: UI test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-200 FrisFocusUITests/GoldenHourUITests/testMemberReadOnly && bash scripts/verify/sql.sh backend/tests/sql/golden_hour_permissions.sql`

**REQ-201 · Late or oversized posts are refused by the database**
- GIVEN a post after the 5-minute window, or with a client-supplied fired_at in the past, or over the size limit WHEN inserted THEN the database refuses it; a post inside the window succeeds
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/golden_hour_posting.sql`

**REQ-202 · Golden Hour notifications**
- GIVEN many circles WHEN scheduled THEN at most 12 moments over the next 3 days are pending, soonest first; only fixed mode gets the 10-minute heads-up; the wall-closing reminder is cancelled on opening the wall
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-202 FrisFocusTests/GoldenHourScheduleTests/testCapAndOrder FrisFocusTests/GoldenHourScheduleTests/testHeadsUpFixedOnly FrisFocusTests/GoldenHourScheduleTests/testWallReminderCancelled`

**REQ-203 · Posting notifies the circle**
- GIVEN a member posts WHEN it uploads THEN other members are sent a golden_post push with time left
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-203 FrisFocusTests/GoldenHourTests/testPostNotifiesMembers`

**REQ-204 · Host routing**
- GIVEN upcoming, live-unposted, live-posted, viewing and over phases WHEN Golden Hour opens THEN residue card, camera, wall, wall and residue card show respectively
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-204 FrisFocusTests/GoldenHourTests/testHostRouting`

**REQ-205 · Post to see**
- GIVEN the wall WHEN the person hasn't posted THEN tiles are blurred; after posting they clear; having missed it they stay blurred with 'Tomorrow's hour is yours.'
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-205 FrisFocusUITests/GoldenHourUITests/testPostToSee`

**REQ-206 · The wall closes**
- GIVEN the wall WHEN shown THEN 'WALL CLOSES IN mm:ss' counts down, members show 'still has m:ss' or 'quiet today', long-press offers Report / Hide / Block, and the footer promises deletion
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-206 FrisFocusUITests/GoldenHourUITests/testWallDetails`

**REQ-207 · Residue card never shows media**
- GIVEN the hour is over WHEN the residue card shows THEN it has attendance ('X of Y made it') and streak and no media
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-207 FrisFocusUITests/GoldenHourUITests/testResidue`

**REQ-208 · Golden Hour sweep**
- GIVEN posts older than 65 minutes with media WHEN golden-hour-sweep runs THEN their objects are removed and media_path nulled, rows kept, at most 200 per run, idempotent
- Check: Deno test · runs on: here
  `bash scripts/verify/deno.sh golden-hour-sweep 'sweep'`

**REQ-323 · Gold orb shows the most urgent moment**
- GIVEN Golden Hour moments in several circles WHEN Home and Circles render THEN one gold orb reflects the most urgent (live before upcoming, soonest first) and opens that circle's Golden Hour; with none, no orb
- Check: UI test + unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-323 FrisFocusTests/GoldenHourTests/testOrbPicksMostUrgent FrisFocusUITests/GoldenHourUITests/testOrbOpensMoment`

**REQ-324 · Golden Hour capture is a strict 5-minute camera**
- GIVEN a live moment WHEN the camera opens THEN tap takes a photo, hold records at most 10 s, there is no editor, and after 5 minutes from fire the shutter is disabled with calm copy
- Check: UI test + unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-324 FrisFocusTests/GoldenHourTests/testCaptureLimits FrisFocusUITests/GoldenHourUITests/testCameraNoEditor`

**REQ-325 · Members take turns picking the time**
- GIVEN turns mode WHEN today's picker is chosen THEN only that member is asked to pick a time, other members cannot see it before it fires, and the rotation advances the next day
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-325 FrisFocusTests/GoldenHourTimeTests/testTurnsRotationAndSecrecy`

**REQ-326 · Golden Hour streaks and attendance**
- GIVEN posting history over several days WHEN the residue card or entry shows THEN 'X of Y made it' counts today's posters and the streak counts consecutive days the circle showed up
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-326 FrisFocusTests/GoldenHourTests/testStreakAndAttendance`

**REQ-327 · Golden Hour posts are members-only and block-aware**
- GIVEN golden_hour_posts and golden-hour bucket objects WHEN read by a non-member, a member, and a member in a block relationship with the poster THEN only the non-blocked member sees them, in both the table and storage
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/golden_hour_visibility.sql`

### Pacts

**REQ-209 · Propose a pact**
- GIVEN a friend WHEN a pact with title, tasks and duration is proposed THEN the friend sees it pending with Accept / Decline and gets a pact invite push
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-209 FrisFocusUITests/PactsUITests/testPropose`

**REQ-210 · Pact lifecycle**
- GIVEN a pending pact WHEN accepted THEN both windows start together; declined → 'This pact was declined.'; ended manually or by window → completed; leave → gone for both
- GIVEN a pact WHEN accepted, declined, ended or left THEN only its two participants can change it and the rows reflect the outcome for both
- Check: unit test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-210 FrisFocusTests/PactTests/testAccept FrisFocusTests/PactTests/testDecline FrisFocusTests/PactTests/testEnd FrisFocusTests/PactTests/testAutoComplete FrisFocusTests/PactTests/testLeaveDeletesForBoth && bash scripts/verify/sql.sh backend/tests/sql/pact_lifecycle.sql`

**REQ-211 · Pact detail is symmetric**
- GIVEN an active pact WHEN detail opens THEN both people face each other with 'N of {window} days' each, today's tasks, Cheer {partner}, and no winner
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-211 FrisFocusUITests/PactsUITests/testDetail`

**REQ-212 · Pact closing**
- GIVEN two pacts ended WHEN the app opens THEN the closing sheet shows the oldest first with both counts and an honest line even if both fell off
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-212 FrisFocusTests/PactTests/testClosingOrderAndLine`

**REQ-213 · Pacts list is reachable in the app**
- GIVEN Friends or a friend's hub WHEN the person looks for their pacts THEN a visible entry opens the Pacts list, which can be closed
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-213 FrisFocusUITests/PactsUITests/testPactsListReachable`

**REQ-361 · Pacts are visible only to the two people**
- GIVEN a pact WHEN a third user queries it or its progress THEN nothing is returned; only the two participants can update it
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/pacts.sql`

**REQ-362 · Pact accept push and Start together entry**
- GIVEN Start together WHEN a pact is proposed from it THEN the friend gets the invite; WHEN they accept THEN the proposer gets an accept push that opens the pact
- Check: UI test + unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-362 FrisFocusUITests/PactsUITests/testProposeFromStartTogether FrisFocusTests/PactTests/testAcceptSendsPush`

### Proofs & messages

**REQ-214 · Send a proof 1:1**
- GIVEN a friend's thread WHEN a photo proof is sent THEN upload progress shows and the friend receives it in direct_messages
- Check: UI test + unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-214 FrisFocusUITests/ProofsUITests/testSendProof FrisFocusTests/MessageGraphTests/testSendProofWritesMessage`

**REQ-215 · Failed sends persist**
- GIVEN an upload failure WHEN it fails THEN the message shows 'Not sent · Tap to retry' with Delete, survives relaunch, and retry sends it
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-215 FrisFocusTests/MessageGraphTests/testFailedSendPersistsAndRetries`

**REQ-216 · Unsend**
- GIVEN a sent message WHEN unsent THEN it disappears for both people
- GIVEN a sent message WHEN its sender deletes it THEN it is gone for both; the recipient cannot delete the sender's message
- Check: unit test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-216 FrisFocusTests/MessageGraphTests/testUnsend && bash scripts/verify/sql.sh backend/tests/sql/direct_messages_unsend.sql`

**REQ-217 · Proofs inbox**
- GIVEN conversations WHEN the inbox opens THEN one row per person shows preview, time, unread dot and Opened/Seen receipt; tap opens the thread, hold opens the camera, compose starts a new one
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-217 FrisFocusUITests/ProofsUITests/testInbox`

**REQ-218 · Thread**
- GIVEN a thread WHEN opened THEN notes show as bubbles and proofs as 'Tap to view' pills, earlier messages load on demand, and an empty thread says 'Just you two'
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-218 FrisFocusUITests/ProofsUITests/testThread`

**REQ-219 · Thread presence**
- GIVEN both people in a thread WHEN one types or watches a proof THEN the other sees here now / TYPING… / WATCHING YOUR PROOF
- GIVEN a pair's presence channel WHEN a third user subscribes THEN they are refused (channel authorization)
- Check: unit test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-219 FrisFocusTests/ThreadPresenceTests/testStates && bash scripts/verify/sql.sh backend/tests/sql/thread_presence.sql`

**REQ-220 · Proof player**
- GIVEN an incoming proof WHEN opened THEN it is marked watched, a reaction sends a big emoji note and a push, and Hide / Report work
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-220 FrisFocusTests/MessageGraphTests/testOpenMarksWatched FrisFocusTests/MessageGraphTests/testReactionSendsNoteAndPush`

**REQ-221 · Attach a proof to the record**
- GIVEN a proof WHEN attached to tasks, to-dos, notes or milestones THEN each holds it; already-pinned items arrive pre-ticked and locked
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-221 FrisFocusTests/ProofAttachTests/testAttachDestinations FrisFocusTests/ProofAttachTests/testPrePinnedLocked`

**REQ-363 · Messages and proofs are participant-only**
- GIVEN a direct message and its proofs object WHEN read by the sender, the recipient and a third user THEN only the two participants can read them, in both direct_messages and the proofs bucket
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/direct_messages.sql`

### Proof library

**REQ-222 · Library holds only your own proofs**
- GIVEN proofs made and received WHEN the library loads THEN it lists every proof the person made and none they received
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-222 FrisFocusTests/ProofLibraryTests/testOwnOnly`

**REQ-223 · Library filters**
- GIVEN proofs tied to tasks, notes and milestones and kept or sent WHEN filters are used THEN the grid narrows correctly
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-223 FrisFocusUITests/ProofLibraryUITests/testFilters`

**REQ-224 · Media uploads wait for unmetered networks**
- GIVEN a cellular connection WHEN a proof is added THEN the row syncs and media waits; on Wi-Fi the media uploads
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-224 FrisFocusTests/ProofLibrarySyncTests/testMediaWaitsForUnmetered`

**REQ-225 · Delete from the library**
- GIVEN a library item that was also sent WHEN deleted and confirmed THEN only the library copy (row and object) is removed, recipients keep theirs, and the confirm says so
- Check: UI test + unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-225 FrisFocusTests/ProofLibraryTests/testDeleteLibraryCopyOnly FrisFocusUITests/ProofLibraryUITests/testDeleteConfirmCopy`

**REQ-226 · Proof library is owner-only**
- GIVEN two users WHEN one queries the other's proof_library rows or bucket objects THEN nothing is returned and writes are refused
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/proof_library.sql`

### Stories

**REQ-227 · Post a story**
- GIVEN 'Your story' WHEN tapped with no story THEN capture opens; with one it plays; a failed upload shows 'Didn't send' and retries on tap
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-227 FrisFocusUITests/StoriesUITests/testPostAndRetry`

**REQ-228 · Audience routing**
- GIVEN capture review WHEN 24h story, two circles and one friend are chosen THEN one story, two circle clips and one direct proof are created
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-228 FrisFocusTests/StoryAudienceTests/testRouting`

**REQ-229 · Story player**
- GIVEN stories WHEN played THEN progress segments, tap zones, hold to pause and swipe-down dismiss work; photos last 5 s and videos play through
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-229 FrisFocusUITests/StoriesUITests/testPlayerControls`

**REQ-230 · Story actions**
- GIVEN someone else's story WHEN Hide, Report, Block or Mute is used THEN it takes effect; on your own story delete removes it for friends
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-230 FrisFocusUITests/StoriesUITests/testActions`

**REQ-231 · Seen by**
- GIVEN viewers who are friends and circle members WHEN Seen by opens THEN all of them show, likers with a heart
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-231 FrisFocusTests/StorySeenByTests/testIncludesCircleMembers`

**REQ-232 · No bare like counts**
- GIVEN your own story with likes WHEN the footer shows THEN likers' faces appear and no number
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-232 FrisFocusUITests/StoriesUITests/testNoLikeCount`

**REQ-233 · Comment rules**
- GIVEN a comment WHEN its author or the story's author deletes it THEN it goes; anyone else is refused
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/story_comments.sql`

**REQ-234 · Stories expire**
- GIVEN a general story older than 24 h WHEN feeds load THEN it is gone; WHEN stories-sweep runs on one older than 25 h THEN its media is deleted and media_path/url nulled; circle clips are never swept
- Check: unit test + Deno test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-234 FrisFocusTests/StoryExpiryTests/testHiddenAfter24h && bash scripts/verify/deno.sh stories-sweep 'sweep'`

**REQ-235 · Circle clips**
- GIVEN circle clips WHEN played THEN Today / Whole journey works, earned badges show for task-tied clips, and clips older than 30 days load when Our story opens
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-235 FrisFocusTests/CircleClipTests/testWindowAndArchive`

**REQ-236 · Story visibility is block-aware**
- GIVEN author A and viewers who are friends, circle members, strangers and blocked WHEN story_posts and the stories bucket are read THEN only non-blocked friends (general) or members (circle) see them, in both the table and storage
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/story_visibility.sql`

**REQ-237 · Muted people leave the feed**
- GIVEN a muted friend WHEN feeds load THEN their stories are absent and they are never told
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-237 FrisFocusTests/MuteTests/testMutedStoriesHidden`

**REQ-364 · Like and comment from the player**
- GIVEN a friend's story WHEN liked and commented on from the player THEN the author sees the like and comment; comments cannot be replied to or edited
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-364 FrisFocusUITests/StoriesUITests/testLikeAndComment`

### Share & cheers

**REQ-238 · Share camera layers**
- GIVEN day, week, milestone and note subjects WHEN layers are toggled THEN season name, tasks and numbers show or hide, numbers only as a percent, never points
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-238 FrisFocusTests/ShareCardTests/testLayersNeverPoints`

**REQ-239 · External shares are attributed**
- GIVEN Share outside WHEN the card exports THEN '@USERNAME · FRISFOCUS' is present; in-app cards stay clean
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-239 FrisFocusTests/ShareCardTests/testExternalAttribution`

**REQ-240 · Reduce Motion makes overlays static**
- GIVEN Reduce Motion on WHEN a video share renders THEN the rising mark is static
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-240 FrisFocusTests/ShareCardTests/testReduceMotionStatic`

**REQ-241 · Sending to friends actually delivers**
- GIVEN a share or capture sent to chosen friends WHEN sent THEN each friend receives it as a proof in direct_messages, and 'Sent to…' shows only after success; failures persist with retry
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-241 FrisFocusTests/DirectSendTests/testSendToFriendsUsesMessageGraph FrisFocusTests/DirectSendTests/testToastOnlyAfterSuccess`

**REQ-242 · Cheers**
- GIVEN a friend WHEN a cheer (≤80 chars or a quick phrase) is sent THEN it lands on their Home today, fades after, cannot be replied to, and their one-emoji reaction is visible to the sender
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-242 FrisFocusTests/CheerTests/testCheerLifecycle`

**REQ-243 · Recent activity**
- GIVEN likes, comments and cheers on you WHEN Recent activity opens THEN rows open the story or say it expired; with none 'Quiet for now'
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-243 FrisFocusUITests/ActivityUITests/testRecentActivity`

**REQ-365 · Share preview destinations**
- GIVEN the share preview WHEN it opens THEN 'Friends · 24h' is pre-selected and story, circles and friends can be combined; 'Hide task chips' removes chips from the export
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-365 FrisFocusUITests/ShareUITests/testPreviewDestinations`

**REQ-366 · Cheer composer and cheer history**
- GIVEN the cheer composer WHEN text over 80 characters is typed THEN it is capped, the three quick phrases send in one tap; My profile lists cheers received with any reaction
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-366 FrisFocusUITests/CheerUITests/testComposerAndHistory`

### Moderation

**REQ-244 · Block**
- GIVEN A blocks B WHEN it applies THEN friendship and requests are gone both ways and B cannot message, request, see A's stories (table or storage) or season card
- Check: unit test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-244 FrisFocusTests/ModerationTests/testBlockSideEffects && bash scripts/verify/sql.sh backend/tests/sql/block_effects.sql`

**REQ-245 · Mute is silent**
- GIVEN A mutes B WHEN B checks anything THEN B cannot tell; A no longer gets B's stories or pushes; friendship and thread remain
- Check: Deno test + SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/mutes.sql && bash scripts/verify/deno.sh send-push 'muted'`

**REQ-246 · Report anything**
- GIVEN a person, proof, story, comment, cheer or Golden Hour post WHEN reported with a reason and note THEN a reports row is written with status open
- Check: UI test + SQL test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-246 FrisFocusUITests/ReportUITests/testReportSheet && bash scripts/verify/sql.sh backend/tests/sql/reports.sql`

**REQ-247 · Hide survives sync**
- GIVEN a hidden story, proof or Golden Hour post WHEN a sync refreshes THEN it stays hidden
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-247 FrisFocusTests/ModerationTests/testHideSurvivesSync`

**REQ-248 · Blocked and muted page**
- GIVEN blocks and mutes WHEN the page opens THEN both lists show with Unblock / Unmute; with none 'No one blocked or muted'
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-248 FrisFocusUITests/ModerationUITests/testBlockedMutedPage`

**REQ-249 · Moderator queue function**
- GIVEN MODERATOR_USER_IDS empty → 503; a non-moderator → 404; a moderator GET → open reports oldest first; POST decision → report updated and a moderation_actions row written
- Check: Deno test · runs on: here
  `bash scripts/verify/deno.sh moderation 'moderation'`

### Tappable profiles

**REQ-250 · Seen by and comments open profiles**
- GIVEN Seen by and comments WHEN a person's photo or name is tapped THEN their profile opens with a light haptic; closing returns to the same place
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-250 FrisFocusUITests/TappableProfileUITests/testSeenBy FrisFocusUITests/TappableProfileUITests/testComments`

**REQ-251 · Circle member rows open profiles**
- GIVEN 'The circle today', witness presence and member rows WHEN a member is tapped THEN their profile opens
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-251 FrisFocusUITests/TappableProfileUITests/testCircleMemberRows`

**REQ-252 · Avatar stacks open each person**
- GIVEN member stacks on circle cards, pact cards (Friends page and Pacts list) and circle detail headers WHEN a fully visible photo is tapped THEN that person opens; '+N' opens a members list where everyone is tappable
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-252 FrisFocusUITests/TappableProfileUITests/testAvatarStacks FrisFocusUITests/TappableProfileUITests/testPlusNMemberList`

**REQ-253 · Story header opens the author**
- GIVEN a friend's story or a circle clip WHEN the header photo/name is tapped THEN the author's profile opens
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-253 FrisFocusUITests/TappableProfileUITests/testStoryHeader`

**REQ-254 · Thread and proof headers open the person**
- GIVEN a proof thread or the proof player WHEN the header person is tapped THEN their profile opens
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-254 FrisFocusUITests/TappableProfileUITests/testThreadAndPlayerHeaders`

**REQ-255 · Proofs inbox photo is its own target**
- GIVEN an inbox row WHEN the photo is tapped THEN the profile opens; WHEN the rest of the row is tapped THEN the thread opens
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-255 FrisFocusUITests/TappableProfileUITests/testInboxPhotoTarget`

**REQ-256 · Pact detail opens both people**
- GIVEN pact detail WHEN the partner or yourself is tapped THEN the partner's profile or My profile opens
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-256 FrisFocusUITests/TappableProfileUITests/testPactDetail`

**REQ-257 · Friends list, mutuals, events and join requests**
- GIVEN Friends rows (friend, request, sent), mutual-friend rows, event RSVP and here-now avatars, and join-request rows WHEN a person is tapped THEN their profile opens, while row actions still work
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-257 FrisFocusUITests/TappableProfileUITests/testFriendsAndMutuals FrisFocusUITests/TappableProfileUITests/testEventsAndJoinRequests`

**REQ-258 · Non-friends open a limited profile**
- GIVEN a circle member who isn't a friend WHEN tapped THEN a limited profile shows name, @handle, shared circles and Add friend
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-258 FrisFocusUITests/TappableProfileUITests/testLimitedProfile`

**REQ-259 · Your own avatar is yours**
- GIVEN any surface showing you WHEN it renders THEN your photo or initial shows and tapping opens My profile; no initial is hard-coded
- Check: UI test + code check · runs on: Mac
  `bash scripts/verify/ios.sh REQ-259 FrisFocusUITests/TappableProfileUITests/testOwnAvatar && ! (grep -rnE '"J"' ios-frisfocus/FrisFocus --include=*.swift | grep -v 'Walkthrough/MoveDemos.swift' | grep -v 'ProfileAvatarButton(initials: "J") {}')`

**REQ-391 · Golden Hour wall and grove trees open profiles**
- GIVEN the Golden Hour wall tiles/member strip and grove trees WHEN a person is tapped THEN their profile opens, while tile full-screen and long-press still work
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-391 FrisFocusUITests/TappableProfileUITests/testGoldenHourWall FrisFocusUITests/TappableProfileUITests/testGroveTrees`

**REQ-392 · Discover, search and contact rows open profiles**
- GIVEN Discover, username search and contact-match rows WHEN a person's photo or name is tapped THEN their profile (or the Discover preview for non-friends) opens, while the Add button still adds
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-392 FrisFocusUITests/TappableProfileUITests/testDiscoverAndSearchRows FrisFocusUITests/TappableProfileUITests/testContactRows`

**REQ-393 · Recent activity and cheers open profiles**
- GIVEN Recent activity rows and cheers (on Home and in cheer history) WHEN the person is tapped THEN their profile opens, while the row still opens the story
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-393 FrisFocusUITests/TappableProfileUITests/testRecentActivityAndCheers`

### Notifications

**REQ-260 · Plan reminders**
- GIVEN real mode and permission WHEN today's plan saves THEN the morning preview, timed windows (≤8), part-of-day nudges and evening check-in (only if open items) are scheduled per their switches; none in demo or without permission
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-260 FrisFocusTests/PlanReminderTests/testSchedule FrisFocusTests/PlanReminderTests/testSwitches FrisFocusTests/PlanReminderTests/testNoneInDemoOrDenied`

**REQ-261 · The 64-notification budget holds**
- GIVEN every local source at its worst case (plan, Golden Hour, milestones, events, groves) WHEN all schedule THEN total pending ≤ 64 and the soonest are kept
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-261 FrisFocusTests/NotificationBudgetTests/testNeverExceeds64 FrisFocusTests/NotificationBudgetTests/testSoonestWin`

**REQ-262 · Friend notification switches are honored**
- GIVEN a disabled group in Settings → Notifications WHEN a push of that kind is sent THEN send-push skips it with kind_disabled
- Check: unit test + Deno test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-262 FrisFocusTests/NotificationPrefsTests/testGroupsSaved && bash scripts/verify/deno.sh send-push 'kind_disabled'`

**REQ-263 · send-push skips and copy**
- GIVEN self, blocked, muted, disabled, unconfigured or no-device cases WHEN send-push runs THEN it skips with that reason in order; otherwise the alert text is built server-side from type and the client preview clipped to 120
- Check: Deno test · runs on: here
  `bash scripts/verify/deno.sh send-push 'skips'`

**REQ-264 · send-push badge, routes and dead tokens**
- GIVEN a delivery WHEN sent THEN the badge is unread DMs + pending requests (≥1), the payload carries the route, and a 410/BadDeviceToken token is deleted
- Check: Deno test · runs on: here
  `bash scripts/verify/deno.sh send-push 'delivery'`

**REQ-265 · Notifications denied state**
- GIVEN permission denied WHEN Settings → Notifications opens THEN 'Notifications are off' links to iOS Settings and the switches dim
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-265 FrisFocusUITests/NotificationsUITests/testDeniedBanner`

**REQ-367 · Device token is registered and removed**
- GIVEN notification permission granted WHEN APNs returns a token THEN it is upserted to device_tokens for the account; WHEN the person signs out THEN that token row is deleted
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-367 FrisFocusTests/PushServiceTests/testTokenRegisteredAndRemoved`

**REQ-368 · Foreground pushes still show**
- GIVEN the app in the foreground WHEN a push arrives THEN it is presented as a banner and the app badge is cleared
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-368 FrisFocusTests/PushServiceTests/testForegroundPresentation`

### Widget

**REQ-266 · Today's sun widget states**
- GIVEN a stale day, an in-progress day, all done, and demo/uninitialized WHEN the timeline builds THEN entries show 'A new day is waiting', the sun at score ÷ goal with next task, 'All N done', and the placeholder
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-266 FrisFocusTests/WidgetTimelineTests/testStates`

**REQ-267 · Widget opens today and refreshes**
- GIVEN the widget WHEN tapped THEN its URL is frisfocus://today; WHEN content changes THEN the timeline reloads, and otherwise every 30 minutes
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-267 FrisFocusTests/WidgetTimelineTests/testURLAndRefresh`

### Cadence

**REQ-268 · Cadence eligibility**
- GIVEN entitlements WHEN only one of frisfocus/cadence is held THEN no Cadence surfaces show; with both they show; release builds never force eligibility
- Check: unit test + code check · runs on: Mac
  `bash scripts/verify/ios.sh REQ-268 FrisFocusTests/CadenceTests/testEligibility && python3 scripts/verify/check_debug_only.py ios-frisfocus/FrisFocus/Services/CadenceLinkService.swift forceEligible`

**REQ-269 · Cadence routines and outcomes credit points**
- GIVEN a linked launch-run routine and passive outcomes WHEN verified routine_completed or outcome events arrive THEN points credit (≤15 per link) and show as Earned from Cadence; removing a link keeps earned points
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-269 FrisFocusTests/CadenceTests/testRoutineCredit FrisFocusTests/CadenceTests/testOutcomeCredit FrisFocusTests/CadenceTests/testCapPerLink FrisFocusTests/CadenceTests/testUnlinkKeepsPoints`

**REQ-270 · Cadence points are private by default**
- GIVEN Cadence points WHEN the friend-facing score is built THEN they are excluded unless the person opted in
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-270 FrisFocusTests/CadenceTests/testPrivateByDefault`

**REQ-271 · Decide Cadence's product relationship**  _(you)_
- GIVEN the Esengo entitlement model WHEN the owner decides bundle / paywall / separate purchase THEN VISION §27 is updated with the decision
- Next step: Owner decision: write the Cadence product relationship into VISION.md §27, then run `python3 .gaps/bin/gaps.py confirm <this REQ>`.
- Check: owner · runs on: you

**REQ-371 · Routine play button opens Cadence**
- GIVEN a launch-run Cadence routine in Today's Plan WHEN play is tapped THEN the app opens Cadence's deep link for that routine
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-371 FrisFocusTests/CadenceTests/testPlayDeepLink`

### Sync & offline

**REQ-272 · Personal record works offline**
- GIVEN no network WHEN tasks are completed, notes written and milestones changed THEN all of it works and syncs when the network returns
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-272 FrisFocusUITests/OfflineUITests/testPersonalRecordOffline`

**REQ-273 · Offline indicator**
- GIVEN no network WHEN a social surface or the season conversation is open THEN 'You're offline. This will send when you're back.' shows, and it clears on reconnect
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-273 FrisFocusUITests/OfflineUITests/testOfflineIndicator`

**REQ-274 · Social actions queue offline**
- GIVEN no network WHEN a message, story or circle create is attempted THEN it persists and sends on reconnect
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-274 FrisFocusTests/OfflineQueueTests/testSocialActionsQueue`

**REQ-275 · Unreadable data never overwrites the cloud**
- GIVEN corrupt local data WHEN the app launches THEN 'Some of your history didn't load…' shows and no sync uploads over the cloud copy
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-275 FrisFocusTests/DataSafetyTests/testCorruptDataDoesNotOverwriteCloud`

**REQ-276 · Foreground and background sync**
- GIVEN pending changes WHEN the app backgrounds THEN they flush; WHEN it foregrounds THEN every sync service pulls and flushes and the badge clears
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-276 FrisFocusTests/LifecycleSyncTests/testBackgroundFlush FrisFocusTests/LifecycleSyncTests/testForegroundPull`

### Backend

**REQ-277 · Baseline schema migration**
- GIVEN an empty Postgres with Supabase roles WHEN backend/migrations apply in order THEN every one succeeds, starting from a baseline that creates the base tables, user_id(), base RLS and buckets
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/migrations_apply.sql`

**REQ-278 · AI quota windows**
- GIVEN a user at the hourly or daily limit WHEN another call is made THEN 429 with Retry-After and a friendly message; refused calls are not charged
- Check: Deno test · runs on: here
  `bash scripts/verify/deno.sh _shared 'quota'`

**REQ-279 · AI quota fails closed**
- GIVEN the ai_usage ledger errors WHEN a metered function is called THEN it returns a friendly 503 and the model is not called
- Check: Deno test · runs on: here
  `bash scripts/verify/deno.sh _shared 'fails closed'`

**REQ-280 · AI usage is pruned daily**
- GIVEN ai_usage rows older than 3 days WHEN prune_ai_usage runs THEN they are deleted; a migration schedules it daily with pg_cron
- GIVEN a database without pg_cron (local tests) WHEN migrations apply THEN the schedule step is skipped, not an error
- Check: SQL test + code check · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/ai_usage_prune.sql && grep -rlqE "cron\.schedule\(.*prune_ai_usage" backend/migrations`

**REQ-281 · Retired functions are gone**
- GIVEN the repo WHEN listed THEN openrouter-chat and test-user-engine are removed, test_engine_state is dropped by a migration, and no client code calls them
- Check: SQL test + code check · runs on: here
  `! test -e backend/functions/openrouter-chat && ! test -e backend/functions/test-user-engine && ! grep -rn 'openrouter-chat\|test-user-engine\|test_engine_state' ios-frisfocus backend/functions && bash scripts/verify/sql.sh backend/tests/sql/retired_tables.sql`

**REQ-282 · Auth required everywhere but invite**
- GIVEN each function except invite WHEN called without a valid JWT THEN it returns 401 'Unauthorized' (task-tune included)
- Check: Deno test · runs on: here
  `bash scripts/verify/deno.sh _shared 'auth' && for f in backend/functions/*/index.ts; do case $f in */invite/*|*/_shared/*) continue;; esac; grep -q 'requireAuth(' "$f" || { echo "no requireAuth in $f"; exit 1; }; done`

**REQ-283 · Entry-point RPCs are not callable by anon**
- GIVEN the anon role WHEN search_people, match_contacts, match_contact_keys, discover_public_circles, get_season_cards or is_muted is executed THEN permission is denied
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/anon_rpcs.sql`

**REQ-284 · SECURITY DEFINER functions pin search_path**
- GIVEN pg_proc WHEN every SECURITY DEFINER function in public is listed THEN each has a search_path setting
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/definer_search_path.sql`

**REQ-285 · Diagnostics are insert-only**
- GIVEN an authenticated user WHEN diagnostics_events is inserted, then selected/updated/deleted THEN the insert works and the rest are refused
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/diagnostics.sql`

**REQ-286 · Mutes, notification prefs and walkthrough are own-row only**
- GIVEN two users WHEN one reads or writes the other's mutes, notification_preferences or walkthrough_progress THEN nothing is returned and writes are refused
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/own_rows.sql`

**REQ-287 · Storage bucket limits**
- GIVEN storage.buckets WHEN read THEN avatars 10 MB images; proofs, stories, golden-hour, proof-library 200 MB image/video; note-media 100 MB image/audio/video
- Check: SQL test · runs on: here
  `bash scripts/verify/sql.sh backend/tests/sql/bucket_limits.sql`

**REQ-288 · types.ts matches the schema**
- GIVEN the schema produced by applying backend/migrations to a fresh Postgres WHEN its public tables, columns and RPCs are compared with backend/types.ts THEN every one is present with a matching type
- Check: Deno test + SQL test · runs on: here
  `SQL_SCHEMA_OUT="${TMPDIR:-/tmp}/frisfocus-schema.txt" bash scripts/verify/sql.sh backend/tests/sql/migrations_apply.sql && SQL_SCHEMA_OUT="${TMPDIR:-/tmp}/frisfocus-schema.txt" bash scripts/verify/deno.sh _shared 'types match schema'`

**REQ-289 · Every function type-checks**
- GIVEN backend/functions/*/index.ts WHEN deno check runs THEN all pass
- Check: type check · runs on: here
  `for f in backend/functions/*/index.ts; do (command -v deno >/dev/null && deno check "$f" || npx -y deno check "$f") || exit 1; done`

**REQ-290 · CI runs backend and SQL tests**
- GIVEN .github/workflows/ios.yml WHEN the Linux job runs THEN it runs deno check, every function's Deno tests, and every backend/tests/sql test
- AND the macOS job still runs the unit tests with xcodebuild test
- Check: SQL test · runs on: here
  `y=$(grep -vE '^\s*#' .github/workflows/ios.yml) && echo "$y" | grep -q 'deno test' && echo "$y" | grep -q 'scripts/verify/sql.sh' && echo "$y" | grep -q 'xcodebuild test'`

**REQ-291 · Drift check before release**  _(you)_
- GIVEN the live Supabase project WHEN checked before a release THEN every function in backend/functions is deployed and every migration is in the applied ledger
- Next step: Before each release: compare `supabase functions list` and `supabase migration list` for project pgrsrgctuclcmbhqnlqo against the repo (or ask Claude to compare via the Supabase connector), deploy/apply anything missing, then confirm this REQ.
- Check: owner · runs on: you

**REQ-372 · Each AI function has its own quota limits**
- GIVEN season-setup, task-tune and todays-read WHEN their quotas are read THEN they are 80/h 200/day, 60/h 150/day and 10/h 30/day, and the call past each limit gets 429
- Check: Deno test · runs on: here
  `bash scripts/verify/deno.sh season-setup 'quota limits' && bash scripts/verify/deno.sh task-tune 'quota limits' && bash scripts/verify/deno.sh todays-read 'quota limits'`

**REQ-373 · Every function answers CORS preflight**
- GIVEN each edge function WHEN an OPTIONS request arrives THEN it returns 2xx with Access-Control-Allow-Origin, -Headers and -Methods, without requiring a JWT
- Check: Deno test · runs on: here
  `for f in delete-account golden-hour-sweep stories-sweep invite moderation season-setup task-tune todays-read send-push; do bash scripts/verify/deno.sh $f 'cors' || exit 1; done`

### Quality

**REQ-292 · App builds clean**
- GIVEN Xcode 26 and the committed empty Config.swift WHEN the FrisFocus scheme builds for the iOS Simulator THEN it succeeds
- Check: build · runs on: Mac
  `bash scripts/verify/build.sh`

**REQ-293 · Accessibility audit passes on key screens**
- GIVEN Home, Friends, a circle, a thread, My profile, Settings, season setup and onboarding WHEN performAccessibilityAudit runs for element description, Dynamic Type, text clipping and hit region (contrast excluded per the owner's no-WCAG decision) THEN no issues are reported
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-293 FrisFocusUITests/AccessibilityUITests/testAuditKeyScreens`

**REQ-294 · Largest Dynamic Type stays usable**
- GIVEN Dynamic Type at accessibility2 WHEN key screens render THEN no text is clipped and every control is reachable
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-294 FrisFocusUITests/AccessibilityUITests/testLargestTypeKeyScreens`

**REQ-295 · Reduce Motion is respected**
- GIVEN Reduce Motion WHEN the sun, sky, share overlays and transitions render THEN large animations are replaced by static or cross-fade
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-295 FrisFocusTests/ReduceMotionTests/testAnimationsRespectReduceMotion`

**REQ-296 · Home to Friends and profile open are fast**
- GIVEN a seeded account with 50 friends and 10 circles WHEN Home → Friends and opening a profile are each measured 5 times in a simulator UI test THEN the median of each settles within 500 ms
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-296 FrisFocusUITests/PerformanceUITests/testHomeToFriendsUnder500ms FrisFocusUITests/PerformanceUITests/testOpenProfileUnder500ms`

**REQ-297 · Light mode and type cap**
- GIVEN the system in dark mode and at the largest accessibility size WHEN the app runs THEN it renders light and caps type at accessibility2
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-297 FrisFocusTests/AppearanceTests/testLightModeAndTypeCap`

**REQ-298 · App Store privacy labels match the manifest**  _(you)_
- GIVEN PrivacyInfo.xcprivacy WHEN the App Store Connect privacy labels are filled in THEN they declare the same data types, purposes and linkage
- Next step: In App Store Connect → App Privacy, enter labels matching ios-frisfocus/PrivacyInfo.xcprivacy (Claude keeps the manifest correct under the agent requirement), then confirm this REQ.
- Check: owner · runs on: you

**REQ-374 · UI tests run against a deterministic stub backend**
- GIVEN UI-test launch arguments WHEN the app starts THEN it uses a seeded signed-in account and a stubbed network (auth, Supabase, AI), and that switch exists only in DEBUG builds
- Check: UI test + unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-374 FrisFocusUITests/HarnessUITests/testStubbedSignedInLaunch FrisFocusTests/HarnessTests/testStubDisabledInRelease`

**REQ-375 · Crash reporting goes to Sentry once a DSN exists**
- GIVEN FRISFOCUS_SENTRY_DSN set WHEN the app launches THEN Sentry starts with no account identifiers; GIVEN it empty THEN Sentry is not started and the build still succeeds
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-375 FrisFocusTests/CrashReportingTests/testStartsOnlyWithDSN`

**REQ-376 · Privacy manifest declares what the app collects**
- GIVEN ios-frisfocus/PrivacyInfo.xcprivacy WHEN checked THEN it declares email, name, photos/videos, contacts (hashed), coarse location, crash and performance data and user content with purpose and linkage, plus required-reason APIs used
- Check: code check · runs on: here
  `python3 scripts/verify/check_privacy_manifest.py ios-frisfocus/PrivacyInfo.xcprivacy`

**REQ-386 · Calm-copy review**  _(you)_
- GIVEN every user-facing string WHEN reviewed once before beta THEN nothing reads as late, behind, failed or pressuring except where intended
- Next step: Read the strings export (ask Claude for a list grouped by screen) and flag any line that pressures; Claude fixes them as gaps; then confirm this REQ.
- Check: owner · runs on: you

### Retire

**REQ-299 · Signal zone retired**
- GIVEN the codebase WHEN searched THEN SignalZoneView, EncouragementChipView, headlineFromFriend and setMySignalOverride are gone and SignalEngine still powers the sharing preview
- Check: code check · runs on: here
  `! test -e ios-frisfocus/FrisFocus/Views/Signal/SignalZoneView.swift && ! grep -rnE 'SignalZoneView|EncouragementChipView|headlineFromFriend|setMySignalOverride' ios-frisfocus/FrisFocus --include=*.swift && grep -rq 'SignalEngine' ios-frisfocus/FrisFocus/Views/Circles/SharingSettingsView.swift`

**REQ-300 · Local DirectShare path retired**
- GIVEN the codebase WHEN searched THEN DirectInboxView, DirectThreadView and the local DirectShare send path are gone
- Check: code check · runs on: here
  `! grep -rnE 'DirectInboxView|DirectThreadView|sendDirectToFriends' ios-frisfocus/FrisFocus --include=*.swift`

**REQ-301 · Other dead code retired**
- GIVEN the codebase WHEN searched THEN FocusTogetherSheet, LooseEndsContainerView, AlertCardView, VoiceMemoCard, Store.looseEnds, Store.alerts, sunBrightness, sunScale, startCleanSeason, onCaptureTap and AIService streaming are gone
- Check: code check · runs on: here
  `! grep -rnwE 'FocusTogetherSheet|LooseEndsContainerView|AlertCardView|VoiceMemoCard|looseEnds|sunBrightness|sunScale|startCleanSeason|onCaptureTap' ios-frisfocus/FrisFocus --include=*.swift && ! grep -rnE 'var alerts\b|func stream\(' ios-frisfocus/FrisFocus --include=*.swift`

### Release (human)

**REQ-302 · Family Controls (Distribution) entitlement**  _(you)_
- GIVEN the release checklist WHEN this item is done THEN the owner confirms it
- Next step: Request the Family Controls (Distribution) entitlement at developer.apple.com/contact/request/family-controls-distribution for com.frisfocus.app. Start first: weeks of lead time.
- Check: owner · runs on: you

**REQ-303 · Signing team and App Store Connect record**  _(you)_
- GIVEN the release checklist WHEN this item is done THEN the owner confirms it
- Next step: Set DEVELOPMENT_TEAM for the FrisFocus and widget targets in Xcode (Signing & Capabilities) and create the App Store Connect app record for com.frisfocus.app.
- Check: owner · runs on: you

**REQ-304 · Hosted legal pages and support mailbox**  _(you)_
- GIVEN the release checklist WHEN this item is done THEN the owner confirms it
- Next step: Publish the Privacy Policy and Terms from LegalView at the URLs in LegalContact, create support@frisfocus.app, and name the legal entity and governing law in both documents.
- Check: owner · runs on: you

**REQ-305 · Supabase secrets**  _(you)_
- GIVEN the release checklist WHEN this item is done THEN the owner confirms it
- Next step: Set APNS_KEY_ID, APNS_TEAM_ID, APNS_PRIVATE_KEY, APNS_BUNDLE_ID=com.frisfocus.app, OPENROUTER_API_KEY and MODERATOR_USER_IDS in the Supabase project's function secrets (INVITE_INSTALL_URL once there's a TestFlight/App Store link).
- Check: owner · runs on: you

**REQ-306 · Crash reporting account**  _(you)_
- GIVEN the release checklist WHEN this item is done THEN the owner confirms it
- Next step: Create a Sentry project and provide its DSN (as a new FRISFOCUS_* config key) so the SDK can be wired.
- Check: owner · runs on: you

**REQ-307 · Staging Supabase project**  _(you)_
- GIVEN the release checklist WHEN this item is done THEN the owner confirms it
- Next step: Decide on and provision a separate staging project; point FRISFOCUS_* at it for beta builds.
- Check: owner · runs on: you

**REQ-308 · GitHub billing for CI**  _(you)_
- GIVEN the release checklist WHEN this item is done THEN the owner confirms it
- Next step: Fix GitHub Settings → Billing & plans so Actions runs again; macOS runners bill at 10x.
- Check: owner · runs on: you

**REQ-309 · Pin Swift package versions**
- GIVEN the first package resolve on the Mac WHEN dependencies resolve THEN Package.resolved is committed so versions are pinned
- Check: command · runs on: here
  `git ls-files --error-unmatch ios-frisfocus/FrisFocus.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`

**REQ-310 · Real-device checks**  _(you)_
- GIVEN the release checklist WHEN this item is done THEN the owner confirms it
- Next step: On a physical iPhone: Sign in with Apple, camera capture, push delivery and taps, Screen Time blocking on chosen apps, the focus Live Activity, and the Home Screen widget. Record any failure as a gap.
- Check: owner · runs on: you

**REQ-377 · Bundle id is com.frisfocus.app**
- GIVEN the Xcode project WHEN its targets are read THEN the app is com.frisfocus.app, the widget its suffix, and no app.rork placeholder remains
- Check: code check · runs on: here
  `! grep -q 'PRODUCT_BUNDLE_IDENTIFIER = app.rork' ios-frisfocus/FrisFocus.xcodeproj/project.pbxproj && grep -q 'PRODUCT_BUNDLE_IDENTIFIER = com.frisfocus.app;' ios-frisfocus/FrisFocus.xcodeproj/project.pbxproj`

### Profile

**REQ-378 · My profile page**
- GIVEN My profile WHEN it opens THEN the hero header, sun-ring avatar (opens your stories, or Edit profile if none), name, handle, 'N days shown up' (hidden at 0), season pill, 7-day horizon with past-day sheets, today's board by area, destinations timeline, Cheers and Activity tiles show, with no point values
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-378 FrisFocusUITests/ProfileUITests/testMyProfileContents`

**REQ-379 · Status line**
- GIVEN My profile WHEN the status line is tapped THEN 'Your status' lets the person Save or Clear it, and a witness line shows when empty
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-379 FrisFocusUITests/ProfileUITests/testStatusLine`

**REQ-380 · Edit profile**
- GIVEN Edit profile WHEN header photo (with crop or remove), season look, accent, intention (≤80), avatar (circular crop), name, @username (live check; Save disabled while checking/invalid/taken), phone and Near you are changed THEN they save and show everywhere
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-380 FrisFocusUITests/ProfileUITests/testEditProfile`

**REQ-381 · Profile images upload and replace**
- GIVEN a new avatar or header WHEN saved THEN it is downscaled to 512, uploaded to the avatars bucket in the person's folder, and the previous object is removed
- Check: unit test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-381 FrisFocusTests/ProfileStoreTests/testImageUploadReplaces`

**REQ-382 · Header Studio**
- GIVEN Header Studio WHEN the person swipes through their photo and crafted skies with the strong/quiet day toggle and taps 'Use this header' THEN the header saves and previews live first
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-382 FrisFocusUITests/ProfileUITests/testHeaderStudio`

**REQ-383 · Account & settings hub**
- GIVEN Account & settings WHEN opened THEN Edit profile, Friends, Circles, Cadence (when eligible), Proofs, Language, Notifications, Why FrisFocus, Blocked and muted, Privacy Policy, Terms, Sign out and Delete account are present and each opens its screen
- Check: UI test · runs on: Mac
  `bash scripts/verify/ios.sh REQ-383 FrisFocusUITests/SettingsUITests/testHubRows`

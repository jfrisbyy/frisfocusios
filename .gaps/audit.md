<!-- finish-gaps-audit head=fef8d8689d9ac1ed59d022f08ab714349f3926d6 tree=75e23a0c2f31c1734e4024429b5aec35dd2b933a -->
# Vision audit (ledger check, before approval)
Verdict: GAPS FOUND
Completion: Vision: 0/375 requirements verified (0.0%); agent-owned 0/363

Scope: this is a ledger check. VISION.md was compared with GAPS.json section by section, and with
the code in ios-frisfocus/FrisFocus and backend/. Nothing is built yet, so nothing was reopened.
The ledger had 310 requirements. 65 omissions were added as REQ-311..REQ-375, using the same
verify-helper conventions. No existing requirement was edited or removed.

## Shortfalls (omissions added as requirements)
- §1 Tokens in the Keychain only -> REQ-311
- §1 Delete account network failure ("Couldn't delete your account. Please try again.") -> REQ-312
- §2 Account step promise and legal links -> REQ-313
- §2 Slow (> 8 s) cloud restore falls through, plus the app-wide restore banner (§4/§28) -> REQ-314
- §2 Claim name: suggested handle and optional photo -> REQ-315
- §2 Quick path: rank sets hidden value -> REQ-316; "Something else" direction -> REQ-317; capstone skip, calibrate, ending choice -> REQ-318
- §2 First-check coaching banner -> REQ-319
- §2 MetricKit crash and hang reports -> REQ-320
- §4 Tour "Next / Do it for me" after a delay -> REQ-321
- §4 Activity glance banner -> REQ-322
- §17/§4 Gold orb on Home and Circles -> REQ-323
- §17 5-minute capture camera (photo, 10 s clip, no editor) -> REQ-324; turns picker -> REQ-325; streak and attendance -> REQ-326; posts and bucket members-only and block-aware -> REQ-327
- §4/§7 Booster and train award toasts -> REQ-328; managers UI for boosters, behaviors to reduce, trains -> REQ-329
- §12 Season day readout forms -> REQ-330
- §5 Sky palette and 60 s refresh -> REQ-331; week stripe opacity -> REQ-332
- §10 Capture sheet four kinds -> REQ-333; camera tap/hold 30 s -> REQ-334; notes, folders and note-media owner-only in the DB -> REQ-335
- §11 Reorder steps -> REQ-336; "Still syncing…" -> REQ-337; milestone share overlay toggles -> REQ-338
- §12 Setup entry points -> REQ-339; Skip to starter board -> REQ-340; spoken replies -> REQ-341; suggested name / "New Season" / pre-selected ending -> REQ-342; snapshot only after engagement, cleared at lock-in -> REQ-343; scoring local after lock-in -> REQ-344; Tasks tab -> REQ-345; week day breakdown and share week suns -> REQ-346; past season recap -> REQ-347; season card customisation -> REQ-348; invitation card CTA -> REQ-349; on-device snapshot fallback -> REQ-350
- §13 People you may know -> REQ-351; Discover profile preview -> REQ-352; friend row menu -> REQ-353; invite "Get FrisFocus" link -> REQ-354; Near you opt-in and coarse -> REQ-355
- §15 Circle content members-only (DB) -> REQ-356; governance permissions (promote/demote, visibility, join rule, blurb, header photo, owner-only delete) enforced and synced -> REQ-357
- §16 Event push to members -> REQ-358; monthly and end-by-date repeats -> REQ-359; event permissions in the DB -> REQ-360
- §18 Pacts participant-only (DB) -> REQ-361; accept push and Start together entry -> REQ-362
- §19 direct_messages and proofs bucket participant-only (DB) -> REQ-363
- §21 Like and comment from the player -> REQ-364
- §22 Share preview default "Friends · 24h" and Hide task chips -> REQ-365; cheer composer cap, quick phrases, cheer history -> REQ-366
- §25 Device token register/remove -> REQ-367; foreground pushes shown as banners -> REQ-368
- §9 Grove nudge-back cheers, co-focus streak, history -> REQ-369; Screen Time first-run explainer -> REQ-370
- §27 Routine play button deep-links to Cadence -> REQ-371
- §29 Per-function AI quota limits -> REQ-372; CORS preflight on every function -> REQ-373
- §30 Test infrastructure: a DEBUG-only stub-backend harness that most UI verify commands depend on -> REQ-374
- §2/§31 Sentry wiring once the DSN exists (agent; waits on REQ-306) -> REQ-375

## Problems with existing requirements (not edited; main agent should fix before approval)
- REQ-259: the negative grep misses hard-coded "J" forms that exist today: `isMe ? "J" :` (Views/Circles/CircleCollectiveSection.swift:195, CirclePresenceSection.swift:159), `return "J"` (CircleSettingsSheet.swift:1085, CircleMemberProgressSection.swift:113), `userInitials: "J",` (PeopleStoryRow.swift:646). It could pass while these remain. Use `grep -rn '"J"'` and exclude `#Preview` blocks.
- REQ-280: pg_cron is not installed in this container's Postgres 16. A migration that calls `cron.schedule` will make sql.sh fail for every SQL requirement unless it is guarded (only schedule when pg_cron exists) or the test DB stubs it. The grep also needs `cron.schedule(` and `prune_ai_usage` on one line.
- REQ-282: `deno.sh _shared 'auth'` only tests the shared helper. It does not prove each function calls it (the task-tune case it names). It needs a per-function loop, like REQ-373.
- REQ-288: a Deno test in `_shared` cannot see the migrated schema. It could pass by comparing types.ts to a hand-written list. It should compare against `information_schema` from a sql.sh database.
- REQ-290: the plain greps would pass on a comment. It also does not check that the macOS job runs unit tests (§29 CI).
- REQ-162: the SQL test cannot exercise the Swift query, and the grep only checks one file. Add a unit test on the query DiscoverService builds.
- All SQL requirements: sql.sh only checks that the word "assert" appears, which a comment satisfies. Tests should raise on failure (DO/ASSERT).
- Server halves are unproven for multi-person outcomes: REQ-163, 177, 184, 193, 210, 216 and 219 promise "both sides" or "for everyone", but they are verified only by client tests on one simulator against a stub. Unsend for both (REQ-216), RSVP tallies (REQ-193) and collective totals (REQ-184) have no DB rule test.
- REQ-022 needs a server-side "age check passed" profile field. No migration or SQL requirement covers it.
- REQ-113 (scheduled groves sync) and REQ-187 (proposals, layers, chapters sync) need new tables. No schema or RLS requirement covers them, and §29's DB rules don't list them.
- REQ-012: the Deno test will run against a mocked client, so it can't prove storage objects are deleted. The SQL half covers tables only.
- Several requirements bundle many outcomes under one test: REQ-041, 045, 164, 186, 206, 260 and 269. They pass or fail as a block, which hides which part is missing.
- REQ-296 (500 ms in the simulator) and REQ-293 (contrast in the accessibility audit) may be flaky or flag the intended calm palette. Expect tuning.

## Owner assignment
- REQ-298 (privacy manifest): the agent can audit and fix PrivacyInfo.xcprivacy against the code. Only the App Store privacy labels need the owner. Consider splitting it.
- REQ-309 (Package.resolved): with the Mac attached, the agent can run `xcodebuild -resolvePackageDependencies` and commit the file. It could be agent-owned.
- REQ-303: changing the bundle id is agent work. The team id and the App Store Connect record are human.
- REQ-291 (live drift check and deploy) stays human: it changes the live project.

## Blockers checked
- None blocked yet (pre-build).

## Ledger omissions (human decides)
- These exist in the app but not in VISION.md: Edit profile (EditProfileView: name, photo, handle), the profile header studio (HeaderStudioView), the season import picker (SeasonImportPickerView), and what My profile shows. Nothing will protect them unless they are added.
- Conflict: §11's milestone share has a "points" toggle, but §0 and §22 say points are never shown to anyone. Which rule wins for external milestone shares?
- §15: what happens when a time-boxed circle's window ends is not described.
- §24 says "anywhere", but the required list leaves out Golden Hour wall members, grove trees, Discover and search rows, Recent activity rows, cheers and contacts. Are those in scope?
- §0 says nothing reads "late" or "failed". No requirement checks copy across the app. A grep is not viable, because the current calm copy uses "failed" and "behind" on purpose ("a day you don't reach isn't a day you failed"). A one-time copy review may be wanted.
- §4: the 16 concept lessons are covered only generically (REQ-047). Their triggers are not checked one by one.
- §9: no database rule covers the grove tables (focus_blocks, focus_participants).

## Verified
- Nothing verified (pre-build ledger check). Read VISION.md, PLAN.md, all 310 requirements, and scripts/verify/*. Spot-checked the code for the REQ-174, REQ-259, REQ-268, REQ-299, REQ-301 and REQ-162 targets, and checked whether pg_cron and deno are available in this container.

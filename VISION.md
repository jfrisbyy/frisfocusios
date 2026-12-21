# FrisFocus: product vision

Status: **Decisions recorded 2026-12-21.** Written from the code, `README.md` and `PLAN.md`.
It describes what FrisFocus is meant to do when finished. Every open question from the draft was
answered by the owner; each answer is written in as a **Decision:** line. One item stays an open
**owner decision** (Cadence's product relationship, §27).

Once approved, this file is the source for the finish-gaps requirements ledger. Anything not in
here will not get built, so if a screen or rule is missing, add it before approving.

---

## 0. What FrisFocus is

An honest record of your life. Your day is a sun that rises as you do what matters, priced by
what each thing costs *you*, shared only with the people you choose, and never gamified into
pressure.

Principles that every surface must respect:

- **Witness, not judge.** Nothing turns red, reads "late" or "failed". Copy is calm. Rest is a
  valid answer. A day you don't reach isn't a day you failed.
- **Private by default.** Points are never shown to anyone else. Friends see you only at the
  tier you chose for them (Quiet / Open / Full). Nothing is ever public.
- **Ephemeral where promised.** Stories expire after 24 h; Golden Hour media is deleted after its
  hour. When the app says something is gone, the bytes are gone on the server too.
- **Offline-first personal record.** Your days, tasks, notes and season live on the phone and
  sync to your account; losing the network never loses a day.
- **One consistent way to reach a person.** Any person's photo or name opens their profile.

---

## 1. Accounts and sign-in

- Sign in with **Apple** or **Google** through Rork Auth (OAuth + PKCE). No email/password, no
  anonymous accounts.
  - **Decision:** use native Sign in with Apple (the system sheet and its credential), not the
    web OAuth flow, on the Apple button.
- Tokens live in the Keychain. Every sign-in upserts the `profiles` row (id, email, name, photo).
- Session restore on launch. The token is refreshed when it has under 15 minutes left, checked on
  every foreground.
- A definitive refresh rejection (4xx) signs the person out and shows the **session-expired
  banner** ("You've been signed out. Your days are safe on this phone…") with inline sign-in. A
  network or 5xx failure keeps the session and retries on the next foreground.
- **Sign out** (Account & settings) deletes tokens and the half-finished season conversation.
  - **Decision:** sign-out and delete account both **wipe all local data** (season, days, tasks,
    notes, proofs cache, drafts, social mirror). Sign-out flushes pending syncs first so nothing
    is lost; a different account signing in on the same phone never sees the previous one's data.
- **Delete account** (Account & settings → Delete account → confirm) calls `delete-account`,
  which erases everything the person owns (see §29), then signs out. Failure shows "Couldn't
  delete your account. Please try again."
  - The Privacy Policy's description of the path and of what is erased must match the real UI and
    the real deletion. (Today it says "You → Delete account" and lists seasons, notes and
    stories, which the confirm copy omits.)
  - **Decision:** if any step fails, `delete-account` returns an error and the app shows "Some
    data couldn't be removed. Try again." Re-running it is safe and finishes the job.

## 2. Onboarding and first run

A non-dismissible cover, resumable after force-quit at every step.

1. **Welcome.** "Your day, lit by what you do." Get started / Explore a demo first / Already have
   an account? Sign in.
2. **Manifesto.** Four swipeable cards (anchor, "This isn't a habit tracker", "Your life isn't a
   checklist" with a tap-to-try task, "No two good days look alike"), Skip on every card, CTA
   "Make it yours". Replayable later from Settings → Why FrisFocus.
3. **Age check.** Date wheel, minimum age 13. The date is not stored, only pass/block. Under 13
   shows "Not just yet." and the block persists on the install.
   - **Decision:** every route (Get started, Sign in, Demo) passes the age check. Signing in to an
     existing account that already passed on another device skips it.
4. **Account.** Apple / Google, the "Nothing you build here is public" promise, legal links.
   After sign-in, wait up to 8 s for a cloud season restore:
   - season found → straight to Home, skipping the rest;
   - account has a handle → the fork;
   - otherwise → Claim name.
5. **Claim name.** "What should friends call you?" @handle 3–20 chars (lowercase, digits, `_`),
   live availability badge, suggested handle, optional photo. Uniqueness enforced on save.
6. **The fork.** "How do you want to start?" Quick door "Build it in about a minute" or deep
   door "Talk it through" (the season conversation, §12; reads "Pick the conversation back up" if
   a saved one exists).
7. **Quick path** (fully local, no network):
   1. Pick directions from 10 area tiles plus "Something else" free text.
   2. One board page per direction: drag/tap starter cards into "Even on a bad day" / "A normal
      day" / "An ideal day"; rank sets hidden value; add your own task; Browse more; edit card;
      skip.
   3. Capstone: "What would make this season a win?" free-text milestones, skippable.
   4. Calibrate: suggested daily target, adjustable.
   5. Name the season: open-ended (default) / set date / when milestones land. Skip → "Season
      One".
   - Commit builds a **provisional** season. Tasks start unpinned so Today's Plan starts empty.
8. **People card.** "Bring your people, or don't." → Invites or Not now.
9. **Invites.** Share your link / find by username / connect contacts. "Start my season" or
   "Later" finishes onboarding.
   - **Decision:** keep the code's behaviour (the link opens the Add sheet after sign-in) and
     change the copy to say so. No deferred deep link across an install.
10. After the cover: the **mechanics tour** (§4) starts if the board has cards, and the first-check
    coaching banner shows on Home.

- **Signed-out landing for a signed-in account with no season** is always the fork.
- **Restoring account** cover shows on cold launch when credentials are restorable.
- **Funnel telemetry** (age check, sign-in, each cold-start step, season-setup open/commit, first
  task completed) and MetricKit crash/hang reports go to `diagnostics_events`, keyed by a random
  install id, never by account.
  - Crash reporting via Sentry is planned but needs a DSN (human, §31).

## 3. Demo mode

- "Explore a demo first" seeds a sample life and social graph locally, before any account.
- A "Demo — a sample life · Exit" pill stays on Home. Exit confirms "Leave the demo?", wipes the
  sample data and resumes onboarding at the account step.
- Demo data never syncs. Reminders and the widget stay off in demo.

## 4. App shell and navigation

- Light mode only; Dynamic Type capped at accessibility2.
- **Bottom pill**: Home (scrolls to top), Friends (badge = unread DMs), profile avatar (red dot =
  unseen friend requests; opens the Profile quick card). Hides while typing.
- **Home** is one vertical scroll of four zones: **Sun, Work, Note, Milestones**, with a right
  **side rail** that shows the current zone, jumps on tap and scrubs on drag, with haptics at zone
  boundaries.
- **Edge swipe** from either side on root pages opens the proof camera; deep pages swipe back.
- **Shake to undo** the last reversible plan action, with an "Undone — …" pill.
- **Profile quick card**: header → My profile; tiles My profile / Friends / Proofs / Help;
  "Account & settings" row. Dismiss by backdrop or drag.
- **Help** ("How FrisFocus moves"): about 22 cards, each with a looping mini demo of a gesture or
  concept.
- **Mechanics tour**: seven steps on the real UI (pin first, check off, swipe to capture,
  quantity when relevant, rhythm, agenda, sunset). Never blocks touches; Skip always available;
  Next / Do it for me after a delay; runs once; replayable from Help.
- **Concept lessons**: one-time bottom sheets (day shape, full day, points private, people privacy,
  the read, share attribution, first proof, golden hour window, first circle, stories expire, who
  sees this, cheers are the reply, pact shape, safety tools, tomorrow starts new, week shape).
  Progress syncs to `walkthrough_progress` by union per account.
- **Deep links**: `frisfocus://add-friend?u=` and the hosted `…/functions/v1/invite?u=` both open
  Add friend; held through sign-in if signed out; self-invites ignored. `frisfocus://today` opens
  Home.
- **Push routing**: thread, friends, circles, circle, golden, milestone, stories, pacts, home,
  grove. Each opens the right screen from cold launch or foreground. An invalid target shows a
  fallback ("This circle link is no longer valid.").
  - Every screen opened from a push must be closable. (The pacts route has no Done button today.)
- **Top banners on Home**, in priority order: session expired, viewing a past day, cold-start
  coach, friend request, activity glance ("N new for you" → Recent activity), upcoming circle
  event, Golden Hour orb, booster/train award toasts, undo, season invitation card. App-wide:
  unreadable local data, cloud restore in progress, demo pill, notification prime card.
- **Notification prime card**: shown only once there is something deliverable (a cheer, friend,
  like, comment or request) and the OS permission is undetermined. "Yes, quietly" triggers the
  one system dialog; "No thanks" is respected for good.
  - **Decision:** add the toggle in Settings → Notifications: it triggers the OS prompt while
    permission is undetermined and opens iOS Settings once denied.
- **Startup permissions**: location is requested from Home on first appear.
  - **Decision:** no OS dialog at startup. Location is asked on first need behind a one-line
    explainer ("Your sun follows your real sunrise"); the sun uses 6:30/20:30 until then.

## 5. The sun and the day record (Sun zone)

- A day's score is the sum of that local day's log entries: completed, skipped, penalty, booster
  bonus, train bonus, milestone, milestone step. Entries before a season's start time don't
  count, so a new season opens at zero. The week is the calendar week by locale.
- **The sun's size and glow** scale with score ÷ daily goal: a small muted disc at 0, full size at
  goal, a whitening core past goal. **Its position** follows real time of day on an arc between
  real sunrise and sunset from location (NOAA algorithm), falling back to 6:30/20:30 if location
  is denied, unavailable or polar.
- **Sky**: palette interpolated across dawn, mid-morning, afternoon, dusk; stars, crescent moon,
  clouds, a flock of birds, horizon glow, rays, grain; a ridge seam into the Work zone. Refreshes
  every 60 s.
- **Headline**: season name, season day, today's score and goal, week score and weekly goal, a
  7-segment week stripe whose past days' opacity tracks goal attainment.
- **Forward sentence** under the score, always non-pressuring ("N to a productive day",
  "productive day locked in", "N over goal, no need to push", "the day's not over").
- Tapping the score band unfolds the **season detail inline** (§12).
- **Time machine**: tapping the date opens a day picker. A past day turns Home into that day's
  snapshot with a banner to return; past days can be edited behind an "editing a previous day"
  confirmation. A future day lists its scheduled to-dos with quick-add.
- **Past-day snapshot**: score, every entry with pinned proofs, pinned tasks, to-dos, notes and
  milestone movement. Empty: "No activity logged this day."
- **Day rollover** at real midnight and on every launch/foreground: charge yesterday's skip
  penalties (never on the first rollover), judge the closed week's floors on the first rollover of
  a week, materialize assigned day templates, settle expired pacts, offer carry-forward, refresh
  reminders, widget and milestone nudges, lift any leftover Screen Time shield.

## 6. Tasks, to-dos, Today's Plan, agenda

- **Tasks** are the season's repeatable, point-bearing library: title, area, value (1–100),
  scoring shape (flat / tiered by amount / quantity with floor + per unit), estimated minutes,
  schedule (unpinned, today only, one date, weekdays, daily), optional time window, part of day.
  Overrides: pin to today, skip one day, pause until a date. Logging 0 of anything never pays.
- **To-dos** are one-time, with optional date and optional points (1–10). Quick-add makes a
  2-point to-do. Only a pointed to-do due today enters Today's Plan.
  - **Decision:** overdue to-dos reach today only through the carry-forward prompt. Never red,
    never auto-added; one rule in every code path.
- **Carry forward**: once a morning, a sheet offers yesterday's leftovers.
- **Today's Plan**: pinned tasks + buckets + today's Cadence routines + due to-dos. Completed items
  stay visible. Swipe right completes; on a done item swipe right opens the proof camera; swipe
  left removes from today. Tiered and quantity tasks open a sheet that prices the amount live.
  "Clear today's plan" skips recurring items for today only. Empty: dashed CTA "Your tasks live in
  your season. Pin the ones you want…".
- **Agenda** view: Morning / Afternoon / Evening bands plus an Anytime tray, drag to reorder or
  move between bands, can be made the default day view.
- **Buckets**: time-bound open blocks. Honoring the block scores once; naming what happened inside
  records it without scoring again.
- **Day templates**: save, stamp onto a day, swap reversibly, assign to weekdays.
- **Week schedule** view with arrange-by-time.
- **Areas**: 8 stable slots (spiritual, fitness, health, work, creative, apartment, learning,
  people), renamed and recolored per season, tiered primary / support / quiet. Quiet areas never
  raise drift nudges. An area can't be removed while it has live items.

## 7. Scoring rules beyond tasks

- **Skip penalty** per task (−1 to −20), charged at rollover for yesterday's pinned-but-undone
  tasks; never on first launch.
- **Weekly floors / limits** per task (more-than or less-than, by days or sum), several per task,
  judged when the week closes.
- **Behaviors to reduce** (avoidance): every time / in excess (free up to N per week or month) /
  gets-worse tiers. Private reduction goals, never shared.
- **Boosters**: a task, a whole area, or a manual tick; days-count or sum threshold per week or
  month; paid all-or-nothing once per period; revoked if the count drops back below.
- **Habit trains**: an ordered routine of task steps and note steps; finishing every task step the
  same day pays a bonus once.
- **Daily goal** defaults to 50 (week 350). A provisional season auto-recalibrates its goal to its
  "strong day".
- **Reminder threshold** ("Remind me about items worth N+", default 8) in Scoring settings.

## 8. Needs You, Today's Read, Task Tune

- **Needs You** (Work zone): a ranked list of high-value open tasks pinned today, Cadence routines
  with a skip penalty, and areas idle 7+ days (non-quiet). Shows only 10 AM–10 PM and hides once
  the day's target is hit. Card actions: Start focus, Log it, Open, "Not today" (free, no guilt),
  "Snooze til evening". Dismiss/snooze state kept per day. Empty: "You're where you need to be
  today."
- **Today's Read**: one bounded AI read per day (3–4 sentences in the witness voice, one CTA:
  start focus / open task / open routine / rest / none, and a tone). Cached for the day. "Think
  again" only when the day changed, at most 2 per day. States: resting prompt → thinking (pulsing
  sun, skeletons) → shown, or a calm failure note. Requires sign-in.
- **Task Tune** ("talk it through" one slipping task or milestone): a short AI chat that proposes
  0–3 changes the person applies by tapping. Task: reschedule (1–7 days), shrink, reprice, pause
  (1–14 days), drop. Milestone: push date, add step, reprice, drop. The AI never changes anything
  itself. Errors show inline.
  - **Decision:** Task Tune reprices within 1–100 like the editor, but one proposal moves the
    value by at most ±50% of its current value.

## 9. Focus sessions and groves

- **Start focus** (Work zone, task cards, Needs You): 25 / 45 / 60 / custom minutes, optional
  label, up to 3 friends (makes it a grove), apps to silence, tasks/to-dos to attach.
- **Solo session**: a wall-clock timer over a tree scene. Leaving the app drops a leaf (locking
  the phone doesn't). On return: "Welcome back · N leaves fell", Back to it / End here. Attached
  tasks are checked off manually in a tray. A session itself scores no points.
  - **Decision:** focus sessions never award points; attached tasks do.
- **App blocking** via Screen Time (FamilyControls / ManagedSettings) on apps picked in Apple's
  picker, with a first-run explainer. States: not determined, approved, denied, unavailable
  (simulator), each with plain-language help. The shield is always lifted when the block ends.
- **Live Activity** on Lock Screen and Dynamic Island: tree canopy thinning as leaves fall, system
  countdown, label.
- **Grove**: up to 4 people focusing together, live via `focus_blocks` / `focus_participants`.
  Friends' trees show only a coarse tier (full / thinning / sparse), never counts. Nudge-back
  cheers, co-focus streak, history. Invite into a running solo session or a live grove.
- **Scheduled groves**: pick friends and time, optional repeat, a local reminder 5 min before,
  and a push to invitees.
  - Recurring weekday/weekly reminders must fire only on the chosen days (today they repeat daily).
  - Invitees must actually get the invite push the model promises (today only a local reminder is
    armed). Scheduled groves are currently local-only and capped at 3 friends.

## 10. Capture, notes and journal

- **Capture sheet** (+): Task, To-do, Note, Voice memo.
- **Notes**: ruled-paper composer with text, multiple voice memos, photos, short videos, optional
  folder, opt-in tags, label, pin. Light formatting (bullets, numbers, checkboxes, headings,
  bold). Autosave on edit.
- **Journal zone** on Home: inline quick composer; shows the displayed day's notes. Empty: "the
  page is blank" / "no notes were written this day".
- **Notes library**: search, folder chips, Unfiled, Pinned, day groups. Folders have 8 tints;
  deleting one asks whether to move its notes out or delete them too.
- **Sync**: owner-only `notes` / `note_folders` and the `note-media` bucket; offline-first queue,
  latest edit wins; first sync after sign-in pushes everything.
- **Camera** (proof / story / clip): tap for photo, hold for up to 30 s video. Editor: 6 filters,
  caption blocks, drawing, task stickers (tag a task visually without completing it). One saved
  draft at a time. Camera, mic and photo-save permission denials each explain and link to
  Settings.

## 11. Milestones

- A season's big goals with a large one-time reward on the completion day. Optional target date,
  optional reorderable steps; with "points per step" each step credits and the remainder lands on
  completion. Un-completing removes the completion credit (step credits stay).
- **Milestone zone** on Home: a vertical journey, the next in-motion milestone glows, "+ New
  milestone". Also a board sheet from season options.
- **Detail**: steps, journey (capture a proof, photo, voice memo), linked journal notes, mark
  complete / not done, delete with confirmation (linked notes stay). Celebration "Milestone
  landed — Capture the moment" → Share / Not now. "This milestone is gone" if deleted elsewhere.
  Media not yet downloaded shows "Still syncing…".
- **Nudge**: one local notification at 9 AM on the target date if not done; never repeats;
  cancelled on complete or delete; deep-links to the milestone.
- **Milestone share** camera with a live overlay (flag mark, eyebrow, title; toggles for journey
  strip, steps/LANDED, points, season name, timeline). External shares always carry "@USERNAME ·
  FRISFOCUS"; in-app shares don't.
  - Milestone copy must stop referring to "target week" now that milestones use a target date.

## 12. Seasons

**What a season is**: a named chapter with start date, daily and weekly goals, areas with tiers,
milestones, cover, accent and intention. It ends open-ended, when milestones land, or on a date.
The day readout shows "day 12", "day 12 of 90 · 79 left", or "day 12 · 2 of 5 milestones".

**Season setup (the guided conversation)**, reachable from the fork, Scoring settings, season
detail "Next season", the "Every milestone landed" alert, and the Home invitation card:

1. **Begin**: "Let's set your season." about 10–15 min. If a save exists, a "continue where you
   left off" card with its age; Begin asks Start fresh / Keep my saved conversation.
2. **Conversation**: not a chat log. A sunrise orb arc tracks progress; the current question is
   large serif with a typewriter effect; thread chips appear as areas are recognized (≤ 8);
   teaching notes; up to 3 answer pills on yes/no turns. Voice-first with an editable transcript
   in the chosen transcription language; keyboard always available; optional spoken replies.
   Skip (to a starter board) and Close (Save & exit / Discard / Keep going). The final turn
   explains the mechanics and waits for "See your season →".
3. **Review** ("Your season"): the full editable rubric: areas, daily tasks in three scoring
   shapes, behaviors to reduce, end-of-week boosters and floors, milestones with priced steps, and
   targets explained in plain language.
4. **Shape your week**: frequency read from the rubric and shown to correct; fixed-time blocks
   (work, class) with days, time and candidate tasks; per-task part of day. Skippable.
5. **Naming**: AI-suggested name (fallback "New Season"), how it ends (pre-selected), optional
   intention.
   - The intention entered here must be saved on the season (today it is collected and dropped).
6. **Begins**: counts and "Your season's begun. Go live a strong day — not a perfect one."

- **Commit**: a new season archives the current one and replaces the board; editing a provisional
  cold-start season keeps its id, start date and logs. To-dos are cleared; logs and notes kept.
  Targets are capped to what's achievable. Milestone nudges and the season card refresh
  immediately. After lock-in, scoring is local; no AI.
- **Resume**: one snapshot saved after every exchange, review edit and stage change (only once the
  person has spoken or used the starter board); restored to the exact stage; corrupt snapshot
  dropped; cleared only at lock-in, Start fresh or Discard. Days paused are sent once so the AI
  re-orients in one sentence.
- **Failure** (offline, 429 quota, 503 not configured, 502 unreadable): banner with the server's
  message and Try again (resends the preserved text). Inline from the fork it also offers "Build
  it in about a minute" (saves and exits to the quick path); as a sheet it offers "Start from a
  simple board". Signed out: "You need to be signed in to set up a season."

**Season view** (inline under the sun):
- Tasks tab: category sections, mode filters, to-dos, "Earned from Cadence".
- Stats tab: Week (7-day chart with goal line, tap a day for breakdown with proof thumbnails, vs
  last week, share week suns), Month, Season (week-by-week chart, totals, days elapsed/left,
  weekly hit rate, milestones). Empty: "A quiet season — so far."
- Season options, minimize.
- **End a season**: "End season & start setup" or "End season, keep what I choose" (carry-forward
  picker: tasks, open to-dos, boosters, behaviors to reduce, routines, unfinished milestones,
  areas and colours, targets, schedule).
- **Milestone-ending season**: "Every milestone landed" when the last one completes → Start the
  next season / Keep going. Nothing is wiped.
- **Date-ending season** (**Decision**): on the end date, the same "Start the next season / Keep
  going" moment as milestone-ending seasons.
- **Scoring settings**: reminder threshold, area editor, New season.

**Past seasons**: full restorable archive (season, tasks, to-dos, boosters, trains, avoidance) plus
a summary. Recap shows cover, intention, length and milestone results. "Make this my season again"
confirms and archives the current one first. Summary-only legacy seasons say they can't be
reopened in full.

**Season invitation card** (local, template-only, no AI): nudges a provisional-season person
toward the deeper conversation or a scoped Task Tune, based on a ranked observation (north star,
3+ day run, untouched area from day 3, 2+ custom tasks). "Not now" quiets that observation for
good; the card retires after 3 dismissals or 30 days.

**Season card** (what friends see): cover (7 crafted skies or your photo/colour), accent,
intention, name, start and length, milestones done/total, past seasons, lifetime days, mood line,
milestone timeline. Published on every season change; read by friends through
`get_season_cards`, filtered by tier and blocks (§14).

**Season sync**: per-slice documents in `season_sync`, latest wins, offline-first with persisted
pending slices and tombstones for deleted entries; flush waits until the cloud restore is
confirmed; on-device snapshots as fallback.

## 13. Friends and discovery

- **Add a friend** by @username / name search; invite link (share, QR, copy); contacts (permission
  explainer; emails and hashed phones matched; "On FrisFocus" with Add, "Invite" with a prefilled
  text; denied → Open Settings); Discover (live search, friends-of-friends by mutual count, newest
  members, opt-in "Near you" by coarse ~50 km area); "People you may know" card.
  - **Decision:** emails are hashed before matching, the same as phones.
- **Invite landing** (`invite` function): public HTML page with the person's name, photo,
  @username, "Open FrisFocus" and an optional "Get FrisFocus" link; invalid code → "missing its
  code" page.
- **Add friend sheet** from a link: Add / Request sent (Cancel) / Accept / Already friends;
  signed out → sign in and the invite is kept; invalid → "We couldn't find that person".
- **Requests**: incoming (accept / decline) and sent (cancel). Home banner on arrival/acceptance.
- **Friend row menu**: Report, Remove friend, Block.
- **Friend profile hub**: sun-ring avatar, their day at the tier they chose for you, area boxes,
  "the record" (points-private row, shared circles and pacts, make a pact, since you connected,
  mutual friends). Actions: Cheer, send proof, open thread, propose pact, view stories. Menu: What
  {name} sees (your tier for them), Mute/Unmute, Report, Block, Remove friend (confirm).
- **Discover profile preview**: header, current season, "N in common", Add.
- Blocked people never appear in search, discover, suggestions or contacts. Test accounts never
  appear anywhere.

## 14. Visibility and privacy

- Per-friend tier, chosen by the person being viewed:
  - **Quiet**: season + mood line only.
  - **Open** (default): progress and rhythm, no task names; days as area summaries.
  - **Full**: the real day (routines, tasks, checklists), with an off-by-default sub-switch to show
    unfinished items.
- Never shared at any tier: points, behaviors to reduce, penalty limits, private focus
  attachments, Cadence points unless opted in.
- **My profile** has "See your page as friends do" previewing Quiet / Open / Full.
- Season cards: `quiet` strips milestones, intention, past seasons and counts; only you and
  non-blocked friends can read a card.
- Profiles: only signed-in users can read them, and only public columns; email and test flags are
  never readable by other users.

## 14a. My profile and Edit profile

(Added after the ledger check: these screens exist in the app and were missing from the draft.)

- **My profile**: stretchy hero header (photo, accent or season cover) and identity card with the
  sun-ring avatar (today's ratio and story ring; opens your stories, or Edit profile if none),
  name, handle, "N days shown up" (hidden at 0), an editable status line ("Your status": Save /
  Clear; a witness line when empty), season pill with day number. Body: 7-day horizon (tap a day
  for its snapshot), today's board by area, "Points are private — friends ask, you approve each
  one.", the season's destinations timeline, Cheers and Activity tiles. No point values anywhere.
  Top bar: close, "See your page as friends do", Account & settings.
- **Edit profile**: header photo (crop or remove), season look (your photo / your colour / a
  crafted sky), accent colour, intention (≤ 80 chars), avatar (circular crop), name, @username
  with live check (Save disabled while checking, invalid or taken), optional phone for contact
  matching, "Appear in Near you" (coarse area; explains when location is off). Images are
  downscaled to 512, stored in the person's `avatars` folder, and the old image is removed.
- **Header Studio**: swipe through your photo and crafted skies with a strong-day / quiet-day
  preview; "Use this header" saves.
- **Account & settings** rows: Edit profile, Friends, Circles, Cadence (when eligible), Proofs,
  Language, Notifications, Why FrisFocus, Blocked and muted, Privacy Policy, Terms; footer Sign
  out and Delete account.

## Open owner questions (from the ledger check)

1. **Points on milestone shares.** §11 lets a milestone share card show points, but §0 and §22
   say points are never shown to anyone. Recommended: remove the points toggle; show steps and
   LANDED only.
2. **Time-boxed circles.** What happens when a 2-week / 30 / 60-day window ends? Recommended:
   the circle closes to new activity, shows a closing card like pacts (each member's days kept,
   no ranking), and stays readable in Our story; the owner can extend or restart it.
3. **"Anywhere" in §24.** Should tappable people also cover the Golden Hour wall, grove trees,
   Discover and search rows, Recent activity, cheers and contact matches? Recommended: yes, all
   of them.

## 15. Circles

- **Shapes**: witness (presence only), parallel (a shared list), collective (a shared number),
  hybrid (both). **Timeframe**: ongoing or time-boxed (2 weeks / 30 / 60 days).
- **Roles**: owner, admin, member. Owner and admins manage; admins can remove plain members only;
  anyone can leave; ownership can be transferred to a member in one step.
- **There must be one circle experience.** Today there are two circle stacks with different
  abilities: the Friends page ("the room") and Profile → Circles (synced shared circles).
  - **Decision:** merge into **one circle surface** where every circle has every capability
    below, built on the synced Profile → Circles stack. The Friends page shows the same circles.
  - **Decision:** **invite-and-accept everywhere.** No path adds someone to a circle without
    their accepting.
- **Create**: name, shape, friends, shared list or target, window; visibility (private / public)
  and join rule (open / ask to join).
- **Join**: invitations list (Join / Decline); public circles in Discover circles ("Open to
  anyone", search), Join instantly or Ask to join → Requested; owners/admins see the "Asked to
  join" queue with approve/decline. Invite more friends from the circle ("Everyone's already
  here" when none left).
- **Circle detail**: type-tinted sky hero, shared header photo (owner/admin can change), member
  stack with "+N", "Our story", new-clip badge, "Add to story" (auto-tags your latest finished
  task).
  - Parallel: "The work" (check off, link to a personal task, add to story) with a Today/Overall
    toggle, and "The circle today" per-member progress bars.
  - Collective: animated bar, log a contribution, member totals.
  - Witness: "In the room" / "N present", each member at their own tier.
  - Events (§16), Golden Hour entry with LIVE and streak (§17).
- **Governance** (settings): promote/demote, transfer ownership, remove, visibility, join rule,
  directory blurb, "Members can propose tasks" with an approve/reject queue, add or set aside a
  layer (shape), delete circle (owner) / leave circle (member), each confirmed.
  - All of these must sync to the server so every member sees the same circle. (Today
    proposals, the request queue, layer changes and chapters are local-only on the Friends-page
    stack.)
- **Our story**: a chapter timeline (completed / set aside / returned); "Nothing here is ever
  deleted".
- **States**: "No circles yet — start one with a friend"; "This circle is no longer available"
  with Back to circles; "Something went wrong" alerts.
- **Blocking and shared circles** (**Decision**): both people stay in the circle, but each stops
  seeing the other's posts, clips, presence and progress in it.

## 16. Circle events

- Any member creates an event: title, when, where, repeat (none / daily / weekly with weekdays /
  monthly; end by date or count), optional linked task, reminder (default 30 min, local).
- **Detail**: proof strip, details, RSVP Going / Maybe / Can't with tallies, "I'm here" check-in
  open from 1 h before start to the end (2 h if no end time), HAPPENING NOW / STARTING SOON,
  present-now row.
- Creator or circle owner/admin can delete; RSVPs and check-ins go, proofs stay. Repeats create
  the next occurrence lazily. Upcoming events glance on Home. Synced, with a push to members.
- Empty: "No events yet".

## 17. Golden Hour

- A per-circle, once-a-day, ephemeral moment. Every member is pinged at the same instant and has
  a strict **5-minute** capture window: tap for photo, hold for up to 10 s clip, no editor.
- The shared **wall** is viewable for **1 hour** from fire time; then media is deleted and only
  attendance ("X of Y made it") and streaks remain.
- **Modes** (owner/admin set; members see a read-only summary):
  - Same time daily (fixed, default 20:00 when chosen), with a 10-minute heads-up.
  - Members take turns: a rotating member secretly picks today's time; surprise time if no one
    picks.
  - Surprise (default): a deterministic time between 9 AM and 6 PM.
  - Every device computes the same instant from the configurer's timezone, with no server cron.
- **Notifications**: next 3 days across circles, at most 12 moments (≤ 24 of iOS's 64 pending
  slots; §25). After you post: "The wall disappears in 10 minutes" reminder, cancelled when you
  open the wall; other members get "golden_post" push with time left.
- **Host routing**: live and not posted → camera; posted or viewing → wall; otherwise → residue
  card (attendance, streak, never media). The most urgent moment across circles drives a gold orb
  on Home and Circles.
- **Wall**: post-to-see (tiles blurred until you post; missed it → stays blurred, "Tomorrow's hour
  is yours"); per-member "still has m:ss" / "quiet today"; "WALL CLOSES IN mm:ss" bar; full-screen
  tile; long-press Report / Hide / Block; "Everything here is deleted when the timer ends. No
  archive, no replay."
- **Posting rules**: refused after the window closes and if the file is too large — enforced by
  the server, not only the client.
  - **Decision:** bring the Golden Hour schema into `backend/migrations/` and enforce the
    late-post and size rules in the database (check what the live database does first).
- **Sweep**: `golden-hour-sweep` deletes media more than 65 minutes after fire time and keeps
  rows. The fire time used must be one a client cannot backdate.

## 18. Pacts

- A two-person commitment to the same tasks over a fixed window (1 week / 10 days / 1 month). No
  winner. Statuses: pending, active, completed, declined.
- **Propose** from Start together or a friend's hub: one friend, title, at least one task
  (optional area, optional link to a personal task), duration. "{Friend} accepts, and you both
  start together."
- **Lifecycle**: accept starts the window for both; decline; end manually; auto-complete when the
  window passes; leave deletes for both ("No record kept"). Synced, with invite and accept pushes.
- **Detail**: two people facing each other, symmetric "N of {window} days" cards, today's tasks,
  Cheer {partner}, settings, Accept/Decline while pending, Cancel pact, "This pact was declined."
- **Closing**: a sheet when a pact ends, both counts side by side, an honest closing line even if
  both fell off; closed pacts shown one at a time, oldest first.
- **Pacts list** must be reachable from inside the app (today only from a push).

## 19. Proofs and messages

- A **proof** is a photo or video sent 1:1, plus notes, through `direct_messages` and the private
  `proofs` bucket.
- **Inbox** (paper plane on Friends; Profile → Proofs): one row per person with preview, time,
  unread dot, "Opened"/"Seen" receipt for your last send. Tap → thread; hold → camera; compose to
  start a new one.
- **Thread**: notes as bubbles, proofs as "Tap to view" pills, load earlier, report/block in the
  header. Empty: "Just you two". Presence: here now, TYPING…, WATCHING YOUR PROOF.
- **Player**: signed URL; photos linger, videos play through; opening marks it watched; 5-glyph
  reaction bar sends a big emoji and a push; Hide, Report.
- **Sending**: upload progress; failures persist as "Not sent · Tap to retry" or Delete; sent
  messages can be unsent.
- **Attaching a proof** to things in your record: camera roll, tasks (pinned for today), to-dos,
  notes, milestones; already-pinned items arrive locked; searchable task library.

## 20. Proof library

- A permanent private archive of every proof you made (never ones you received): 3-column grid,
  filters by what it was tied to and where it went ("kept only" / "out to people"), looping
  videos. From the Sun zone and the Profile quick card.
- Owner-only `proof_library` table and its own bucket (never `stories`). Rows sync on any
  connection; media uploads only on an unmetered connection.
- **Delete** (**Decision**): items can be deleted from the library. That removes only the library
  copy; proofs already sent stay with their recipients, and the confirm says so.

## 21. Stories

- **Post** from "Your story" (opens capture if none, plays yours if one; "+" always captures) or
  from capture review. Failed uploads show "Didn't send" and retry on tap.
- **Audience**: 24 h story (friends), and/or circles (each becomes a circle clip), and/or chosen
  friends.
- **Player** (mine / friend / circle / event): segmented progress, tap zones, hold to pause, swipe
  down to dismiss; photos 5 s, videos play. Likes, comments, cheer from inside. Others' stories:
  Hide, Report, Block, Mute/Unmute. Own: delete ("Friends won't see it anymore").
- **Seen by** on your own posts: real views plus likers and commenters (heart for likers).
  - **Decision:** viewers who share a circle with you appear too.
- **Comments**: no replies or edits; delete your own anywhere and anyone's on your post; report or
  block others.
- **Expiry**: general stories leave the UI at 24 h, and their media bytes are deleted on the server
  by `stories-sweep` (rows kept).
- **Circle clips** never expire; Today / Whole journey toggle; "earned" badge when tied to a circle
  task; event tags; 30-day live window, older clips load when "Our story" opens.
- **Visibility**: a story is visible to its author, to friends (general) or circle members (circle
  clip), and never to anyone in a block relationship with the author, in both the table and the
  storage bucket. Muted people's stories leave your feed.
- **No bare like counts** (**Decision**): your own story footer shows likers' faces, never a
  number.

## 22. Share cards and cheers

- **Share camera** subjects: blank, day (sun mark; week variant with 7 suns), milestone, note.
  Tap photo / hold video ≤ 30 s. Hide task chips; Layers toggles season name, tasks, numbers
  (percent only, off by default, never points).
- **Preview** destinations default "Friends · 24h": story, circles and/or friends. "Share outside"
  uses the iOS share sheet and always adds "@USERNAME · FRISFOCUS". Rendering is local; motion is
  static under Reduce Motion.
- **Sending a share or capture to chosen friends must actually deliver it** to their proofs
  inbox. (Today it writes local-only rows nobody receives while the toast says "Sent to…".)
- **Cheers**: up to 80 characters, three quick phrases; "Lands on their home today, then fades.
  No reply, no thread." The recipient can react with one emoji; the sender sees it. Cheer history
  on My profile.
- **Recent activity**: likes, comments and cheers on you; rows open the story or say it expired.
  Empty: "Quiet for now".

## 23. Moderation and safety

- **Block**: removes the friendship and pending requests both ways; the blocked person can't
  message, request, see your stories (table or storage) or season card, and disappears from your
  lists, search and discover.
- **Mute**: silent and never revealed; their stories leave your feed and their pushes stop;
  friendship, thread and profile stay.
- **Report** a person, proof, story, comment, cheer or Golden Hour post: Spam / Harassment or
  bullying / Inappropriate or explicit / Impersonation / Something else, optional note.
- **Hide** a story, proof or Golden Hour post for yourself; survives sync.
- **Blocked and muted** page with Unblock / Unmute; empty "No one blocked or muted".
- **Moderator queue** (`moderation` function): allowlisted moderators list open reports oldest
  first and mark them actioned or dismissed with a note, writing an audit row. Not configured →
  503; non-moderator → 404.
  - **Decision:** no moderator UI for beta; the owner works the queue through the function.
  - **Decision:** account suspension is out of scope.

## 24. Every person is tappable (from PLAN.md)

Any person's photo or name, anywhere, opens their profile hub (friend) or My profile (you), over
whatever you were doing, with a light haptic, and closing returns you exactly where you were.
Where a row or card already has its own tap action, the photo becomes a separate target and the
rest keeps its action. In an overlapping avatar stack, each fully visible photo opens that
person and "+N" opens a members list where everyone is tappable.

Required locations:
- Story "Seen by" list.
- Comments (photo and name).
- "The circle today" member rows and witness presence rows.
- Member stacks on circle cards, pact cards and the circle detail header, **in every circle and
  pact surface** (including the synced circles list/detail and the Pacts list, which aren't done).
- Story header (friend stories and circle-clip authors).
- Message/proof thread header and proof player header.
- **Proofs inbox**: the photo opens the profile while the row still opens the thread (not done).
- Pact detail: partner and you.
- Also: Friends list rows (friend, request, sent), mutual-friends rows, event RSVP and "here now"
  avatars, join-request rows.
- Your own avatar always shows *your* initial or photo (several places hard-code "J").
- **Non-friend circle members** (**Decision**): their photo opens a limited profile (name,
  @handle, shared circles, Add friend).

Calm tone preserved: this adds navigation only and changes no copy, counts or sharing rules.

## 25. Notifications

- **From your plan** (on-device, real mode only, only with permission; four switches, on by
  default): morning preview ~8:15; each timed task's window opening (≤ 8); part-of-day nudges at
  9:00, 12:30, 17:30 naming floating tasks; evening check-in ~19:30 only if something is open.
- **Other local**: Golden Hour, milestone nudges, circle event reminders, scheduled grove
  reminders.
- **The 64-notification budget**: all local sources together must never exceed iOS's 64 pending
  notifications. Plan ≤ 24, Golden Hour ≤ 24, milestones one each, events one each. Anything new
  is counted against the same 64, and the soonest win.
- **From friends** (push via `send-push`; six switches stored on the account): proofs and notes,
  friend requests, circle activity, cheers and reactions, Golden Hour, pacts and shared focus.
- `send-push` builds the copy on the server from the kind (clients can't forge text), skips
  self, blocked, muted and disabled kinds, deep-links to the right route, sets the badge to unread
  DMs + pending requests, and removes dead device tokens.
- Notifications denied: a "Notifications are off" banner opens iOS Settings and the switches dim.
- Foreground: badge cleared; pushes still show as banners.

## 26. Widget and Live Activity

- **"Today's sun" widget** (small, medium): sun on its arc at score ÷ goal, done/total, season
  name, next task with time or part of day. States: "A new day is waiting / Open the app to light
  it", "All N done", empty placeholder in demo or before setup. Tap → Home. Refreshes on change
  and every 30 min.
- **Focus Live Activity** (§9).

## 27. Cadence integration

- Optional link to the sibling Cadence app, offered only when the account holds both `frisfocus`
  and `cadence` entitlements (`esengo_has_product`).
  - **Owner decision (open):** the product relationship (bundle, paywall, separate purchase).
  - Release builds never force eligibility on (DEBUG may).
- **Launch-run routines** in Today's Plan with a play button that deep-links into Cadence; a
  verified `routine_completed` event credits the points.
- **Passive outcomes** (sleep duration, focus block, wind-down timing) fulfil themselves and show
  as "Earned from Cadence".
- At most 15 points per link, optional skip penalty, private by default (excluded from what
  friends see unless opted in). Removing a link keeps points already earned.

## 28. Sync, offline and data safety

- Personal record (season, days, tasks, notes, milestones, proof library) works fully offline and
  syncs when the network returns, with persisted queues and latest-edit-wins.
- Social actions that fail offline (message, story upload, circle create) persist and offer or
  perform retry; nothing silently vanishes.
- **Offline indicator** (**Decision**): social surfaces and the season conversation show a calm
  line when offline: "You're offline. This will send when you're back."
- Corrupt or unreadable local data shows "Some of your history didn't load. It's still saved —
  don't re-enter it yet." and never overwrites the cloud copy.
- Foreground pulls and flushes every sync service; background flushes pending saves.

## 29. Backend and data rules

**Edge functions** (all require a valid Rork Auth JWT unless noted; CORS answered):

| Function | Must do |
|---|---|
| `delete-account` | Erase everything the caller owns: owned circles and all their contents, their activity in others' circles, messages, friendships, requests, blocks, cheers, device tokens, pacts, groves, stories (and likes/comments/views), notes, folders, season sync, Cadence data, contact keys, proof library, mutes, notification and walkthrough prefs, AI usage, all their storage objects, then the profile. Reports they filed are deleted; reports about them keep the row with the user nulled. |
| `golden-hour-sweep` | Delete Golden Hour media > 65 min after fire; keep rows; idempotent; ≤ 200/run. |
| `stories-sweep` | Delete media of general stories > 25 h old; never circle clips; keep rows; ≤ 200/run. |
| `invite` | Public (no JWT). Validate `u`, render an escaped landing page, 405 on other methods, cache 5 min. |
| `moderation` | Allowlist-gated report queue (see §23). |
| `season-setup` | Season conversation; quota 80/h, 200/day; validate and clamp the rubric; one retry on malformed output; 503 when unconfigured. |
| `task-tune` | Scoped conversation; quota 60/h, 150/day; whitelist and clamp proposed changes. |
| `todays-read` | Daily read; quota 10/h, 30/day; coerce invalid CTA/tone. |
| `openrouter-chat` | **Decision: remove** (unused; let the client pick the model), with the unused `AIService` streaming code. |
| `send-push` | See §25. |
| `test-user-engine` | **Decision: delete**, drop `test_engine_state`, remove it from `delete-account`. |

**AI quota**: rolling hourly and daily windows per user per function in `ai_usage`, counted before
the model call, refused calls not charged, 429 with `Retry-After` and a friendly message.
**Decision:** it **fails closed**: a ledger error returns a friendly 503 instead of an unmetered
call. Old rows are pruned daily by scheduling `prune_ai_usage` with pg_cron.

**Database rules** (each enforced in migrations in `backend/migrations/`):
- Profiles readable only by signed-in users, public columns only.
- Story visibility block-aware in table and storage.
- Season cards three-tier, default Open, friends-only, block-aware.
- Circle member removal and ownership transfer rules as in §15; the transfer RPC is atomic and not
  callable by anon.
- Client entry-point RPCs (`search_people`, `match_contacts`, `match_contact_keys`,
  `discover_public_circles`, `get_season_cards`, `is_muted`) not executable by anon.
- Every SECURITY DEFINER function pins `search_path`.
- Mutes and notification preferences own-row only; comment takedown by author or story author.
- Reports workflow with an audit trail reachable only by the service role.
- Test accounts hidden from discover, contacts and search.
- Diagnostics insert-only.
- Every user table cascades or is cleaned on account delete.
- Storage bucket size and MIME limits: avatars 10 MB images; proofs, stories, golden-hour,
  proof-library 200 MB image/video; note-media 100 MB image/audio/video.
- Proof library own-rows only, in its own bucket.
- **Baseline schema** (**Decision**): add a schema-only dump of the live project (tables,
  `user_id()`, base RLS, buckets, Golden Hour) as a baseline migration, so every rule above is
  tested end to end against a local Postgres.
- `backend/types.ts` must match the live schema (today it is missing `ai_usage`, `mutes`,
  `notification_preferences`, `moderation_actions`, `walkthrough_progress`, `diagnostics_events`,
  `proof_library`, the reports workflow columns and newer RPCs).
- Discover queries must not filter on columns signed-in users can't read (the `is_test` filter in
  `DiscoverService` likely fails under the profiles lockdown).
- **Drift checks** before any release: every function in `backend/functions/` is deployed; every
  migration is in the applied ledger.
- **Advisor findings deliberately left open** (README): `rls_enabled_no_policy` on service-only
  tables; anon execute on RLS helper functions; 17 unused indexes; 24 overlapping permissive
  policies. These stay open by decision and are not requirements.

**CI**: build and unit tests on macOS, `deno check` on every function, on every relevant push.
- **Decision:** CI's Linux job also runs the Deno function tests and the SQL rule tests. CI is
  blocked on GitHub billing until the owner fixes it (§31).

## 30. Quality bars (non-functional)

- **Builds clean** on Xcode 26 for iOS 18+, with the committed empty `Config.swift`.
- **Every requirement has an automated check**: XCUITest for flows, unit tests for rules, Deno
  tests for functions. (Today the test targets are templates.)
- **Accessibility**: VoiceOver labels on every control, Dynamic Type up to accessibility2 without
  clipping, Reduce Motion respected (static share overlays, no large animations), comfortable
  touch targets (PLAN.md).
  - **Decision:** these four, plus 44 pt minimum touch targets. No full WCAG audit.
- **Performance**: no felt lag between Home and Friends and when opening a profile (recent
  fixes targeted these). **Decision:** Home → Friends and opening a profile each settle within 500 ms in a
  simulator UI test.
- **Localization**: English-only for beta. The language setting only sets speech transcription.
  Full localization (392 variable `Text`s, 265 interpolated strings, accessibility labels, alerts,
  notification bodies) needs a translator. **Decision:** out of scope; English-only beta.
- **Privacy manifest** (`PrivacyInfo.xcprivacy`) matches what the app actually collects.

## 31. Release items only a human can do

From README; these become `owner: human` requirements:
- Family Controls (Distribution) entitlement from Apple (weeks of lead time; start first).
- `DEVELOPMENT_TEAM`, bundle id `com.frisfocus.app`, App Store Connect record.
- Hosted Privacy Policy and Terms URLs; support mailbox `support@frisfocus.app`; legal entity and
  governing law in both documents.
- Sentry account and DSN.
- Supabase secrets: APNs (`APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_PRIVATE_KEY`, `APNS_BUNDLE_ID`
  matching the new bundle id), `OPENROUTER_API_KEY`, `MODERATOR_USER_IDS`, `INVITE_INSTALL_URL`
  once there is an install link.
- Separate staging Supabase project (cost decision).
- GitHub billing so CI runs again.
- Commit `Package.resolved` after the first local resolve.
- Real-device checks: camera, push, Screen Time blocking, Live Activity, widget.

## 32. Code to retire

Dead or superseded code, to be removed so it can't drift (**Decision:** retire all of it):
- **Signal zone** (`Views/Signal/*`, not mounted on Home; hard-coded "Aaron + 2 others" copy),
  `headlineFromFriend`, `setMySignalOverride`. Keep `SignalEngine` for the "how friends see you"
  preview. **Decision:** retire the Signal zone.
- Local `DirectShare` inbox/thread views (`DirectInboxView`, `DirectThreadView`).
- `FocusTogetherSheet`, `LooseEndsContainerView`, `AlertCardView`, `VoiceMemoCard`,
  `Store.looseEnds`, `Store.alerts` (still counted in the Work subline), unused
  `sunBrightness`/`sunScale`, `Store.startCleanSeason`, the dead `onCaptureTap` parameter.
- `AIService` streaming plumbing if `openrouter-chat` goes.
- Stale comments that contradict the code (listed in the explorers' notes; fix as touched).

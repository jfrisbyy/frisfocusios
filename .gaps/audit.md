<!-- finish-gaps-audit head=443968568c823fbd9c27dc205b913e2091aa1b17 tree=1169c6439f0c09da32644c4a07684f26baeb0890 -->
# Vision audit
Verdict: GAPS FOUND
Completion: Vision: 377/393 requirements verified (95.9%); agent-owned 377/381 (3 gaps added by this audit)

## Shortfalls (each became a gap)
- REQ-386 [Quality] Alerts and inline errors still read "Sign in failed" (x3), "Screen Time approval failed", "Search failed.", "The read failed (N).", "Setup request failed (N).", "Upload failed with status N"; VISION section 0 says nothing reads "failed", and raw HTTP codes reach users -> G-363 added
- REQ-301 [Retire] Models/SampleData.swift is dead (referenced nowhere): OneShotItem ("loose end", "2d late" comment), NoteEntry, TodayTask, FolderTag -> G-364 added
- REQ-293 [Quality] While REQ-293 is blocked, VoiceOver labels and 44 pt targets (VISION section 30 decision) have no passing automated check; an audit without .dynamicType can pass today -> G-365 added

## Blockers checked
- REQ-001 blocked: genuine (Rork Auth has no native Apple credential exchange; needs Rork contract and Apple capability)
- REQ-293 blocked: genuine product conflict (AX2 cap vs the audit's dynamicType probe); human picks cap or audit scope
- REQ-296 blocked: genuine definition decision (measured 890 ms / 735 ms to presentation finished, about 180 ms to content ready; evidence .gaps/evidence/perf-homeToFriends.txt)

## Ledger omissions (human decides)
- None blocking. Observation only: Theme.alertRed is used for the notifications-off banner icon, the location hint, username-taken text and the Sign out label; none is a day or score judgement, so left to the human calm-copy review (REQ-386).

## Verified
- Retire list (VISION 32): grep finds no Signal views, DirectInbox/Thread, FocusTogetherSheet, LooseEnds, AlertCardView, VoiceMemoCard, Store.looseEnds/alerts, startCleanSeason, onCaptureTap, sunBrightness/sunScale, AIService, openrouter-chat or test-user-engine function; test_engine_state is dropped (retired_tables.sql). Only SampleData remains (gap above).
- Private by default: no points text in FriendDetailView, StoryPlayerView, DiscoverProfileSheet or Share views.
- All 48 backend/tests/sql/*.sql tests pass when run now; CI workflow runs deno check, deno tests and the SQL tests.
- ios.sh fails when a named test does not run; no test is skipped or empty (the few without direct asserts use assertion helpers).
- Ledger covers every VISION section; no uncovered capability found.

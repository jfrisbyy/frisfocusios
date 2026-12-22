-- Every migration in backend/migrations applies on the test shim and yields
-- the same public tables and storage buckets as the live project
-- (pgrsrgctuclcmbhqnlqo, read 2026-12-21), each table with RLS on.
-- One exception: test_engine_state is live but retired by the pending
-- migration 20261221120000_retire_test_engine_state (REQ-281), so it must
-- be absent after all migrations apply.
-- Pending additions: tables created by migrations not yet applied live
-- (scheduled_groves, scheduled_grove_invitees from
-- 20261221172310_scheduled_groves, REQ-113) must be present too.
do $$
declare
  want_tables text[] := array['ai_usage','blocks','cadence_outcome_events','cadence_routines','cheers','circle_contributions','circle_event_checkins','circle_event_rsvps','circle_events','circle_invitations','circle_join_requests','circle_members','circle_task_completions','circle_tasks','circles','contact_keys','device_tokens','diagnostics_events','direct_messages','esengo_entitlements','focus_blocks','focus_participants','focus_shared_tasks','friend_requests','friendships','golden_hour_picks','golden_hour_posts','golden_hour_settings','moderation_actions','mutes','note_folders','notes','notification_preferences','pact_completions','pact_tasks','pacts','profiles','proof_library','reports','season_cards','season_sync','share_tiers','story_comments','story_likes','story_posts','story_views','suspensions','test_engine_state','walkthrough_progress'];
  want_buckets text[] := array['avatars','golden-hour','note-media','proof-library','proofs','stories'];
  retired text[] := array['test_engine_state'];
  pending_added text[] := array['scheduled_grove_invitees','scheduled_groves','circle_task_requests','circle_chapters'];
  got text[];
  norls text;
begin
  assert cardinality(want_tables) = 49, 'expected list has 49 tables';
  assert to_regclass('public.test_engine_state') is null, 'retired test_engine_state still exists';
  want_tables := array(select x from unnest(want_tables || pending_added) x where x <> all(retired) order by x);
  select array_agg(relname::text order by relname) into got
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r','p');
  assert got = want_tables, format('public tables differ from live: missing %s, extra %s',
    (select array_agg(x) from unnest(want_tables) x where x <> all(got)),
    (select array_agg(x) from unnest(got) x where x <> all(want_tables)));
  select array_agg(id order by id) into got from storage.buckets;
  assert got = want_buckets, format('buckets differ from live: %s', got);
  select string_agg(relname, ', ') into norls
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity;
  assert norls is null, format('RLS off on: %s', norls);
end $$;

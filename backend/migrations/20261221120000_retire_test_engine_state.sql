-- The simulated-friends engine is retired (VISION.md §29): its edge function
-- test-user-engine is removed, so its state table goes too. No cascade: if
-- anything still depends on the table, this migration should fail loudly.
drop table if exists public.test_engine_state;

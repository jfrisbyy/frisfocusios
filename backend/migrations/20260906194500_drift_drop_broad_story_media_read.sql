-- DRIFT (repo only, not in the live migration ledger).
-- 20260611074733 created "Authenticated read story media" (any signed-in user
-- could read every object in the stories bucket). The live project no longer
-- has it, but no migration drops it: it was removed outside the migration
-- history, presumably alongside 20260906194459_block_aware_story_storage,
-- whose block-aware policies replace it. Without this drop a replayed
-- database would keep the broad read.
drop policy if exists "Authenticated read story media" on storage.objects;

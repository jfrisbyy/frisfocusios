-- DRIFT (repo only, not in the live migration ledger).
-- The live project has direct_messages.story_post_id (a story reply points at
-- its story), but no migration adds it: it was added outside the migration
-- history before 20260906191804_index_foreign_keys indexed it. Recreated from
-- the live definition read on 2026-12-21.
alter table public.direct_messages
  add column if not exists story_post_id uuid
  constraint direct_messages_story_post_id_fkey references public.story_posts(id) on delete set null;

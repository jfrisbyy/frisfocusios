-- Emit postgres changes for the friend graph and circle tables so the
-- app's Realtime subscriptions deliver live updates. Idempotent: only
-- adds a table to the publication when it isn't already a member.
do $$
declare
  t text;
  tbls text[] := array[
    'friendships',
    'friend_requests',
    'circles',
    'circle_members',
    'circle_tasks',
    'circle_task_completions',
    'circle_contributions'
  ];
begin
  foreach t in array tbls loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;
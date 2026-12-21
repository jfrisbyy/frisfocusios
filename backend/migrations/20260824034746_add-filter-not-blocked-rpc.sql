-- Discover/search suggestion filter: strips candidates with a block in
-- EITHER direction. A "they blocked me" edge is invisible to the client
-- (blocks SELECT is blocker-only by design), so only a definer function
-- can apply it. Returns the subset of candidate_ids that are visible to
-- the caller. Never exposes who blocked whom.
create or replace function public.filter_not_blocked(candidate_ids text[])
returns text[]
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(array_agg(cid), '{}'::text[])
  from unnest(candidate_ids) as cid
  where not exists (
    select 1 from blocks b
    where (b.blocker_id = cid and b.blocked_id = user_id())
       or (b.blocker_id = user_id() and b.blocked_id = cid)
  );
$$;

revoke all on function public.filter_not_blocked(text[]) from public;
grant execute on function public.filter_not_blocked(text[]) to authenticated;
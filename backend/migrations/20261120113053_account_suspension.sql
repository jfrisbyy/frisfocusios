-- Rationale: backend/migrations/20261120000112_account_suspension.sql
create table if not exists public.suspensions (
  user_id text primary key references public.profiles(id) on delete cascade,
  reason text,
  created_at timestamptz not null default now()
);
alter table public.suspensions enable row level security;
revoke all on public.suspensions from anon;
revoke all on public.suspensions from authenticated;
grant select on public.suspensions to authenticated;
grant all on public.suspensions to service_role;
drop policy if exists "Read my own suspension" on public.suspensions;
create policy "Read my own suspension" on public.suspensions
  for select
  using (user_id = public.user_id());
create or replace function public.is_suspended(p_user_id text)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $function$
  select exists (
    select 1 from public.suspensions s where s.user_id = p_user_id
  );
$function$;
do $$
declare
  t text;
begin
  foreach t in array array[
    'story_posts',
    'story_comments',
    'story_likes',
    'direct_messages',
    'cheers',
    'golden_hour_posts',
    'circles',
    'circle_members',
    'circle_invitations',
    'circle_join_requests',
    'circle_events',
    'circle_tasks',
    'friend_requests',
    'friendships',
    'pacts',
    'focus_blocks'
  ]
  loop
    execute format('drop policy if exists "Suspended accounts cannot create" on public.%I', t);
    execute format(
      'create policy "Suspended accounts cannot create" on public.%I as restrictive for insert with check (not public.is_suspended(public.user_id()))',
      t
    );
  end loop;
end $$;
do $$
declare
  t text;
begin
  foreach t in array array['circles', 'circle_events', 'circle_tasks']
  loop
    execute format('drop policy if exists "Suspended accounts cannot edit" on public.%I', t);
    execute format(
      'create policy "Suspended accounts cannot edit" on public.%I as restrictive for update using (not public.is_suspended(public.user_id()))',
      t
    );
  end loop;
end $$;
drop policy if exists "Suspended accounts cannot upload shared media" on storage.objects;
create policy "Suspended accounts cannot upload shared media" on storage.objects
  as restrictive
  for insert
  with check (
    bucket_id not in ('stories', 'golden-hour', 'proofs', 'avatars')
    or not public.is_suspended(public.user_id())
  );
drop policy if exists "Hide stories from suspended accounts" on public.story_posts;
create policy "Hide stories from suspended accounts" on public.story_posts
  as restrictive
  for select
  using (author_id = public.user_id() or not public.is_suspended(author_id));
drop policy if exists "Hide comments from suspended accounts" on public.story_comments;
create policy "Hide comments from suspended accounts" on public.story_comments
  as restrictive
  for select
  using (user_id = public.user_id() or not public.is_suspended(user_id));
drop policy if exists "Hide captures from suspended accounts" on public.golden_hour_posts;
create policy "Hide captures from suspended accounts" on public.golden_hour_posts
  as restrictive
  for select
  using (user_id = public.user_id() or not public.is_suspended(user_id));
create or replace function public.can_see_story(p_post_id uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $function$
  SELECT EXISTS (
    SELECT 1 FROM story_posts p
    WHERE p.id = p_post_id
      AND (
        p.author_id = user_id()
        OR (
          NOT is_blocked(p.author_id)
          AND NOT is_suspended(p.author_id)
          AND (
            (p.circle_id IS NOT NULL AND is_circle_member(p.circle_id))
            OR (p.circle_id IS NULL AND are_friends(p.author_id))
          )
        )
      )
  );
$function$;
create or replace function public.search_people(q text)
returns table(id text, name text, username text, avatar_url text, header_url text)
language sql
stable
security definer
set search_path to 'public'
as $function$
  SELECT p.id, p.name, p.username, p.avatar_url, p.header_url
  FROM profiles p
  WHERE user_id() IS NOT NULL
    AND length(btrim(q)) >= 2
    AND p.id <> user_id()
    AND COALESCE(p.is_test, false) = false
    AND NOT is_blocked(p.id)
    AND NOT is_suspended(p.id)
    AND (
      p.name ILIKE '%' || btrim(q) || '%'
      OR p.username ILIKE '%' || ltrim(btrim(q), '@') || '%'
      OR (position('@' in btrim(q)) > 1 AND lower(p.email) = lower(btrim(q)))
    )
  ORDER BY (lower(COALESCE(p.username, '')) = lower(ltrim(btrim(q), '@'))) DESC,
           p.name NULLS LAST
  LIMIT 20;
$function$;
create or replace function public.discover_public_circles(search text default null::text)
returns table(
  id uuid, name text, type text, timeframe_kind text,
  end_date timestamp with time zone, collective_unit text,
  collective_target double precision, description text, join_rule text,
  member_count bigint, created_at timestamp with time zone
)
language sql
security definer
set search_path to 'public'
as $function$
  SELECT c.id, c.name, c.type, c.timeframe_kind, c.end_date,
         c.collective_unit, c.collective_target, c.description, c.join_rule,
         (SELECT count(*) FROM circle_members m WHERE m.circle_id = c.id) AS member_count,
         c.created_at
  FROM circles c
  WHERE c.visibility = 'public'
    AND NOT EXISTS (
      SELECT 1 FROM circle_members m2
      WHERE m2.circle_id = c.id AND m2.user_id = user_id()
    )
    AND NOT EXISTS (
      SELECT 1 FROM profiles owner
      WHERE owner.id = c.owner_id AND coalesce(owner.is_test, false)
    )
    AND NOT is_suspended(c.owner_id)
    AND (c.end_date IS NULL OR c.end_date > now())
    AND (
      search IS NULL OR btrim(search) = ''
      OR c.name ILIKE '%' || btrim(search) || '%'
      OR coalesce(c.description, '') ILIKE '%' || btrim(search) || '%'
    )
  ORDER BY c.created_at DESC
  LIMIT 50;
$function$;
create or replace function public.filter_not_blocked(candidate_ids text[])
returns text[]
language sql
stable
security definer
set search_path to 'public'
as $function$
  select coalesce(array_agg(cid), '{}'::text[])
  from unnest(candidate_ids) as cid
  where not exists (
    select 1 from blocks b
    where (b.blocker_id = cid and b.blocked_id = user_id())
       or (b.blocker_id = user_id() and b.blocked_id = cid)
  )
  and not is_suspended(cid);
$function$;
create or replace function public.match_contacts(p_emails text[], p_phone_hashes text[])
returns setof text
language sql
stable
security definer
set search_path to 'public'
as $function$
  select p.id from profiles p
  where user_id() is not null
    and coalesce(p.is_test, false) = false
    and not is_suspended(p.id)
    and p.email is not null
    and lower(p.email) in (select lower(e) from unnest(coalesce(p_emails, '{}'::text[])) e)
  union
  select ck.user_id from contact_keys ck
  join profiles cp on cp.id = ck.user_id
  where user_id() is not null
    and coalesce(cp.is_test, false) = false
    and not is_suspended(cp.id)
    and ck.phone_hash is not null
    and ck.phone_hash in (select h from unnest(coalesce(p_phone_hashes, '{}'::text[])) h)
$function$;
create or replace function public.match_contact_keys(p_emails text[], p_phone_hashes text[])
returns table(profile_id text, matched_email text, matched_phone_hash text)
language sql
stable
security definer
set search_path to 'public'
as $function$
  select p.id, lower(p.email), null::text
  from profiles p
  where user_id() is not null
    and coalesce(p.is_test, false) = false
    and not is_suspended(p.id)
    and p.email is not null
    and lower(p.email) in (select lower(e) from unnest(coalesce(p_emails, '{}'::text[])) e)
  union
  select ck.user_id, null::text, ck.phone_hash
  from contact_keys ck
  join profiles cp on cp.id = ck.user_id
  where user_id() is not null
    and coalesce(cp.is_test, false) = false
    and not is_suspended(cp.id)
    and ck.phone_hash is not null
    and ck.phone_hash in (select h from unnest(coalesce(p_phone_hashes, '{}'::text[])) h)
$function$;
-- Discover queries that work under the profiles lockdown (REQ-162,
-- VISION.md §13, §14). The friendships policy only shows a person their
-- OWN edges, so "friends of friends" and "mutual friends" read straight
-- from the table always came back empty for a signed-in user. These
-- definer functions answer them without exposing anyone's edge list:
-- only ids, public profile columns and counts come back. Test accounts,
-- suspended accounts and blocks in either direction never surface.
-- Discover's profile preview also shows a stranger's current season
-- ("Discover profile preview: header, current season, N in common"):
-- discover_season_glimpses returns only the season's name, start, length
-- and look, never the card's milestones, intention, mood or counts.

-- People two steps away, ranked by how many of my friends they share.
-- Excludes me, my friends and anyone with a pending request either way.
create or replace function public.friends_of_friends()
returns table(id text, name text, username text, avatar_url text, header_url text,
              area_key text, area_name text, mutual_count bigint)
language sql
stable security definer
set search_path to 'public'
as $function$
  with me as (select user_id() as uid),
  mine as (
    select case when f.user_a = me.uid then f.user_b else f.user_a end as fid
    from friendships f, me
    where me.uid is not null and (f.user_a = me.uid or f.user_b = me.uid)
  ),
  two_steps as (
    select case when f.user_a = m.fid then f.user_b else f.user_a end as cid, m.fid
    from friendships f join mine m on (f.user_a = m.fid or f.user_b = m.fid)
  )
  select p.id, p.name, p.username, p.avatar_url, p.header_url, p.area_key, p.area_name,
         count(distinct t.fid) as mutual_count
  from two_steps t
  join profiles p on p.id = t.cid
  cross join me
  where t.cid <> me.uid
    and t.cid not in (select fid from mine)
    and coalesce(p.is_test, false) = false
    and not is_suspended(p.id)
    and not is_blocked(p.id)
    and not exists (
      select 1 from friend_requests r
      where r.status = 'pending'
        and ((r.requester_id = me.uid and r.addressee_id = p.id)
          or (r.requester_id = p.id and r.addressee_id = me.uid))
    )
  group by p.id, p.name, p.username, p.avatar_url, p.header_url, p.area_key, p.area_name
  order by mutual_count desc, p.name nulls last
  limit 60
$function$;

-- The friends I share with another person (friend or stranger).
create or replace function public.mutual_friends(other_id text)
returns table(id text, name text, username text, avatar_url text, header_url text)
language sql
stable security definer
set search_path to 'public'
as $function$
  with mine as (
    select case when f.user_a = user_id() then f.user_b else f.user_a end as fid
    from friendships f
    where user_id() is not null and (f.user_a = user_id() or f.user_b = user_id())
  ),
  theirs as (
    select case when f.user_a = other_id then f.user_b else f.user_a end as fid
    from friendships f
    where f.user_a = other_id or f.user_b = other_id
  )
  select p.id, p.name, p.username, p.avatar_url, p.header_url
  from profiles p
  where user_id() is not null
    and other_id <> user_id()
    and not is_blocked(other_id)
    and p.id in (select fid from mine)
    and p.id in (select fid from theirs)
    and coalesce(p.is_test, false) = false
    and not is_blocked(p.id)
  order by p.name nulls last
$function$;

-- A stranger's current season, as Discover's preview shows it.
create or replace function public.discover_season_glimpses(target_ids text[])
returns table(user_id text, season_name text, season_start_date text,
              season_length_days integer, cover_id text, accent_hex text)
language sql
stable security definer
set search_path to 'public'
as $function$
  select sc.user_id,
         public.try_jsonb(sc.card) ->> 'seasonName',
         public.try_jsonb(sc.card) ->> 'seasonStartDate',
         nullif(public.try_jsonb(sc.card) ->> 'seasonLengthDays', '')::integer,
         public.try_jsonb(sc.card) ->> 'coverId',
         public.try_jsonb(sc.card) ->> 'accentHex'
  from season_cards sc
  join profiles p on p.id = sc.user_id
  where public.user_id() is not null
    and sc.user_id = any(target_ids)
    and coalesce(p.is_test, false) = false
    and not is_suspended(p.id)
    and not is_blocked(p.id)
$function$;

revoke all on function public.friends_of_friends() from public, anon;
revoke all on function public.mutual_friends(text) from public, anon;
revoke all on function public.discover_season_glimpses(text[]) from public, anon;
grant execute on function public.friends_of_friends() to authenticated;
grant execute on function public.mutual_friends(text) to authenticated;
grant execute on function public.discover_season_glimpses(text[]) to authenticated;

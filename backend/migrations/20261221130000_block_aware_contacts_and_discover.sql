-- Blocked people never surface in contacts or Discover (REQ-166, VISION.md
-- §13 and §23: "Blocked people never appear in search, discover,
-- suggestions or contacts"). search_people already skips blocks in both
-- directions; match_contacts, match_contact_keys and discover_public_circles
-- did not, so a blocked person (or someone who blocked you) still came back
-- from a contacts match, and their public circles still showed in Discover.
-- Same signatures and columns as before; grants are kept by CREATE OR REPLACE.

create or replace function public.match_contacts(p_emails text[], p_phone_hashes text[])
returns setof text
language sql
stable security definer
set search_path to 'public'
as $function$
  select p.id from profiles p
  where user_id() is not null
    and coalesce(p.is_test, false) = false
    and not is_suspended(p.id)
    and not is_blocked(p.id)
    and p.email is not null
    and lower(p.email) in (select lower(e) from unnest(coalesce(p_emails, '{}'::text[])) e)
  union
  select ck.user_id from contact_keys ck
  join profiles cp on cp.id = ck.user_id
  where user_id() is not null
    and coalesce(cp.is_test, false) = false
    and not is_suspended(cp.id)
    and not is_blocked(cp.id)
    and ck.phone_hash is not null
    and ck.phone_hash in (select h from unnest(coalesce(p_phone_hashes, '{}'::text[])) h)
$function$;

create or replace function public.match_contact_keys(p_emails text[], p_phone_hashes text[])
returns table(profile_id text, matched_email text, matched_phone_hash text)
language sql
stable security definer
set search_path to 'public'
as $function$
  select p.id, lower(p.email), null::text
  from profiles p
  where user_id() is not null
    and coalesce(p.is_test, false) = false
    and not is_suspended(p.id)
    and not is_blocked(p.id)
    and p.email is not null
    and lower(p.email) in (select lower(e) from unnest(coalesce(p_emails, '{}'::text[])) e)
  union
  select ck.user_id, null::text, ck.phone_hash
  from contact_keys ck
  join profiles cp on cp.id = ck.user_id
  where user_id() is not null
    and coalesce(cp.is_test, false) = false
    and not is_suspended(cp.id)
    and not is_blocked(cp.id)
    and ck.phone_hash is not null
    and ck.phone_hash in (select h from unnest(coalesce(p_phone_hashes, '{}'::text[])) h)
$function$;

create or replace function public.discover_public_circles(search text default null)
returns table(id uuid, name text, type text, timeframe_kind text, end_date timestamptz,
              collective_unit text, collective_target double precision, description text,
              join_rule text, member_count bigint, created_at timestamptz)
language sql
security definer
set search_path to 'public'
as $function$
  select c.id, c.name, c.type, c.timeframe_kind, c.end_date,
         c.collective_unit, c.collective_target, c.description, c.join_rule,
         (select count(*) from circle_members m where m.circle_id = c.id) as member_count,
         c.created_at
  from circles c
  where c.visibility = 'public'
    and not exists (
      select 1 from circle_members m2
      where m2.circle_id = c.id and m2.user_id = user_id()
    )
    and not exists (
      select 1 from profiles owner
      where owner.id = c.owner_id and coalesce(owner.is_test, false)
    )
    and not is_suspended(c.owner_id)
    and not is_blocked(c.owner_id)
    and (c.end_date is null or c.end_date > now())
    and (
      search is null or btrim(search) = ''
      or c.name ilike '%' || btrim(search) || '%'
      or coalesce(c.description, '') ilike '%' || btrim(search) || '%'
    )
  order by c.created_at desc
  limit 50;
$function$;

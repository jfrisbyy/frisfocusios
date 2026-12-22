-- Contacts matching takes only hashes (REQ-159, VISION.md §13 decision:
-- "emails are hashed before matching, the same as phones"). The phone
-- sends SHA-256 hex of each lower-cased, trimmed email and of each
-- normalized phone number; the server hashes profile emails the same way
-- and compares. No plain email from the address book reaches the server.
-- Same exclusions as match_contact_keys: test accounts, suspended accounts
-- and blocks in either direction never match.

create or replace function public.email_hash(p_email text)
returns text
language sql
immutable
set search_path to 'public', 'pg_catalog'
as $function$
  select case when p_email is null then null
    else encode(sha256(convert_to(lower(btrim(p_email)), 'UTF8')), 'hex') end
$function$;

create or replace function public.match_contact_hashes(p_email_hashes text[], p_phone_hashes text[])
returns table(profile_id text, matched_email_hash text, matched_phone_hash text)
language sql
stable security definer
set search_path to 'public'
as $function$
  select p.id, email_hash(p.email), null::text
  from profiles p
  where user_id() is not null
    and coalesce(p.is_test, false) = false
    and not is_suspended(p.id)
    and not is_blocked(p.id)
    and p.email is not null
    and email_hash(p.email) in (select lower(h) from unnest(coalesce(p_email_hashes, '{}'::text[])) h)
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

revoke all on function public.match_contact_hashes(text[], text[]) from public, anon;
grant execute on function public.match_contact_hashes(text[], text[]) to authenticated;

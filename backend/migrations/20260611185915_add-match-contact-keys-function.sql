-- Like match_contacts, but echoes back WHICH supplied key matched so the
-- client can group its own contacts without ever seeing anyone else's data.
create or replace function match_contact_keys(p_emails text[], p_phone_hashes text[])
returns table(profile_id text, matched_email text, matched_phone_hash text)
language sql
stable
security definer
set search_path = public
as $$
  select p.id, lower(p.email), null::text
  from profiles p
  where user_id() is not null
    and p.email is not null
    and lower(p.email) in (select lower(e) from unnest(coalesce(p_emails, '{}'::text[])) e)
  union
  select ck.user_id, null::text, ck.phone_hash
  from contact_keys ck
  where user_id() is not null
    and ck.phone_hash is not null
    and ck.phone_hash in (select h from unnest(coalesce(p_phone_hashes, '{}'::text[])) h)
$$;
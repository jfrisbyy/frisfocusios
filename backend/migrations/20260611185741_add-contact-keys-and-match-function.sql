create table if not exists contact_keys (
  user_id text primary key default user_id(),
  phone text,
  phone_hash text,
  updated_at timestamptz not null default now()
);

alter table contact_keys enable row level security;

drop policy if exists "Own contact keys" on contact_keys;
create policy "Own contact keys" on contact_keys
  for all using (user_id = user_id()) with check (user_id = user_id());

create index if not exists contact_keys_phone_hash_idx on contact_keys(phone_hash) where phone_hash is not null;

-- Match a batch of contact emails / phone hashes against accounts.
-- SECURITY DEFINER so it can see private contact_keys rows, but it only
-- ever returns profile ids (never phones or emails), and only to a
-- signed-in caller.
create or replace function match_contacts(p_emails text[], p_phone_hashes text[])
returns setof text
language sql
stable
security definer
set search_path = public
as $$
  select p.id from profiles p
  where user_id() is not null
    and p.email is not null
    and lower(p.email) in (select lower(e) from unnest(coalesce(p_emails, '{}'::text[])) e)
  union
  select ck.user_id from contact_keys ck
  where user_id() is not null
    and ck.phone_hash is not null
    and ck.phone_hash in (select h from unnest(coalesce(p_phone_hashes, '{}'::text[])) h)
$$;
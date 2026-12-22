-- Test-only stand-in for the pieces of a Supabase project that the live
-- migrations rely on. Loaded by scripts/verify/sql.sh before
-- backend/migrations so they apply unchanged on a plain Postgres 16.
-- Never applied to a real project.

-- Roles PostgREST switches to.
create role anon nologin noinherit;
create role authenticated nologin noinherit;
create role service_role nologin noinherit bypassrls;
create role authenticator login noinherit;
grant anon, authenticated, service_role to authenticator;

-- Extensions live in their own schema, as on Supabase.
create schema extensions;
create extension pgcrypto with schema extensions;
create extension "uuid-ossp" with schema extensions;
grant usage on schema extensions to anon, authenticated, service_role;
alter database postgres set search_path = "$user", public, extensions;
set search_path = "$user", public, extensions;

-- Default grants on public match a Supabase project (RLS does the gating).
grant usage on schema public to anon, authenticated, service_role;
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on sequences to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;

-- auth: claims come from request.jwt.claims, as PostgREST sets them.
create schema auth;
grant usage on schema auth to anon, authenticated, service_role;
create function auth.jwt() returns jsonb language sql stable as $$
  select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb $$;
create function auth.uid() returns uuid language sql stable as $$
  select nullif(auth.jwt() ->> 'sub', '')::uuid $$;
create function auth.role() returns text language sql stable as $$
  select coalesce(auth.jwt() ->> 'role', current_user) $$;

-- storage: the tables and helpers that bucket policies use.
create schema storage;
grant usage on schema storage to anon, authenticated, service_role;
create table storage.buckets (
  id text primary key, name text not null unique, owner uuid, owner_id text,
  created_at timestamptz default now(), updated_at timestamptz default now(),
  public boolean default false, avif_autodetection boolean default false,
  file_size_limit bigint, allowed_mime_types text[], type text default 'STANDARD',
  versioning_status text default 'DISABLED');
create table storage.objects (
  id uuid primary key default gen_random_uuid(), bucket_id text references storage.buckets(id),
  name text, owner uuid, owner_id text, created_at timestamptz default now(),
  updated_at timestamptz default now(), last_accessed_at timestamptz default now(),
  metadata jsonb, path_tokens text[] generated always as (string_to_array(name, '/')) stored,
  version text, user_metadata jsonb, archived_at timestamptz,
  is_delete_marker boolean default false, is_versioned boolean default false,
  unique (bucket_id, name));
alter table storage.buckets enable row level security;
alter table storage.objects enable row level security;
grant all on storage.buckets, storage.objects to anon, authenticated, service_role;
create function storage.foldername(name text) returns text[] language sql immutable as $$
  select (string_to_array(name, '/'))[1:array_length(string_to_array(name, '/'), 1) - 1] $$;
create function storage.filename(name text) returns text language sql immutable as $$
  select (string_to_array(name, '/'))[array_length(string_to_array(name, '/'), 1)] $$;
create function storage.extension(name text) returns text language sql immutable as $$
  select reverse(split_part(reverse(storage.filename(name)), '.', 1)) $$;

-- vault: secrets readable in clear by the definer functions that need them.
create schema vault;
create table vault.secrets (
  id uuid primary key default gen_random_uuid(), name text unique, description text,
  secret text, key_id uuid, nonce bytea, created_at timestamptz default now(),
  updated_at timestamptz default now());
create view vault.decrypted_secrets as
  select id, name, description, secret, secret as decrypted_secret, key_id, nonce, created_at, updated_at
  from vault.secrets;

-- realtime
create publication supabase_realtime;
-- Realtime authorization: joining a private channel (broadcast/presence)
-- is an RLS check on realtime.messages, with realtime.topic() naming the
-- channel being joined. Same shape as a Supabase project.
create schema realtime;
grant usage on schema realtime to anon, authenticated, service_role;
create table realtime.messages (
  id uuid primary key default gen_random_uuid(), topic text not null, extension text not null,
  payload jsonb, event text, private boolean default false,
  updated_at timestamp not null default now(), inserted_at timestamp not null default now());
alter table realtime.messages enable row level security;
grant select, insert, update on realtime.messages to anon, authenticated, service_role;
create function realtime.topic() returns text language sql stable as $$
  select nullif(current_setting('realtime.topic', true), '')::text $$;

-- Test helper: act as a signed-in user (or anon when sub is null) for the
-- rest of the transaction.
create function public._test_as(sub text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    case when sub is null then '{"role":"anon"}' else json_build_object('sub', sub, 'role', 'authenticated')::text end, true);
  execute format('set local role %I', case when sub is null then 'anon' else 'authenticated' end);
end $$;

-- public.user_id(): the live project had this before its first migration
-- (provided with the Rork Auth setup; a later migration redefines it). Same
-- body as live.
create or replace function public.user_id() returns text language sql stable
  set search_path to 'public', 'pg_catalog' as $function$
  select nullif(current_setting('request.jwt.claims', true)::json->>'sub', '')::text;
$function$;

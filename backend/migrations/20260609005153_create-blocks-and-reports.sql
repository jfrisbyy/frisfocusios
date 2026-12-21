-- Blocks: a one-way record; enforcement treats either direction as blocked.
create table if not exists blocks (
  id uuid primary key default gen_random_uuid(),
  blocker_id text not null references profiles(id),
  blocked_id text not null references profiles(id),
  created_at timestamptz not null default now(),
  unique (blocker_id, blocked_id)
);
alter table blocks enable row level security;

drop policy if exists "Read my blocks" on blocks;
create policy "Read my blocks" on blocks for select using (blocker_id = user_id());
drop policy if exists "Create my blocks" on blocks;
create policy "Create my blocks" on blocks for insert with check (blocker_id = user_id());
drop policy if exists "Remove my blocks" on blocks;
create policy "Remove my blocks" on blocks for delete using (blocker_id = user_id());

-- Reports: written by the reporter, reviewed out of band via service role.
create table if not exists reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id text not null references profiles(id),
  reported_user_id text references profiles(id),
  message_id uuid references direct_messages(id) on delete set null,
  reason text not null,
  details text,
  created_at timestamptz not null default now()
);
alter table reports enable row level security;

drop policy if exists "Create my reports" on reports;
create policy "Create my reports" on reports for insert with check (reporter_id = user_id());
drop policy if exists "Read my reports" on reports;
create policy "Read my reports" on reports for select using (reporter_id = user_id());

-- True when the current user and other_id have blocked each other in
-- either direction. SECURITY DEFINER so it can be used inside policies
-- without recursive RLS on blocks.
create or replace function public.is_blocked(other_id text)
returns boolean
language sql
security definer
set search_path = public
as $$
  select exists (
    select 1 from blocks b
    where (b.blocker_id = user_id() and b.blocked_id = other_id)
       or (b.blocker_id = other_id and b.blocked_id = user_id())
  );
$$;
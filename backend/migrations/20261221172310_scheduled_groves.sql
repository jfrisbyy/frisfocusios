-- Scheduled groves (REQ-113): a grove planned for later is stored on the
-- server so its invitees see it, readable by the host and the invitees only.
-- Invitees live in their own rows (not an id array) so an account deletion
-- takes them with the profile.
create table if not exists public.scheduled_groves (
  id uuid primary key default gen_random_uuid(),
  host_id text not null references public.profiles(id) on delete cascade,
  label text check (label is null or char_length(label) <= 80),
  planned_minutes integer not null default 45 check (planned_minutes between 1 and 600),
  start_at timestamptz not null,
  recurrence text not null default 'once'
    check (recurrence in ('once', 'daily', 'weekdays', 'weekly')),
  -- Calendar weekdays (1 = Sunday … 7 = Saturday) a weekly grove repeats on.
  weekdays smallint[] not null default '{}'
    check (weekdays <@ array[1, 2, 3, 4, 5, 6, 7]::smallint[]),
  created_at timestamptz not null default now()
);
create index if not exists scheduled_groves_host_id_idx on public.scheduled_groves (host_id);

create table if not exists public.scheduled_grove_invitees (
  grove_id uuid not null references public.scheduled_groves(id) on delete cascade,
  user_id text not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (grove_id, user_id)
);
create index if not exists scheduled_grove_invitees_user_id_idx on public.scheduled_grove_invitees (user_id);

alter table public.scheduled_groves enable row level security;
alter table public.scheduled_grove_invitees enable row level security;

-- Host or invitee of a scheduled grove (definer: reads both tables without
-- recursing through their policies).
create or replace function public.can_see_scheduled_grove(p_grove_id uuid)
returns boolean
language sql stable security definer
set search_path to 'public'
as $function$
  select exists (
    select 1 from public.scheduled_groves g where g.id = p_grove_id and g.host_id = public.user_id()
  ) or exists (
    select 1 from public.scheduled_grove_invitees i where i.grove_id = p_grove_id and i.user_id = public.user_id()
  );
$function$;

create or replace function public.hosts_scheduled_grove(p_grove_id uuid)
returns boolean
language sql stable security definer
set search_path to 'public'
as $function$
  select exists (
    select 1 from public.scheduled_groves g where g.id = p_grove_id and g.host_id = public.user_id()
  );
$function$;

revoke execute on function public.can_see_scheduled_grove(uuid) from public;
revoke execute on function public.can_see_scheduled_grove(uuid) from anon;
grant execute on function public.can_see_scheduled_grove(uuid) to authenticated;
revoke execute on function public.hosts_scheduled_grove(uuid) from public;
revoke execute on function public.hosts_scheduled_grove(uuid) from anon;
grant execute on function public.hosts_scheduled_grove(uuid) to authenticated;

drop policy if exists "Host or invitee reads scheduled grove" on public.scheduled_groves;
create policy "Host or invitee reads scheduled grove" on public.scheduled_groves
  for select using (public.can_see_scheduled_grove(id));
drop policy if exists "Host schedules a grove" on public.scheduled_groves;
create policy "Host schedules a grove" on public.scheduled_groves
  for insert with check (host_id = public.user_id());
drop policy if exists "Host edits a scheduled grove" on public.scheduled_groves;
create policy "Host edits a scheduled grove" on public.scheduled_groves
  for update using (host_id = public.user_id()) with check (host_id = public.user_id());
drop policy if exists "Host cancels a scheduled grove" on public.scheduled_groves;
create policy "Host cancels a scheduled grove" on public.scheduled_groves
  for delete using (host_id = public.user_id());

drop policy if exists "Host or invitee reads invitees" on public.scheduled_grove_invitees;
create policy "Host or invitee reads invitees" on public.scheduled_grove_invitees
  for select using (public.can_see_scheduled_grove(grove_id));
-- Only the host invites, and only their friends.
drop policy if exists "Host invites a friend" on public.scheduled_grove_invitees;
create policy "Host invites a friend" on public.scheduled_grove_invitees
  for insert with check (public.hosts_scheduled_grove(grove_id) and public.are_friends(user_id));
-- The host removes an invitee; an invitee can step out.
drop policy if exists "Host removes or invitee leaves" on public.scheduled_grove_invitees;
create policy "Host removes or invitee leaves" on public.scheduled_grove_invitees
  for delete using (public.hosts_scheduled_grove(grove_id) or user_id = public.user_id());

revoke all on public.scheduled_groves from anon;
revoke all on public.scheduled_grove_invitees from anon;
grant select, insert, update, delete on public.scheduled_groves to authenticated;
grant select, insert, delete on public.scheduled_grove_invitees to authenticated;
grant all on public.scheduled_groves to service_role;
grant all on public.scheduled_grove_invitees to service_role;

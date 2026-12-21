-- Circle events: multi-member gatherings inside a circle, with per-member
-- RSVPs and timestamped check-ins. Everything is scoped by circle
-- membership via the existing is_circle_member() helper.

create table if not exists public.circle_events (
  id uuid primary key,
  circle_id uuid not null references public.circles(id) on delete cascade,
  series_id uuid not null,
  creator_id text not null,
  title text not null,
  details text,
  location text,
  start_at timestamptz not null,
  end_at timestamptz,
  linked_circle_task_id uuid,
  repeat_frequency text not null default 'none',
  repeat_weekdays integer[] not null default '{}',
  repeat_end_date timestamptz,
  repeat_end_count integer,
  reminder_minutes integer not null default 30,
  created_at timestamptz not null default now()
);

create index if not exists idx_circle_events_circle on public.circle_events (circle_id);

alter table public.circle_events enable row level security;

drop policy if exists "Members read events" on public.circle_events;
create policy "Members read events" on public.circle_events
  for select using (is_circle_member(circle_id));

drop policy if exists "Members create events" on public.circle_events;
create policy "Members create events" on public.circle_events
  for insert with check ((creator_id = user_id()) and is_circle_member(circle_id));

drop policy if exists "Creator or owner/admin update events" on public.circle_events;
create policy "Creator or owner/admin update events" on public.circle_events
  for update using ((creator_id = user_id()) or (my_circle_role(circle_id) = any (array['owner'::text, 'admin'::text])))
  with check ((creator_id = user_id()) or (my_circle_role(circle_id) = any (array['owner'::text, 'admin'::text])));

drop policy if exists "Creator or owner/admin delete events" on public.circle_events;
create policy "Creator or owner/admin delete events" on public.circle_events
  for delete using ((creator_id = user_id()) or (my_circle_role(circle_id) = any (array['owner'::text, 'admin'::text])));

create table if not exists public.circle_event_rsvps (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.circle_events(id) on delete cascade,
  user_id text not null,
  status text not null,
  updated_at timestamptz not null default now(),
  unique (event_id, user_id)
);

create index if not exists idx_circle_event_rsvps_event on public.circle_event_rsvps (event_id);

alter table public.circle_event_rsvps enable row level security;

drop policy if exists "Members read rsvps" on public.circle_event_rsvps;
create policy "Members read rsvps" on public.circle_event_rsvps
  for select using (exists (
    select 1 from public.circle_events e
    where e.id = circle_event_rsvps.event_id and is_circle_member(e.circle_id)
  ));

drop policy if exists "Set own rsvp" on public.circle_event_rsvps;
create policy "Set own rsvp" on public.circle_event_rsvps
  for insert with check ((user_id = user_id()) and exists (
    select 1 from public.circle_events e
    where e.id = circle_event_rsvps.event_id and is_circle_member(e.circle_id)
  ));

drop policy if exists "Update own rsvp" on public.circle_event_rsvps;
create policy "Update own rsvp" on public.circle_event_rsvps
  for update using (user_id = user_id()) with check (user_id = user_id());

drop policy if exists "Remove own rsvp" on public.circle_event_rsvps;
create policy "Remove own rsvp" on public.circle_event_rsvps
  for delete using (user_id = user_id());

create table if not exists public.circle_event_checkins (
  id uuid primary key,
  event_id uuid not null references public.circle_events(id) on delete cascade,
  user_id text not null,
  at timestamptz not null default now()
);

create index if not exists idx_circle_event_checkins_event on public.circle_event_checkins (event_id);

alter table public.circle_event_checkins enable row level security;

drop policy if exists "Members read checkins" on public.circle_event_checkins;
create policy "Members read checkins" on public.circle_event_checkins
  for select using (exists (
    select 1 from public.circle_events e
    where e.id = circle_event_checkins.event_id and is_circle_member(e.circle_id)
  ));

drop policy if exists "Record own checkin" on public.circle_event_checkins;
create policy "Record own checkin" on public.circle_event_checkins
  for insert with check ((user_id = user_id()) and exists (
    select 1 from public.circle_events e
    where e.id = circle_event_checkins.event_id and is_circle_member(e.circle_id)
  ));

drop policy if exists "Remove own checkin" on public.circle_event_checkins;
create policy "Remove own checkin" on public.circle_event_checkins
  for delete using (user_id = user_id());

-- Realtime delivery for the three event tables (ignore if already added
-- or if the publication doesn't exist in this environment).
do $$ begin
  alter publication supabase_realtime add table public.circle_events;
exception when others then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.circle_event_rsvps;
exception when others then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.circle_event_checkins;
exception when others then null; end $$;
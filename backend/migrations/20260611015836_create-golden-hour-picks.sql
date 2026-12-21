create table if not exists golden_hour_picks (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references circles(id) on delete cascade,
  day date not null,
  picker_id text not null,
  fire_minute integer not null,
  created_at timestamptz not null default now(),
  unique (circle_id, day)
);

create index if not exists golden_hour_picks_circle_day_idx on golden_hour_picks (circle_id, day);

alter table golden_hour_picks enable row level security;

create policy "Members read golden hour picks" on golden_hour_picks
  for select using (is_circle_member(circle_id));

create policy "Picker inserts own pick" on golden_hour_picks
  for insert with check ((picker_id = user_id()) and is_circle_member(circle_id));

create policy "Picker updates own pick" on golden_hour_picks
  for update using (picker_id = user_id())
  with check (picker_id = user_id());
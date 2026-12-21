create table if not exists golden_hour_settings (
  circle_id uuid primary key references circles(id) on delete cascade,
  enabled boolean not null default false,
  mode text not null default 'fixed',
  fire_minute integer not null default 1200,
  time_zone text not null default 'UTC',
  updated_by text,
  updated_at timestamptz not null default now()
);

alter table golden_hour_settings enable row level security;

create policy "Members read golden hour settings" on golden_hour_settings
  for select using (is_circle_member(circle_id));

create policy "Owner/admin insert golden hour settings" on golden_hour_settings
  for insert with check (my_circle_role(circle_id) = any (array['owner'::text, 'admin'::text]));

create policy "Owner/admin update golden hour settings" on golden_hour_settings
  for update using (my_circle_role(circle_id) = any (array['owner'::text, 'admin'::text]))
  with check (my_circle_role(circle_id) = any (array['owner'::text, 'admin'::text]));

create policy "Owner/admin delete golden hour settings" on golden_hour_settings
  for delete using (my_circle_role(circle_id) = any (array['owner'::text, 'admin'::text]));
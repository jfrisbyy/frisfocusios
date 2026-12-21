create table if not exists public.walkthrough_progress (
  user_id text primary key,
  seen_lessons text[] not null default '{}',
  tour_completed boolean not null default false,
  updated_at timestamptz not null default now()
);

alter table public.walkthrough_progress enable row level security;

create policy "Own walkthrough progress" on public.walkthrough_progress
  for all
  using (user_id = public.user_id())
  with check (user_id = public.user_id());
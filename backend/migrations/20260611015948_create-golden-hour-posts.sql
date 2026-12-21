create table if not exists golden_hour_posts (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references circles(id) on delete cascade,
  day date not null,
  user_id text not null,
  media_path text,
  media_kind text not null default 'photo',
  media_duration double precision,
  fired_at timestamptz not null,
  posted_at timestamptz not null default now(),
  seconds_to_spare integer,
  unique (circle_id, day, user_id)
);

create index if not exists golden_hour_posts_circle_day_idx on golden_hour_posts (circle_id, day);
create index if not exists golden_hour_posts_user_idx on golden_hour_posts (user_id, day);

alter table golden_hour_posts enable row level security;

create policy "Members read golden hour posts" on golden_hour_posts
  for select using (is_circle_member(circle_id));

create policy "Post my own golden hour capture" on golden_hour_posts
  for insert with check ((user_id = user_id()) and is_circle_member(circle_id));
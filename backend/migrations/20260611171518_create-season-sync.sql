create table if not exists season_sync (
  user_id text not null default user_id(),
  slice_key text not null,
  payload text not null,
  updated_at timestamptz not null default now(),
  primary key (user_id, slice_key)
);

alter table season_sync enable row level security;

drop policy if exists season_sync_own on season_sync;
create policy season_sync_own on season_sync
  for all
  using (user_id = user_id())
  with check (user_id = user_id());
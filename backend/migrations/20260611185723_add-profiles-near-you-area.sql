alter table profiles add column if not exists area_key text;
alter table profiles add column if not exists area_name text;
create index if not exists profiles_area_key_idx on profiles(area_key) where area_key is not null;
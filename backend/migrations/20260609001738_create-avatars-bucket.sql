-- Public bucket for user-chosen profile photos. Public so AsyncImage can load
-- the stored avatar_url directly, just like a Google/Apple photo URL.
insert into storage.buckets (id, name, public)
values ('avatars', 'avatars', true)
on conflict (id) do nothing;

drop policy if exists "Avatars are publicly readable" on storage.objects;
create policy "Avatars are publicly readable"
  on storage.objects for select
  using (bucket_id = 'avatars');

-- A user may only write inside their own {userId}/ folder.
drop policy if exists "Users upload own avatar" on storage.objects;
create policy "Users upload own avatar"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' AND (storage.foldername(name))[1] = user_id());

drop policy if exists "Users update own avatar" on storage.objects;
create policy "Users update own avatar"
  on storage.objects for update to authenticated
  using (bucket_id = 'avatars' AND (storage.foldername(name))[1] = user_id())
  with check (bucket_id = 'avatars' AND (storage.foldername(name))[1] = user_id());

drop policy if exists "Users delete own avatar" on storage.objects;
create policy "Users delete own avatar"
  on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' AND (storage.foldername(name))[1] = user_id());
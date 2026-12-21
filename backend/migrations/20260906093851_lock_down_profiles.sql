drop policy if exists "Anyone can read profiles" on public.profiles;

create policy "Signed-in members read profiles"
  on public.profiles
  for select
  using (public.user_id() is not null);

revoke select on public.profiles from anon;
revoke select on public.profiles from authenticated;

grant select (
  id,
  name,
  username,
  avatar_url,
  header_url,
  bio,
  area_key,
  area_name,
  created_at,
  updated_at
) on public.profiles to authenticated;
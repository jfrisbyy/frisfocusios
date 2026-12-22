-- Only owners and admins change Golden Hour (REQ-200, VISION §17): a plain
-- member reads the settings but every write they try is refused; an admin
-- and the owner can change them.
insert into public.profiles (id, name) values
  ('gh-own', 'Owner'), ('gh-adm', 'Admin'), ('gh-mem', 'Member'), ('gh-out', 'Outsider');
insert into public.circles (id, owner_id, name) values
  ('b0000000-0000-0000-0000-000000000001', 'gh-own', 'Configured'),
  ('b0000000-0000-0000-0000-000000000002', 'gh-own', 'Unconfigured');
insert into public.circle_members (circle_id, user_id, role) values
  ('b0000000-0000-0000-0000-000000000001', 'gh-own', 'owner'),
  ('b0000000-0000-0000-0000-000000000001', 'gh-adm', 'admin'),
  ('b0000000-0000-0000-0000-000000000001', 'gh-mem', 'member'),
  ('b0000000-0000-0000-0000-000000000002', 'gh-own', 'owner'),
  ('b0000000-0000-0000-0000-000000000002', 'gh-mem', 'member')
  on conflict do nothing;
insert into public.golden_hour_settings (circle_id, enabled, mode, fire_minute, time_zone) values
  ('b0000000-0000-0000-0000-000000000001', true, 'surprise', 1200, 'America/Chicago');

do $$
declare
  c1 constant uuid := 'b0000000-0000-0000-0000-000000000001';
  c2 constant uuid := 'b0000000-0000-0000-0000-000000000002';
  n int;
begin
  -- A member can read the summary...
  perform public._test_as('gh-mem');
  assert (select mode from public.golden_hour_settings where circle_id = c1) = 'surprise',
    'member cannot read the Golden Hour settings';
  -- ...but every way of writing is refused.
  update public.golden_hour_settings set mode = 'fixed', fire_minute = 600 where circle_id = c1;
  get diagnostics n = row_count; assert n = 0, 'member changed Golden Hour settings';
  delete from public.golden_hour_settings where circle_id = c1;
  get diagnostics n = row_count; assert n = 0, 'member deleted Golden Hour settings';
  begin
    insert into public.golden_hour_settings (circle_id, enabled, mode, fire_minute, time_zone)
      values (c2, true, 'fixed', 600, 'UTC');
    assert false, 'member turned on Golden Hour for a circle';
  exception when insufficient_privilege then null;
  end;
  begin
    -- The app's write path is an upsert on circle_id.
    insert into public.golden_hour_settings (circle_id, enabled, mode, fire_minute, time_zone)
      values (c1, false, 'fixed', 600, 'UTC')
      on conflict (circle_id) do update set enabled = excluded.enabled, mode = excluded.mode;
    assert false, 'member overwrote Golden Hour settings via upsert';
  exception when insufficient_privilege then null;
  end;

  -- An outsider can neither read nor write.
  perform public._test_as('gh-out');
  assert (select count(*) from public.golden_hour_settings) = 0, 'outsider read Golden Hour settings';
  update public.golden_hour_settings set enabled = false where circle_id = c1;
  get diagnostics n = row_count; assert n = 0, 'outsider changed Golden Hour settings';
  reset role;
  assert (select enabled from public.golden_hour_settings where circle_id = c1) = true
     and (select mode from public.golden_hour_settings where circle_id = c1) = 'surprise'
     and (select fire_minute from public.golden_hour_settings where circle_id = c1) = 1200,
    'a refused write changed the settings';
  assert (select count(*) from public.golden_hour_settings where circle_id = c2) = 0, 'a refused insert landed';

  -- An admin and the owner can change them.
  perform public._test_as('gh-adm');
  update public.golden_hour_settings set mode = 'fixed', fire_minute = 1260 where circle_id = c1;
  get diagnostics n = row_count; assert n = 1, 'admin could not change Golden Hour settings';
  perform public._test_as('gh-own');
  insert into public.golden_hour_settings (circle_id, enabled, mode, fire_minute, time_zone)
    values (c2, true, 'turns', 0, 'UTC');
  update public.golden_hour_settings set enabled = false where circle_id = c1;
  get diagnostics n = row_count; assert n = 1, 'owner could not change Golden Hour settings';
  reset role;
  assert (select enabled from public.golden_hour_settings where circle_id = c1) = false
     and (select mode from public.golden_hour_settings where circle_id = c1) = 'fixed'
     and (select fire_minute from public.golden_hour_settings where circle_id = c1) = 1260,
    'owner/admin edits did not land';
  assert (select mode from public.golden_hour_settings where circle_id = c2) = 'turns', 'owner insert did not land';
end $$;

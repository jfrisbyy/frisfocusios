-- The Golden Hour schema is versioned in backend/migrations (REQ-198):
-- on a fresh database the three tables exist with their columns, RLS is on,
-- and each has the policies the app relies on.
do $$
declare
  t text;
  need record;
begin
  foreach t in array array['golden_hour_settings', 'golden_hour_picks', 'golden_hour_posts'] loop
    assert to_regclass('public.' || t) is not null, format('%s is missing', t);
    assert (select relrowsecurity from pg_class where oid = ('public.' || t)::regclass), format('RLS off on %s', t);
  end loop;

  -- Columns the app reads and writes (GoldenHourService.swift).
  for need in select * from (values
      ('golden_hour_settings', array['circle_id','enabled','mode','fire_minute','time_zone','updated_by','updated_at']),
      ('golden_hour_picks', array['id','circle_id','day','picker_id','fire_minute','created_at']),
      ('golden_hour_posts', array['id','circle_id','day','user_id','media_path','media_kind','media_duration','fired_at','posted_at','seconds_to_spare'])) v(tbl, cols)
  loop
    assert (select count(*) from information_schema.columns c
             where c.table_schema = 'public' and c.table_name = need.tbl and c.column_name = any(need.cols))
           = cardinality(need.cols),
      format('%s is missing columns: %s', need.tbl,
        (select array_agg(x) from unnest(need.cols) x where not exists (
           select 1 from information_schema.columns c
           where c.table_schema = 'public' and c.table_name = need.tbl and c.column_name = x)));
  end loop;

  -- Policies per command.
  for need in select * from (values
      ('golden_hour_settings', array['SELECT','INSERT','UPDATE','DELETE']),
      ('golden_hour_picks', array['SELECT','INSERT','UPDATE']),
      ('golden_hour_posts', array['SELECT','INSERT'])) v(tbl, cols)
  loop
    assert (select count(distinct cmd) from pg_policies p
             where p.schemaname = 'public' and p.tablename = need.tbl and p.cmd = any(need.cols)
               and p.permissive = 'PERMISSIVE')
           = cardinality(need.cols),
      format('%s lacks policies: has %s', need.tbl,
        (select array_agg(distinct cmd) from pg_policies p where p.schemaname = 'public' and p.tablename = need.tbl));
  end loop;

  -- One pick and one post per circle per day (per user).
  assert exists (select 1 from pg_constraint where conrelid = 'public.golden_hour_picks'::regclass and contype = 'u'),
    'golden_hour_picks has no (circle_id, day) unique';
  assert exists (select 1 from pg_constraint where conrelid = 'public.golden_hour_posts'::regclass and contype = 'u'),
    'golden_hour_posts has no (circle_id, day, user_id) unique';
  -- The private bucket exists.
  assert exists (select 1 from storage.buckets where id = 'golden-hour' and not public), 'golden-hour bucket missing or public';
end $$;

-- The policies really apply: a non-member reads nothing and cannot write settings.
insert into public.profiles (id, name) values ('gh-owner', 'O'), ('gh-out', 'X');
insert into public.circles (id, owner_id, name) values ('11111111-1111-1111-1111-111111111111', 'gh-owner', 'C');
insert into public.circle_members (circle_id, user_id, role)
  values ('11111111-1111-1111-1111-111111111111', 'gh-owner', 'owner') on conflict do nothing;
insert into public.golden_hour_settings (circle_id, enabled, mode, fire_minute, time_zone)
  values ('11111111-1111-1111-1111-111111111111', true, 'fixed', 1200, 'UTC');
do $$
begin
  perform public._test_as('gh-out');
  assert (select count(*) from public.golden_hour_settings) = 0, 'non-member reads settings';
  begin
    insert into public.golden_hour_settings (circle_id) values ('11111111-1111-1111-1111-111111111111');
    assert false, 'non-member wrote settings';
  exception when insufficient_privilege then null;
  end;
  reset role;
  perform public._test_as('gh-owner');
  assert (select count(*) from public.golden_hour_settings) = 1, 'owner cannot read settings';
  reset role;
end $$;

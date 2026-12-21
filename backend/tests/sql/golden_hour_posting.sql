-- Late, backdated or oversized Golden Hour posts are refused by the
-- database; a post inside the 5-minute window succeeds (REQ-201).
-- The fire instant comes from the circle's settings / pick, computed by the
-- server; every fire time here is set relative to now().
insert into public.profiles (id, name) values ('gp-a', 'A'), ('gp-b', 'B'), ('gp-out', 'Out');
insert into public.circles (id, owner_id, name) values
  ('a0000000-0000-0000-0000-000000000001', 'gp-a', 'live fixed'),
  ('a0000000-0000-0000-0000-000000000002', 'gp-a', 'late fixed'),
  ('a0000000-0000-0000-0000-000000000003', 'gp-a', 'turns, picked'),
  ('a0000000-0000-0000-0000-000000000004', 'gp-a', 'disabled'),
  ('a0000000-0000-0000-0000-000000000005', 'gp-a', 'not yet');
insert into public.circle_members (circle_id, user_id, role)
  select c, u, case when u = 'gp-a' then 'owner' else 'member' end
  from unnest(array['a0000000-0000-0000-0000-000000000001','a0000000-0000-0000-0000-000000000002',
                    'a0000000-0000-0000-0000-000000000003','a0000000-0000-0000-0000-000000000004',
                    'a0000000-0000-0000-0000-000000000005']::uuid[]) c,
       unnest(array['gp-a','gp-b']) u
  on conflict do nothing;

-- Fire instants (UTC): live = now - 2 min, late = now - 10 min, picked = now - 1 min, not yet = now + 3 min.
create temp table gp_t as select
  now() - interval '2 minutes' as live,
  now() - interval '10 minutes' as late,
  now() - interval '1 minute' as picked,
  now() + interval '3 minutes' as notyet;
grant select on gp_t to authenticated;
create function pg_temp.gp_day(t timestamptz) returns date language sql as $$ select (t at time zone 'UTC')::date $$;
create function pg_temp.gp_min(t timestamptz) returns int language sql as $$
  select (extract(hour from t at time zone 'UTC') * 60 + extract(minute from t at time zone 'UTC'))::int $$;
-- The server works on whole minutes; snap the expected instants the same way.
create function pg_temp.gp_fire(t timestamptz) returns timestamptz language sql as $$
  select (pg_temp.gp_day(t)::timestamp + make_interval(mins => pg_temp.gp_min(t))) at time zone 'UTC' $$;

insert into public.golden_hour_settings (circle_id, enabled, mode, fire_minute, time_zone)
select 'a0000000-0000-0000-0000-000000000001'::uuid, true, 'fixed', pg_temp.gp_min(live), 'UTC' from gp_t union all
select 'a0000000-0000-0000-0000-000000000002'::uuid, true, 'fixed', pg_temp.gp_min(late), 'UTC' from gp_t union all
select 'a0000000-0000-0000-0000-000000000003'::uuid, true, 'turns', 0, 'UTC' from gp_t union all
select 'a0000000-0000-0000-0000-000000000004'::uuid, false, 'fixed', pg_temp.gp_min(live), 'UTC' from gp_t union all
select 'a0000000-0000-0000-0000-000000000005'::uuid, true, 'fixed', pg_temp.gp_min(notyet), 'UTC' from gp_t;
insert into public.golden_hour_picks (circle_id, day, picker_id, fire_minute)
select 'a0000000-0000-0000-0000-000000000003'::uuid, pg_temp.gp_day(picked), 'gp-a', pg_temp.gp_min(picked) from gp_t;

-- Surprise minute matches the device's FNV-1a value (vectors computed from
-- GoldenHourSchedule.surpriseMinute's algorithm).
do $$
begin
  assert public.golden_hour_surprise_minute('11111111-1111-1111-1111-111111111111', '2026-12-21') = 542, 'surprise minute #1 differs from the app';
  assert public.golden_hour_surprise_minute('2d1f0c8e-5b6a-4c3d-9e7f-0123456789ab', '2027-01-05') = 1077, 'surprise minute #2 differs from the app';
end $$;

-- Helper: upload an object as the current user, returning its path.
create function pg_temp.gp_upload(circle uuid, d date, who text, size bigint) returns text language plpgsql as $$
declare p text := circle::text || '/' || to_char(d, 'YYYY-MM-DD') || '/' || who || '-' || gen_random_uuid() || '.jpg';
begin
  insert into storage.objects (bucket_id, name, owner_id, metadata)
    values ('golden-hour', p, who, jsonb_build_object('size', size, 'mimetype', 'image/jpeg'));
  return p;
end $$;

do $$
declare
  t record;
  p text;
  r public.golden_hour_posts;
  c1 uuid := 'a0000000-0000-0000-0000-000000000001';
  c2 uuid := 'a0000000-0000-0000-0000-000000000002';
  c3 uuid := 'a0000000-0000-0000-0000-000000000003';
  c4 uuid := 'a0000000-0000-0000-0000-000000000004';
  c5 uuid := 'a0000000-0000-0000-0000-000000000005';
  limit_bytes bigint := 200 * 1024 * 1024;
begin
  select * into t from gp_t;
  perform public._test_as('gp-b');

  -- Late: fire was 10 minutes ago.
  p := pg_temp.gp_upload(c2, pg_temp.gp_day(t.late), 'gp-b', 1000);
  begin
    insert into public.golden_hour_posts (circle_id, day, user_id, media_path, fired_at)
      values (c2, pg_temp.gp_day(t.late), 'gp-b', p, pg_temp.gp_fire(t.late));
    assert false, 'late post accepted';
  exception when insufficient_privilege then null;
  end;
  -- Late, but the client claims the moment fired a minute ago.
  begin
    insert into public.golden_hour_posts (circle_id, day, user_id, media_path, fired_at)
      values (c2, pg_temp.gp_day(t.late), 'gp-b', p, now() - interval '1 minute');
    assert false, 'late post with a fresh client fired_at accepted';
  exception when insufficient_privilege then null;
  end;
  -- Too early: the moment has not fired yet.
  p := pg_temp.gp_upload(c5, pg_temp.gp_day(t.notyet), 'gp-b', 1000);
  begin
    insert into public.golden_hour_posts (circle_id, day, user_id, media_path, fired_at)
      values (c5, pg_temp.gp_day(t.notyet), 'gp-b', p, pg_temp.gp_fire(t.notyet));
    assert false, 'post before the fire time accepted';
  exception when insufficient_privilege then null;
  end;
  -- Golden Hour off for the circle.
  p := pg_temp.gp_upload(c4, pg_temp.gp_day(t.live), 'gp-b', 1000);
  begin
    insert into public.golden_hour_posts (circle_id, day, user_id, media_path, fired_at)
      values (c4, pg_temp.gp_day(t.live), 'gp-b', p, pg_temp.gp_fire(t.live));
    assert false, 'post in a circle with Golden Hour off accepted';
  exception when insufficient_privilege then null;
  end;

  -- Inside the window, but a client-supplied fired_at in the past (backdated an hour).
  p := pg_temp.gp_upload(c1, pg_temp.gp_day(t.live), 'gp-b', 1000);
  begin
    insert into public.golden_hour_posts (circle_id, day, user_id, media_path, fired_at)
      values (c1, pg_temp.gp_day(t.live), 'gp-b', p, pg_temp.gp_fire(t.live) - interval '1 hour');
    assert false, 'backdated fired_at accepted';
  exception when insufficient_privilege then null;
  end;
  -- ... or forward-dated (would keep media past the sweep).
  begin
    insert into public.golden_hour_posts (circle_id, day, user_id, media_path, fired_at)
      values (c1, pg_temp.gp_day(t.live), 'gp-b', p, pg_temp.gp_fire(t.live) + interval '1 hour');
    assert false, 'forward-dated fired_at accepted';
  exception when insufficient_privilege then null;
  end;

  -- Oversized media (one byte over the 200 MB bucket limit).
  p := pg_temp.gp_upload(c1, pg_temp.gp_day(t.live), 'gp-b', limit_bytes + 1);
  begin
    insert into public.golden_hour_posts (circle_id, day, user_id, media_path, fired_at)
      values (c1, pg_temp.gp_day(t.live), 'gp-b', p, pg_temp.gp_fire(t.live));
    assert false, 'oversized media accepted';
  exception when insufficient_privilege then null;
  end;
  -- Media that is not in the bucket.
  begin
    insert into public.golden_hour_posts (circle_id, day, user_id, media_path, fired_at)
      values (c1, pg_temp.gp_day(t.live), 'gp-b',
              c1::text || '/' || to_char(pg_temp.gp_day(t.live), 'YYYY-MM-DD') || '/gp-b-nothing.jpg', pg_temp.gp_fire(t.live));
    assert false, 'post with missing media accepted';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- Someone else's upload cannot be claimed.
  perform public._test_as('gp-a');
  p := pg_temp.gp_upload(c1, pg_temp.gp_day(t.live), 'gp-a', 1000);
  reset role;
  perform public._test_as('gp-b');
  begin
    insert into public.golden_hour_posts (circle_id, day, user_id, media_path, fired_at)
      values (c1, pg_temp.gp_day(t.live), 'gp-b', p, pg_temp.gp_fire(t.live));
    assert false, 'post claiming another member''s media accepted';
  exception when insufficient_privilege then null;
  end;

  -- Inside the window with media at the limit: accepted, server times stored.
  p := pg_temp.gp_upload(c1, pg_temp.gp_day(t.live), 'gp-b', limit_bytes);
  insert into public.golden_hour_posts (circle_id, day, user_id, media_path, fired_at, posted_at, seconds_to_spare)
    values (c1, pg_temp.gp_day(t.live), 'gp-b', p, pg_temp.gp_fire(t.live), now() - interval '1 day', 9999)
    returning * into r;
  assert r.fired_at = pg_temp.gp_fire(t.live), format('stored fired_at %s, want %s', r.fired_at, pg_temp.gp_fire(t.live));
  assert r.posted_at = now(), 'posted_at was taken from the client';
  assert r.seconds_to_spare between 0 and 300, format('seconds_to_spare %s was taken from the client', r.seconds_to_spare);

  -- Turns mode: the window comes from today's pick.
  p := pg_temp.gp_upload(c3, pg_temp.gp_day(t.picked), 'gp-b', 1000);
  insert into public.golden_hour_posts (circle_id, day, user_id, media_path, fired_at)
    values (c3, pg_temp.gp_day(t.picked), 'gp-b', p, pg_temp.gp_fire(t.picked))
    returning * into r;
  assert r.fired_at = pg_temp.gp_fire(t.picked), 'turns-mode fire time not taken from the pick';
  reset role;

  -- A non-member is still refused, even inside the window.
  perform public._test_as('gp-out');
  begin
    insert into public.golden_hour_posts (circle_id, day, user_id, media_path, fired_at)
      values (c1, pg_temp.gp_day(t.live), 'gp-out', null, pg_temp.gp_fire(t.live));
    assert false, 'non-member post accepted';
  exception when insufficient_privilege then null;
  end;
  reset role;

  assert (select count(*) from public.golden_hour_posts where user_id = 'gp-b') = 2, 'refused posts were written';
end $$;

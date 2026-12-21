-- Golden Hour posts and their bucket objects are members-only and
-- block-aware (REQ-327; VISION.md §15: in a shared circle both people stay
-- members but stop seeing each other's posts).
-- gv-p posts. gv-m is a plain member, gv-x blocked gv-p, gv-p blocked gv-y,
-- gv-n is not in the circle. Everyone in the circle has posted, so the
-- post-to-see rule is satisfied for them.
insert into public.profiles (id, name) values
  ('gv-p', 'Poster'), ('gv-m', 'Member'), ('gv-x', 'Blocker'), ('gv-y', 'Blocked'), ('gv-n', 'Outsider');
insert into public.circles (id, owner_id, name) values ('b0000000-0000-0000-0000-000000000001', 'gv-p', 'GH');
insert into public.circle_members (circle_id, user_id, role)
  select 'b0000000-0000-0000-0000-000000000001', u, case when u = 'gv-p' then 'owner' else 'member' end
  from unnest(array['gv-p','gv-m','gv-x','gv-y']) u
  on conflict do nothing;
insert into public.blocks (blocker_id, blocked_id) values ('gv-x', 'gv-p'), ('gv-p', 'gv-y');

-- Fixed moment that fired two minutes ago (UTC).
create temp table gv_t as select now() - interval '2 minutes' as fire;
create function pg_temp.gv_day() returns date language sql as $$ select (fire at time zone 'UTC')::date from gv_t $$;
insert into public.golden_hour_settings (circle_id, enabled, mode, fire_minute, time_zone)
  select 'b0000000-0000-0000-0000-000000000001'::uuid, true, 'fixed',
         (extract(hour from fire at time zone 'UTC') * 60 + extract(minute from fire at time zone 'UTC'))::int, 'UTC'
  from gv_t;

create temp table gv_paths as
  select u as user_id,
         'b0000000-0000-0000-0000-000000000001/' || to_char(pg_temp.gv_day(), 'YYYY-MM-DD') || '/' || u || '-'
           || gen_random_uuid() || '.jpg' as name
  from unnest(array['gv-p','gv-m','gv-x','gv-y']) u;
insert into storage.objects (bucket_id, name, owner_id, metadata)
  select 'golden-hour', name, user_id, '{"size": 1000, "mimetype": "image/jpeg"}' from gv_paths;
insert into public.golden_hour_posts (circle_id, day, user_id, media_path, fired_at)
  select 'b0000000-0000-0000-0000-000000000001', pg_temp.gv_day(), user_id, name, null from gv_paths;
grant select on gv_paths to authenticated, anon;

do $$
declare
  p_name text := (select name from gv_paths where user_id = 'gv-p');
  who text;
begin
  assert (select count(*) from public.golden_hour_posts) = 4, 'setup: posts missing';

  -- The plain member sees the poster's row and media.
  perform public._test_as('gv-m');
  assert exists (select 1 from public.golden_hour_posts where user_id = 'gv-p'), 'member cannot see the post';
  assert exists (select 1 from storage.objects where bucket_id = 'golden-hour' and name = p_name), 'member cannot see the media';
  reset role;

  -- Blocked in either direction, or outside the circle: neither row nor media.
  foreach who in array array['gv-x', 'gv-y', 'gv-n'] loop
    perform public._test_as(who);
    assert not exists (select 1 from public.golden_hour_posts where user_id = 'gv-p'),
      format('%s sees the poster''s row', who);
    assert not exists (select 1 from storage.objects where bucket_id = 'golden-hour' and name = p_name),
      format('%s sees the poster''s media', who);
    reset role;
  end loop;

  -- ... and the poster, symmetrically, does not see theirs.
  perform public._test_as('gv-p');
  assert (select array_agg(user_id order by user_id) from public.golden_hour_posts) = array['gv-m','gv-p'],
    format('poster sees rows of %s', (select array_agg(user_id order by user_id) from public.golden_hour_posts));
  assert (select count(*) from storage.objects where bucket_id = 'golden-hour') = 2,
    'poster sees media of people in a block with them';
  reset role;

  -- The outsider sees nothing at all; anon sees nothing.
  perform public._test_as('gv-n');
  assert (select count(*) from public.golden_hour_posts) = 0, 'non-member sees posts';
  assert (select count(*) from storage.objects where bucket_id = 'golden-hour') = 0, 'non-member sees media';
  reset role;
  perform public._test_as(null);
  assert (select count(*) from public.golden_hour_posts) = 0, 'anon sees posts';
  assert (select count(*) from storage.objects where bucket_id = 'golden-hour') = 0, 'anon sees media';
  reset role;
end $$;

-- Blocking inside a shared circle (REQ-191, VISION §15 Decision): when two
-- members block each other, neither reads the other's clips, Golden Hour
-- captures (presence) or progress (check-offs, contributions) in the circle,
-- and both stay members. A third member still sees everyone.
insert into public.profiles (id, name) values ('a', 'A'), ('b', 'B'), ('c', 'C');
insert into public.circles (id, owner_id, name, type, timeframe_kind, collective_unit, collective_target) values
  ('00000000-0000-0000-0000-0000000000b1', 'a', 'Both', 'hybrid', 'ongoing', 'pages', 100);
insert into public.circle_members (circle_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000b1', 'a', 'owner'),
  ('00000000-0000-0000-0000-0000000000b1', 'b', 'member'),
  ('00000000-0000-0000-0000-0000000000b1', 'c', 'member');
insert into public.circle_tasks (id, circle_id, title) values
  ('00000000-0000-0000-0000-0000000000a7', '00000000-0000-0000-0000-0000000000b1', 'Write');
insert into public.circle_task_completions (circle_id, task_id, user_id)
  select '00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a7', u from unnest(array['a', 'b', 'c']) u;
insert into public.circle_contributions (circle_id, user_id, amount)
  select '00000000-0000-0000-0000-0000000000b1', u, 1 from unnest(array['a', 'b', 'c']) u;
insert into public.story_posts (author_id, circle_id, caption)
  select u, '00000000-0000-0000-0000-0000000000b1', 'clip ' || u from unnest(array['a', 'b', 'c']) u;
-- Seed captures directly (the posting window itself is golden_hour_posting.sql's job).
alter table public.golden_hour_posts disable trigger golden_hour_post_guard;
insert into public.golden_hour_posts (circle_id, day, user_id, fired_at)
  select '00000000-0000-0000-0000-0000000000b1', current_date, u, now() from unnest(array['a', 'b', 'c']) u;
alter table public.golden_hour_posts enable trigger golden_hour_post_guard;
insert into public.blocks (blocker_id, blocked_id) values ('a', 'b');

do $$
declare
  c constant uuid := '00000000-0000-0000-0000-0000000000b1';
  seen text[];
  who text;
  other text;
begin
  foreach who in array array['a', 'b'] loop
    other := case who when 'a' then 'b' else 'a' end;
    perform public._test_as(who);
    select array_agg(user_id order by user_id) into seen from public.circle_task_completions where circle_id = c;
    assert not (other = any(seen)), format('%s sees %s''s check-offs: %s', who, other, seen);
    assert who = any(seen) and 'c' = any(seen), format('%s lost their own or c''s check-offs: %s', who, seen);
    select array_agg(user_id order by user_id) into seen from public.circle_contributions where circle_id = c;
    assert not (other = any(seen)), format('%s sees %s''s contributions: %s', who, other, seen);
    assert who = any(seen) and 'c' = any(seen), format('%s lost contributions: %s', who, seen);
    select array_agg(author_id order by author_id) into seen from public.story_posts where circle_id = c;
    assert not (other = any(seen)), format('%s sees %s''s clips: %s', who, other, seen);
    select array_agg(user_id order by user_id) into seen from public.golden_hour_posts where circle_id = c;
    assert not (other = any(seen)), format('%s sees %s''s presence: %s', who, other, seen);
    -- Both stay members.
    select array_agg(user_id order by user_id) into seen from public.circle_members where circle_id = c;
    assert seen = array['a', 'b', 'c'], format('membership changed for %s: %s', who, seen);
    reset role;
  end loop;

  perform public._test_as('c');
  select array_agg(user_id order by user_id) into seen from public.circle_task_completions where circle_id = c;
  assert seen = array['a', 'b', 'c'], format('third member lost check-offs: %s', seen);
  select array_agg(user_id order by user_id) into seen from public.circle_contributions where circle_id = c;
  assert seen = array['a', 'b', 'c'], format('third member lost contributions: %s', seen);
  select array_agg(author_id order by author_id) into seen from public.story_posts where circle_id = c;
  assert seen = array['a', 'b', 'c'], format('third member lost clips: %s', seen);
  reset role;
end $$;

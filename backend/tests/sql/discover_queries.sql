-- Every Discover query works for a signed-in role under the profiles
-- lockdown, and test accounts are excluded by the server (REQ-162,
-- VISION.md §13, §14). The queries are the ones DiscoverService makes:
-- newest members and Near you (profile reads of public columns),
-- friends of friends, mutual friends, search, the block filter and the
-- preview's season glimpse.
-- me is friends with f1 and f2. fof is a friend of both; fof1 of f1 only.
-- tst (a test account), blk (I blocked them) and pend (I asked them) are
-- also friends of f1 and must never be suggested.
insert into public.profiles (id, name, username, email, is_test, area_key, created_at) values
  ('d-me',   'Dee Me',      'dee_me',   'me@dq.test',   false, 'a60:-148', now() - interval '9 days'),
  ('d-f1',   'Dee Friend1', 'dee_f1',   'f1@dq.test',   false, null,       now() - interval '8 days'),
  ('d-f2',   'Dee Friend2', 'dee_f2',   'f2@dq.test',   false, null,       now() - interval '7 days'),
  ('d-fof',  'Dee Both',    'dee_fof',  'fof@dq.test',  false, 'a60:-147', now() - interval '6 days'),
  ('d-fof1', 'Dee One',     'dee_fof1', 'fof1@dq.test', false, null,       now() - interval '5 days'),
  ('d-tst',  'Dee Test',    'dee_tst',  'tst@dq.test',  true,  'a60:-148', now() - interval '1 days'),
  ('d-blk',  'Dee Blocked', 'dee_blk',  'blk@dq.test',  false, null,       now() - interval '4 days'),
  ('d-pend', 'Dee Pending', 'dee_pend', 'pend@dq.test', false, null,       now() - interval '3 days');
insert into public.friendships (user_a, user_b) values
  ('d-f1', 'd-me'), ('d-f2', 'd-me'),
  ('d-f1', 'd-fof'), ('d-f2', 'd-fof'), ('d-f1', 'd-fof1'),
  ('d-f1', 'd-tst'), ('d-blk', 'd-f1'), ('d-f1', 'd-pend');
insert into public.blocks (blocker_id, blocked_id) values ('d-me', 'd-blk');
insert into public.friend_requests (requester_id, addressee_id, status) values ('d-me', 'd-pend', 'pending');
insert into public.season_cards (user_id, card) values
  ('d-fof', '{"seasonName":"Garden Season","seasonStartDate":"2026-12-01T00:00:00Z","seasonLengthDays":60,"intention":"grow","moodLine":"calm","milestones":[{"title":"Beds"}]}'),
  ('d-tst', '{"seasonName":"Test Season"}'),
  ('d-blk', '{"seasonName":"Blocked Season"}');

do $$
declare
  ids text[];
  n bigint;
  r record;
begin
  perform public._test_as('d-me');

  -- Newest members: the exact column list DiscoverService selects.
  select array_agg(id order by created_at desc) into ids from (
    select id, name, username, avatar_url, header_url, area_key, area_name, created_at
    from public.profiles order by created_at desc limit 60) q;
  assert 'd-fof' = any(ids) and 'd-me' = any(ids), format('newest members lost people: %s', ids);
  assert not ('d-tst' = any(ids)), 'newest members surfaced a test account';

  -- Near you: profiles in the 3x3 cells around mine.
  select array_agg(id order by id) into ids from (
    select id, name, username, avatar_url, header_url, area_key, area_name
    from public.profiles where area_key in ('a60:-148', 'a60:-147', 'a59:-148') and id <> 'd-me') q;
  assert ids = array['d-fof'], format('Near you surfaced %s', ids);

  -- Columns outside the public set cannot be read or filtered on.
  begin
    perform 1 from public.profiles where is_test = false;
    assert false, 'a signed-in user filtered on is_test';
  exception when insufficient_privilege then null;
  end;
  begin
    perform email from public.profiles limit 1;
    assert false, 'a signed-in user read email';
  exception when insufficient_privilege then null;
  end;

  -- The edge list itself stays private, which is why the RPCs exist.
  select count(*) into n from public.friendships where user_a = 'd-f1' and user_b = 'd-fof';
  assert n = 0, 'a signed-in user read someone else''s friendship';

  -- Friends of friends, ranked by mutual count.
  select array_agg(id || ':' || mutual_count order by mutual_count desc, id) into ids from public.friends_of_friends();
  assert ids = array['d-fof:2', 'd-fof1:1'], format('friends_of_friends returned %s', ids);

  -- Mutual friends with a person.
  select array_agg(id order by id) into ids from public.mutual_friends('d-fof');
  assert ids = array['d-f1', 'd-f2'], format('mutual_friends returned %s', ids);
  assert not exists (select 1 from public.mutual_friends('d-blk')), 'mutual_friends answered for a blocked person';

  -- Live search, and the block filter Discover runs on its candidates.
  select array_agg(id order by id) into ids from public.search_people('Dee');
  assert not ('d-tst' = any(ids)) and not ('d-blk' = any(ids)) and 'd-fof' = any(ids), format('search_people surfaced %s', ids);
  assert public.filter_not_blocked(array['d-fof', 'd-blk']) = array['d-fof'], 'filter_not_blocked kept a block';

  -- The preview's season glimpse: name and length only, never the card.
  select * into r from public.discover_season_glimpses(array['d-fof']);
  assert r.season_name = 'Garden Season' and r.season_length_days = 60, format('glimpse was %s', r);
  select count(*) into n from public.discover_season_glimpses(array['d-tst', 'd-blk']);
  assert n = 0, 'discover_season_glimpses answered for a test or blocked account';
  reset role;

  -- Anon calls none of them.
  perform public._test_as(null);
  begin
    perform public.friends_of_friends();
    assert false, 'anon called friends_of_friends';
  exception when insufficient_privilege then null;
  end;
  reset role;
  assert not has_function_privilege('anon', 'public.mutual_friends(text)', 'execute'), 'anon can call mutual_friends';
  assert not has_function_privilege('anon', 'public.discover_season_glimpses(text[])', 'execute'), 'anon can call discover_season_glimpses';
end $$;

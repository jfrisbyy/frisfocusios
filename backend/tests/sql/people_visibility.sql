-- Blocked and test accounts never surface (REQ-166, VISION.md §13).
-- me blocks blk; blkme blocks me; tst is a test account; ok is a normal member.
-- search_people, match_contacts, match_contact_keys and Discover (public
-- circles plus the profile reads it filters through filter_not_blocked)
-- must show ok and never blk, blkme or tst.
insert into public.profiles (id, name, username, email, is_test, area_key) values
  ('u-me',    'Pat Me',      'pat_me',    'me@example.com',    false, 'grid-1'),
  ('u-ok',    'Pat Okay',    'pat_ok',    'ok@example.com',    false, 'grid-1'),
  ('u-blk',   'Pat Blocked', 'pat_blk',   'blk@example.com',   false, 'grid-1'),
  ('u-blkme', 'Pat Blocker', 'pat_blkme', 'blkme@example.com', false, 'grid-1'),
  ('u-tst',   'Pat Test',    'pat_tst',   'tst@example.com',   true,  'grid-1');
insert into public.blocks (blocker_id, blocked_id) values ('u-me', 'u-blk'), ('u-blkme', 'u-me');
insert into public.contact_keys (user_id, phone_hash) values
  ('u-ok', 'h-ok'), ('u-blk', 'h-blk'), ('u-blkme', 'h-blkme'), ('u-tst', 'h-tst');
insert into public.circles (owner_id, name, visibility) values
  ('u-ok', 'Pat circle ok', 'public'),
  ('u-blk', 'Pat circle blk', 'public'),
  ('u-blkme', 'Pat circle blkme', 'public'),
  ('u-tst', 'Pat circle tst', 'public');
insert into public.circle_members (circle_id, user_id, role)
  select id, owner_id, 'owner' from public.circles where name like 'Pat circle%';

do $$
declare
  hidden text[] := array['u-blk', 'u-blkme', 'u-tst'];
  emails text[] := array['ok@example.com', 'blk@example.com', 'blkme@example.com', 'tst@example.com'];
  hashes text[] := array['h-ok', 'h-blk', 'h-blkme', 'h-tst'];
  ids text[];
begin
  perform public._test_as('u-me');

  -- search_people, by name, by @username and by exact email.
  select array_agg(id) into ids from public.search_people('Pat');
  assert 'u-ok' = any(ids), 'search_people lost the normal member';
  assert not (ids && hidden), format('search_people by name surfaced %s', ids);
  select array_agg(id) into ids from public.search_people('@pat_');
  assert 'u-ok' = any(ids) and not (ids && hidden), format('search_people by username surfaced %s', ids);
  assert not exists (select 1 from public.search_people('blk@example.com')), 'search_people by email found a blocked person';
  assert not exists (select 1 from public.search_people('blkme@example.com')), 'search_people by email found a blocker';
  assert not exists (select 1 from public.search_people('tst@example.com')), 'search_people by email found a test account';

  -- Contacts, by email and by phone hash.
  select array_agg(x) into ids from public.match_contacts(emails, hashes) x;
  assert 'u-ok' = any(ids), 'match_contacts lost the normal member';
  assert not (ids && hidden), format('match_contacts surfaced %s', ids);
  select array_agg(profile_id) into ids from public.match_contact_keys(emails, null);
  assert ids = array['u-ok'], format('match_contact_keys by email surfaced %s', ids);
  select array_agg(profile_id) into ids from public.match_contact_keys(null, hashes);
  assert ids = array['u-ok'], format('match_contact_keys by phone surfaced %s', ids);

  -- Discover: public circles.
  select array_agg(name) into ids from public.discover_public_circles(null) where name like 'Pat circle%';
  assert ids = array['Pat circle ok'], format('discover_public_circles surfaced %s', ids);
  select array_agg(name) into ids from public.discover_public_circles('Pat');
  assert ids = array['Pat circle ok'], format('discover_public_circles search surfaced %s', ids);

  -- Discover: newest members / Near you read profiles, then filter_not_blocked.
  select array_agg(id order by id) into ids from public.profiles
   where area_key = 'grid-1' and id <> 'u-me';
  assert not ('u-tst' = any(ids)), 'profiles read surfaced a test account';
  select array_agg(x order by x) into ids from unnest(public.filter_not_blocked(ids)) x;
  assert ids = array['u-ok'], format('Discover profile reads surfaced %s', ids);
  assert public.filter_not_blocked(array['u-blk', 'u-blkme', 'u-ok']) = array['u-ok'],
    'filter_not_blocked kept a block edge';
  reset role;

  -- The hidden people are still hidden from each other's view of me, both ways.
  perform public._test_as('u-blk');
  assert not exists (select 1 from public.search_people('Pat Me')), 'blocked person finds the blocker in search';
  assert not exists (select 1 from public.match_contact_keys(array['me@example.com'], null)), 'blocked person matches the blocker in contacts';
  reset role;
end $$;

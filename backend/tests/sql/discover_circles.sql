-- Discover public circles (REQ-178, VISION §15): the directory lists public
-- circles I can join, and leaves out circles owned by test accounts, circles
-- I'm already in, ended circles and private ones. Open circles join instantly;
-- approval circles take a request.
insert into public.profiles (id, name, is_test) values
  ('me', 'Me', false), ('own', 'Owner', false), ('tst', 'Tester', true);
insert into public.circles (id, owner_id, name, type, timeframe_kind, end_date, visibility, join_rule) values
  ('00000000-0000-0000-0000-0000000000d1', 'own', 'Open run', 'collective', 'ongoing', null, 'public', 'open'),
  ('00000000-0000-0000-0000-0000000000d2', 'own', 'Ask pages', 'parallel', 'time_boxed', now() + interval '10 days', 'public', 'approval'),
  ('00000000-0000-0000-0000-0000000000d3', 'tst', 'Tester circle', 'parallel', 'ongoing', null, 'public', 'open'),
  ('00000000-0000-0000-0000-0000000000d4', 'own', 'Joined already', 'parallel', 'ongoing', null, 'public', 'open'),
  ('00000000-0000-0000-0000-0000000000d5', 'own', 'Ended', 'parallel', 'time_boxed', now() - interval '1 day', 'public', 'open'),
  ('00000000-0000-0000-0000-0000000000d6', 'own', 'Private', 'parallel', 'ongoing', null, 'private', 'open');
insert into public.circle_members (circle_id, user_id, role)
  select id, owner_id, 'owner' from public.circles where owner_id in ('own', 'tst');
insert into public.circle_members (circle_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000d4', 'me', 'member');

do $$
declare
  names text[];
  n int;
begin
  perform public._test_as('me');
  select array_agg(name order by name) into names from public.discover_public_circles(null);
  assert names = array['Ask pages', 'Open run'], format('unexpected directory: %s', names);
  select array_agg(name order by name) into names from public.discover_public_circles('pages');
  assert names = array['Ask pages'], format('search did not narrow: %s', names);
  assert (select member_count from public.discover_public_circles(null) where name = 'Open run') = 1,
    'member count missing';

  -- Open: Join is instant.
  insert into public.circle_members (circle_id, user_id, role)
    values ('00000000-0000-0000-0000-0000000000d1', 'me', 'member');
  -- Approval: no instant join, Ask to join instead.
  begin
    insert into public.circle_members (circle_id, user_id, role)
      values ('00000000-0000-0000-0000-0000000000d2', 'me', 'member');
    assert false, 'joined an approval circle without asking';
  exception when insufficient_privilege then null;
  end;
  insert into public.circle_join_requests (circle_id, requester_id)
    values ('00000000-0000-0000-0000-0000000000d2', 'me');
  -- Neither the ended nor the tester circle takes an open join through the directory.
  select count(*) into n from public.discover_public_circles(null);
  assert n = 1, 'joined circle still listed';
  reset role;

  assert exists (select 1 from public.circle_join_requests where requester_id = 'me' and status = 'pending'),
    'ask to join was not recorded as Requested';
end $$;

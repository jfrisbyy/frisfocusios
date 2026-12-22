-- Invite-and-accept everywhere (REQ-175, VISION §15 Decision): nobody writes a
-- circle_members row for someone else. Owners and admins invite; the invitee
-- joins themselves. An approved join request seats the requester through
-- approve_circle_join_request, never a raw insert.
insert into public.profiles (id, name) values
  ('own', 'Owner'), ('adm', 'Admin'), ('mem', 'Member'), ('frd', 'Friend'), ('ask', 'Asker'), ('out', 'Outsider');
insert into public.circles (id, owner_id, name, type, timeframe_kind, visibility, join_rule) values
  ('00000000-0000-0000-0000-0000000000c1', 'own', 'Private', 'parallel', 'ongoing', 'private', 'open'),
  ('00000000-0000-0000-0000-0000000000c2', 'own', 'Ask', 'parallel', 'ongoing', 'public', 'approval');
insert into public.circle_members (circle_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000c1', 'own', 'owner'),
  ('00000000-0000-0000-0000-0000000000c1', 'adm', 'admin'),
  ('00000000-0000-0000-0000-0000000000c1', 'mem', 'member'),
  ('00000000-0000-0000-0000-0000000000c2', 'own', 'owner');

do $$
declare
  c1 constant uuid := '00000000-0000-0000-0000-0000000000c1';
  c2 constant uuid := '00000000-0000-0000-0000-0000000000c2';
  who text;
  req uuid;
begin
  -- The owner, an admin, a member and an outsider each try to enrol a friend.
  foreach who in array array['own', 'adm', 'mem', 'out'] loop
    perform public._test_as(who);
    begin
      insert into public.circle_members (circle_id, user_id, role) values (c1, 'frd', 'member');
      assert false, format('%s enrolled a friend without their accepting', who);
    exception when insufficient_privilege then null;
    end;
    reset role;
  end loop;

  -- A private circle can't be joined uninvited either.
  perform public._test_as('frd');
  begin
    insert into public.circle_members (circle_id, user_id, role) values (c1, 'frd', 'member');
    assert false, 'joined a private circle without an invitation';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- The owner invites instead; the friend accepts by joining themselves.
  perform public._test_as('own');
  insert into public.circle_invitations (circle_id, inviter_id, invitee_id) values (c1, 'own', 'frd');
  reset role;
  assert not exists (select 1 from public.circle_members where circle_id = c1 and user_id = 'frd'),
    'an invitation made a membership';
  perform public._test_as('frd');
  insert into public.circle_members (circle_id, user_id, role) values (c1, 'frd', 'member');
  reset role;
  assert exists (select 1 from public.circle_members where circle_id = c1 and user_id = 'frd' and role = 'member'),
    'invitee could not accept';

  -- An approved request seats the asker through the RPC, not a raw insert.
  perform public._test_as('ask');
  insert into public.circle_join_requests (circle_id, requester_id) values (c2, 'ask') returning id into req;
  reset role;
  perform public._test_as('own');
  begin
    insert into public.circle_members (circle_id, user_id, role) values (c2, 'ask', 'member');
    assert false, 'owner inserted the asker directly';
  exception when insufficient_privilege then null;
  end;
  reset role;
  perform public._test_as('mem');
  begin
    perform public.approve_circle_join_request(req);
    assert false, 'a non-member approved a request';
  exception when insufficient_privilege then null;
  end;
  reset role;
  perform public._test_as('own');
  perform public.approve_circle_join_request(req);
  reset role;
  assert (select status from public.circle_join_requests where id = req) = 'approved', 'request not stamped approved';
  assert exists (select 1 from public.circle_members where circle_id = c2 and user_id = 'ask' and role = 'member'),
    'approved asker not seated';
end $$;

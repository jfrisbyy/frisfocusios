-- Scheduled groves are stored server-side, readable by the host and the
-- invitees only; only the host writes them and invites (friends only) (REQ-113).
insert into public.profiles (id, name) values
  ('sg-h', 'Host'), ('sg-i', 'Invitee'), ('sg-j', 'Invitee 2'), ('sg-f', 'Friend'), ('sg-o', 'Out');
-- The friend is the host's friend but not invited: friendship alone must not open it.
insert into public.friendships (user_a, user_b) values ('sg-h', 'sg-i'), ('sg-h', 'sg-j'), ('sg-f', 'sg-h');
do $$
declare n int; u text;
begin
  -- The host schedules a grove and invites two friends.
  perform public._test_as('sg-h');
  insert into public.scheduled_groves (id, host_id, label, planned_minutes, start_at, recurrence, weekdays)
    values ('00000000-0000-0000-0000-00000005c001', 'sg-h', 'Study hall', 45, now() + interval '1 day', 'weekly', '{2,4}');
  insert into public.scheduled_grove_invitees (grove_id, user_id)
    values ('00000000-0000-0000-0000-00000005c001', 'sg-i'), ('00000000-0000-0000-0000-00000005c001', 'sg-j');
  assert (select count(*) from public.scheduled_groves) = 1, 'host cannot read their grove';
  assert (select count(*) from public.scheduled_grove_invitees) = 2, 'host cannot read the invitees';
  -- A stranger can't be invited.
  begin
    insert into public.scheduled_grove_invitees (grove_id, user_id) values ('00000000-0000-0000-0000-00000005c001', 'sg-o');
    assert false, 'host invited a non-friend';
  exception when insufficient_privilege then null;
  end;
  -- A grove can't be scheduled in someone else's name.
  begin
    insert into public.scheduled_groves (host_id, start_at) values ('sg-i', now());
    assert false, 'host scheduled a grove as someone else';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- Anon sees nothing.
  perform public._test_as(null);
  begin
    assert (select count(*) from public.scheduled_groves) = 0, 'anon sees scheduled groves';
    assert (select count(*) from public.scheduled_grove_invitees) = 0, 'anon sees invitees';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- Each invitee reads the grove and who else is coming, and can't change it.
  foreach u in array array['sg-i', 'sg-j'] loop
    perform public._test_as(u);
    assert (select count(*) from public.scheduled_groves) = 1, format('%s cannot see the grove', u);
    assert (select label from public.scheduled_groves) = 'Study hall', format('%s reads the wrong grove', u);
    assert (select count(*) from public.scheduled_grove_invitees) = 2, format('%s cannot see the invitees', u);
    update public.scheduled_groves set label = 'mine now';
    get diagnostics n = row_count; assert n = 0, format('%s edited the host''s grove', u);
    delete from public.scheduled_groves;
    get diagnostics n = row_count; assert n = 0, format('%s cancelled the host''s grove', u);
    begin
      insert into public.scheduled_grove_invitees (grove_id, user_id) values ('00000000-0000-0000-0000-00000005c001', 'sg-f');
      assert false, format('%s invited someone', u);
    exception when insufficient_privilege then null;
    end;
    reset role;
  end loop;

  -- The host's uninvited friend and a stranger see nothing and change nothing.
  foreach u in array array['sg-f', 'sg-o'] loop
    perform public._test_as(u);
    assert (select count(*) from public.scheduled_groves) = 0, format('%s sees the grove', u);
    assert (select count(*) from public.scheduled_grove_invitees) = 0, format('%s sees the invitees', u);
    update public.scheduled_groves set label = 'hacked';
    get diagnostics n = row_count; assert n = 0, format('%s edited the grove', u);
    delete from public.scheduled_groves;
    get diagnostics n = row_count; assert n = 0, format('%s cancelled the grove', u);
    delete from public.scheduled_grove_invitees;
    get diagnostics n = row_count; assert n = 0, format('%s removed an invitee', u);
    begin
      insert into public.scheduled_grove_invitees (grove_id, user_id) values ('00000000-0000-0000-0000-00000005c001', u);
      assert false, format('%s invited themselves', u);
    exception when insufficient_privilege then null;
    end;
    reset role;
  end loop;

  -- An invitee can step out; then they no longer see it.
  perform public._test_as('sg-j');
  delete from public.scheduled_grove_invitees where user_id = 'sg-j';
  get diagnostics n = row_count; assert n = 1, 'invitee cannot step out';
  assert (select count(*) from public.scheduled_groves) = 0, 'a departed invitee still sees the grove';
  reset role;

  -- The host edits it.
  perform public._test_as('sg-h');
  update public.scheduled_groves set planned_minutes = 60;
  get diagnostics n = row_count; assert n = 1, 'host cannot edit the grove';
  reset role;

  assert (select label from public.scheduled_groves) = 'Study hall', 'label changed';
  assert (select planned_minutes from public.scheduled_groves) = 60, 'host edit lost';
  assert (select array_agg(user_id order by user_id) from public.scheduled_grove_invitees) = array['sg-i'], 'invitees changed';

  -- Deleting the invitee's account takes their invite with it.
  delete from public.profiles where id = 'sg-i';
  assert (select count(*) from public.scheduled_grove_invitees) = 0, 'invite outlived the account';
  -- Deleting the host takes the grove.
  delete from public.profiles where id = 'sg-h';
  assert (select count(*) from public.scheduled_groves) = 0, 'grove outlived the host';
end $$;

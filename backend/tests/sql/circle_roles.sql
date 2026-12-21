-- Circle role and removal rules (REQ-181, VISION §15): anyone can leave, the
-- owner removes non-owners, an admin removes plain members only, everyone else
-- is refused. Roles themselves can't be self-granted: joining always makes a
-- plain member, only the owner promotes/demotes, and the owner row only moves
-- through transfer_circle_ownership.
insert into public.profiles (id, name) values
  ('own', 'Owner'), ('adm', 'Admin'), ('adm2', 'Admin 2'),
  ('m1', 'Member 1'), ('m2', 'Member 2'), ('m3', 'Member 3'), ('m4', 'Member 4'),
  ('out', 'Outsider'), ('inv', 'Invitee'), ('new', 'Creator');
insert into public.circles (id, owner_id, name, type, timeframe_kind, visibility, join_rule) values
  ('00000000-0000-0000-0000-0000000000c1', 'own', 'Private', 'parallel', 'ongoing', 'private', 'approval'),
  ('00000000-0000-0000-0000-0000000000c2', 'own', 'Open', 'parallel', 'ongoing', 'public', 'open');
insert into public.circle_members (circle_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000c1', 'own', 'owner'),
  ('00000000-0000-0000-0000-0000000000c1', 'adm', 'admin'),
  ('00000000-0000-0000-0000-0000000000c1', 'adm2', 'admin'),
  ('00000000-0000-0000-0000-0000000000c1', 'm1', 'member'),
  ('00000000-0000-0000-0000-0000000000c1', 'm2', 'member'),
  ('00000000-0000-0000-0000-0000000000c1', 'm3', 'member'),
  ('00000000-0000-0000-0000-0000000000c1', 'm4', 'member'),
  ('00000000-0000-0000-0000-0000000000c2', 'own', 'owner');
insert into public.circle_invitations (circle_id, inviter_id, invitee_id, status) values
  ('00000000-0000-0000-0000-0000000000c1', 'own', 'inv', 'pending');

do $$
declare
  c1 constant uuid := '00000000-0000-0000-0000-0000000000c1';
  c2 constant uuid := '00000000-0000-0000-0000-0000000000c2';
  n int;
begin
  -- A plain member removes nobody but themselves.
  perform public._test_as('m1');
  delete from public.circle_members where circle_id = c1 and user_id = 'm2';
  get diagnostics n = row_count; assert n = 0, 'member removed another member';
  delete from public.circle_members where circle_id = c1 and user_id = 'adm';
  get diagnostics n = row_count; assert n = 0, 'member removed an admin';
  delete from public.circle_members where circle_id = c1 and user_id = 'own';
  get diagnostics n = row_count; assert n = 0, 'member removed the owner';

  -- An outsider and anon remove nobody.
  perform public._test_as('out');
  delete from public.circle_members where circle_id = c1 and user_id = 'm2';
  get diagnostics n = row_count; assert n = 0, 'outsider removed a member';
  perform public._test_as(null);
  delete from public.circle_members where circle_id = c1;
  get diagnostics n = row_count; assert n = 0, 'anon removed members';

  -- An admin removes plain members only.
  perform public._test_as('adm');
  delete from public.circle_members where circle_id = c1 and user_id = 'own';
  get diagnostics n = row_count; assert n = 0, 'admin removed the owner';
  delete from public.circle_members where circle_id = c1 and user_id = 'adm2';
  get diagnostics n = row_count; assert n = 0, 'admin removed another admin';
  delete from public.circle_members where circle_id = c1 and user_id = 'm2';
  get diagnostics n = row_count; assert n = 1, 'admin could not remove a plain member';

  -- The owner removes admins and members, but the owner row can't be removed
  -- by anyone else.
  perform public._test_as('own');
  delete from public.circle_members where circle_id = c1 and user_id = 'adm2';
  get diagnostics n = row_count; assert n = 1, 'owner could not remove an admin';
  delete from public.circle_members where circle_id = c1 and user_id = 'm3';
  get diagnostics n = row_count; assert n = 1, 'owner could not remove a member';

  -- Anyone can leave.
  perform public._test_as('m1');
  delete from public.circle_members where circle_id = c1 and user_id = 'm1';
  get diagnostics n = row_count; assert n = 1, 'member could not leave';
  perform public._test_as('adm');
  delete from public.circle_members where circle_id = c1 and user_id = 'adm';
  get diagnostics n = row_count; assert n = 1, 'admin could not leave';

  -- Roles can't be self-granted. Joining an open public circle makes a member.
  perform public._test_as('out');
  begin
    insert into public.circle_members (circle_id, user_id, role) values (c2, 'out', 'owner');
    assert false, 'joined an open circle as owner';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.circle_members (circle_id, user_id, role) values (c2, 'out', 'admin');
    assert false, 'joined an open circle as admin';
  exception when insufficient_privilege then null;
  end;
  insert into public.circle_members (circle_id, user_id, role) values (c2, 'out', 'member');
  update public.circle_members set role = 'admin' where circle_id = c2 and user_id = 'out';
  get diagnostics n = row_count; assert n = 0, 'member promoted themselves';
  delete from public.circle_members where circle_id = c2 and user_id = 'own';
  get diagnostics n = row_count; assert n = 0, 'new member removed the owner';

  -- Accepting an invitation makes a member, never an admin or owner.
  perform public._test_as('inv');
  begin
    insert into public.circle_members (circle_id, user_id, role) values (c1, 'inv', 'admin');
    assert false, 'invitee joined as admin';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.circle_members (circle_id, user_id, role) values (c1, 'inv', 'owner');
    assert false, 'invitee joined as owner';
  exception when insufficient_privilege then null;
  end;
  insert into public.circle_members (circle_id, user_id, role) values (c1, 'inv', 'member');

  -- Only the owner changes roles, and never to or from owner.
  perform public._test_as('own');
  update public.circle_members set role = 'admin' where circle_id = c1 and user_id = 'm4';
  get diagnostics n = row_count; assert n = 1, 'owner could not promote a member';
  begin
    update public.circle_members set role = 'owner' where circle_id = c1 and user_id = 'inv';
    assert false, 'owner made a second owner by role change';
  exception when insufficient_privilege then null;
  end;
  update public.circle_members set role = 'member' where circle_id = c1 and user_id = 'own';
  get diagnostics n = row_count; assert n = 0, 'owner demoted the owner row outside a transfer';

  perform public._test_as('m4');  -- now an admin
  update public.circle_members set role = 'admin' where circle_id = c1 and user_id = 'inv';
  get diagnostics n = row_count; assert n = 0, 'admin promoted a member';
  begin
    insert into public.circle_members (circle_id, user_id, role) values (c1, 'm2', 'admin');
    assert false, 'admin added someone as admin';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.circle_members (circle_id, user_id, role) values (c1, 'm2', 'owner');
    assert false, 'admin added someone as owner';
  exception when insufficient_privilege then null;
  end;

  -- The creator of a new circle still seats themselves as its owner.
  perform public._test_as('new');
  insert into public.circles (id, owner_id, name, type, timeframe_kind)
    values ('00000000-0000-0000-0000-0000000000c3', 'new', 'Mine', 'parallel', 'ongoing');
  insert into public.circle_members (circle_id, user_id, role)
    values ('00000000-0000-0000-0000-0000000000c3', 'new', 'owner');
  reset role;

  assert (select array_agg(user_id || ':' || role order by user_id) from public.circle_members where circle_id = c1)
       = array['inv:member', 'm4:admin', 'own:owner'], 'unexpected c1 membership after removals';
  assert (select array_agg(user_id || ':' || role order by user_id) from public.circle_members where circle_id = c2)
       = array['out:member', 'own:owner'], 'unexpected c2 membership';
  assert (select role from public.circle_members where user_id = 'new') = 'owner', 'creator not seated as owner';
end $$;

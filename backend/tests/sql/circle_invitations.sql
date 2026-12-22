-- Join by invitation (REQ-177, VISION §15): only the invitee accepts or
-- declines. Accepting makes them a member and stamps the invitation; declining
-- leaves no membership. The inviter can withdraw or re-invite, never answer
-- for the other person; nobody else touches the invitation.
insert into public.profiles (id, name) values
  ('own', 'Owner'), ('mem', 'Member'), ('a', 'Accepter'), ('d', 'Decliner'), ('out', 'Outsider');
insert into public.circles (id, owner_id, name, type, timeframe_kind) values
  ('00000000-0000-0000-0000-0000000000c1', 'own', 'Pages', 'parallel', 'ongoing');
insert into public.circle_members (circle_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000c1', 'own', 'owner'),
  ('00000000-0000-0000-0000-0000000000c1', 'mem', 'member');

do $$
declare
  c1 constant uuid := '00000000-0000-0000-0000-0000000000c1';
  ia uuid;
  id_ uuid;
  n int;
  who text;
begin
  perform public._test_as('own');
  insert into public.circle_invitations (circle_id, inviter_id, invitee_id) values (c1, 'own', 'a') returning id into ia;
  insert into public.circle_invitations (circle_id, inviter_id, invitee_id) values (c1, 'own', 'd') returning id into id_;
  -- The inviter can't answer for the invitee.
  begin
    update public.circle_invitations set status = 'accepted', responded_at = now() where id = ia;
    get diagnostics n = row_count;
    assert n = 0, 'inviter accepted on the invitee''s behalf';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.circle_invitations set status = 'declined', responded_at = now() where id = id_;
    get diagnostics n = row_count;
    assert n = 0, 'inviter declined on the invitee''s behalf';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- Another member or an outsider can't answer either.
  foreach who in array array['mem', 'out'] loop
    perform public._test_as(who);
    update public.circle_invitations set status = 'accepted' where id = ia;
    get diagnostics n = row_count; assert n = 0, 'a third party answered an invitation';
    reset role;
  end loop;
  -- A non-invitee can't join on the invitation.
  perform public._test_as('out');
  begin
    insert into public.circle_members (circle_id, user_id, role) values (c1, 'out', 'member');
    assert false, 'outsider joined on someone else''s invitation';
  exception when insufficient_privilege then null;
  end;
  reset role;

  assert (select array_agg(status order by invitee_id) from public.circle_invitations) = array['pending', 'pending'],
    'invitations changed by someone other than the invitee';

  -- The invitee accepts: membership, then the stamp.
  perform public._test_as('a');
  insert into public.circle_members (circle_id, user_id, role) values (c1, 'a', 'member');
  update public.circle_invitations set status = 'accepted', responded_at = now() where id = ia;
  get diagnostics n = row_count; assert n = 1, 'invitee could not accept';
  reset role;

  -- The other invitee declines: no membership, and the invite leaves both inboxes.
  perform public._test_as('d');
  update public.circle_invitations set status = 'declined', responded_at = now() where id = id_;
  get diagnostics n = row_count; assert n = 1, 'invitee could not decline';
  reset role;

  assert exists (select 1 from public.circle_members where circle_id = c1 and user_id = 'a' and role = 'member'),
    'accepter is not a member';
  assert not exists (select 1 from public.circle_members where circle_id = c1 and user_id = 'd'),
    'decliner became a member';
  assert (select status from public.circle_invitations where id = ia) = 'accepted', 'accepted invite not stamped';
  assert (select status from public.circle_invitations where id = id_) = 'declined', 'declined invite not stamped';
  perform public._test_as('own');
  assert (select count(*) from public.circle_invitations where circle_id = c1 and status = 'pending') = 0,
    'inviter still sees a pending invite after the answers';
  -- The inviter may re-invite the decliner (back to pending) or withdraw it.
  update public.circle_invitations set status = 'pending', responded_at = null where id = id_;
  get diagnostics n = row_count; assert n = 1, 'inviter could not re-invite';
  delete from public.circle_invitations where id = id_;
  get diagnostics n = row_count; assert n = 1, 'inviter could not withdraw';
  reset role;
end $$;

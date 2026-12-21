-- transfer_circle_ownership is atomic (REQ-182, VISION §15 and database rules):
-- the owner hands the circle to a member and circles.owner_id plus both roles
-- move together; to a non-member, to themselves, by a non-owner or by anon it
-- fails and nothing changes.
insert into public.profiles (id, name) values
  ('own', 'Owner'), ('adm', 'Admin'), ('mem', 'Member'), ('out', 'Outsider');
insert into public.circles (id, owner_id, name, type, timeframe_kind) values
  ('00000000-0000-0000-0000-0000000000c1', 'own', 'Circle', 'parallel', 'ongoing');
insert into public.circle_members (circle_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000c1', 'own', 'owner'),
  ('00000000-0000-0000-0000-0000000000c1', 'adm', 'admin'),
  ('00000000-0000-0000-0000-0000000000c1', 'mem', 'member');

create function pg_temp.circle_state() returns text language sql as $$
  select (select owner_id from public.circles where id = '00000000-0000-0000-0000-0000000000c1') || '|' ||
         (select string_agg(user_id || ':' || role, ',' order by user_id)
            from public.circle_members where circle_id = '00000000-0000-0000-0000-0000000000c1');
$$;

do $$
declare
  c1 constant uuid := '00000000-0000-0000-0000-0000000000c1';
  before text := pg_temp.circle_state();
begin
  assert before = 'own|adm:admin,mem:member,own:owner', 'unexpected starting state ' || before;
  assert not has_function_privilege('anon', 'public.transfer_circle_ownership(uuid, text)', 'execute'),
    'anon can execute transfer_circle_ownership';

  -- Anon is refused outright.
  perform public._test_as(null);
  begin
    perform public.transfer_circle_ownership(c1, 'mem');
    assert false, 'anon transferred ownership';
  exception when insufficient_privilege then null;
  end;
  reset role;
  assert pg_temp.circle_state() = before, 'anon attempt changed the circle';

  -- An admin (not the owner) is refused.
  perform public._test_as('adm');
  begin
    perform public.transfer_circle_ownership(c1, 'adm');
    assert false, 'admin took ownership';
  exception when insufficient_privilege then null;
  end;
  -- A plain member is refused.
  perform public._test_as('mem');
  begin
    perform public.transfer_circle_ownership(c1, 'mem');
    assert false, 'member took ownership';
  exception when insufficient_privilege then null;
  end;
  -- An outsider is refused.
  perform public._test_as('out');
  begin
    perform public.transfer_circle_ownership(c1, 'out');
    assert false, 'outsider took ownership';
  exception when insufficient_privilege then null;
  end;

  -- The owner can't hand it to a non-member, or to themselves.
  perform public._test_as('own');
  begin
    perform public.transfer_circle_ownership(c1, 'out');
    assert false, 'ownership passed to a non-member';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.transfer_circle_ownership(c1, 'own');
    assert false, 'ownership passed to the owner';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.transfer_circle_ownership(c1, 'nobody');
    assert false, 'ownership passed to an unknown user';
  exception when invalid_parameter_value then null;
  end;
  reset role;
  assert pg_temp.circle_state() = before, 'a refused transfer changed the circle: ' || pg_temp.circle_state();

  -- The owner hands it to a member: everything moves in one call.
  perform public._test_as('own');
  perform public.transfer_circle_ownership(c1, 'mem');
  reset role;
  assert pg_temp.circle_state() = 'mem|adm:admin,mem:owner,own:member',
    'transfer left a split state: ' || pg_temp.circle_state();
  assert (select count(*) from public.circle_members where circle_id = c1 and role = 'owner') = 1,
    'more than one owner after transfer';

  -- The old owner has no authority left; the new owner does.
  perform public._test_as('own');
  begin
    perform public.transfer_circle_ownership(c1, 'own');
    assert false, 'old owner still transfers';
  exception when insufficient_privilege then null;
  end;
  perform public._test_as('mem');
  perform public.transfer_circle_ownership(c1, 'adm');
  reset role;
  assert pg_temp.circle_state() = 'adm|adm:owner,mem:member,own:member',
    'second transfer state wrong: ' || pg_temp.circle_state();
end $$;

-- Atomic: if any write inside the transfer fails, none of them stick.
create function pg_temp.fail_owner_update() returns trigger language plpgsql as $$
begin raise exception 'simulated failure'; end $$;
create trigger fail_owner_update before update on public.circles
  for each row execute function pg_temp.fail_owner_update();
do $$
declare
  c1 constant uuid := '00000000-0000-0000-0000-0000000000c1';
  before text := pg_temp.circle_state();
begin
  perform public._test_as('adm');
  begin
    perform public.transfer_circle_ownership(c1, 'own');
    assert false, 'transfer succeeded despite failing owner_id write';
  exception when raise_exception then null;
  end;
  reset role;
  assert pg_temp.circle_state() = before, 'partial transfer persisted: ' || pg_temp.circle_state();
end $$;
drop trigger fail_owner_update on public.circles;

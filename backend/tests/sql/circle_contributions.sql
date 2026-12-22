-- Collective contributions (REQ-184, VISION §15): a member logs their own
-- contribution; every member reads it; a non-member (signed in or anon) reads
-- none and can't log one.
insert into public.profiles (id, name) values ('own', 'Owner'), ('mem', 'Member'), ('out', 'Outsider');
insert into public.circles (id, owner_id, name, type, timeframe_kind, collective_unit, collective_target) values
  ('00000000-0000-0000-0000-0000000000e1', 'own', 'Miles', 'collective', 'ongoing', 'miles', 100);
insert into public.circle_members (circle_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000e1', 'own', 'owner'),
  ('00000000-0000-0000-0000-0000000000e1', 'mem', 'member');

do $$
declare
  c constant uuid := '00000000-0000-0000-0000-0000000000e1';
  total double precision;
  n int;
begin
  perform public._test_as('mem');
  insert into public.circle_contributions (circle_id, user_id, amount) values (c, 'mem', 5);
  begin
    insert into public.circle_contributions (circle_id, user_id, amount) values (c, 'own', 50);
    assert false, 'member logged a contribution for someone else';
  exception when insufficient_privilege then null;
  end;
  reset role;

  perform public._test_as('own');
  insert into public.circle_contributions (circle_id, user_id, amount) values (c, 'own', 3);
  select sum(amount) into total from public.circle_contributions where circle_id = c;
  assert total = 8, format('owner reads total %s, want 8', total);
  reset role;

  perform public._test_as('mem');
  select sum(amount) into total from public.circle_contributions where circle_id = c;
  assert total = 8, format('member reads total %s, want 8', total);
  select count(*) into n from public.circle_contributions where circle_id = c and user_id = 'own';
  assert n = 1, 'member can''t read the owner''s contribution';
  reset role;

  perform public._test_as('out');
  select count(*) into n from public.circle_contributions where circle_id = c;
  assert n = 0, 'non-member read contributions';
  begin
    insert into public.circle_contributions (circle_id, user_id, amount) values (c, 'out', 1);
    assert false, 'non-member logged a contribution';
  exception when insufficient_privilege then null;
  end;
  reset role;

  perform public._test_as(null);
  select count(*) into n from public.circle_contributions where circle_id = c;
  assert n = 0, 'anon read contributions';
  reset role;
end $$;

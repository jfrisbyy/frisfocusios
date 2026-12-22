-- Event RSVPs (REQ-193, VISION §16): every member of the circle reads the
-- tallies; each member writes only their own RSVP; outsiders read and write
-- nothing.
insert into public.profiles (id, name) values
  ('rv-a', 'A'), ('rv-b', 'B'), ('rv-c', 'C'), ('rv-out', 'Outsider');
insert into public.circles (id, owner_id, name, type, timeframe_kind) values
  ('00000000-0000-0000-0000-0000000000d1', 'rv-a', 'Circle', 'parallel', 'ongoing');
insert into public.circle_members (circle_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000d1', 'rv-a', 'owner'),
  ('00000000-0000-0000-0000-0000000000d1', 'rv-b', 'member'),
  ('00000000-0000-0000-0000-0000000000d1', 'rv-c', 'member');
insert into public.circle_events (id, circle_id, series_id, creator_id, title, start_at) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000d1',
   gen_random_uuid(), 'rv-a', 'Run', now() + interval '1 day');

do $$
declare
  ev constant uuid := '00000000-0000-0000-0000-0000000000e1';
  n int;
begin
  -- Each member answers for themselves.
  perform public._test_as('rv-a');
  insert into public.circle_event_rsvps (event_id, user_id, status) values (ev, 'rv-a', 'going');
  perform public._test_as('rv-b');
  insert into public.circle_event_rsvps (event_id, user_id, status) values (ev, 'rv-b', 'maybe');
  perform public._test_as('rv-c');
  insert into public.circle_event_rsvps (event_id, user_id, status) values (ev, 'rv-c', 'cant');

  -- Nobody can answer for someone else.
  perform public._test_as('rv-b');
  begin
    insert into public.circle_event_rsvps (event_id, user_id, status) values (ev, 'rv-out', 'going');
    assert false, 'member wrote an RSVP for someone else';
  exception when insufficient_privilege then null;
  end;
  update public.circle_event_rsvps set status = 'going' where event_id = ev and user_id = 'rv-c';
  get diagnostics n = row_count; assert n = 0, 'member changed another member''s RSVP';
  delete from public.circle_event_rsvps where event_id = ev and user_id = 'rv-a';
  get diagnostics n = row_count; assert n = 0, 'member deleted another member''s RSVP';
  begin
    update public.circle_event_rsvps set user_id = 'rv-c' where event_id = ev and user_id = 'rv-b';
    assert false, 'member moved their RSVP onto someone else';
  exception when insufficient_privilege then null;
  end;

  -- Changing your own answer works, and every member reads the same tallies.
  update public.circle_event_rsvps set status = 'going' where event_id = ev and user_id = 'rv-b';
  get diagnostics n = row_count; assert n = 1, 'member could not change their own RSVP';
  perform public._test_as('rv-c');
  assert (select count(*) from public.circle_event_rsvps where event_id = ev and status = 'going') = 2,
    'member does not see the updated Going tally';
  assert (select count(*) from public.circle_event_rsvps where event_id = ev and status = 'cant') = 1,
    'member does not see the Can''t tally';
  perform public._test_as('rv-a');
  assert (select count(*) from public.circle_event_rsvps where event_id = ev) = 3, 'owner does not see every RSVP';

  -- An outsider reads nothing and cannot RSVP.
  perform public._test_as('rv-out');
  assert (select count(*) from public.circle_event_rsvps where event_id = ev) = 0, 'outsider read RSVPs';
  begin
    insert into public.circle_event_rsvps (event_id, user_id, status) values (ev, 'rv-out', 'going');
    assert false, 'outsider RSVPed to a circle event';
  exception when insufficient_privilege then null;
  end;
  perform public._test_as(null);
  assert (select count(*) from public.circle_event_rsvps) = 0, 'anon read RSVPs';
  reset role;

  assert (select status from public.circle_event_rsvps where event_id = ev and user_id = 'rv-c') = 'cant',
    'a refused write changed an RSVP';
  assert (select count(*) from public.circle_event_rsvps where event_id = ev) = 3, 'RSVP count changed by refused writes';
end $$;

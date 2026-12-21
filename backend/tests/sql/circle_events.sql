-- Circle event permissions (REQ-360, VISION §16): a plain member who didn't
-- create an event can't edit or delete it; the creator, or the circle's owner
-- or an admin, can, and deleting takes the RSVPs and check-ins with it. An
-- edit can't carry an event out of its circle into one the editor isn't in.
insert into public.profiles (id, name) values
  ('own', 'Owner'), ('adm', 'Admin'), ('cre', 'Creator'), ('mem', 'Member'), ('out', 'Outsider');
insert into public.circles (id, owner_id, name, type, timeframe_kind) values
  ('00000000-0000-0000-0000-0000000000c1', 'own', 'Circle', 'parallel', 'ongoing'),
  ('00000000-0000-0000-0000-0000000000c2', 'out', 'Elsewhere', 'parallel', 'ongoing');
insert into public.circle_members (circle_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000c1', 'own', 'owner'),
  ('00000000-0000-0000-0000-0000000000c1', 'adm', 'admin'),
  ('00000000-0000-0000-0000-0000000000c1', 'cre', 'member'),
  ('00000000-0000-0000-0000-0000000000c1', 'mem', 'member'),
  ('00000000-0000-0000-0000-0000000000c2', 'out', 'owner');
insert into public.circle_events (id, circle_id, series_id, creator_id, title, start_at)
  select ('00000000-0000-0000-0000-00000000000' || i)::uuid, '00000000-0000-0000-0000-0000000000c1',
         gen_random_uuid(), 'cre', 'Event ' || i, now() + interval '1 day'
  from generate_series(1, 4) i;
insert into public.circle_event_rsvps (event_id, user_id, status)
  select e.id, u, 'going' from public.circle_events e, unnest(array['cre', 'mem', 'adm']) u
  where e.circle_id = '00000000-0000-0000-0000-0000000000c1';
insert into public.circle_event_checkins (id, event_id, user_id)
  select gen_random_uuid(), e.id, u from public.circle_events e, unnest(array['cre', 'mem']) u
  where e.circle_id = '00000000-0000-0000-0000-0000000000c1';

do $$
declare
  e1 constant uuid := '00000000-0000-0000-0000-000000000001';
  e2 constant uuid := '00000000-0000-0000-0000-000000000002';
  e3 constant uuid := '00000000-0000-0000-0000-000000000003';
  e4 constant uuid := '00000000-0000-0000-0000-000000000004';
  n int;
begin
  -- A plain member who didn't create it: no edit, no delete.
  perform public._test_as('mem');
  assert (select count(*) from public.circle_events where id = e1) = 1, 'member cannot see the event';
  update public.circle_events set title = 'Hijacked' where id = e1;
  get diagnostics n = row_count; assert n = 0, 'plain member edited someone else''s event';
  delete from public.circle_events where id = e1;
  get diagnostics n = row_count; assert n = 0, 'plain member deleted someone else''s event';
  -- Nor can they wipe others' RSVPs or check-ins on it.
  delete from public.circle_event_rsvps where event_id = e1 and user_id <> 'mem';
  get diagnostics n = row_count; assert n = 0, 'member deleted others'' RSVPs';
  delete from public.circle_event_checkins where event_id = e1 and user_id <> 'mem';
  get diagnostics n = row_count; assert n = 0, 'member deleted others'' check-ins';
  -- Upserting over an existing event (the client's write path) is refused too.
  begin
    insert into public.circle_events (id, circle_id, series_id, creator_id, title, start_at)
      values (e1, '00000000-0000-0000-0000-0000000000c1', gen_random_uuid(), 'mem', 'Mine now', now())
      on conflict (id) do update set title = excluded.title, creator_id = excluded.creator_id;
    assert false, 'member overwrote an event via upsert';
  exception when insufficient_privilege then null;
  end;

  -- Outsiders and anon: nothing.
  perform public._test_as('out');
  update public.circle_events set title = 'x' where id = e1;
  get diagnostics n = row_count; assert n = 0, 'outsider edited an event';
  delete from public.circle_events where id = e1;
  get diagnostics n = row_count; assert n = 0, 'outsider deleted an event';
  perform public._test_as(null);
  delete from public.circle_events;
  get diagnostics n = row_count; assert n = 0, 'anon deleted events';
  reset role;
  assert (select title from public.circle_events where id = e1) = 'Event 1', 'event changed by a refused edit';
  assert (select count(*) from public.circle_event_rsvps where event_id = e1) = 3, 'RSVPs changed by refused deletes';
  assert (select count(*) from public.circle_event_checkins where event_id = e1) = 2, 'check-ins changed by refused deletes';

  -- An edit can't move the event into a circle the editor isn't in.
  perform public._test_as('cre');
  begin
    update public.circle_events set circle_id = '00000000-0000-0000-0000-0000000000c2' where id = e1;
    assert false, 'creator moved an event into a circle they are not in';
  exception when insufficient_privilege then null;
  end;

  -- The creator edits and deletes their own event.
  update public.circle_events set title = 'Renamed' where id = e1;
  get diagnostics n = row_count; assert n = 1, 'creator could not edit';
  delete from public.circle_events where id = e1;
  get diagnostics n = row_count; assert n = 1, 'creator could not delete';

  -- An admin edits and deletes a member's event.
  perform public._test_as('adm');
  update public.circle_events set title = 'Admin edit' where id = e2;
  get diagnostics n = row_count; assert n = 1, 'admin could not edit';
  delete from public.circle_events where id = e2;
  get diagnostics n = row_count; assert n = 1, 'admin could not delete';

  -- The owner edits and deletes a member's event.
  perform public._test_as('own');
  update public.circle_events set title = 'Owner edit' where id = e3;
  get diagnostics n = row_count; assert n = 1, 'owner could not edit';
  delete from public.circle_events where id = e3;
  get diagnostics n = row_count; assert n = 1, 'owner could not delete';
  reset role;

  -- RSVPs and check-ins went with the deleted events; the survivor keeps its own.
  assert (select count(*) from public.circle_event_rsvps where event_id in (e1, e2, e3)) = 0, 'RSVPs outlived their event';
  assert (select count(*) from public.circle_event_checkins where event_id in (e1, e2, e3)) = 0, 'check-ins outlived their event';
  assert (select count(*) from public.circle_event_rsvps where event_id = e4) = 3, 'surviving event lost RSVPs';
  assert (select count(*) from public.circle_event_checkins where event_id = e4) = 2, 'surviving event lost check-ins';
  assert (select title from public.circle_events where id = e4) = 'Event 4', 'surviving event changed';
end $$;

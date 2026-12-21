-- Circle content is members-only (REQ-356, VISION §15): a non-member (signed in
-- or anon) sees none of a circle's members, shared tasks, completions,
-- contributions, clips, events, RSVPs or check-ins, private or public. A public
-- circle shows non-members only its discover_public_circles listing; the raw
-- circles row (owner id, header photo) stays with members and invitees.
insert into public.profiles (id, name) values
  ('own', 'Owner'), ('mem', 'Member'), ('out', 'Outsider'), ('inv', 'Invitee');
insert into public.circles (id, owner_id, name, type, timeframe_kind, visibility, join_rule, description, header_url) values
  ('00000000-0000-0000-0000-0000000000a1', 'own', 'Secret circle', 'parallel', 'ongoing', 'private', 'approval', null, 'https://x/h1.jpg'),
  ('00000000-0000-0000-0000-0000000000b1', 'own', 'Open circle', 'collective', 'ongoing', 'public', 'open', 'Come run', 'https://x/h2.jpg'),
  ('00000000-0000-0000-0000-0000000000b2', 'own', 'Ask circle', 'parallel', 'ongoing', 'public', 'approval', null, null);
insert into public.circle_members (circle_id, user_id, role)
  select c, u, case u when 'own' then 'owner' else 'member' end
  from unnest(array['00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000b1',
                    '00000000-0000-0000-0000-0000000000b2']::uuid[]) c,
       unnest(array['own', 'mem']) u;
create temp table mine as select id from public.circles where owner_id = 'own';
insert into public.circle_tasks (id, circle_id, title)
  select gen_random_uuid(), id, 'Task' from mine;
insert into public.circle_task_completions (circle_id, task_id, user_id, completed_on)
  select t.circle_id, t.id, 'mem', current_date from public.circle_tasks t join mine on mine.id = t.circle_id;
insert into public.circle_contributions (circle_id, user_id, amount)
  select id, 'mem', 3 from mine;
insert into public.story_posts (author_id, circle_id, caption)
  select 'mem', id, 'clip' from mine;
insert into public.circle_events (id, circle_id, series_id, creator_id, title, start_at)
  select gen_random_uuid(), id, gen_random_uuid(), 'mem', 'Run', now() + interval '1 day' from mine;
insert into public.circle_event_rsvps (event_id, user_id, status)
  select id, 'mem', 'going' from public.circle_events;
insert into public.circle_event_checkins (id, event_id, user_id)
  select gen_random_uuid(), id, 'mem' from public.circle_events;
insert into public.circle_invitations (circle_id, inviter_id, invitee_id, status) values
  ('00000000-0000-0000-0000-0000000000a1', 'own', 'inv', 'pending');

do $$
declare
  who text;
  t text;
  n bigint;
begin
  -- Members see everything in their circles (the control for what follows).
  perform public._test_as('mem');
  assert (select count(*) from public.circles where owner_id = 'own') = 3, 'member cannot see their circles';
  foreach t in array array['circle_members', 'circle_tasks', 'circle_task_completions', 'circle_contributions',
                           'circle_events', 'circle_event_rsvps', 'circle_event_checkins'] loop
    execute format('select count(*) from public.%I', t) into n;
    assert n > 0, 'member sees no ' || t;
  end loop;
  assert (select count(*) from public.story_posts where circle_id is not null) = 3, 'member cannot see circle clips';
  reset role;

  -- Non-members, signed in or not, see none of it.
  foreach who in array array['out', 'inv', null] loop
    perform public._test_as(who);
    foreach t in array array['circle_members', 'circle_tasks', 'circle_task_completions', 'circle_contributions',
                             'circle_events', 'circle_event_rsvps', 'circle_event_checkins'] loop
      execute format('select count(*) from public.%I', t) into n;
      assert n = 0, coalesce(who, 'anon') || ' (non-member) sees ' || n || ' rows of ' || t;
    end loop;
    assert (select count(*) from public.story_posts where circle_id is not null) = 0,
      coalesce(who, 'anon') || ' (non-member) sees circle clips';
    assert public.is_circle_member('00000000-0000-0000-0000-0000000000b1') = false,
      coalesce(who, 'anon') || ' counted as a member';
    -- Public circles: no raw row for non-members (the listing is the RPC).
    assert (select count(*) from public.circles where visibility = 'public') = 0,
      coalesce(who, 'anon') || ' (non-member) reads raw public circle rows';
    reset role;
  end loop;

  -- An outsider can't read the private circle row; the invitee can (to decide).
  perform public._test_as('out');
  assert (select count(*) from public.circles) = 0, 'outsider reads a circle row';
  perform public._test_as('inv');
  assert (select array_agg(name) from public.circles) = array['Secret circle'], 'invitee cannot read the inviting circle';
  reset role;

  -- The discover listing is how a non-member sees a public circle: headline
  -- fields only, never private circles.
  perform public._test_as('out');
  assert (select array_agg(name order by name) from public.discover_public_circles(null))
       = array['Ask circle', 'Open circle'], 'discover listing wrong for a non-member';
  assert (select member_count from public.discover_public_circles('run')) = 2, 'discover member count wrong';
  -- Members don't get their own circles back in discover.
  perform public._test_as('mem');
  assert (select count(*) from public.discover_public_circles(null)) = 0, 'discover lists circles I am in';
  reset role;

  -- Anon can't call discover at all.
  assert not has_function_privilege('anon', 'public.discover_public_circles(text)', 'execute'),
    'anon can run discover_public_circles';

  -- Joining still works from the listing alone: open circle instantly, ask circle by request.
  perform public._test_as('out');
  insert into public.circle_members (circle_id, user_id, role)
    values ('00000000-0000-0000-0000-0000000000b1', 'out', 'member');
  begin
    insert into public.circle_members (circle_id, user_id, role)
      values ('00000000-0000-0000-0000-0000000000b2', 'out', 'member');
    assert false, 'joined an ask-to-join circle without approval';
  exception when insufficient_privilege then null;
  end;
  insert into public.circle_join_requests (circle_id, requester_id, status)
    values ('00000000-0000-0000-0000-0000000000b2', 'out', 'pending');
  begin
    insert into public.circle_join_requests (circle_id, requester_id, status)
      values ('00000000-0000-0000-0000-0000000000a1', 'out', 'pending');
    assert false, 'requested to join a private circle';
  exception when insufficient_privilege then null;
  end;
  -- Now a member of the open circle, they see its content and row.
  assert (select array_agg(name) from public.circles) = array['Open circle'], 'joined member cannot read their circle';
  assert (select count(*) from public.circle_events) = 1, 'joined member cannot see the circle''s events';
  assert (select count(*) from public.story_posts where circle_id is not null) = 1, 'joined member cannot see its clips';
  reset role;
end $$;

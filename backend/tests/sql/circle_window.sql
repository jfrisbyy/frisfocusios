-- A time-boxed circle closes when its window ends (REQ-388, VISION §15): once
-- end_date passes, new check-offs, contributions and clips are refused, and
-- what's there stays readable. An ongoing circle and one still inside its
-- window take them. Moving end_date (owner) reopens it.
insert into public.profiles (id, name) values ('own', 'Owner'), ('mem', 'Member');
insert into public.circles (id, owner_id, name, type, timeframe_kind, end_date, collective_unit, collective_target) values
  ('00000000-0000-0000-0000-0000000000a1', 'own', 'Closed', 'hybrid', 'time_boxed', now() - interval '1 hour', 'pages', 10),
  ('00000000-0000-0000-0000-0000000000a2', 'own', 'Open window', 'hybrid', 'time_boxed', now() + interval '3 days', 'pages', 10),
  ('00000000-0000-0000-0000-0000000000a3', 'own', 'Ongoing', 'hybrid', 'ongoing', null, 'pages', 10);
insert into public.circle_members (circle_id, user_id, role)
  select id, u, case u when 'own' then 'owner' else 'member' end
  from public.circles, unnest(array['own', 'mem']) u;
insert into public.circle_tasks (id, circle_id, title)
  select gen_random_uuid(), id, 'Write' from public.circles;
-- History from inside the window.
insert into public.circle_task_completions (circle_id, task_id, user_id, completed_on)
  select t.circle_id, t.id, 'mem', current_date - 2 from public.circle_tasks t
  where t.circle_id = '00000000-0000-0000-0000-0000000000a1';
insert into public.circle_contributions (circle_id, user_id, amount) values ('00000000-0000-0000-0000-0000000000a1', 'mem', 4);
insert into public.story_posts (author_id, circle_id, caption) values ('mem', '00000000-0000-0000-0000-0000000000a1', 'day one');

do $$
declare
  closed constant uuid := '00000000-0000-0000-0000-0000000000a1';
  cid uuid;
  tid uuid;
begin
  perform public._test_as('mem');
  select id into tid from public.circle_tasks where circle_id = closed;
  begin
    insert into public.circle_task_completions (circle_id, task_id, user_id) values (closed, tid, 'mem');
    assert false, 'check-off accepted after the window ended';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.circle_contributions (circle_id, user_id, amount) values (closed, 'mem', 1);
    assert false, 'contribution accepted after the window ended';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.story_posts (author_id, circle_id, caption) values ('mem', closed, 'late clip');
    assert false, 'clip accepted after the window ended';
  exception when insufficient_privilege then null;
  end;
  -- Still readable.
  assert (select count(*) from public.circle_task_completions where circle_id = closed) = 1, 'history unreadable';
  assert (select count(*) from public.circle_contributions where circle_id = closed) = 1, 'contributions unreadable';
  assert (select count(*) from public.story_posts where circle_id = closed) = 1, 'clips unreadable';
  assert (select count(*) from public.circles where id = closed) = 1, 'closed circle unreadable';

  -- Open window and ongoing circles take all three.
  foreach cid in array array['00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-0000000000a3']::uuid[] loop
    select id into tid from public.circle_tasks where circle_id = cid;
    insert into public.circle_task_completions (circle_id, task_id, user_id) values (cid, tid, 'mem');
    insert into public.circle_contributions (circle_id, user_id, amount) values (cid, 'mem', 1);
    insert into public.story_posts (author_id, circle_id, caption) values ('mem', cid, 'clip');
  end loop;
  -- A personal clip (no circle) is unaffected.
  insert into public.story_posts (author_id, caption) values ('mem', 'mine');

  -- A member can't reopen it.
  update public.circles set end_date = now() + interval '14 days' where id = closed;
  assert (select end_date < now() from public.circles where id = closed), 'member extended the window';
  reset role;

  -- The owner extends it; it takes check-offs again.
  perform public._test_as('own');
  update public.circles set end_date = now() + interval '14 days' where id = closed;
  reset role;
  perform public._test_as('mem');
  select id into tid from public.circle_tasks where circle_id = closed;
  insert into public.circle_task_completions (circle_id, task_id, user_id) values (closed, tid, 'mem');
  reset role;
end $$;

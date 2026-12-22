-- A pact's lifecycle: accept / decline / end / auto-complete / leave (REQ-210).
-- Only its two people change it, only along the product's path, and both
-- read the same outcome.
insert into public.profiles (id, name) values ('pl-a', 'A'), ('pl-b', 'B'), ('pl-c', 'C');
insert into public.friendships (user_a, user_b) values ('pl-a', 'pl-b'), ('pl-a', 'pl-c'), ('pl-b', 'pl-c');

do $$
declare
  p_accept uuid := '00000000-0000-0000-0000-0000000ad001';
  p_decline uuid := '00000000-0000-0000-0000-0000000ad002';
  p_end uuid := '00000000-0000-0000-0000-0000000ad003';
  p_leave uuid := '00000000-0000-0000-0000-0000000ad004';
  n int;
  r record;
begin
  -- A proposes four pacts to B.
  perform public._test_as('pl-a');
  insert into public.pacts (id, proposer_id, partner_id, status, title, duration_days) values
    (p_accept, 'pl-a', 'pl-b', 'pending', 'Run', 7),
    (p_decline, 'pl-a', 'pl-b', 'pending', 'Swim', 10),
    (p_end, 'pl-a', 'pl-b', 'pending', 'Read', 30),
    (p_leave, 'pl-a', 'pl-b', 'pending', 'Write', 7);
  insert into public.pact_tasks (pact_id, title) select id, title || ' daily' from public.pacts;

  -- The proposer can't accept their own pact, nor decline it.
  begin
    update public.pacts set status = 'active' where id = p_accept;
    assert false, 'the proposer accepted their own pact';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.pacts set status = 'declined' where id = p_decline;
    assert false, 'the proposer declined for the partner';
  exception when insufficient_privilege then null;
  end;
  -- Nor skip straight to completed.
  begin
    update public.pacts set status = 'completed' where id = p_end;
    assert false, 'a pending pact completed';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- A third person changes nothing.
  perform public._test_as('pl-c');
  update public.pacts set status = 'active';
  get diagnostics n = row_count; assert n = 0, 'C accepted a pact';
  delete from public.pacts;
  get diagnostics n = row_count; assert n = 0, 'C deleted a pact';
  reset role;

  -- B accepts one (the window opens for both), declines one, accepts two more.
  perform public._test_as('pl-b');
  update public.pacts set status = 'active' where id in (p_accept, p_end, p_leave);
  get diagnostics n = row_count; assert n = 3, 'the partner could not accept';
  update public.pacts set status = 'declined' where id = p_decline;
  get diagnostics n = row_count; assert n = 1, 'the partner could not decline';
  -- The two people never change.
  begin
    update public.pacts set partner_id = 'pl-c' where id = p_accept;
    assert false, 'the pact changed hands';
  exception when insufficient_privilege then null;
  end;
  -- Declined is terminal.
  begin
    update public.pacts set status = 'active' where id = p_decline;
    assert false, 'a declined pact came back';
  exception when insufficient_privilege then null;
  end;
  -- Both log a day on the pact they'll leave.
  insert into public.pact_completions (pact_id, task_id, user_id)
    select p_leave, t.id, 'pl-b' from public.pact_tasks t where t.pact_id = p_leave;
  reset role;
  perform public._test_as('pl-a');
  insert into public.pact_completions (pact_id, task_id, user_id)
    select p_leave, t.id, 'pl-a' from public.pact_tasks t where t.pact_id = p_leave;

  -- The proposer reads the accepted window: it started today for both.
  select * into r from public.pacts where id = p_accept;
  assert r.status = 'active', 'the proposer does not see it accepted';
  assert r.start_date = current_date, 'the window did not start today';
  assert r.end_date = current_date + 7, 'the window is not the pact''s length';
  assert r.responded_at is not null, 'the answer has no time';
  assert (select status from public.pacts where id = p_decline) = 'declined', 'the proposer does not see the decline';

  -- A ends one by hand; the window ending completes another.
  update public.pacts set status = 'completed' where id = p_end;
  get diagnostics n = row_count; assert n = 1, 'a participant could not end the pact';
  reset role;
  update public.pacts set end_date = current_date - 1 where id = p_accept;
  perform public._test_as('pl-b');
  update public.pacts set status = 'completed' where id = p_accept and end_date <= current_date;
  get diagnostics n = row_count; assert n = 1, 'the window close did not complete the pact';
  -- Completed is terminal.
  begin
    update public.pacts set status = 'active' where id = p_end;
    assert false, 'a completed pact reopened';
  exception when insufficient_privilege then null;
  end;
  assert (select status from public.pacts where id = p_end) = 'completed', 'B does not see the ended pact';
  reset role;

  -- B leaves one: gone for both, tasks and progress with it.
  perform public._test_as('pl-b');
  assert (select count(*) from public.pact_completions where pact_id = p_leave) = 2, 'B cannot see both days';
  delete from public.pacts where id = p_leave;
  get diagnostics n = row_count; assert n = 1, 'the partner could not leave';
  assert (select count(*) from public.pacts where id = p_leave) = 0, 'B still sees the left pact';
  reset role;
  perform public._test_as('pl-a');
  assert (select count(*) from public.pacts where id = p_leave) = 0, 'A still sees the left pact';
  assert (select count(*) from public.pacts) = 3, 'A lost other pacts';
  reset role;

  -- Nothing of the left pact is kept anywhere.
  assert (select count(*) from public.pact_tasks where pact_id = p_leave) = 0, 'left pact tasks kept';
  assert (select count(*) from public.pact_completions where pact_id = p_leave) = 0, 'left pact progress kept';
  -- And both people read the same outcomes.
  assert (select array_agg(status order by title) from public.pacts) = array['completed', 'completed', 'declined'],
    'the outcomes are wrong';
  -- Status is one of the four.
  begin
    update public.pacts set status = 'won' where id = p_end;
    assert false, 'an unknown status was stored';
  exception when check_violation or insufficient_privilege then null;
  end;
end $$;

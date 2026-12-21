-- A pact and its progress are visible only to the two people; only they can update it (REQ-361).
insert into public.profiles (id, name) values ('pc-a', 'A'), ('pc-b', 'B'), ('pc-c', 'C');
-- C is friends with both, so friendship alone must not open the pact.
insert into public.friendships (user_a, user_b) values ('pc-a', 'pc-b'), ('pc-a', 'pc-c'), ('pc-b', 'pc-c');
insert into public.pacts (id, proposer_id, partner_id, status, title)
  values ('00000000-0000-0000-0000-0000000ac001', 'pc-a', 'pc-b', 'pending', 'Run');
insert into public.pact_tasks (id, pact_id, title)
  values ('00000000-0000-0000-0000-0000000ac0f1', '00000000-0000-0000-0000-0000000ac001', 'Run 2k');
insert into public.pact_completions (pact_id, task_id, user_id)
  values ('00000000-0000-0000-0000-0000000ac001', '00000000-0000-0000-0000-0000000ac0f1', 'pc-a');
do $$
declare n int;
begin
  perform public._test_as(null);
  begin
    assert (select count(*) from public.pacts) = 0, 'anon sees pacts';
    assert (select count(*) from public.pact_tasks) = 0, 'anon sees pact tasks';
    assert (select count(*) from public.pact_completions) = 0, 'anon sees pact progress';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- A third user sees nothing and cannot change anything.
  perform public._test_as('pc-c');
  assert (select count(*) from public.pacts) = 0, 'C sees the pact';
  assert (select count(*) from public.pact_tasks) = 0, 'C sees pact tasks';
  assert (select count(*) from public.pact_completions) = 0, 'C sees pact progress';
  update public.pacts set status = 'active' where id = '00000000-0000-0000-0000-0000000ac001';
  get diagnostics n = row_count; assert n = 0, 'C updated the pact';
  delete from public.pacts where id = '00000000-0000-0000-0000-0000000ac001';
  get diagnostics n = row_count; assert n = 0, 'C deleted the pact';
  update public.pact_tasks set title = 'hacked';
  get diagnostics n = row_count; assert n = 0, 'C updated a pact task';
  delete from public.pact_tasks;
  get diagnostics n = row_count; assert n = 0, 'C deleted a pact task';
  update public.pact_completions set completed_on = current_date - 1;
  get diagnostics n = row_count; assert n = 0, 'C updated pact progress';
  delete from public.pact_completions;
  get diagnostics n = row_count; assert n = 0, 'C deleted pact progress';
  begin
    insert into public.pact_completions (pact_id, task_id, user_id)
      values ('00000000-0000-0000-0000-0000000ac001', '00000000-0000-0000-0000-0000000ac0f1', 'pc-c');
    assert false, 'C logged progress on the pact';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.pact_tasks (pact_id, title) values ('00000000-0000-0000-0000-0000000ac001', 'planted');
    assert false, 'C added a pact task';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.pacts (proposer_id, partner_id) values ('pc-a', 'pc-b');
    assert false, 'C proposed a pact as A';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- Both participants see it; each can update it.
  perform public._test_as('pc-b');
  assert (select count(*) from public.pacts) = 1, 'partner cannot see the pact';
  assert (select count(*) from public.pact_tasks) = 1, 'partner cannot see pact tasks';
  assert (select count(*) from public.pact_completions) = 1, 'partner cannot see pact progress';
  update public.pacts set status = 'active', responded_at = now() where id = '00000000-0000-0000-0000-0000000ac001';
  get diagnostics n = row_count; assert n = 1, 'partner cannot accept the pact';
  insert into public.pact_completions (pact_id, task_id, user_id)
    values ('00000000-0000-0000-0000-0000000ac001', '00000000-0000-0000-0000-0000000ac0f1', 'pc-b');
  begin
    insert into public.pact_completions (pact_id, task_id, user_id)
      values ('00000000-0000-0000-0000-0000000ac001', '00000000-0000-0000-0000-0000000ac0f1', 'pc-a');
    assert false, 'partner logged progress as the proposer';
  exception when insufficient_privilege then null;
  end;
  reset role;

  perform public._test_as('pc-a');
  assert (select count(*) from public.pact_completions) = 2, 'proposer cannot see both people''s progress';
  update public.pacts set title = 'Run daily' where id = '00000000-0000-0000-0000-0000000ac001';
  get diagnostics n = row_count; assert n = 1, 'proposer cannot update the pact';
  reset role;

  perform public._test_as('pc-c');
  assert (select count(*) from public.pacts) = 0, 'C sees the accepted pact';
  assert (select count(*) from public.pact_completions) = 0, 'C sees accepted pact progress';
  reset role;

  assert (select status from public.pacts where id = '00000000-0000-0000-0000-0000000ac001') = 'active', 'pact status wrong';
  assert (select title from public.pact_tasks) = 'Run 2k', 'pact task changed';
  assert (select count(*) from public.pact_tasks) = 1, 'pact tasks changed';
end $$;

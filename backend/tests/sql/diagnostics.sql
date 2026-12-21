-- diagnostics_events is insert-only for signed-in users (REQ-285).
do $$
declare n int;
begin
  perform public._test_as('user-a');
  insert into public.diagnostics_events (install_id, kind, name, occurred_at)
    values (gen_random_uuid(), 'crash', 'test', now());
  begin
    select count(*) into n from public.diagnostics_events;
    assert n = 0, 'a user can read diagnostics';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.diagnostics_events set name = 'x';
    get diagnostics n = row_count;
    assert n = 0, 'a user can update diagnostics';
  exception when insufficient_privilege then null;
  end;
  begin
    delete from public.diagnostics_events;
    get diagnostics n = row_count;
    assert n = 0, 'a user can delete diagnostics';
  exception when insufficient_privilege then null;
  end;
  reset role;
  assert (select count(*) from public.diagnostics_events where name = 'test') = 1, 'the insert did not land, or was changed';
end $$;

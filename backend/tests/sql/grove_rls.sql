-- focus_blocks and focus_participants are participant-only (REQ-385): the host and
-- participants read them; a non-participant sees nothing and cannot write.
insert into public.profiles (id, name) values ('gv-h', 'Host'), ('gv-p', 'Part'), ('gv-f', 'Friend'), ('gv-o', 'Out');
insert into public.friendships (user_a, user_b) values ('gv-h', 'gv-p'), ('gv-f', 'gv-h');
insert into public.focus_blocks (id, host_id, label) values ('00000000-0000-0000-0000-0000000b10c1', 'gv-h', 'Deep work');
insert into public.focus_participants (id, block_id, user_id, state)
  values ('00000000-0000-0000-0000-0000000aa001', '00000000-0000-0000-0000-0000000b10c1', 'gv-p', 'joined');
do $$
declare n int; u text;
begin
  perform public._test_as(null);
  begin
    assert (select count(*) from public.focus_blocks) = 0, 'anon sees focus blocks';
    assert (select count(*) from public.focus_participants) = 0, 'anon sees focus participants';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- Non-participants (a friend of the host and a stranger) read nothing.
  foreach u in array array['gv-f', 'gv-o'] loop
    perform public._test_as(u);
    assert (select count(*) from public.focus_blocks) = 0, format('%s sees the block', u);
    assert (select count(*) from public.focus_participants) = 0, format('%s sees participants', u);
    update public.focus_blocks set label = 'hacked';
    get diagnostics n = row_count; assert n = 0, format('%s updated the block', u);
    delete from public.focus_blocks;
    get diagnostics n = row_count; assert n = 0, format('%s deleted the block', u);
    update public.focus_participants set state = 'left';
    get diagnostics n = row_count; assert n = 0, format('%s updated a participant', u);
    delete from public.focus_participants;
    get diagnostics n = row_count; assert n = 0, format('%s removed a participant', u);
    begin
      insert into public.focus_blocks (host_id, label) values ('gv-h', 'planted');
      assert false, format('%s created a block as the host', u);
    exception when insufficient_privilege then null;
    end;
    begin
      insert into public.focus_participants (block_id, user_id)
        values ('00000000-0000-0000-0000-0000000b10c1', 'gv-p');
      assert false, format('%s added someone else to the block', u);
    exception when insufficient_privilege then null;
    end;
    reset role;
  end loop;

  -- A stranger (not the host's friend) cannot join the block.
  perform public._test_as('gv-o');
  begin
    insert into public.focus_participants (block_id, user_id) values ('00000000-0000-0000-0000-0000000b10c1', 'gv-o');
    assert false, 'stranger joined the block';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- Host and participant read the block and the roster.
  foreach u in array array['gv-h', 'gv-p'] loop
    perform public._test_as(u);
    assert (select count(*) from public.focus_blocks) = 1, format('%s cannot see the block', u);
    assert (select count(*) from public.focus_participants) = 1, format('%s cannot see participants', u);
    reset role;
  end loop;

  -- A participant cannot change the block; the host can.
  perform public._test_as('gv-p');
  update public.focus_blocks set label = 'mine now';
  get diagnostics n = row_count; assert n = 0, 'participant updated the host''s block';
  reset role;
  perform public._test_as('gv-h');
  update public.focus_blocks set ended_at = now();
  get diagnostics n = row_count; assert n = 1, 'host cannot end the block';
  reset role;

  assert (select label from public.focus_blocks) = 'Deep work', 'block label changed';
  assert (select count(*) from public.focus_blocks) = 1, 'blocks changed';
  assert (select state from public.focus_participants) = 'joined', 'participant changed';
  assert (select count(*) from public.focus_participants) = 1, 'participants changed';
end $$;
